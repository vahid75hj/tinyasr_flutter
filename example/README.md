# tinyasr_flutter_example

Demonstrates offline speech recognition with `tinyasr_flutter` on Android, iOS, macOS, Windows, Linux, and Web.

## Entry Points

* **Full Material 3 demo** (`lib/main.dart`): Persian (RTL), English, German, and all 75 official TinyASR language packs, download progress, cache storage management, live microphone streaming, and WAV file transcription with real-time factor timing.
* **Simple minimal demo** (`lib/simple_main.dart`): Shortest possible usage (~80 lines).

## Running

```bash
# Full example
flutter run

# Minimal simple example
flutter run -t lib/simple_main.dart

# Web (first copy or build tinyasr.wasm into web/tinyasr.wasm)
../scripts/build_native.sh wasm
flutter run -d chrome
```
