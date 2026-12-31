import 'exceptions.dart';

/// Stub for platforms without `dart:ffi` (such as Web).
Object openTinyAsrLibrary({String? libraryPath}) {
  throw const TinyAsrException(
    'openTinyAsrLibrary is only available on native platforms (Android, iOS, '
    'macOS, Windows, Linux). On Web, TinyAsrEngine loads tinyasr.wasm '
    'automatically inside a Web Worker.',
  );
}
