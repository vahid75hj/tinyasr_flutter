import 'dart:async';

import 'worker_stub.dart'
    if (dart.library.ffi) 'worker_native.dart'
    if (dart.library.js_interop) 'worker_web.dart'
    as impl;

/// Platform-agnostic worker backend (background Isolate+FFI on native,
/// Web Worker + WebAssembly on Web).
abstract interface class TinyAsrWorkerBackend {
  /// Unsolicited worker events (e.g. streaming partials).
  Stream<Map<String, dynamic>> get streamEvents;

  /// Sends a command to the worker and awaits its reply.
  Future<Map<String, dynamic>> request(Map<String, dynamic> payload);

  /// Frees resources and terminates the worker.
  Future<void> close();
}

/// Name of the active runtime backend for this platform (`'ffi'` or `'wasm'`).
String get tinyAsrBackendName => impl.tinyAsrBackendName;

/// Spawns the platform-appropriate TinyASR worker.
Future<TinyAsrWorkerBackend> spawnTinyAsrWorker() => impl.spawnTinyAsrWorker();
