import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tinyasr_flutter/tinyasr_flutter.dart';

void main() {
  final library = _firstExisting([
    Platform.environment['TINYASR_LIBRARY_PATH'],
    '/workspace/tinyasr_flutter_dev/upstream-tinyasr/target/release/libtinyasr.so',
    '/tmp/tinyasr/target/release/libtinyasr.so',
    '${Directory.current.path}/native-out/host/libtinyasr.so',
    '${Directory.current.path}/linux/prebuilt/x86_64/libtinyasr.so',
  ]);
  final vad = _firstExisting([
    Platform.environment['TINYASR_TEST_VAD'],
    '/workspace/tinyasr_flutter_dev/test_models/silero_vad.onnx',
    '/tmp/tinyasr-models/silero_vad.onnx',
  ]);
  final faModel = _firstExisting([
    Platform.environment['TINYASR_TEST_MODEL'],
    '/workspace/tinyasr_flutter_dev/test_models/fa.tzf',
    '/tmp/tinyasr-models/fa.tzf',
  ]);
  final enModel = _firstExisting([
    Platform.environment['TINYASR_TEST_EN_MODEL'],
    '/workspace/tinyasr_flutter_dev/test_models/en-ru-uk.tzf',
  ]);
  final deModel = _firstExisting([
    Platform.environment['TINYASR_TEST_DE_MODEL'],
    '/workspace/tinyasr_flutter_dev/test_models/fr-de.tzf',
  ]);

  final faWav = _firstExisting([
    Platform.environment['TINYASR_TEST_FA_WAV'],
    '/workspace/tinyasr_flutter_dev/test_audio/fa.wav',
  ]);
  final enWav = _firstExisting([
    Platform.environment['TINYASR_TEST_EN_WAV'],
    '/workspace/tinyasr_flutter_dev/test_audio/en.wav',
  ]);
  final deWav = _firstExisting([
    Platform.environment['TINYASR_TEST_DE_WAV'],
    '/workspace/tinyasr_flutter_dev/test_audio/de.wav',
  ]);

  test('native library opens cleanly', () {
    final lib = openTinyAsrLibrary(libraryPath: library);
    expect(lib, isNotNull);
  }, skip: library == null ? 'libtinyasr.so is not available' : false);

  test(
    'loads Persian model, verifies lifecycle/errors, and transcribes silence + stream',
    () async {
      final dir = await Directory.systemTemp.createTemp('tinyasr_e2e');
      addTearDown(() => dir.delete(recursive: true));
      final wav = File('${dir.path}/silence.wav');
      await wav.writeAsBytes(TinyAsrWav.encodePcm16(Float32List(16000)));

      final engine = await TinyAsrEngine.load(
        asrPath: faModel!,
        vadPath: vad!,
        libraryPath: library,
        threads: 1,
      );

      expect(engine.nativeVersion, 10);
      expect(engine.backendName, 'ffi');
      expect(engine.isDisposed, isFalse);
      expect(engine.languages.map((e) => e.toLowerCase()), contains('fa'));

      final result = await engine.transcribeFile(wav.path, language: 'fa');
      expect(result.language.toLowerCase(), 'fa');
      expect(result.words, isA<List<TinyAsrWord>>());

      // Concurrent stream rejection + stream state machine
      final stream = await engine.startStream(language: 'fa');
      expect(
        () => engine.startStream(language: 'fa'),
        throwsA(isA<TinyAsrException>()),
      );
      await stream.feedPcm(Float32List(1600));
      final finished = await stream.finish();
      expect(finished.language.toLowerCase(), 'fa');
      expect(stream.isClosed, isTrue);
      expect(
        () => stream.feedPcm(Float32List(1600)),
        throwsA(isA<TinyAsrException>()),
      );

      // Invalid language throws TinyAsrException
      await expectLater(
        () => engine.transcribePcm(Float32List(1600), language: 'zz-invalid'),
        throwsA(isA<TinyAsrException>()),
      );

      // Dispose and double-dispose are safe; calls after dispose throw.
      await engine.dispose();
      await engine.dispose();
      expect(engine.isDisposed, isTrue);
      await expectLater(
        () => engine.transcribePcm(Float32List(1600), language: 'fa'),
        throwsA(isA<TinyAsrException>()),
      );
    },
    skip: (library != null && faModel != null && vad != null)
        ? false
        : 'native library or fa.tzf / silero_vad.onnx missing',
  );

  test(
    'transcribes real Persian speech (fa.tzf) via load() and loadBytes() and streaming',
    () async {
      final wavBytes = await File(faWav!).readAsBytes();
      final engine = await TinyAsrEngine.loadBytes(
        asrBytes: await File(faModel!).readAsBytes(),
        vadBytes: await File(vad!).readAsBytes(),
        libraryPath: library,
        threads: 2,
      );
      addTearDown(engine.dispose);

      final result = await engine.transcribeWav(wavBytes, language: 'fa');
      // ignore: avoid_print
      print('LINUX_E2E_FA: ${result.text}');
      expect(result.text.trim(), isNotEmpty);
      expect(result.words, isNotEmpty);
      expect(
        result.text,
        anyOf(contains('سلام'), contains('تهران'), contains('آفلاین')),
      );

      // Also verify live streaming on real Persian speech
      final pcm = TinyAsrWav.decode(wavBytes).samples;
      final stream = await engine.startStream(language: 'fa');
      const step = 3200; // 200 ms chunks
      for (var i = 0; i < pcm.length; i += step) {
        final end = (i + step < pcm.length) ? i + step : pcm.length;
        await stream.feedPcm(Float32List.sublistView(pcm, i, end));
      }
      final streamed = await stream.finish();
      // ignore: avoid_print
      print('LINUX_E2E_FA_STREAM: ${streamed.text}');
      expect(streamed.text.trim(), isNotEmpty);
    },
    skip: (library != null && faModel != null && vad != null && faWav != null)
        ? false
        : 'Persian real audio E2E fixtures not present',
  );

  test(
    'transcribes real English speech (en-ru-uk.tzf)',
    () async {
      final wavBytes = await File(enWav!).readAsBytes();
      final engine = await TinyAsrEngine.load(
        asrPath: enModel!,
        vadPath: vad!,
        libraryPath: library,
        threads: 2,
      );
      addTearDown(engine.dispose);

      final result = await engine.transcribeWav(wavBytes, language: 'en');
      // ignore: avoid_print
      print('LINUX_E2E_EN: ${result.text}');
      expect(result.text.trim(), isNotEmpty);
      expect(result.text.toLowerCase(), contains('offline'));
      expect(result.text.toLowerCase(), contains('speech'));
    },
    skip: (library != null && enModel != null && vad != null && enWav != null)
        ? false
        : 'English real audio E2E fixtures not present',
  );

  test(
    'transcribes real German speech (fr-de.tzf)',
    () async {
      final wavBytes = await File(deWav!).readAsBytes();
      final engine = await TinyAsrEngine.load(
        asrPath: deModel!,
        vadPath: vad!,
        libraryPath: library,
        threads: 2,
      );
      addTearDown(engine.dispose);

      expect(engine.languages.map((e) => e.toLowerCase()), contains('de'));
      final result = await engine.transcribeWav(wavBytes, language: 'de');
      // ignore: avoid_print
      print('LINUX_E2E_DE: ${result.text}');
      expect(result.text.trim(), isNotEmpty);
      expect(
        result.text.toLowerCase(),
        anyOf(contains('hallo'), contains('heute'), contains('offline')),
      );
    },
    skip: (library != null && deModel != null && vad != null && deWav != null)
        ? false
        : 'German real audio E2E fixtures not present',
  );
}

String? _firstExisting(List<String?> paths) {
  for (final path in paths) {
    if (path != null && path.isNotEmpty && File(path).existsSync()) {
      return path;
    }
  }
  return null;
}
