#
# TinyASR Flutter FFI plugin for macOS. Links the prebuilt universal
# TinyASR.xcframework (arm64 + x86_64 static library) so Dart can resolve
# symbols with DynamicLibrary.process().
#
Pod::Spec.new do |s|
  s.name             = 'tinyasr_flutter'
  s.version          = '0.2.0'
  s.summary          = 'Offline on-device speech recognition powered by Telegram TinyASR.'
  s.description      = <<-DESC
Offline on-device speech recognition for Flutter on macOS, powered by Telegram TinyASR.
                       DESC
  s.homepage         = 'https://github.com/vahid75hj/tinyasr_flutter'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Vahid' => 'vahid_hj@proton.me' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.public_header_files = 'Classes/**/*.h'
  s.dependency 'FlutterMacOS'
  s.platform         = :osx, '11.0'
  s.swift_version    = '5.0'
  s.static_framework = true

  xcframework = 'TinyASR.xcframework'
  version = s.version.to_s
  zip_name = 'TinyASR-macos.xcframework.zip'
  zip_url = "https://github.com/vahid75hj/tinyasr_flutter/releases/download/v#{version}/#{zip_name}"
  sums_url = "https://github.com/vahid75hj/tinyasr_flutter/releases/download/v#{version}/SHA256SUMS"

  s.prepare_command = <<-CMD
    set -e
    if [ -d "#{xcframework}" ]; then
      echo "tinyasr_flutter: using existing macOS #{xcframework}"
      exit 0
    fi
    if [ -n "$TINYASR_MACOS_XCFRAMEWORK" ] && [ -d "$TINYASR_MACOS_XCFRAMEWORK" ]; then
      echo "tinyasr_flutter: copying $TINYASR_MACOS_XCFRAMEWORK"
      cp -R "$TINYASR_MACOS_XCFRAMEWORK" "#{xcframework}"
      exit 0
    fi
    if [ -n "$TINYASR_NATIVE_DIR" ] && [ -d "$TINYASR_NATIVE_DIR/TinyASR-macos.xcframework" ]; then
      echo "tinyasr_flutter: copying $TINYASR_NATIVE_DIR/TinyASR-macos.xcframework"
      cp -R "$TINYASR_NATIVE_DIR/TinyASR-macos.xcframework" "#{xcframework}"
      exit 0
    fi
    echo "tinyasr_flutter: downloading #{zip_url}"
    curl -fL --retry 3 -o "#{zip_name}" "#{zip_url}"
    curl -fL --retry 3 -o SHA256SUMS "#{sums_url}"
    EXPECTED=$(awk '$2 == "#{zip_name}" || $2 == "*#{zip_name}" { print $1 }' SHA256SUMS)
    ACTUAL=$(shasum -a 256 "#{zip_name}" | awk '{ print $1 }')
    if [ -z "$EXPECTED" ] || [ "$EXPECTED" != "$ACTUAL" ]; then
      echo "SHA-256 mismatch for #{zip_name} (expected $EXPECTED, got $ACTUAL)" >&2
      rm -f "#{zip_name}" SHA256SUMS
      exit 1
    fi
    unzip -o "#{zip_name}"
    if [ -d "TinyASR-macos.xcframework" ] && [ ! -d "#{xcframework}" ]; then
      mv TinyASR-macos.xcframework "#{xcframework}"
    fi
    rm -f "#{zip_name}" SHA256SUMS
  CMD

  s.vendored_frameworks = xcframework
  s.libraries = 'c++'
  s.frameworks = 'Foundation'
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'HEADER_SEARCH_PATHS' => '$(inherited) $(PODS_TARGET_SRCROOT)/../src',
    'OTHER_LDFLAGS' => '$(inherited) -ObjC'
  }
  s.user_target_xcconfig = {
    'OTHER_LDFLAGS' => '$(inherited) -ObjC'
  }
end
