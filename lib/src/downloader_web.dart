import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:web/web.dart' as web;

import 'exceptions.dart';
import 'models.dart';

const String _idbPrefix = 'tinyasr-idb://';
const String _idbName = 'tinyasr_models_v1';
const String _idbStore = 'files';

/// Downloads official TinyASR models in the browser, verifies SHA-256,
/// decompresses gzip via `DecompressionStream`, and caches the uncompressed
/// bytes in IndexedDB.
class TinyAsrModelDownloader {
  /// Creates a web model downloader.
  ///
  /// [baseUrl] optionally overrides the base URL where `<fileName>` files are
  /// fetched from (must allow CORS).
  TinyAsrModelDownloader({
    Object? cacheDirectory,
    Object? httpClient,
    String? baseUrl,
  }) : _baseUrl = baseUrl;

  final String? _baseUrl;

  /// Ensures [model], Silero VAD, and optional extras are cached in IndexedDB.
  Future<TinyAsrModelFiles> ensure(
    TinyAsrModel model, {
    bool paragraphModel = false,
    bool languageId = false,
    void Function(TinyAsrDownloadProgress progress)? onProgress,
  }) async {
    final asrPath = await _ensureFile(model.file, onProgress);
    final vadPath = await _ensureFile(TinyAsrModels.vad, onProgress);
    String? paraPath;
    String? lidPath;
    if (paragraphModel) {
      paraPath = await _ensureFile(TinyAsrModels.tinypar, onProgress);
    }
    if (languageId) {
      lidPath = await _ensureFile(TinyAsrModels.tinylid, onProgress);
    }
    return TinyAsrModelFiles(
      model: model,
      asrPath: asrPath,
      vadPath: vadPath,
      paraPath: paraPath,
      lidPath: lidPath,
    );
  }

  /// Returns whether [model] is cached in IndexedDB.
  Future<bool> isCached(TinyAsrModel model) async {
    final existing = await _idbGet(model.file.uncompressedName);
    return existing != null && existing.isNotEmpty;
  }

  /// Returns ids of all official ASR models cached in IndexedDB.
  Future<List<String>> listCachedModelIds() async {
    final keys = await _idbKeys();
    final keySet = keys.toSet();
    return [
      for (final model in TinyAsrModels.asr)
        if (keySet.contains(model.file.uncompressedName)) model.id,
    ];
  }

  /// Deletes [model] from IndexedDB.
  Future<void> deleteModel(TinyAsrModel model) async {
    await _idbDelete(model.file.uncompressedName);
  }

  /// Clears all cached TinyASR models from IndexedDB.
  Future<void> clearCache() async {
    await _idbClear();
  }

  /// Returns total cached bytes across all entries in IndexedDB.
  Future<int> cachedSizeBytes() async {
    final keys = await _idbKeys();
    var total = 0;
    for (final key in keys) {
      final bytes = await _idbGet(key);
      if (bytes != null) {
        total += bytes.length;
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
    TinyAsrModelFile file,
    void Function(TinyAsrDownloadProgress progress)? onProgress,
  ) async {
    final key = file.uncompressedName;
    final cached = await _idbGet(key);
    if (cached != null && cached.isNotEmpty) {
      onProgress?.call(
        TinyAsrDownloadProgress(
          fileName: key,
          receivedBytes: file.bytes,
          totalBytes: file.bytes,
          stage: 'done',
        ),
      );
      return '$_idbPrefix$key';
    }

    final gzBytes = await _fetchBytes(file, onProgress);

    onProgress?.call(
      TinyAsrDownloadProgress(
        fileName: file.fileName,
        receivedBytes: file.bytes,
        totalBytes: file.bytes,
        stage: 'verify',
      ),
    );
    final digest = sha256.convert(gzBytes).toString();
    if (digest != file.sha256) {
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
    final uncompressed = await _gunzipBytes(gzBytes);
    await _idbPut(key, uncompressed);

    onProgress?.call(
      TinyAsrDownloadProgress(
        fileName: key,
        receivedBytes: file.bytes,
        totalBytes: file.bytes,
        stage: 'done',
      ),
    );
    return '$_idbPrefix$key';
  }

  Future<Uint8List> _fetchBytes(
    TinyAsrModelFile file,
    void Function(TinyAsrDownloadProgress progress)? onProgress,
  ) async {
    final url = _urlFor(file);
    final web.Response response;
    try {
      response = await web.window.fetch(url.toJS).toDart;
    } catch (error) {
      throw TinyAsrModelException(
        'Could not download ${file.fileName} from $url',
        cause: error,
      );
    }
    if (!response.ok) {
      throw TinyAsrModelException(
        'Download failed for ${file.fileName}: HTTP ${response.status} from $url',
      );
    }

    final contentLengthHeader = response.headers.get('content-length');
    final parsedLength = contentLengthHeader != null
        ? int.tryParse(contentLengthHeader)
        : null;
    final total = (parsedLength != null && parsedLength > 0)
        ? parsedLength
        : file.bytes;

    final body = response.body;
    if (body == null) {
      final ab = await response.arrayBuffer().toDart;
      return ab.toDart.asUint8List();
    }

    final reader = body.getReader() as web.ReadableStreamDefaultReader;
    final chunks = <Uint8List>[];
    var received = 0;
    try {
      while (true) {
        final result = await reader.read().toDart;
        if (result.done) {
          break;
        }
        final value = result.value;
        if (value != null) {
          final chunk = (value as JSUint8Array).toDart;
          chunks.add(chunk);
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
      }
    } finally {
      reader.releaseLock();
    }

    final merged = Uint8List(received);
    var offset = 0;
    for (final c in chunks) {
      merged.setAll(offset, c);
      offset += c.length;
    }
    return merged;
  }

  Future<Uint8List> _gunzipBytes(Uint8List gzBytes) async {
    try {
      final blob = web.Blob(<JSAny>[gzBytes.toJS].toJS);
      final ds = web.DecompressionStream('gzip');
      final stream = blob.stream().pipeThrough(ds as web.ReadableWritablePair);
      final resp = web.Response(stream as JSAny);
      final ab = await resp.arrayBuffer().toDart;
      return ab.toDart.asUint8List();
    } catch (error) {
      throw TinyAsrModelException(
        'Could not decompress gzip model bytes in browser',
        cause: error,
      );
    }
  }

  Future<web.IDBDatabase> _openDb() {
    final completer = Completer<web.IDBDatabase>();
    final req = web.window.indexedDB.open(_idbName, 1);
    req.onupgradeneeded = ((web.Event _) {
      final db = req.result as web.IDBDatabase;
      if (!db.objectStoreNames.contains(_idbStore)) {
        db.createObjectStore(_idbStore);
      }
    }).toJS;
    req.onsuccess = ((web.Event _) {
      completer.complete(req.result as web.IDBDatabase);
    }).toJS;
    req.onerror = ((web.Event _) {
      completer.completeError(
        const TinyAsrModelException('Failed to open IndexedDB cache.'),
      );
    }).toJS;
    return completer.future;
  }

  Future<Uint8List?> _idbGet(String key) async {
    final db = await _openDb();
    try {
      final completer = Completer<Uint8List?>();
      final tx = db.transaction(_idbStore.toJS, 'readonly');
      final req = tx.objectStore(_idbStore).get(key.toJS);
      req.onsuccess = ((web.Event _) {
        final res = req.result;
        if (res == null || res.isUndefinedOrNull) {
          completer.complete(null);
        } else {
          completer.complete((res as JSUint8Array).toDart);
        }
      }).toJS;
      req.onerror = ((web.Event _) {
        completer.completeError(
          const TinyAsrModelException('IndexedDB get failed.'),
        );
      }).toJS;
      return await completer.future;
    } finally {
      db.close();
    }
  }

  Future<void> _idbPut(String key, Uint8List bytes) async {
    final db = await _openDb();
    try {
      final completer = Completer<void>();
      final tx = db.transaction(_idbStore.toJS, 'readwrite');
      final req = tx.objectStore(_idbStore).put(bytes.toJS, key.toJS);
      req.onsuccess = ((web.Event _) => completer.complete()).toJS;
      req.onerror = ((web.Event _) {
        completer.completeError(
          const TinyAsrModelException('IndexedDB put failed.'),
        );
      }).toJS;
      await completer.future;
    } finally {
      db.close();
    }
  }

  Future<void> _idbDelete(String key) async {
    final db = await _openDb();
    try {
      final completer = Completer<void>();
      final tx = db.transaction(_idbStore.toJS, 'readwrite');
      final req = tx.objectStore(_idbStore).delete(key.toJS);
      req.onsuccess = ((web.Event _) => completer.complete()).toJS;
      req.onerror = ((web.Event _) {
        completer.completeError(
          const TinyAsrModelException('IndexedDB delete failed.'),
        );
      }).toJS;
      await completer.future;
    } finally {
      db.close();
    }
  }

  Future<void> _idbClear() async {
    final db = await _openDb();
    try {
      final completer = Completer<void>();
      final tx = db.transaction(_idbStore.toJS, 'readwrite');
      final req = tx.objectStore(_idbStore).clear();
      req.onsuccess = ((web.Event _) => completer.complete()).toJS;
      req.onerror = ((web.Event _) {
        completer.completeError(
          const TinyAsrModelException('IndexedDB clear failed.'),
        );
      }).toJS;
      await completer.future;
    } finally {
      db.close();
    }
  }

  Future<List<String>> _idbKeys() async {
    final db = await _openDb();
    try {
      final completer = Completer<List<String>>();
      final tx = db.transaction(_idbStore.toJS, 'readonly');
      final req = tx.objectStore(_idbStore).getAllKeys();
      req.onsuccess = ((web.Event _) {
        final raw = req.result?.dartify();
        if (raw is List) {
          completer.complete(raw.map((e) => e.toString()).toList());
        } else {
          completer.complete(const []);
        }
      }).toJS;
      req.onerror = ((web.Event _) {
        completer.completeError(
          const TinyAsrModelException('IndexedDB getAllKeys failed.'),
        );
      }).toJS;
      return await completer.future;
    } finally {
      db.close();
    }
  }
}
