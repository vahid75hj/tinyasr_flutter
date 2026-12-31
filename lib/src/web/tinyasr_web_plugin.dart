import 'package:flutter_web_plugins/flutter_web_plugins.dart';

/// Web plugin registration entry point for `tinyasr_flutter`.
///
/// The actual WebAssembly engine runs via conditional imports in
/// `TinyAsrEngine` and `TinyAsrModelDownloader`.
class TinyAsrWebPlugin {
  /// Registers the plugin with the Flutter web registrar.
  static void registerWith(Registrar registrar) {
    // No platform channel needed; TinyAsrEngine uses WebAssembly in a Web Worker.
  }
}
