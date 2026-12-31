import 'exceptions.dart';
import 'worker_interface.dart';

/// Backend name on unsupported platforms.
String get tinyAsrBackendName => 'unsupported';

/// Throws on platforms that support neither `dart:ffi` nor `dart:js_interop`.
Future<TinyAsrWorkerBackend> spawnTinyAsrWorker() {
  throw const TinyAsrException(
    'TinyASR is not supported on this Dart platform.',
  );
}
