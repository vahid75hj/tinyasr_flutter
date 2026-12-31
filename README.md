# tinyasr_flutter

Offline, on-device speech recognition for Flutter across **Android, iOS, macOS, Windows, Linux, and Web**, powered by [Telegram TinyASR](https://github.com/dkaraush/tinyasr) (quantized INT4 Zipformer + Silero VAD, ~30–38 MB per language pack covering 75 languages).

## Platform Support

| Platform | Backend | Prebuilt Binary | Notes |
| --- | --- | --- | --- |
| **Android** | Dart FFI (background isolate) | `libtinyasr-{abi}.so` (arm64-v8a, armeabi-v7a, x86_64) | Auto-downloaded by Gradle with SHA-256 check |
| **iOS** | Dart FFI (background isolate) | `TinyASR.xcframework.zip` | Auto-downloaded by CocoaPods with SHA-256 check |
| **macOS** | Dart FFI (background isolate) | `TinyASR-macos.xcframework.zip` (universal arm64 + x86_64) | Auto-downloaded by CocoaPods with SHA-256 check |
| **Linux** | Dart FFI (background isolate) | `libtinyasr-linux-{x86_64,aarch64}.so` | Auto-downloaded by CMake with SHA-256 check |
| **Windows** | Dart FFI (background isolate) | `tinyasr-windows-x86_64.dll` | Auto-downloaded by CMake with SHA-256 check |
| **Web** | WebAssembly SIMD128 (Web Worker) | `tinyasr.wasm` (~867 KB / ~300 KB gzipped) | Place `tinyasr.wasm` in your app's `web/` folder (or pass `wasmUrl`) |

## Quick Start

```dart
import 'dart:typed_data';
import 'package:tinyasr_flutter/tinyasr_flutter.dart';

// 1. Download (or reuse cached) model pack + Silero VAD.
//    Works on mobile, desktop (filesystem) and Web (IndexedDB).
final downloader = TinyAsrModelDownloader();
final files = await downloader.ensure(
  TinyAsrModels.fa, // Also: TinyAsrModels.en, TinyAsrModels.de (fr-de), or any pack in TinyAsrModels.asr
  onProgress: (p) => print('${p.stage}: ${p.fileName}'),
);

// 2. Load the engine off the UI thread (Isolate on native, Web Worker on Web).
final engine = await TinyAsrEngine.load(
  asrPath: files.asrPath,
  vadPath: files.vadPath,
);

// 3. Transcribe WAV bytes (with optional stereo downmix + resampling to 16 kHz).
final result = await engine.transcribeWav(
  wavBytes,
  language: 'fa',
  normalize: true,
);
print(result.text);

// 4. Or stream live 16 kHz mono PCM from a microphone.
final stream = await engine.startStream(language: 'fa');
stream.partials.listen((p) => print(p.text));
await stream.feedPcm16(pcm16Chunk);
final finalResult = await stream.finish();

await engine.dispose();
```

You can also load models directly from in-memory bytes on any platform using `TinyAsrEngine.loadBytes(asrBytes: ..., vadBytes: ...)`.

## Web Setup

On Web, `tinyasr_flutter` runs `tinyasr.wasm` inside a dedicated **Web Worker** using `package:web` and `dart:js_interop` so the Flutter UI never freezes. Models are fetched from Hugging Face, verified via SHA-256, decompressed with the browser's `DecompressionStream('gzip')`, and cached in **IndexedDB**.

1. Download `tinyasr.wasm` from the matching [GitHub Release](https://github.com/vahid75hj/tinyasr_flutter/releases) (or build it locally with `./scripts/build_native.sh wasm`).
2. Copy it into your Flutter app's `web/tinyasr.wasm` (so it is served same-origin without CORS issues), **or** host it on a CORS-enabled CDN and pass `wasmUrl` to `TinyAsrEngine.load(..., wasmUrl: 'https://.../tinyasr.wasm')`.

### Web Threading & Headers Note

By default, `tinyasr.wasm` runs in **single-threaded WebAssembly SIMD128** mode. This works out-of-the-box on any static host (GitHub Pages, Netlify, Vercel, Firebase Hosting) **without** requiring `Cross-Origin-Opener-Policy` (COOP) / `Cross-Origin-Embedder-Policy` (COEP) headers. Multi-threaded WASM via `SharedArrayBuffer` is not enabled by default because COOP/COEP headers can break third-party embeds and are unavailable on many static hosts.

## Desktop & Local Native Override

On Android, iOS, macOS, Linux, and Windows, the build scripts automatically download the matching prebuilt binary from GitHub Releases and verify its SHA-256 against `SHA256SUMS`.

To use a locally compiled binary instead (e.g. during development or offline builds):

```bash
./scripts/build_native.sh linux   # or: macos, windows, wasm, android, ios
TINYASR_NATIVE_DIR=./native-out/host flutter run -d linux
```

* **macOS apps** with App Sandbox enabled need `com.apple.security.network.client` (for model downloads) and `com.apple.security.device.audio-input` + `NSMicrophoneUsageDescription` (for live mic streaming). See `example/macos/Runner/`.

## Example Apps

* **Full Material 3 app** (`example/lib/main.dart`): Persian (RTL), English, German, and all 75 official languages, download progress, cache management/deletion, live microphone streaming, WAV file transcription, and real-time factor timing.
* **Minimal example** (`example/lib/simple_main.dart`): Shortest possible usage (~80 lines). Run with `flutter run -t lib/simple_main.dart`.

## License

This package is licensed under **GPL-3.0** (matching the official Telegram TinyASR model weights). See [LICENSE](LICENSE).
