import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tinyasr_flutter/tinyasr_flutter.dart';

void main() {
  late HttpServer server;
  late Directory tempDir;
  late Map<String, Uint8List> filesOnServer;
  late int requestCount;
  late bool forceError;
  late bool supportRange;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('tinyasr_dl_test_');
    filesOnServer = {};
    requestCount = 0;
    forceError = false;
    supportRange = true;

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest req) async {
      requestCount++;
      if (forceError) {
        req.response.statusCode = HttpStatus.internalServerError;
        await req.response.close();
        return;
      }
      final name = req.uri.pathSegments.isNotEmpty
          ? req.uri.pathSegments.last
          : '';
      final payload = filesOnServer[name];
      if (payload == null) {
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
        return;
      }

      final rangeHeader = req.headers.value(HttpHeaders.rangeHeader);
      if (supportRange &&
          rangeHeader != null &&
          rangeHeader.startsWith('bytes=')) {
        final start = int.tryParse(
          rangeHeader.substring('bytes='.length).split('-').first,
        );
        if (start != null && start >= 0 && start < payload.length) {
          final slice = payload.sublist(start);
          req.response.statusCode = HttpStatus.partialContent;
          req.response.headers.set(
            HttpHeaders.contentLengthHeader,
            slice.length,
          );
          req.response.add(slice);
          await req.response.close();
          return;
        } else {
          req.response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
          await req.response.close();
          return;
        }
      }

      req.response.statusCode = HttpStatus.ok;
      req.response.headers.set(HttpHeaders.contentLengthHeader, payload.length);
      req.response.add(payload);
      await req.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  TinyAsrModel makeFakeModel(String id, Uint8List gzBytes, {String? sha}) {
    return TinyAsrModel(
      id: id,
      displayName: 'Fake $id',
      languages: [id],
      file: TinyAsrModelFile(
        fileName: '$id.tzf.gz',
        sha256: sha ?? sha256.convert(gzBytes).toString(),
        bytes: gzBytes.length,
      ),
    );
  }

  test('downloads, verifies SHA-256, decompresses, and caches', () async {
    final asrRaw = Uint8List.fromList(List.generate(4096, (i) => i % 251));
    final asrGz = Uint8List.fromList(gzip.encode(asrRaw));
    final model = makeFakeModel('fake', asrGz);
    filesOnServer['fake.tzf.gz'] = asrGz;

    // Pre-seed VAD uncompressed so we only test our fake ASR model file.
    await File('${tempDir.path}/silero_vad.onnx').writeAsBytes([1, 2, 3, 4]);

    final downloader = TinyAsrModelDownloader(
      cacheDirectory: tempDir,
      baseUrl: 'http://127.0.0.1:${server.port}',
    );

    final stages = <String>[];
    final result = await downloader.ensure(
      model,
      onProgress: (p) {
        if (p.fileName.startsWith('fake')) stages.add(p.stage);
      },
    );

    expect(await File(result.asrPath).readAsBytes(), asrRaw);
    expect(
      stages,
      containsAllInOrder(['download', 'verify', 'decompress', 'done']),
    );
    expect(requestCount, 1);
    expect(await downloader.isCached(model), isTrue);
    expect(await downloader.cachedSizeBytes(), greaterThan(4000));

    // Second call must hit cache without making any HTTP request.
    await downloader.ensure(model);
    expect(requestCount, 1);

    // Delete removes the model cleanly.
    await downloader.deleteModel(model);
    expect(await downloader.isCached(model), isFalse);
  });

  test('resumes partial download via HTTP Range 206', () async {
    final asrRaw = Uint8List.fromList(
      List.generate(8192, (i) => (i * 7) % 256),
    );
    final asrGz = Uint8List.fromList(gzip.encode(asrRaw));
    final model = makeFakeModel('resume', asrGz);
    filesOnServer['resume.tzf.gz'] = asrGz;
    await File('${tempDir.path}/silero_vad.onnx').writeAsBytes([1, 2, 3, 4]);

    // Pre-seed half of the .part file.
    final half = asrGz.length ~/ 2;
    await File(
      '${tempDir.path}/resume.tzf.gz.part',
    ).writeAsBytes(asrGz.sublist(0, half));

    final downloader = TinyAsrModelDownloader(
      cacheDirectory: tempDir,
      baseUrl: 'http://127.0.0.1:${server.port}',
    );

    final files = await downloader.ensure(model);
    expect(await File(files.asrPath).readAsBytes(), asrRaw);
    expect(requestCount, 1);
  });

  test(
    'throws TinyAsrModelException and removes file on SHA-256 mismatch',
    () async {
      final asrGz = Uint8List.fromList(gzip.encode([10, 20, 30, 40]));
      final model = makeFakeModel('bad', asrGz, sha: '0' * 64);
      filesOnServer['bad.tzf.gz'] = asrGz;
      await File('${tempDir.path}/silero_vad.onnx').writeAsBytes([1, 2, 3, 4]);

      final downloader = TinyAsrModelDownloader(
        cacheDirectory: tempDir,
        baseUrl: 'http://127.0.0.1:${server.port}',
      );

      await expectLater(
        () => downloader.ensure(model),
        throwsA(
          isA<TinyAsrModelException>().having(
            (e) => e.message,
            'message',
            contains('SHA-256 mismatch'),
          ),
        ),
      );
      expect(await File('${tempDir.path}/bad.tzf.gz').exists(), isFalse);
      expect(await downloader.isCached(model), isFalse);
    },
  );

  test(
    'throws TinyAsrModelException on HTTP 500 and clears cache cleanly',
    () async {
      final asrGz = Uint8List.fromList(gzip.encode([1, 2, 3]));
      final model = makeFakeModel('err', asrGz);
      forceError = true;
      await File('${tempDir.path}/silero_vad.onnx').writeAsBytes([1, 2, 3, 4]);

      final downloader = TinyAsrModelDownloader(
        cacheDirectory: tempDir,
        baseUrl: 'http://127.0.0.1:${server.port}',
      );

      await expectLater(
        () => downloader.ensure(model),
        throwsA(isA<TinyAsrModelException>()),
      );

      await downloader.clearCache();
      expect(await downloader.cachedSizeBytes(), 0);
    },
  );
}
