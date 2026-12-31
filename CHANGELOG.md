## 0.2.0

* Added full **Web** support using WebAssembly SIMD128 (`tinyasr.wasm`) running inside a dedicated Web Worker via `package:web` and `dart:js_interop` (zero UI freeze, no COOP/COEP headers required for single-threaded SIMD128).
* Added **macOS** (universal arm64 + x86_64 `TinyASR-macos.xcframework`), **Windows** (`tinyasr.dll` via CMake), and **Linux** (`libtinyasr.so` via CMake) FFI plugin support with SHA-256 verified prebuilt downloads from GitHub Releases and `TINYASR_NATIVE_DIR` local override.
* Added `TinyAsrEngine.loadBytes` (works across all 6 platforms), `TinyAsrWav.decodeAndNormalize`, `TinyAsrWav.downmixToMono`, `TinyAsrWav.resampleLinear`, and `TinyAsrModels.frDe` / `TinyAsrModels.de` constants.
* Added browser IndexedDB model caching with `DecompressionStream('gzip')` on Web, HTTP Range download resume on native, and storage management APIs (`isCached`, `listCachedModelIds`, `deleteModel`, `clearCache`, `cachedSizeBytes`) on all platforms.
* Upgraded `example/` to a Material 3 multi-platform app supporting Persian (RTL), English, German, and all 75 official languages, plus a minimal `example/lib/simple_main.dart`.
* Expanded unit tests (WAV normalization/edge cases, fake HTTP downloader with resume/corruption/error cases, platform backend selection) and real multi-language E2E tests (Persian, English, German).

## 0.1.0

* Initial release with Android and iOS FFI support for Telegram TinyASR (`tinyasr.h` v10 and `tinylid.h`), background isolate inference, live streaming, WAV helpers, and Hugging Face model downloader.
