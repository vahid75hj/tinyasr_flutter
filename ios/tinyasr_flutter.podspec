#
# TinyASR Flutter FFI plugin. Links the prebuilt TinyASR.xcframework
# (static library) so Dart can resolve symbols with DynamicLibrary.process().
#
Pod::Spec.new do |s|
  s.name             = 'tinyasr_flutter'
  s.version          = '0.2.0'
  s.summary          = 'Offline on-device speech recognition powered by Telegram TinyASR.'
  s.description      = <<-DESC
Offline on-device speech recognition for Flutter, powered by Telegram TinyASR.
                       DESC
  s.homepage         = 'https://github.com/vahid75hj/tinyasr_flutter'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Vahid' => 'vahid_hj@proton.me' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.public_header_files = 'Classes/**/*.h'
  s.dependency 'Flutter'
  s.platform         = :ios, '15.0'
  s.swift_version    = '5.0'
  s.static_framework = true

  xcframework = 'TinyASR.xcframework'
  local_xcframework = File.expand_path(xcframework, __dir__)
  version = s.version.to_s
  zip_url = "https://github.com/vahid75hj/tinyasr_flutter/releases/download/v#{version}/TinyASR.xcframework.zip"
  sums_url = "https://github.com/vahid75hj/tinyasr_flutter/releases/download/v#{version}/SHA256SUMS"

  s.prepare_command = <<-CMD
    set -e
    if [ -d "#{xcframework}" ]; then
      echo "tinyasr_flutter: using existing #{xcframework}"
      exit 0
    fi
    if [ -n "$TINYASR_XCFRAMEWORK" ] && [ -d "$TINYASR_XCFRAMEWORK" ]; then
      echo "tinyasr_flutter: copying $TINYASR_XCFRAMEWORK"
      cp -R "$TINYASR_XCFRAMEWORK" "#{xcframework}"
      exit 0
    fi
    echo "tinyasr_flutter: downloading #{zip_url}"
    curl -fL --retry 3 -o TinyASR.xcframework.zip "#{zip_url}"
    curl -fL --retry 3 -o SHA256SUMS "#{sums_url}"
    EXPECTED=$(awk '$2 == "TinyASR.xcframework.zip" || $2 == "*TinyASR.xcframework.zip" { print $1 }' SHA256SUMS)
    ACTUAL=$(shasum -a 256 TinyASR.xcframework.zip | awk '{ print $1 }')
    if [ -z "$EXPECTED" ] || [ "$EXPECTED" != "$ACTUAL" ]; then
      echo "SHA-256 mismatch for TinyASR.xcframework.zip (expected $EXPECTED, got $ACTUAL)" >&2
      exit 1
    fi
    unzip -o TinyASR.xcframework.zip
    rm -f TinyASR.xcframework.zip SHA256SUMS
  CMD

  s.vendored_frameworks = xcframework
  s.libraries = 'c++'
  s.frameworks = 'Foundation'
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386',
    'HEADER_SEARCH_PATHS' => '$(inherited) $(PODS_TARGET_SRCROOT)/../src',
    'OTHER_LDFLAGS' => '$(inherited) -ObjC'
  }
  s.user_target_xcconfig = {
    'OTHER_LDFLAGS' => '$(inherited) -ObjC'
  }
end

