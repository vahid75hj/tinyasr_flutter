import 'exceptions.dart';
import 'models.dart';

/// Stub downloader for unsupported Dart platforms.
class TinyAsrModelDownloader {
  /// Creates a stub downloader.
  TinyAsrModelDownloader({
    Object? cacheDirectory,
    Object? httpClient,
    String? baseUrl,
  });

  /// Throws on unsupported platforms.
  Future<TinyAsrModelFiles> ensure(
    TinyAsrModel model, {
    bool paragraphModel = false,
    bool languageId = false,
    void Function(TinyAsrDownloadProgress progress)? onProgress,
  }) => throw const TinyAsrModelException('Model download is not supported.');

  /// Returns whether [model] is cached.
  Future<bool> isCached(TinyAsrModel model) async => false;

  /// Returns ids of cached ASR models.
  Future<List<String>> listCachedModelIds() async => const [];

  /// Deletes a cached model.
  Future<void> deleteModel(TinyAsrModel model) async {}

  /// Clears all cached models.
  Future<void> clearCache() async {}

  /// Returns total cached bytes.
  Future<int> cachedSizeBytes() async => 0;
}
