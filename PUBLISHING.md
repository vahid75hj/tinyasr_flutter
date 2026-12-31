# Publishing `tinyasr_flutter`

`tinyasr_flutter` keeps the pub.dev archive small and source-only. Native libraries (Android, iOS, macOS, Linux, Windows) and `tinyasr.wasm` are built by `.github/workflows/build-native.yml` and attached to the matching GitHub Release with `SHA256SUMS`.

Because Gradle, CocoaPods, and CMake download binaries from `https://github.com/vahid75hj/tinyasr_flutter/releases/download/v<version>/`, **the GitHub Release must exist before publishing to pub.dev**.

## Release Checklist (e.g. `0.2.0`)

1. Ensure `pubspec.yaml`, `android/build.gradle`, `ios/tinyasr_flutter.podspec`, `macos/tinyasr_flutter.podspec`, `linux/CMakeLists.txt`, `windows/CMakeLists.txt`, and `CHANGELOG.md` all match the new version (`0.2.0`).
2. Merge the release PR into `main` and confirm `.github/workflows/ci.yml` is green across Linux, macOS, Windows, and Web.
3. Push the matching git tag:
   ```bash
   git checkout main && git pull
   git tag v0.2.0
   git push origin v0.2.0
   ```
4. Wait for the **build-native** GitHub Actions workflow to finish and verify that the GitHub Release `v0.2.0` contains:
   * `libtinyasr-arm64-v8a.so`
   * `libtinyasr-armeabi-v7a.so`
   * `libtinyasr-x86_64.so`
   * `TinyASR.xcframework.zip`
   * `TinyASR-macos.xcframework.zip`
   * `libtinyasr-linux-x86_64.so`
   * `libtinyasr-linux-aarch64.so`
   * `tinyasr-windows-x86_64.dll`
   * `tinyasr.wasm`
   * `SHA256SUMS`
5. Run a final dry run from a clean working tree and confirm **0 warnings** and no binary artifacts:
   ```bash
   flutter pub publish --dry-run
   ```
6. Publish to pub.dev:
   ```bash
   flutter pub publish
   ```
