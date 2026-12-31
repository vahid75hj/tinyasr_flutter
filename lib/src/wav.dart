import 'dart:typed_data';

import 'exceptions.dart';

/// TinyASR requires mono 16 kHz float samples in \[-1, 1\].
const int tinyAsrSampleRate = 16000;

/// Decoded PCM ready for TinyASR.
class TinyAsrPcm {
  /// Creates a PCM buffer.
  const TinyAsrPcm({
    required this.samples,
    required this.sampleRate,
    required this.channels,
  });

  /// Mono samples in \[-1, 1\].
  final Float32List samples;

  /// Sample rate of [samples]. Always 16 kHz after [TinyAsrWav.decode].
  final int sampleRate;

  /// Channel count. Always 1 after [TinyAsrWav.decode].
  final int channels;

  /// Duration of the clip.
  Duration get duration =>
      Duration(microseconds: (samples.length * 1000000 / sampleRate).round());
}

/// Pure-Dart WAV / PCM helpers for TinyASR input.
class TinyAsrWav {
  TinyAsrWav._();

  /// Decodes a WAV file to 16 kHz mono float PCM.
  ///
  /// Supported encodings:
  /// * PCM integer, 16-bit (`audioFormat == 1`)
  /// * IEEE float, 32-bit (`audioFormat == 3`)
  ///
  /// The file must be mono and 16 kHz. Other layouts fail with a
  /// [TinyAsrAudioException] that names the actual format.
  static TinyAsrPcm decode(Uint8List bytes) {
    if (bytes.length < 44) {
      throw const TinyAsrAudioException(
        'WAV file is too small to contain a RIFF header. '
        'Provide a 16 kHz mono 16-bit PCM WAV, or raw 16-bit PCM.',
      );
    }
    final data = ByteData.sublistView(bytes);
    final riff = _ascii(bytes, 0, 4);
    final wave = _ascii(bytes, 8, 4);
    if (riff != 'RIFF' || wave != 'WAVE') {
      throw TinyAsrAudioException(
        'Not a WAV file (expected RIFF/WAVE, got "$riff"/"$wave"). '
        'TinyASR accepts 16 kHz mono WAV or raw 16-bit little-endian PCM.',
      );
    }

    var offset = 12;
    int? audioFormat;
    int? channels;
    int? sampleRate;
    int? bitsPerSample;
    Uint8List? pcmBytes;

    while (offset + 8 <= bytes.length) {
      final chunkId = _ascii(bytes, offset, 4);
      final chunkSize = data.getUint32(offset + 4, Endian.little);
      final chunkData = offset + 8;
      if (chunkData + chunkSize > bytes.length) {
        throw TinyAsrAudioException(
          'WAV chunk "$chunkId" is truncated '
          '(needs $chunkSize bytes at offset $chunkData, file is ${bytes.length}).',
        );
      }
      if (chunkId == 'fmt ') {
        if (chunkSize < 16) {
          throw const TinyAsrAudioException(
            'WAV fmt chunk is smaller than 16 bytes.',
          );
        }
        audioFormat = data.getUint16(chunkData, Endian.little);
        channels = data.getUint16(chunkData + 2, Endian.little);
        sampleRate = data.getUint32(chunkData + 4, Endian.little);
        bitsPerSample = data.getUint16(chunkData + 14, Endian.little);
      } else if (chunkId == 'data') {
        pcmBytes = Uint8List.sublistView(
          bytes,
          chunkData,
          chunkData + chunkSize,
        );
      }
      offset = chunkData + chunkSize + (chunkSize.isOdd ? 1 : 0);
    }

    if (audioFormat == null ||
        channels == null ||
        sampleRate == null ||
        bitsPerSample == null) {
      throw const TinyAsrAudioException('WAV file is missing a fmt chunk.');
    }
    if (pcmBytes == null) {
      throw const TinyAsrAudioException('WAV file is missing a data chunk.');
    }
    if (channels != 1) {
      throw TinyAsrAudioException(
        'TinyASR requires mono audio, but this WAV has $channels channels. '
        'Downmix to a single channel before transcription.',
      );
    }
    if (sampleRate != tinyAsrSampleRate) {
      throw TinyAsrAudioException(
        'TinyASR requires 16 kHz audio, but this WAV is $sampleRate Hz. '
        'Resample to 16000 Hz before transcription.',
      );
    }

    final Float32List samples;
    if (audioFormat == 1 && bitsPerSample == 16) {
      samples = pcm16LeToFloat32(pcmBytes);
    } else if (audioFormat == 3 && bitsPerSample == 32) {
      samples = float32LeToFloat32(pcmBytes);
    } else {
      throw TinyAsrAudioException(
        'Unsupported WAV encoding: format=$audioFormat, bits=$bitsPerSample. '
        'Use 16-bit PCM (format 1) or 32-bit IEEE float (format 3).',
      );
    }

    return TinyAsrPcm(
      samples: samples,
      sampleRate: sampleRate,
      channels: channels,
    );
  }

  /// Converts little-endian signed 16-bit PCM to float samples in \[-1, 1\].
  static Float32List pcm16LeToFloat32(Uint8List bytes) {
    if (bytes.length.isOdd) {
      throw TinyAsrAudioException(
        '16-bit PCM length must be even, got ${bytes.length} bytes.',
      );
    }
    final count = bytes.length ~/ 2;
    final out = Float32List(count);
    final data = ByteData.sublistView(bytes);
    for (var i = 0; i < count; i++) {
      out[i] = data.getInt16(i * 2, Endian.little) / 32768.0;
    }
    return out;
  }

  /// Interprets little-endian 32-bit float PCM.
  static Float32List float32LeToFloat32(Uint8List bytes) {
    if (bytes.length % 4 != 0) {
      throw TinyAsrAudioException(
        '32-bit float PCM length must be a multiple of 4, got ${bytes.length} bytes.',
      );
    }
    final count = bytes.length ~/ 4;
    final out = Float32List(count);
    final data = ByteData.sublistView(bytes);
    for (var i = 0; i < count; i++) {
      out[i] = data.getFloat32(i * 4, Endian.little);
    }
    return out;
  }

  /// Builds a 16 kHz mono 16-bit PCM WAV from float samples. Useful for tests.
  static Uint8List encodePcm16(
    Float32List samples, {
    int sampleRate = tinyAsrSampleRate,
  }) {
    final dataSize = samples.length * 2;
    final bytes = Uint8List(44 + dataSize);
    final data = ByteData.sublistView(bytes);
    void ascii(int offset, String value) {
      for (var i = 0; i < value.length; i++) {
        bytes[offset + i] = value.codeUnitAt(i);
      }
    }

    ascii(0, 'RIFF');
    data.setUint32(4, 36 + dataSize, Endian.little);
    ascii(8, 'WAVE');
    ascii(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little);
    data.setUint16(22, 1, Endian.little);
    data.setUint32(24, sampleRate, Endian.little);
    data.setUint32(28, sampleRate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    ascii(36, 'data');
    data.setUint32(40, dataSize, Endian.little);
    for (var i = 0; i < samples.length; i++) {
      final clipped = samples[i].clamp(-1.0, 1.0);
      data.setInt16(44 + i * 2, (clipped * 32767.0).round(), Endian.little);
    }
    return bytes;
  }

  /// Decodes a WAV file and normalizes it to 16 kHz mono float PCM.
  ///
  /// Unlike [decode], multi-channel audio is averaged to mono and sample rates
  /// other than 16 kHz are linearly resampled to 16 kHz.
  static TinyAsrPcm decodeAndNormalize(Uint8List bytes) {
    if (bytes.length < 44) {
      throw const TinyAsrAudioException(
        'WAV file is too small to contain a RIFF header. '
        'Provide a 16 kHz mono 16-bit PCM WAV, or raw 16-bit PCM.',
      );
    }
    final data = ByteData.sublistView(bytes);
    final riff = _ascii(bytes, 0, 4);
    final wave = _ascii(bytes, 8, 4);
    if (riff != 'RIFF' || wave != 'WAVE') {
      throw TinyAsrAudioException(
        'Not a WAV file (expected RIFF/WAVE, got "$riff"/"$wave"). '
        'TinyASR accepts 16 kHz mono WAV or raw 16-bit little-endian PCM.',
      );
    }

    var offset = 12;
    int? audioFormat;
    int? channels;
    int? sampleRate;
    int? bitsPerSample;
    Uint8List? pcmBytes;

    while (offset + 8 <= bytes.length) {
      final chunkId = _ascii(bytes, offset, 4);
      final chunkSize = data.getUint32(offset + 4, Endian.little);
      final chunkData = offset + 8;
      if (chunkData + chunkSize > bytes.length) {
        throw TinyAsrAudioException(
          'WAV chunk "$chunkId" is truncated '
          '(needs $chunkSize bytes at offset $chunkData, file is ${bytes.length}).',
        );
      }
      if (chunkId == 'fmt ') {
        if (chunkSize < 16) {
          throw const TinyAsrAudioException(
            'WAV fmt chunk is smaller than 16 bytes.',
          );
        }
        audioFormat = data.getUint16(chunkData, Endian.little);
        channels = data.getUint16(chunkData + 2, Endian.little);
        sampleRate = data.getUint32(chunkData + 4, Endian.little);
        bitsPerSample = data.getUint16(chunkData + 14, Endian.little);
      } else if (chunkId == 'data') {
        pcmBytes = Uint8List.sublistView(
          bytes,
          chunkData,
          chunkData + chunkSize,
        );
      }
      offset = chunkData + chunkSize + (chunkSize.isOdd ? 1 : 0);
    }

    if (audioFormat == null ||
        channels == null ||
        sampleRate == null ||
        bitsPerSample == null) {
      throw const TinyAsrAudioException('WAV file is missing a fmt chunk.');
    }
    if (pcmBytes == null) {
      throw const TinyAsrAudioException('WAV file is missing a data chunk.');
    }
    if (channels < 1) {
      throw TinyAsrAudioException('Invalid channel count: $channels.');
    }
    if (sampleRate < 1) {
      throw TinyAsrAudioException('Invalid sample rate: $sampleRate.');
    }

    Float32List samples;
    if (audioFormat == 1 && bitsPerSample == 16) {
      samples = pcm16LeToFloat32(pcmBytes);
    } else if (audioFormat == 3 && bitsPerSample == 32) {
      samples = float32LeToFloat32(pcmBytes);
    } else {
      throw TinyAsrAudioException(
        'Unsupported WAV encoding: format=$audioFormat, bits=$bitsPerSample. '
        'Use 16-bit PCM (format 1) or 32-bit IEEE float (format 3).',
      );
    }

    if (channels > 1) {
      samples = downmixToMono(samples, channels);
    }
    if (sampleRate != tinyAsrSampleRate) {
      samples = resampleLinear(samples, sampleRate, tinyAsrSampleRate);
    }

    return TinyAsrPcm(
      samples: samples,
      sampleRate: tinyAsrSampleRate,
      channels: 1,
    );
  }

  /// Averages interleaved multi-channel PCM into a single mono channel.
  static Float32List downmixToMono(Float32List interleaved, int channels) {
    if (channels < 1) {
      throw TinyAsrAudioException('Channel count must be >= 1, got $channels.');
    }
    if (channels == 1) {
      return interleaved;
    }
    if (interleaved.length % channels != 0) {
      throw TinyAsrAudioException(
        'Interleaved sample count (${interleaved.length}) is not divisible by '
        'channel count ($channels).',
      );
    }
    final frames = interleaved.length ~/ channels;
    final out = Float32List(frames);
    for (var i = 0; i < frames; i++) {
      var sum = 0.0;
      final base = i * channels;
      for (var c = 0; c < channels; c++) {
        sum += interleaved[base + c];
      }
      out[i] = sum / channels;
    }
    return out;
  }

  /// Linearly resamples mono float PCM from [fromRate] Hz to [toRate] Hz.
  static Float32List resampleLinear(
    Float32List input,
    int fromRate,
    int toRate,
  ) {
    if (fromRate <= 0 || toRate <= 0) {
      throw TinyAsrAudioException(
        'Sample rates must be positive (from=$fromRate, to=$toRate).',
      );
    }
    if (fromRate == toRate || input.isEmpty) {
      return Float32List.fromList(input);
    }
    final outLen = (input.length * toRate / fromRate).round();
    if (outLen <= 0) {
      return Float32List(0);
    }
    final out = Float32List(outLen);
    final ratio = fromRate / toRate;
    for (var i = 0; i < outLen; i++) {
      final pos = i * ratio;
      final idx = pos.floor();
      final frac = pos - idx;
      if (idx + 1 < input.length) {
        out[i] = input[idx] * (1.0 - frac) + input[idx + 1] * frac;
      } else {
        out[i] = input[input.length - 1];
      }
    }
    return out;
  }

  static String _ascii(Uint8List bytes, int offset, int length) {
    return String.fromCharCodes(bytes.sublist(offset, offset + length));
  }
}
