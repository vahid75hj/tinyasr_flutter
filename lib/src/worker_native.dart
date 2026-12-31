import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'bindings/tinyasr_bindings.dart';
import 'exceptions.dart';
import 'native_library_native.dart';
import 'result.dart';
import 'wav.dart';
import 'worker_interface.dart';

/// Name of the native FFI backend.
String get tinyAsrBackendName => 'ffi';

/// Spawns the native isolate worker.
Future<TinyAsrWorkerBackend> spawnTinyAsrWorker() => TinyAsrWorker.spawn();

/// Commands executed on the TinyASR worker isolate.
class TinyAsrWorker implements TinyAsrWorkerBackend {
  TinyAsrWorker._(this._commands, this._events, this._isolate);

  final SendPort _commands;
  final ReceivePort _events;
  final Isolate _isolate;
  final Map<int, Completer<Map<String, dynamic>>> _pending = {};
  final StreamController<Map<String, dynamic>> _streamEvents =
      StreamController<Map<String, dynamic>>.broadcast();
  int _nextId = 1;
  bool _closed = false;

  /// Stream of unsolicited worker events (streaming partials).
  @override
  Stream<Map<String, dynamic>> get streamEvents => _streamEvents.stream;

  /// Spawns the worker isolate and waits until it is ready.
  static Future<TinyAsrWorker> spawn() async {
    final ready = ReceivePort();
    final isolate = await Isolate.spawn(_workerMain, ready.sendPort);
    final commands = await ready.first as SendPort;
    ready.close();
    final events = ReceivePort();
    final worker = TinyAsrWorker._(commands, events, isolate);
    events.listen(worker._onMessage);
    commands.send({'op': 'attach', 'port': events.sendPort});
    return worker;
  }

  void _onMessage(dynamic message) {
    if (message is! Map) {
      return;
    }
    final map = Map<String, dynamic>.from(message);
    if (map['stream'] == true) {
      _streamEvents.add(map);
      return;
    }
    final id = map['id'] as int?;
    if (id == null) {
      return;
    }
    final completer = _pending.remove(id);
    completer?.complete(map);
  }

  @override
  Future<Map<String, dynamic>> request(Map<String, dynamic> payload) {
    if (_closed) {
      throw const TinyAsrException('TinyASR engine is disposed.');
    }
    final id = _nextId++;
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    _commands.send({...payload, 'id': id});
    return completer.future.then((reply) {
      if (reply['ok'] == true) {
        return reply;
      }
      throw TinyAsrException(
        reply['error'] as String? ?? 'TinyASR worker failed',
      );
    });
  }

  /// Stops the isolate after native resources are freed.
  @override
  Future<void> close() async {
    if (_closed) {
      return;
    }
    try {
      await request({'op': 'dispose'});
    } catch (_) {
      // Isolate may already be gone.
    }
    _closed = true;
    _events.close();
    await _streamEvents.close();
    _isolate.kill(priority: Isolate.immediate);
  }
}

void _workerMain(SendPort ready) {
  final inbox = ReceivePort();
  ready.send(inbox.sendPort);
  _NativeRuntime? runtime;
  SendPort? events;

  inbox.listen((dynamic message) {
    if (message is! Map) {
      return;
    }
    final map = Map<String, dynamic>.from(message);
    if (map['op'] == 'attach') {
      events = map['port'] as SendPort;
      return;
    }
    final id = map['id'] as int?;
    try {
      switch (map['op'] as String?) {
        case 'load':
          runtime?.dispose();
          runtime = _NativeRuntime.load(map);
          events?.send({
            'id': id,
            'ok': true,
            'languages': runtime!.languages,
            'chunkMs': runtime!.chunkMs,
            'version': runtime!.version,
          });
        case 'loadBytes':
          runtime?.dispose();
          runtime = _NativeRuntime.loadBytes(map);
          events?.send({
            'id': id,
            'ok': true,
            'languages': runtime!.languages,
            'chunkMs': runtime!.chunkMs,
            'version': runtime!.version,
          });
        case 'transcribePcm':
          final result = runtime!.transcribePcm(
            map['pcm'] as Float32List,
            language: map['language'] as String,
            beam: map['beam'] as int? ?? 0,
          );
          events?.send({'id': id, 'ok': true, ...result});
        case 'transcribeFile':
          final result = runtime!.transcribeFile(
            map['path'] as String,
            language: map['language'] as String,
            beam: map['beam'] as int? ?? 0,
          );
          events?.send({'id': id, 'ok': true, ...result});
        case 'streamStart':
          runtime!.streamStart(
            language: map['language'] as String,
            beam: map['beam'] as int? ?? 0,
            lowCpu: map['lowCpu'] as bool? ?? false,
          );
          events?.send({'id': id, 'ok': true});
        case 'streamFeed':
          final json = runtime!.streamFeed(map['pcm'] as Float32List);
          events?.send({'id': id, 'ok': true, 'json': json});
          events?.send({'stream': true, 'json': json});
        case 'streamFinish':
          final json = runtime!.streamFinish();
          events?.send({'id': id, 'ok': true, 'json': json});
          events?.send({'stream': true, 'json': json, 'finished': true});
        case 'streamClose':
          runtime!.streamClose();
          events?.send({'id': id, 'ok': true});
        case 'detect':
          final guess = runtime!.detectLanguage(
            map['pcm'] as Float32List,
            candidates: (map['candidates'] as List?)?.cast<String>(),
          );
          events?.send({'id': id, 'ok': true, ...guess});
        case 'dispose':
          runtime?.dispose();
          runtime = null;
          events?.send({'id': id, 'ok': true});
        default:
          events?.send({
            'id': id,
            'ok': false,
            'error': 'Unknown worker op ${map['op']}',
          });
      }
    } catch (error) {
      events?.send({'id': id, 'ok': false, 'error': error.toString()});
    }
  });
}

class _NativeRuntime implements Finalizable {
  _NativeRuntime({
    required this.library,
    required this.bindings,
    required this.models,
    required this.languages,
    required this.chunkMs,
    required this.version,
    this.lid,
  });

  final DynamicLibrary library;
  final TinyAsrBindings bindings;
  final Pointer<tinyasr_models> models;
  final List<String> languages;
  final int chunkMs;
  final int version;
  Pointer<TinylidModel>? lid;
  Pointer<tinyasr_session>? session;
  bool disposed = false;

  late final NativeFinalizer _modelsFinalizer = NativeFinalizer(
    library
        .lookup<NativeFunction<Void Function(Pointer<tinyasr_models>)>>(
          'tinyasr_free',
        )
        .cast(),
  );
  late final NativeFinalizer _sessionFinalizer = NativeFinalizer(
    library
        .lookup<NativeFunction<Void Function(Pointer<tinyasr_session>)>>(
          'tinyasr_session_free',
        )
        .cast(),
  );
  late final NativeFinalizer _lidFinalizer = NativeFinalizer(
    library
        .lookup<NativeFunction<Void Function(Pointer<TinylidModel>)>>(
          'tinylid_free',
        )
        .cast(),
  );

  static _NativeRuntime loadBytes(Map<String, dynamic> map) {
    final library = openTinyAsrLibrary(
      libraryPath: map['libraryPath'] as String?,
    );
    final bindings = TinyAsrBindings(library);
    final asrBytes = map['asrBytes'] as Uint8List;
    final vadBytes = map['vadBytes'] as Uint8List;
    if (asrBytes.isEmpty) {
      throw const TinyAsrException('Recognizer model bytes are empty.');
    }
    if (vadBytes.isEmpty) {
      throw const TinyAsrException('VAD model bytes are empty.');
    }

    final err = calloc<Char>(512);
    final asrPtr = calloc<Uint8>(asrBytes.length);
    final vadPtr = calloc<Uint8>(vadBytes.length);
    try {
      asrPtr.asTypedList(asrBytes.length).setAll(0, asrBytes);
      vadPtr.asTypedList(vadBytes.length).setAll(0, vadBytes);
      final models = bindings.tinyasr_load(
        asrPtr,
        asrBytes.length,
        vadPtr,
        vadBytes.length,
        err,
        512,
      );
      if (models == nullptr) {
        throw TinyAsrException(
          'tinyasr_load failed: ${err.cast<Utf8>().toDartString()}',
        );
      }
      final threads = map['threads'] as int? ?? 1;
      if (threads > 1) {
        bindings.tinyasr_set_threads(models, threads);
      }
      final paraBytes = map['paraBytes'] as Uint8List?;
      if (paraBytes != null && paraBytes.isNotEmpty) {
        final paraPtr = calloc<Uint8>(paraBytes.length);
        try {
          paraPtr.asTypedList(paraBytes.length).setAll(0, paraBytes);
          final ok = bindings.tinyasr_set_para(
            models,
            paraPtr,
            paraBytes.length,
            err,
            512,
          );
          if (ok != 0) {
            bindings.tinyasr_free(models);
            throw TinyAsrException(
              'tinyasr_set_para failed: ${err.cast<Utf8>().toDartString()}',
            );
          }
        } finally {
          calloc.free(paraPtr);
        }
      }

      Pointer<TinylidModel>? lid;
      final lidBytes = map['lidBytes'] as Uint8List?;
      if (lidBytes != null && lidBytes.isNotEmpty) {
        final lidPtr = calloc<Uint8>(lidBytes.length);
        try {
          lidPtr.asTypedList(lidBytes.length).setAll(0, lidBytes);
          lid = bindings.tinylid_load(lidPtr, lidBytes.length);
          if (lid == nullptr) {
            bindings.tinyasr_free(models);
            throw const TinyAsrException('tinylid_load failed.');
          }
          if (threads > 1) {
            bindings.tinylid_set_threads(lid, threads);
          }
          final vadRc = bindings.tinylid_set_vad(lid, vadPtr, vadBytes.length);
          if (vadRc != 0) {
            bindings.tinylid_free(lid);
            bindings.tinyasr_free(models);
            throw TinyAsrException('tinylid_set_vad failed (code $vadRc).');
          }
        } finally {
          calloc.free(lidPtr);
        }
      }

      final count = bindings.tinyasr_lang_count(models);
      final languages = <String>[];
      for (var i = 0; i < count; i++) {
        final langPtr = bindings.tinyasr_lang(models, i);
        if (langPtr != nullptr) {
          languages.add(langPtr.cast<Utf8>().toDartString());
        }
      }
      final runtime = _NativeRuntime(
        library: library,
        bindings: bindings,
        models: models,
        languages: languages,
        chunkMs: bindings.tinyasr_chunk_ms(models),
        version: bindings.tinyasr_version(),
        lid: lid,
      );
      runtime._modelsFinalizer.attach(runtime, models.cast(), detach: runtime);
      if (lid != null) {
        runtime._lidFinalizer.attach(runtime, lid.cast(), detach: runtime);
      }
      return runtime;
    } finally {
      calloc.free(err);
      calloc.free(asrPtr);
      calloc.free(vadPtr);
    }
  }

  static _NativeRuntime load(Map<String, dynamic> map) {
    final library = openTinyAsrLibrary(
      libraryPath: map['libraryPath'] as String?,
    );
    final bindings = TinyAsrBindings(library);
    final asrPath = map['asrPath'] as String;
    final vadPath = map['vadPath'] as String;
    if (!File(asrPath).existsSync()) {
      throw TinyAsrException('Recognizer model not found: $asrPath');
    }
    if (!File(vadPath).existsSync()) {
      throw TinyAsrException('VAD model not found: $vadPath');
    }

    final err = calloc<Char>(512);
    final asrPtr = asrPath.toNativeUtf8();
    final vadPtr = vadPath.toNativeUtf8();
    try {
      final models = bindings.tinyasr_load_file(
        asrPtr.cast(),
        vadPtr.cast(),
        err,
        512,
      );
      if (models == nullptr) {
        throw TinyAsrException(
          'tinyasr_load_file failed: ${err.cast<Utf8>().toDartString()}',
        );
      }
      final threads = map['threads'] as int? ?? 1;
      if (threads > 1) {
        bindings.tinyasr_set_threads(models, threads);
      }
      final paraPath = map['paraPath'] as String?;
      if (paraPath != null && paraPath.isNotEmpty) {
        final paraPtr = paraPath.toNativeUtf8();
        try {
          final ok = bindings.tinyasr_set_para_file(
            models,
            paraPtr.cast(),
            err,
            512,
          );
          if (ok != 1) {
            bindings.tinyasr_free(models);
            throw TinyAsrException(
              'tinyasr_set_para_file failed: ${err.cast<Utf8>().toDartString()}',
            );
          }
        } finally {
          calloc.free(paraPtr);
        }
      }

      Pointer<TinylidModel>? lid;
      final lidPath = map['lidPath'] as String?;
      if (lidPath != null && lidPath.isNotEmpty) {
        final lidBytes = File(lidPath).readAsBytesSync();
        final vadBytes = File(vadPath).readAsBytesSync();
        final lidBuf = calloc<Uint8>(lidBytes.length);
        final vadBuf = calloc<Uint8>(vadBytes.length);
        try {
          lidBuf.asTypedList(lidBytes.length).setAll(0, lidBytes);
          vadBuf.asTypedList(vadBytes.length).setAll(0, vadBytes);
          lid = bindings.tinylid_load(lidBuf, lidBytes.length);
          if (lid == nullptr) {
            bindings.tinyasr_free(models);
            throw const TinyAsrException('tinylid_load failed');
          }
          if (bindings.tinylid_set_vad(lid, vadBuf, vadBytes.length) != 0) {
            bindings.tinylid_free(lid);
            bindings.tinyasr_free(models);
            throw const TinyAsrException('tinylid_set_vad failed');
          }
        } finally {
          calloc.free(lidBuf);
          calloc.free(vadBuf);
        }
      }

      final count = bindings.tinyasr_lang_count(models);
      final languages = <String>[
        for (var i = 0; i < count; i++)
          bindings.tinyasr_lang(models, i).cast<Utf8>().toDartString(),
      ];
      final runtime = _NativeRuntime(
        library: library,
        bindings: bindings,
        models: models,
        languages: languages,
        chunkMs: bindings.tinyasr_chunk_ms(models),
        version: bindings.tinyasr_version(),
        lid: lid,
      );
      runtime._modelsFinalizer.attach(runtime, models.cast(), detach: runtime);
      if (lid != null) {
        runtime._lidFinalizer.attach(runtime, lid.cast(), detach: runtime);
      }
      return runtime;
    } finally {
      calloc.free(err);
      calloc.free(asrPtr);
      calloc.free(vadPtr);
    }
  }

  Map<String, dynamic> transcribeFile(
    String path, {
    required String language,
    required int beam,
  }) {
    final bytes = File(path).readAsBytesSync();
    final pcm = _pcmFromFile(path, bytes);
    return transcribePcm(pcm, language: language, beam: beam);
  }

  Float32List _pcmFromFile(String path, Uint8List bytes) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.wav')) {
      return TinyAsrWav.decode(bytes).samples;
    }
    if (lower.endsWith('.pcm') ||
        lower.endsWith('.raw') ||
        lower.endsWith('.s16le')) {
      return TinyAsrWav.pcm16LeToFloat32(bytes);
    }
    // Try WAV first, then raw PCM.
    try {
      return TinyAsrWav.decode(bytes).samples;
    } on TinyAsrAudioException {
      throw TinyAsrAudioException(
        'Unsupported audio file "$path". Provide a 16 kHz mono WAV '
        '(.wav) or raw 16-bit little-endian PCM (.pcm / .raw / .s16le).',
      );
    }
  }

  Map<String, dynamic> transcribePcm(
    Float32List pcm, {
    required String language,
    required int beam,
  }) {
    _ensureAlive();
    streamClose();
    final started = DateTime.now();
    final err = calloc<Char>(512);
    final langPtr = language.toNativeUtf8();
    Pointer<tinyasr_file>? file;
    final fileFinalizer = NativeFinalizer(
      library
          .lookup<NativeFunction<Void Function(Pointer<tinyasr_file>)>>(
            'tinyasr_file_free',
          )
          .cast(),
    );
    try {
      file = bindings.tinyasr_file_new(models, langPtr.cast(), beam, err, 512);
      if (file == nullptr) {
        throw TinyAsrException(
          'tinyasr_file_new failed: ${err.cast<Utf8>().toDartString()}',
        );
      }
      fileFinalizer.attach(
        this,
        file.cast(),
        detach: this,
        externalSize: pcm.lengthInBytes,
      );

      const chunk = 16000; // 1 second
      final buf = calloc<Float>(chunk);
      try {
        var offset = 0;
        while (offset < pcm.length) {
          final n = (pcm.length - offset).clamp(0, chunk);
          buf.asTypedList(n).setAll(0, pcm.sublist(offset, offset + n));
          bindings.tinyasr_file_push(file, buf, n);
          offset += n;
        }
      } finally {
        calloc.free(buf);
      }
      bindings.tinyasr_file_finish(file);
      final words = <TinyAsrWord>[];
      while (true) {
        final next = bindings.tinyasr_file_next(file);
        if (next == nullptr) {
          break;
        }
        words.addAll(_parseWordArray(next.cast<Utf8>().toDartString()));
      }
      final langOut = bindings.tinyasr_file_lang(file);
      final resolved = langOut == nullptr
          ? language
          : langOut.cast<Utf8>().toDartString();
      return {
        'text': joinTinyAsrWords(words),
        'language': resolved,
        'elapsedMs': DateTime.now().difference(started).inMilliseconds,
        'words': [for (final word in words) word.toJson()],
      };
    } finally {
      if (file != null && file != nullptr) {
        fileFinalizer.detach(this);
        bindings.tinyasr_file_free(file);
      }
      calloc.free(err);
      calloc.free(langPtr);
    }
  }

  void streamStart({
    required String language,
    required int beam,
    required bool lowCpu,
  }) {
    _ensureAlive();
    streamClose();
    final err = calloc<Char>(512);
    final langPtr = language.toNativeUtf8();
    try {
      final created = bindings.tinyasr_session_new(
        models,
        langPtr.cast(),
        nullptr,
        beam,
        lowCpu ? 1 : 0,
        err,
        512,
      );
      if (created == nullptr) {
        throw TinyAsrException(
          'tinyasr_session_new failed: ${err.cast<Utf8>().toDartString()}',
        );
      }
      session = created;
      _sessionFinalizer.attach(this, created.cast(), detach: this);
    } finally {
      calloc.free(err);
      calloc.free(langPtr);
    }
  }

  String streamFeed(Float32List pcm) {
    _ensureAlive();
    final current = session;
    if (current == null || current == nullptr) {
      throw const TinyAsrException(
        'No streaming session. Call startStream first.',
      );
    }
    if (pcm.isEmpty) {
      return '[]';
    }
    final buf = calloc<Float>(pcm.length);
    try {
      buf.asTypedList(pcm.length).setAll(0, pcm);
      final json = bindings.tinyasr_session_push(current, buf, pcm.length);
      if (json == nullptr) {
        return '[]';
      }
      return json.cast<Utf8>().toDartString();
    } finally {
      calloc.free(buf);
    }
  }

  String streamFinish() {
    _ensureAlive();
    final current = session;
    if (current == null || current == nullptr) {
      throw const TinyAsrException(
        'No streaming session. Call startStream first.',
      );
    }
    final json = bindings.tinyasr_session_finish(current);
    if (json == nullptr) {
      return '[]';
    }
    return json.cast<Utf8>().toDartString();
  }

  void streamClose() {
    final current = session;
    if (current != null && current != nullptr) {
      _sessionFinalizer.detach(this);
      bindings.tinyasr_session_free(current);
    }
    session = null;
  }

  Map<String, dynamic> detectLanguage(
    Float32List pcm, {
    List<String>? candidates,
  }) {
    _ensureAlive();
    final model = lid;
    if (model == null || model == nullptr) {
      throw const TinyAsrException(
        'Language identification requires tinylid.bin. '
        'Download it with TinyAsrModelDownloader.ensure(..., languageId: true).',
      );
    }
    final audio = calloc<Float>(pcm.length);
    final langOut = calloc<Char>(32);
    final pOut = calloc<Float>();
    final cand = (candidates == null || candidates.isEmpty)
        ? nullptr
        : candidates.join(',').toNativeUtf8();
    try {
      audio.asTypedList(pcm.length).setAll(0, pcm);
      final rc = bindings.tinylid_detect(
        model,
        audio,
        pcm.length,
        cand == nullptr ? nullptr : cand.cast(),
        langOut,
        32,
        pOut,
      );
      if (rc != 1) {
        throw TinyAsrException(
          rc == 0
              ? 'tinylid_detect found no speech or none of the candidate languages.'
              : 'tinylid_detect failed (code $rc).',
        );
      }
      return {
        'language': langOut.cast<Utf8>().toDartString(),
        'probability': pOut.value,
      };
    } finally {
      calloc.free(audio);
      calloc.free(langOut);
      calloc.free(pOut);
      if (cand != nullptr) {
        calloc.free(cand);
      }
    }
  }

  void dispose() {
    if (disposed) {
      return;
    }
    disposed = true;
    streamClose();
    final lidPtr = lid;
    if (lidPtr != null && lidPtr != nullptr) {
      _lidFinalizer.detach(this);
      bindings.tinylid_free(lidPtr);
      lid = null;
    }
    _modelsFinalizer.detach(this);
    bindings.tinyasr_free(models);
  }

  void _ensureAlive() {
    if (disposed) {
      throw const TinyAsrException('TinyASR native runtime is disposed.');
    }
  }
}

List<TinyAsrWord> _parseWordArray(String json) => parseTinyAsrWords(json);
