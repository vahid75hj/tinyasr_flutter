import 'dart:ffi';
import 'dart:io';

import 'exceptions.dart';

/// Opens the TinyASR native library for the current platform.
DynamicLibrary openTinyAsrLibrary({String? libraryPath}) {
  if (libraryPath != null && libraryPath.isNotEmpty) {
    return DynamicLibrary.open(libraryPath);
  }
  final envPath = Platform.environment['TINYASR_LIBRARY_PATH'];
  if (envPath != null && envPath.isNotEmpty) {
    return DynamicLibrary.open(envPath);
  }

  if (Platform.isIOS) {
    // Static library linked into the process via TinyASR.xcframework.
    return DynamicLibrary.process();
  }
  if (Platform.isMacOS) {
    // Static library linked into the process via TinyASR-macos.xcframework,
    // with fallback to a standalone dylib for CLI/test runs.
    final process = DynamicLibrary.process();
    if (process.providesSymbol('tinyasr_version')) {
      return process;
    }
    for (final candidate in _macosCandidates()) {
      if (File(candidate).existsSync()) {
        return DynamicLibrary.open(candidate);
      }
    }
    try {
      return DynamicLibrary.open('libtinyasr.dylib');
    } on ArgumentError catch (error) {
      throw TinyAsrException(
        'Could not load libtinyasr.dylib. Set TINYASR_LIBRARY_PATH or link '
        'TinyASR.xcframework.',
        cause: error,
      );
    }
  }
  if (Platform.isAndroid) {
    return DynamicLibrary.open('libtinyasr.so');
  }
  if (Platform.isLinux) {
    for (final candidate in _linuxCandidates()) {
      if (File(candidate).existsSync()) {
        return DynamicLibrary.open(candidate);
      }
    }
    try {
      return DynamicLibrary.open('libtinyasr.so');
    } on ArgumentError catch (error) {
      throw TinyAsrException(
        'Could not load libtinyasr.so. Set TINYASR_LIBRARY_PATH to the built '
        'library or bundle it via CMake.',
        cause: error,
      );
    }
  }
  if (Platform.isWindows) {
    for (final candidate in _windowsCandidates()) {
      if (File(candidate).existsSync()) {
        return DynamicLibrary.open(candidate);
      }
    }
    try {
      return DynamicLibrary.open('tinyasr.dll');
    } on ArgumentError catch (error) {
      throw TinyAsrException(
        'Could not load tinyasr.dll. Set TINYASR_LIBRARY_PATH to the built '
        'library or bundle it via CMake.',
        cause: error,
      );
    }
  }
  throw TinyAsrException(
    'Unsupported native platform: ${Platform.operatingSystem}.',
  );
}

List<String> _linuxCandidates() {
  final cwd = Directory.current.path;
  final exeDir = File(Platform.resolvedExecutable).parent.path;
  return [
    '$exeDir/lib/libtinyasr.so',
    '$exeDir/libtinyasr.so',
    '$cwd/libtinyasr.so',
    '$cwd/native-out/host/libtinyasr.so',
    '$cwd/native-out/linux-x86_64/libtinyasr.so',
    '$cwd/native-out/linux-aarch64/libtinyasr.so',
    '/tmp/tinyasr/target/release/libtinyasr.so',
  ];
}

List<String> _macosCandidates() {
  final cwd = Directory.current.path;
  final exeDir = File(Platform.resolvedExecutable).parent.path;
  return [
    '$exeDir/../Frameworks/libtinyasr.dylib',
    '$exeDir/libtinyasr.dylib',
    '$cwd/libtinyasr.dylib',
    '$cwd/native-out/host/libtinyasr.dylib',
    '$cwd/native-out/macos/libtinyasr.dylib',
  ];
}

List<String> _windowsCandidates() {
  final cwd = Directory.current.path;
  final exeDir = File(Platform.resolvedExecutable).parent.path;
  return [
    '$exeDir\\tinyasr.dll',
    '$cwd\\tinyasr.dll',
    '$cwd\\native-out\\host\\tinyasr.dll',
    '$cwd\\native-out\\windows-x86_64\\tinyasr.dll',
    '$cwd\\native-out\\windows-arm64\\tinyasr.dll',
  ];
}
