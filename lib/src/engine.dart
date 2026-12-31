import 'dart:async';
import 'dart:typed_data';

import 'exceptions.dart';
import 'result.dart';
import 'wav.dart';
import 'worker_interface.dart';

/// Loaded TinyASR engine.
///
/// On Android, iOS, macOS, Windows, and Linux, inference runs on a background
/// Dart isolate via FFI. On Web, inference runs inside a dedicated Web Worker
/// via WebAssembly (`tinyasr.wasm`).
class TinyAsrEngine {
  TinyAsrEngine._(
    this._worker,
    this.languages,
    this.chunkMs,
    this.nativeVersion,
  );

  final TinyAsrWorkerBackend _worker;

  /// Language codes reported by the loaded `.tzf` model.
  final List<String> languages;

  /// Streaming chunk size in milliseconds (`tinyasr_chunk_ms`).
  final int chunkMs;

  /// Native/WASM library version (`tinyasr_version`, currently 10).
  final int nativeVersion;

  /// Active backend name: `'ffi'` on native platforms, `'wasm'` on Web.
  String get backendName => tinyAsrBackendName;

  /// Whether [dispose] has been called on this engine.
  bool get isDisposed => _disposed;

  bool _disposed = false;
  TinyAsrStream? _activeStream;

  /// Loads models from local paths (native) or browser cache keys / URLs (Web).
  ///
  /// [asrPath] is a `.tzf` file (or `tinyasr-idb://...` key returned by
  /// `TinyAsrModelDownloader` on Web), [vadPath] is `silero_vad.onnx`.
  /// Optional [paraPath] enables paragraph breaks; [lidPath] enables tinylid.
  ///
  /// On native platforms, [libraryPath] optionally overrides the dynamic
  /// library path. On Web, [wasmUrl] optionally overrides the URL to
  /// `tinyasr.wasm` (defaults to `'tinyasr.wasm'`).
  static Future<TinyAsrEngine> load({
    required String asrPath,
    required String vadPath,
    String? paraPath,
    String? lidPath,
    int threads = 1,
    String? libraryPath,
    String? wasmUrl,
  }) async {
    final worker = await spawnTinyAsrWorker();
    try {
      final reply = await worker.request({
        'op': 'load',
        'asrPath': asrPath,
        'vadPath': vadPath,
        'paraPath': paraPath,
        'lidPath': lidPath,
        'threads': threads,
        'libraryPath': libraryPath,
        'wasmUrl': wasmUrl,
      });
      return TinyAsrEngine._(
        worker,
        (reply['languages'] as List).cast<String>(),
        (reply['chunkMs'] as num).toInt(),
        (reply['version'] as num).toInt(),
      );
    } catch (error) {
      await worker.close();
      rethrow;
    }
  }

  /// Loads models directly from uncompressed in-memory bytes.
  ///
  /// Works on all platforms (Android, iOS, macOS, Windows, Linux, and Web).
  static Future<TinyAsrEngine> loadBytes({
    required Uint8List asrBytes,
    required Uint8List vadBytes,
    Uint8List? paraBytes,
    Uint8List? lidBytes,
    int threads = 1,
    String? libraryPath,
    String? wasmUrl,
  }) async {
    final worker = await spawnTinyAsrWorker();
    try {
      final reply = await worker.request({
        'op': 'loadBytes',
        'asrBytes': asrBytes,
        'vadBytes': vadBytes,
        'paraBytes': paraBytes,
        'lidBytes': lidBytes,
        'threads': threads,
        'libraryPath': libraryPath,
        'wasmUrl': wasmUrl,
      });
      return TinyAsrEngine._(
        worker,
        (reply['languages'] as List).cast<String>(),
        (reply['chunkMs'] as num).toInt(),
        (reply['version'] as num).toInt(),
      );
    } catch (error) {
      await worker.close();
      rethrow;
    }
  }

  /// Transcribes a WAV or raw PCM file on native platforms.
  ///
  /// On Web (where there is no local filesystem), use [transcribeWav] or
  /// [transcribePcm] instead.
  Future<TinyAsrResult> transcribeFile(
    String path, {
    required String language,
    int beam = 0,
  }) async {
    _ensureAlive();
    final reply = await _worker.request({
      'op': 'transcribeFile',
      'path': path,
      'language': language,
      'beam': beam,
    });
    return _resultFromReply(reply);
  }

  /// Transcribes 16 kHz mono float PCM in \[-1, 1\].
  Future<TinyAsrResult> transcribePcm(
    Float32List pcm, {
    required String language,
    int beam = 0,
  }) async {
    _ensureAlive();
    final reply = await _worker.request({
      'op': 'transcribePcm',
      'pcm': pcm,
      'language': language,
      'beam': beam,
    });
    return _resultFromReply(reply);
  }

  /// Transcribes WAV bytes.
  ///
  /// When [normalize] is `false` (default), the WAV must already be 16 kHz
  /// mono. When [normalize] is `true`, multi-channel audio is downmixed to
  /// mono and other sample rates are resampled to 16 kHz.
  Future<TinyAsrResult> transcribeWav(
    Uint8List wavBytes, {
    required String language,
    int beam = 0,
    bool normalize = false,
  }) {
    _ensureAlive();
    final pcm = normalize
        ? TinyAsrWav.decodeAndNormalize(wavBytes)
        : TinyAsrWav.decode(wavBytes);
    return transcribePcm(pcm.samples, language: language, beam: beam);
  }

  /// Starts a live recognition session.
  Future<TinyAsrStream> startStream({
    required String language,
    int beam = 0,
    bool lowCpu = false,
  }) async {
    _ensureAlive();
    if (_activeStream != null) {
      throw const TinyAsrException(
        'A streaming session is already active. Call finish() or dispose() first.',
      );
    }
    await _worker.request({
      'op': 'streamStart',
      'language': language,
      'beam': beam,
      'lowCpu': lowCpu,
    });
    final stream = TinyAsrStream._(this, language);
    _activeStream = stream;
    return stream;
  }

  /// Runs tinylid on 16 kHz mono PCM. Requires [lidPath] / [lidBytes] at load time.
  Future<TinyAsrLanguageGuess> detectLanguage(
    Float32List pcm, {
    List<String>? candidates,
  }) async {
    _ensureAlive();
    final reply = await _worker.request({
      'op': 'detect',
      'pcm': pcm,
      'candidates': candidates ?? languages,
    });
    return TinyAsrLanguageGuess(
      language: reply['language'] as String,
      probability: (reply['probability'] as num).toDouble(),
    );
  }

  /// Frees models and stops the background worker. Safe to call multiple times.
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    final stream = _activeStream;
    _activeStream = null;
    if (stream != null) {
      await stream._close(finishNative: false);
    }
    await _worker.close();
  }

  TinyAsrResult _resultFromReply(Map<String, dynamic> reply) {
    final words = [
      for (final item in (reply['words'] as List? ?? const []))
        if (item is Map) TinyAsrWord.fromJson(Map<String, dynamic>.from(item)),
    ];
    return TinyAsrResult(
      text: reply['text'] as String? ?? joinTinyAsrWords(words),
      words: words,
      language: reply['language'] as String? ?? '',
      elapsed: Duration(
        milliseconds: (reply['elapsedMs'] as num?)?.toInt() ?? 0,
      ),
    );
  }

  void _ensureAlive() {
    if (_disposed) {
      throw const TinyAsrException('TinyAsrEngine is disposed.');
    }
  }
}

/// Live transcription session (`startStream` / `feedPcm` / `finish`).
class TinyAsrStream {
  TinyAsrStream._(this._engine, this.language) {
    _subscription = _engine._worker.streamEvents.listen(_onWorkerEvent);
  }

  final TinyAsrEngine _engine;

  /// Language of this session.
  final String language;

  final StreamController<TinyAsrStreamEvent> _events =
      StreamController<TinyAsrStreamEvent>.broadcast();
  final StreamController<TinyAsrPartialResult> _partials =
      StreamController<TinyAsrPartialResult>.broadcast();
  late final StreamSubscription<Map<String, dynamic>> _subscription;

  final List<TinyAsrWord> _committed = [];
  List<TinyAsrWord> _partial = [];
  bool _closed = false;

  /// Whether this streaming session has been finished or disposed.
  bool get isClosed => _closed;

  /// Raw C-API events (`commit`, `partial`, `replace`, `eou`).
  Stream<TinyAsrStreamEvent> get events => _events.stream;

  /// Combined committed + partial text after each native event batch.
  Stream<TinyAsrPartialResult> get partials => _partials.stream;

  /// Feeds 16 kHz mono float PCM. Integer PCM can be converted with
  /// [TinyAsrWav.pcm16LeToFloat32].
  Future<List<TinyAsrStreamEvent>> feedPcm(Float32List pcm) async {
    _ensureOpen();
    final reply = await _engine._worker.request({
      'op': 'streamFeed',
      'pcm': pcm,
    });
    return _applyJson(reply['json'] as String? ?? '[]');
  }

  /// Feeds little-endian 16-bit PCM bytes.
  Future<List<TinyAsrStreamEvent>> feedPcm16(Uint8List pcm16le) {
    return feedPcm(TinyAsrWav.pcm16LeToFloat32(pcm16le));
  }

  /// Ends the stream and runs the second-pass full-context decode.
  Future<TinyAsrResult> finish() async {
    _ensureOpen();
    final started = DateTime.now();
    final reply = await _engine._worker.request({'op': 'streamFinish'});
    _applyJson(reply['json'] as String? ?? '[]');
    await _close(finishNative: true);
    return TinyAsrResult(
      text: joinTinyAsrWords(_committed),
      words: List<TinyAsrWord>.unmodifiable(_committed),
      language: language,
      elapsed: DateTime.now().difference(started),
    );
  }

  /// Drops the session without a final decode. Safe to call multiple times.
  Future<void> dispose() => _close(finishNative: false);

  void _onWorkerEvent(Map<String, dynamic> message) {
    if (_closed) {
      return;
    }
    final json = message['json'] as String?;
    if (json != null) {
      _applyJson(json);
    }
  }

  List<TinyAsrStreamEvent> _applyJson(String json) {
    final parsed = TinyAsrStreamEvent.parseJson(json);
    for (final event in parsed) {
      if (!_events.isClosed) {
        _events.add(event);
      }
      switch (event) {
        case TinyAsrCommitEvent(:final words):
          _committed.addAll(words);
          _partial = [];
        case TinyAsrReplaceEvent(:final words):
          if (words.isNotEmpty) {
            final cut = words.first.start;
            _committed.removeWhere((w) => w.start >= cut - 0.001);
            _committed.addAll(words);
          }
          _partial = [];
        case TinyAsrPartialEvent(:final words):
          _partial = words;
        case TinyAsrEouEvent():
        case TinyAsrUnknownEvent():
          break;
      }
    }
    if (parsed.isNotEmpty && !_partials.isClosed) {
      _partials.add(
        TinyAsrPartialResult(
          committed: joinTinyAsrWords(_committed),
          partial: joinTinyAsrWords(_partial),
          committedWords: List<TinyAsrWord>.unmodifiable(_committed),
          partialWords: List<TinyAsrWord>.unmodifiable(_partial),
        ),
      );
    }
    return parsed;
  }

  Future<void> _close({required bool finishNative}) async {
    if (_closed) {
      return;
    }
    _closed = true;
    if (_engine._activeStream == this) {
      _engine._activeStream = null;
    }
    if (!finishNative && !_engine._disposed) {
      try {
        await _engine._worker.request({'op': 'streamClose'});
      } catch (_) {
        // Ignore if worker already closed.
      }
    }
    await _subscription.cancel();
    await _events.close();
    await _partials.close();
  }

  void _ensureOpen() {
    if (_closed || _engine._disposed) {
      throw const TinyAsrException('TinyAsrStream is closed.');
    }
  }
}
