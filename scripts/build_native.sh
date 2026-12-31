#!/usr/bin/env bash
# Build dkaraush/tinyasr with --features c-api for host, Android, iOS, macOS, Linux, Windows, and WebAssembly.
# Usage:
#   scripts/build_native.sh              # host cdylib
#   scripts/build_native.sh linux        # Linux x86_64/aarch64 cdylib
#   scripts/build_native.sh macos        # macOS universal xcframework (macOS + Xcode)
#   scripts/build_native.sh windows      # Windows x86_64 DLL (on Windows/MSYS2 or cross)
#   scripts/build_native.sh wasm         # WebAssembly SIMD128 (tinyasr.wasm)
#   scripts/build_native.sh android      # Android ABIs (needs NDK + cargo-ndk)
#   scripts/build_native.sh ios          # iOS xcframework (macOS + Xcode)
#   scripts/build_native.sh all
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC_DIR="${TINYASR_SRC:-$ROOT/third_party/tinyasr}"
OUT_DIR="${TINYASR_OUT:-$ROOT/native-out}"
REPO_URL="${TINYASR_REPO:-https://github.com/dkaraush/tinyasr.git}"
TARGET="${1:-host}"

need() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "missing required tool: $1" >&2
    exit 1
  }
}

clone_src() {
  if [[ ! -f "$SRC_DIR/Cargo.toml" ]]; then
    mkdir -p "$(dirname "$SRC_DIR")"
    git clone --depth 1 "$REPO_URL" "$SRC_DIR"
  fi
}

build_cdylib() {
  local target_triple="${1:-}"
  local dest="$2"
  mkdir -p "$dest"
  pushd "$SRC_DIR" >/dev/null
  if [[ -n "$target_triple" ]]; then
    cargo rustc --release --features c-api --target "$target_triple" --crate-type cdylib
    for ext in libtinyasr.so libtinyasr.dylib tinyasr.dll; do
      if [[ -f "target/${target_triple}/release/${ext}" ]]; then
        cp "target/${target_triple}/release/${ext}" "$dest/"
        popd >/dev/null
        return 0
      fi
    done
    echo "cdylib was not produced for $target_triple" >&2
    exit 1
  else
    cargo rustc --release --features c-api --crate-type cdylib
    for ext in libtinyasr.so libtinyasr.dylib tinyasr.dll; do
      if [[ -f "target/release/${ext}" ]]; then
        cp "target/release/${ext}" "$dest/"
        popd >/dev/null
        return 0
      fi
    done
    echo "cdylib was not produced" >&2
    exit 1
  fi
}

build_static() {
  local target_triple="$1"
  local dest="$2"
  mkdir -p "$dest"
  pushd "$SRC_DIR" >/dev/null
  cargo build --release --features c-api --target "$target_triple"
  cp "target/${target_triple}/release/libtinyasr.a" "$dest/"
  popd >/dev/null
}

build_host() {
  need cargo
  need rustc
  clone_src
  echo "==> host cdylib"
  build_cdylib "" "$OUT_DIR/host"
  echo "wrote $OUT_DIR/host"
}

build_linux() {
  need cargo
  need rustc
  clone_src
  local arch
  arch="$(uname -m)"
  echo "==> Linux $arch cdylib"
  build_cdylib "" "$OUT_DIR/linux-$arch"
  mkdir -p "$ROOT/linux/prebuilt/$arch"
  cp "$OUT_DIR/linux-$arch/libtinyasr.so" "$ROOT/linux/prebuilt/$arch/libtinyasr.so"
  echo "wrote $ROOT/linux/prebuilt/$arch/libtinyasr.so"
}

build_windows() {
  need cargo
  need rustc
  clone_src
  local arch="x86_64"
  echo "==> Windows $arch DLL"
  build_cdylib "" "$OUT_DIR/windows-$arch"
  mkdir -p "$ROOT/windows/prebuilt/$arch"
  cp "$OUT_DIR/windows-$arch/tinyasr.dll" "$ROOT/windows/prebuilt/$arch/tinyasr.dll"
  echo "wrote $ROOT/windows/prebuilt/$arch/tinyasr.dll"
}

build_wasm() {
  need cargo
  need rustc
  clone_src
  if command -v rustup >/dev/null 2>&1; then
    rustup target add wasm32-unknown-unknown
  fi
  echo "==> WebAssembly SIMD128 (tinyasr.wasm)"
  mkdir -p "$OUT_DIR/wasm"
  pushd "$SRC_DIR" >/dev/null
  RUSTFLAGS="${RUSTFLAGS:+$RUSTFLAGS }-C target-feature=+simd128"     cargo rustc --release --features c-api --target wasm32-unknown-unknown --crate-type cdylib
  cp "target/wasm32-unknown-unknown/release/tinyasr.wasm" "$OUT_DIR/wasm/tinyasr.wasm"
  popd >/dev/null
  if [[ -d "$ROOT/example/web" ]]; then
    cp "$OUT_DIR/wasm/tinyasr.wasm" "$ROOT/example/web/tinyasr.wasm"
  fi
  echo "wrote $OUT_DIR/wasm/tinyasr.wasm"
}

build_android() {
  need cargo
  need rustup
  clone_src
  if ! command -v cargo-ndk >/dev/null 2>&1; then
    cargo install cargo-ndk
  fi
  rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
  export CARGO_TARGET_ARMV7_LINUX_ANDROIDEABI_RUSTFLAGS="${CARGO_TARGET_ARMV7_LINUX_ANDROIDEABI_RUSTFLAGS:+$CARGO_TARGET_ARMV7_LINUX_ANDROIDEABI_RUSTFLAGS }-C target-feature=+neon"
  local triples=(aarch64-linux-android armv7-linux-androideabi x86_64-linux-android)
  local abis=(arm64-v8a armeabi-v7a x86_64)
  local i triple abi dest
  for i in "${!triples[@]}"; do
    triple="${triples[$i]}"
    abi="${abis[$i]}"
    echo "==> Android $triple ($abi)"
    dest="$OUT_DIR/android/$abi"
    mkdir -p "$dest"
    pushd "$SRC_DIR" >/dev/null
    cargo ndk -t "$abi" --platform 24 -- rustc --release --features c-api --crate-type cdylib
    cp "target/${triple}/release/libtinyasr.so" "$dest/libtinyasr.so"
    popd >/dev/null
    mkdir -p "$ROOT/android/src/main/jniLibs/$abi"
    cp "$dest/libtinyasr.so" "$ROOT/android/src/main/jniLibs/$abi/libtinyasr.so"
  done
}

build_ios() {
  need cargo
  need rustup
  need xcodebuild
  clone_src
  rustup target add aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios
  echo "==> iOS device arm64"
  build_static aarch64-apple-ios "$OUT_DIR/ios/aarch64-apple-ios"
  echo "==> iOS simulator arm64"
  build_static aarch64-apple-ios-sim "$OUT_DIR/ios/aarch64-apple-ios-sim"
  echo "==> iOS simulator x86_64"
  build_static x86_64-apple-ios "$OUT_DIR/ios/x86_64-apple-ios"

  local sim_fat="$OUT_DIR/ios/libtinyasr-sim.a"
  lipo -create     "$OUT_DIR/ios/aarch64-apple-ios-sim/libtinyasr.a"     "$OUT_DIR/ios/x86_64-apple-ios/libtinyasr.a"     -output "$sim_fat"

  local xc="$OUT_DIR/TinyASR.xcframework"
  rm -rf "$xc"
  xcodebuild -create-xcframework     -library "$OUT_DIR/ios/aarch64-apple-ios/libtinyasr.a" -headers "$SRC_DIR/include"     -library "$sim_fat" -headers "$SRC_DIR/include"     -output "$xc"
  rm -rf "$ROOT/ios/TinyASR.xcframework"
  cp -R "$xc" "$ROOT/ios/TinyASR.xcframework"
  echo "wrote $ROOT/ios/TinyASR.xcframework"
}

build_macos() {
  need cargo
  need rustup
  need xcodebuild
  clone_src
  rustup target add aarch64-apple-darwin x86_64-apple-darwin
  echo "==> macOS arm64"
  build_static aarch64-apple-darwin "$OUT_DIR/macos/aarch64-apple-darwin"
  echo "==> macOS x86_64"
  build_static x86_64-apple-darwin "$OUT_DIR/macos/x86_64-apple-darwin"

  local fat="$OUT_DIR/macos/libtinyasr.a"
  lipo -create     "$OUT_DIR/macos/aarch64-apple-darwin/libtinyasr.a"     "$OUT_DIR/macos/x86_64-apple-darwin/libtinyasr.a"     -output "$fat"

  local xc="$OUT_DIR/TinyASR-macos.xcframework"
  rm -rf "$xc"
  xcodebuild -create-xcframework     -library "$fat" -headers "$SRC_DIR/include"     -output "$xc"
  rm -rf "$ROOT/macos/TinyASR.xcframework"
  cp -R "$xc" "$ROOT/macos/TinyASR.xcframework"
  echo "wrote $ROOT/macos/TinyASR.xcframework"
}

case "$TARGET" in
  host) build_host ;;
  linux) build_linux ;;
  windows) build_windows ;;
  wasm) build_wasm ;;
  android) build_android ;;
  ios) build_ios ;;
  macos) build_macos ;;
  all)
    build_host
    build_wasm
    if [[ "$(uname -s)" == "Linux" ]]; then
      build_linux
    fi
    if [[ "$(uname -s)" == "Darwin" ]]; then
      build_ios
      build_macos
    fi
    ;;
  *)
    echo "usage: $0 [host|linux|macos|windows|wasm|android|ios|all]" >&2
    exit 1
    ;;
esac
