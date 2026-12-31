import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tinyasr_flutter/tinyasr_flutter.dart';

Uint8List _buildCustomWav({
  required int audioFormat,
  required int channels,
  required int sampleRate,
  required int bitsPerSample,
  required Uint8List pcmData,
  bool includeFmt = true,
  bool includeData = true,
  Uint8List? extraChunk,
}) {
  final chunks = <int>[];
  void addAscii(List<int> out, String s) => out.addAll(s.codeUnits);
  void addU16(List<int> out, int v) => out.addAll([v & 0xff, (v >> 8) & 0xff]);
  void addU32(List<int> out, int v) => out.addAll([
    v & 0xff,
    (v >> 8) & 0xff,
    (v >> 16) & 0xff,
    (v >> 24) & 0xff,
  ]);

  if (includeFmt) {
    addAscii(chunks, 'fmt ');
    addU32(chunks, 16);
    addU16(chunks, audioFormat);
    addU16(chunks, channels);
    addU32(chunks, sampleRate);
    addU32(chunks, sampleRate * channels * (bitsPerSample ~/ 8));
    addU16(chunks, channels * (bitsPerSample ~/ 8));
    addU16(chunks, bitsPerSample);
  }
  if (extraChunk != null) {
    addAscii(chunks, 'JUNK');
    addU32(chunks, extraChunk.length);
    chunks.addAll(extraChunk);
    if (extraChunk.length.isOdd) chunks.add(0);
  }
  if (includeData) {
    addAscii(chunks, 'data');
    addU32(chunks, pcmData.length);
    chunks.addAll(pcmData);
  }

  final out = <int>[];
  addAscii(out, 'RIFF');
  addU32(out, 4 + chunks.length);
  addAscii(out, 'WAVE');
  out.addAll(chunks);
  return Uint8List.fromList(out);
}

void main() {
  test('round-trips 16 kHz mono PCM WAV', () {
    final samples = Float32List.fromList([0.0, 0.5, -0.5, 0.25, -1.0, 1.0]);
    final wav = TinyAsrWav.encodePcm16(samples);
    final decoded = TinyAsrWav.decode(wav);

    expect(decoded.sampleRate, tinyAsrSampleRate);
    expect(decoded.channels, 1);
    expect(decoded.samples.length, samples.length);
    for (var i = 0; i < samples.length; i++) {
      expect(decoded.samples[i], closeTo(samples[i], 0.001));
    }
  });

  test('decodes 32-bit IEEE float WAV with odd-length JUNK chunk', () {
    final f32 = Float32List.fromList([0.0, 0.25, -0.75, 0.5]);
    final wav = _buildCustomWav(
      audioFormat: 3,
      channels: 1,
      sampleRate: 16000,
      bitsPerSample: 32,
      pcmData: f32.buffer.asUint8List(),
      extraChunk: Uint8List.fromList([1, 2, 3]), // odd length -> 1 pad byte
    );
    final decoded = TinyAsrWav.decode(wav);
    expect(decoded.samples.length, 4);
    expect(decoded.samples[2], closeTo(-0.75, 1e-6));
  });

  test('rejects non-WAV bytes and truncated buffers with clear errors', () {
    expect(
      () => TinyAsrWav.decode(Uint8List.fromList([1, 2, 3])),
      throwsA(isA<TinyAsrAudioException>()),
    );
    expect(
      () => TinyAsrWav.decode(Uint8List(64)),
      throwsA(isA<TinyAsrAudioException>()),
    );
    final missingFmt = _buildCustomWav(
      audioFormat: 1,
      channels: 1,
      sampleRate: 16000,
      bitsPerSample: 16,
      pcmData: Uint8List(8),
      includeFmt: false,
    );
    expect(
      () => TinyAsrWav.decode(missingFmt),
      throwsA(isA<TinyAsrAudioException>()),
    );
    final missingData = _buildCustomWav(
      audioFormat: 1,
      channels: 1,
      sampleRate: 16000,
      bitsPerSample: 16,
      pcmData: Uint8List(8),
      includeData: false,
    );
    expect(
      () => TinyAsrWav.decode(missingData),
      throwsA(isA<TinyAsrAudioException>()),
    );
  });

  test('rejects stereo and non-16 kHz WAV files in strict decode()', () {
    final stereo = TinyAsrWav.encodePcm16(Float32List(16));
    ByteData.sublistView(stereo).setUint16(22, 2, Endian.little);
    expect(
      () => TinyAsrWav.decode(stereo),
      throwsA(isA<TinyAsrAudioException>()),
    );

    final rate44k = TinyAsrWav.encodePcm16(Float32List(16), sampleRate: 44100);
    expect(
      () => TinyAsrWav.decode(rate44k),
      throwsA(isA<TinyAsrAudioException>()),
    );
  });

  test(
    'decodeAndNormalize downmixes stereo and resamples 48 kHz to 16 kHz',
    () {
      // 480 frames of stereo 48 kHz -> 10 ms -> 160 samples at 16 kHz mono.
      const frames = 480;
      final interleaved = Int16List(frames * 2);
      for (var i = 0; i < frames; i++) {
        interleaved[i * 2] = 16384; // +0.5
        interleaved[i * 2 + 1] = 0; // 0.0 -> average +0.25
      }
      final wav = _buildCustomWav(
        audioFormat: 1,
        channels: 2,
        sampleRate: 48000,
        bitsPerSample: 16,
        pcmData: interleaved.buffer.asUint8List(),
      );

      final normalized = TinyAsrWav.decodeAndNormalize(wav);
      expect(normalized.sampleRate, 16000);
      expect(normalized.channels, 1);
      expect(normalized.samples.length, 160);
      expect(normalized.samples[10], closeTo(0.25, 0.01));
      expect(normalized.duration.inMilliseconds, 10);
    },
  );

  test('downmixToMono and resampleLinear validate inputs', () {
    expect(
      () => TinyAsrWav.downmixToMono(Float32List(3), 2),
      throwsA(isA<TinyAsrAudioException>()),
    );
    expect(
      () => TinyAsrWav.downmixToMono(Float32List(4), 0),
      throwsA(isA<TinyAsrAudioException>()),
    );
    expect(
      () => TinyAsrWav.resampleLinear(Float32List(10), 0, 16000),
      throwsA(isA<TinyAsrAudioException>()),
    );
    expect(TinyAsrWav.resampleLinear(Float32List(0), 48000, 16000), isEmpty);
  });

  test('converts 16-bit and 32-bit PCM to float and rejects odd lengths', () {
    final bytes = Uint8List.fromList([0x00, 0x40, 0x00, 0xC0]);
    final pcm = TinyAsrWav.pcm16LeToFloat32(bytes);
    expect(pcm.length, 2);
    expect(pcm[0], closeTo(0.5, 0.001));
    expect(pcm[1], closeTo(-0.5, 0.001));

    expect(
      () => TinyAsrWav.pcm16LeToFloat32(Uint8List(3)),
      throwsA(isA<TinyAsrAudioException>()),
    );
    expect(
      () => TinyAsrWav.float32LeToFloat32(Uint8List(6)),
      throwsA(isA<TinyAsrAudioException>()),
    );
  });
}
