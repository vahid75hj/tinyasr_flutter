import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import 'exceptions.dart';
import 'models.dart';

/// Downloads official TinyASR models into the app support directory.
class TinyAsrModelDownloader {
  /// Creates a downloader.
  ///
  /// [cacheDirectory] overrides the default `{appSupport}/tinyasr_models`.
  /// [baseUrl] optionally overrides the base URL where `<fileName>` files are
  /// fetched from (useful for mirrors or tests).
  TinyAsrModelDownloader({
    Directory? cacheDirectory,
    HttpClient? httpClient,
    String? baseUrl,
  }) : _cacheDirectory = cacheDirectory,
       _httpClient = httpClient,
       _baseUrl = baseUrl;

  final Directory? _cacheDirectory;
  final HttpClient? _httpClient;
  final String? _baseUrl;

  /// Resolves the cache directory, creating it if needed.
  Future<Directory> cacheDirectory() async {
    final override = _cacheDirectory;
    if (override != null) {
      await override.create(recursive: true);
      return override;
    }
    final support = await getApplicationSupportDirectory();
    final dir = Directory('${support.path}/tinyasr_models');
    await dir.create(recursive: true);
    return dir;
  }

  /// Ensures [model], Silero VAD, and optional extras are cached locally.
  Future<TinyAsrModelFiles> ensure(
    TinyAsrModel model, {
    bool paragraphModel = false,
    bool languageId = false,
    void Function(TinyAsrDownloadProgress progress)? onProgress,
  }) async {
    final dir = await cacheDirectory();
    final asrPath = await _ensureFile(dir, model.file, onProgress);
    final vadPath = await _ensureFile(dir, TinyAsrModels.vad, onProgress);
    String? paraPath;
    String? lidPath;
    if (paragraphModel) {
      paraPath = await _ensureFile(dir, TinyAsrModels.tinypar, onProgress);
    }
    if (languageId) {
      lidPath = await _ensureFile(dir, TinyAsrModels.tinylid, onProgress);
    }
    return TinyAsrModelFiles(
      model: model,
      asrPath: asrPath,
      vadPath: vadPath,
      paraPath: paraPath,
      lidPath: lidPath,
    );
  }

  /// Returns whether [model] (uncompressed `.tzf`) is already cached locally.
  Future<bool> isCached(TinyAsrModel model) async {
    final dir = await cacheDirectory();
    final f = File('${dir.path}/${model.file.uncompressedName}');
    return await f.exists() && await f.length() > 0;
  }

  /// Returns the ids of all official ASR models currently cached locally.
  Future<List<String>> listCachedModelIds() async {
    final ids = <String>[];
    for (final model in TinyAsrModels.asr) {
      if (await isCached(model)) {
        ids.add(model.id);
      }
    }
    return ids;
  }

  /// Deletes the cached files for [model] (both uncompressed and `.gz`/`.part`).
  Future<void> deleteModel(TinyAsrModel model) async {
    final dir = await cacheDirectory();
    for (final name in [
      model.file.uncompressedName,
      model.file.fileName,
      '${model.file.fileName}.part',
      '${model.file.uncompressedName}.part',
    ]) {
      final f = File('${dir.path}/$name');
      if (await f.exists()) {
        await f.delete();
      }
    }
  }

  /// Deletes all cached model files in [cacheDirectory].
  Future<void> clearCache() async {
    final dir = await cacheDirectory();
    if (!await dir.exists()) {
      return;
    }
    await for (final entity in dir.list()) {
      if (entity is File) {
        await entity.delete();
      }
    }
  }

  /// Returns total size in bytes of all files currently stored in [cacheDirectory].
  Future<int> cachedSizeBytes() async {
    final dir = await cacheDirectory();
    if (!await dir.exists()) {
      return 0;
    }
    var total = 0;
    await for (final entity in dir.list()) {
      if (entity is File) {
        total += await entity.length();
      }
    }
    return total;
  }

  String _urlFor(TinyAsrModelFile file) {
    final base = _baseUrl;
    if (base == null || base.isEmpty) {
      return file.url;
    }
    final normalized = base.endsWith('/') ? base : '$base/';
    return '$normalized${file.fileName}';
  }

  Future<String> _ensureFile(
    Directory dir,
    TinyAsrModelFile file,
    void Function(TinyAsrDownloadProgress progress)? onProgress,
  ) async {
    final uncompressed = File('${dir.path}/${file.uncompressedName}');
    if (await uncompressed.exists() && await uncompressed.length() > 0) {
      onProgress?.call(
        TinyAsrDownloadProgress(
          fileName: file.uncompressedName,
          receivedBytes: file.bytes,
          totalBytes: file.bytes,
          stage: 'done',
        ),
      );
      return uncompressed.path;
    }

    final gz = File('${dir.path}/${file.fileName}');
    if (!await gz.exists() || await gz.length() != file.bytes) {
      await _download(file, gz, onProgress);
    }

    onProgress?.call(
      TinyAsrDownloadProgress(
        fileName: file.fileName,
        receivedBytes: file.bytes,
        totalBytes: file.bytes,
        stage: 'verify',
      ),
    );
    final digest = sha256.convert(await gz.readAsBytes()).toString();
    if (digest != file.sha256) {
      await gz.delete();
      throw TinyAsrModelException(
        'SHA-256 mismatch for ${file.fileName}: expected ${file.sha256}, got $digest.',
      );
    }

    onProgress?.call(
      TinyAsrDownloadProgress(
        fileName: file.fileName,
        receivedBytes: file.bytes,
        totalBytes: file.bytes,
        stage: 'decompress',
      ),
    );
    await _gunzip(gz, uncompressed);
    // Remove .gz after successful decompression to save disk space.
    if (await gz.exists()) {
      await gz.delete();
    }
    onProgress?.call(
      TinyAsrDownloadProgress(
        fileName: file.uncompressedName,
        receivedBytes: file.bytes,
        totalBytes: file.bytes,
        stage: 'done',
      ),
    );
    return uncompressed.path;
  }

  Future<void> _download(
    TinyAsrModelFile file,
    File destination,
    void Function(TinyAsrDownloadProgress progress)? onProgress,
  ) async {
    final url = _urlFor(file);
    final client = _httpClient ?? HttpClient();
    final owned = _httpClient == null;
    final tmp = File('${destination.path}.part');
    try {
      var existingBytes = 0;
      if (await tmp.exists()) {
        existingBytes = await tmp.length();
        if (existingBytes >= file.bytes) {
          await tmp.delete();
          existingBytes = 0;
        }
      }

      final request = await client.getUrl(Uri.parse(url));
      request.followRedirects = true;
      request.maxRedirects = 8;
      if (existingBytes > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$existingBytes-');
      }
      var response = await request.close();

      // If server rejects the range (416), restart from byte 0.
      if (response.statusCode == HttpStatus.requestedRangeNotSatisfiable &&
          existingBytes > 0) {
        await response.drain<void>();
        await tmp.delete();
        existingBytes = 0;
        final retry = await client.getUrl(Uri.parse(url));
        retry.followRedirects = true;
        retry.maxRedirects = 8;
        response = await retry.close();
      }

      final isPartial = response.statusCode == HttpStatus.partialContent;
      if (response.statusCode != HttpStatus.ok && !isPartial) {
        await response.drain<void>();
        throw TinyAsrModelException(
          'Download failed for ${file.fileName}: HTTP ${response.statusCode} from $url',
        );
      }

      final fileMode = isPartial ? FileMode.append : FileMode.write;
      var received = isPartial ? existingBytes : 0;
      final total = isPartial
          ? (response.contentLength > 0
                ? existingBytes + response.contentLength
                : file.bytes)
          : (response.contentLength > 0 ? response.contentLength : file.bytes);

      final sink = tmp.openWrite(mode: fileMode);
      try {
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(
            TinyAsrDownloadProgress(
              fileName: file.fileName,
              receivedBytes: received,
              totalBytes: total,
              stage: 'download',
            ),
          );
        }
      } finally {
        await sink.close();
      }
      if (await destination.exists()) {
        await destination.delete();
      }
      await tmp.rename(destination.path);
    } on TinyAsrException {
      rethrow;
    } catch (error) {
      throw TinyAsrModelException(
        'Could not download ${file.fileName} from $url',
        cause: error,
      );
    } finally {
      if (owned) {
        client.close(force: true);
      }
    }
  }

  Future<void> _gunzip(File gz, File destination) async {
    final tmp = File('${destination.path}.part');
    try {
      final input = gz.openRead().transform(gzip.decoder);
      final sink = tmp.openWrite();
      try {
        await sink.addStream(input);
      } finally {
        await sink.close();
      }
      if (await destination.exists()) {
        await destination.delete();
      }
      await tmp.rename(destination.path);
    } catch (error) {
      if (await tmp.exists()) {
        await tmp.delete();
      }
      throw TinyAsrModelException(
        'Could not decompress ${gz.path}',
        cause: error,
      );
    }
  }
}
