/// Official TinyASR runtime files hosted on Hugging Face.
///
/// Verified against https://huggingface.co/TelegramMessenger/TinyASR (`models/`).
class TinyAsrModelFile {
  /// Creates a catalog entry for one downloadable file.
  const TinyAsrModelFile({
    required this.fileName,
    required this.sha256,
    required this.bytes,
  });

  /// File name under `models/` on Hugging Face, including `.gz`.
  final String fileName;

  /// SHA-256 of the gzipped file (Hugging Face LFS oid).
  final String sha256;

  /// Size of the gzipped file in bytes.
  final int bytes;

  /// Direct download URL.
  String get url =>
      'https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/models/$fileName';

  /// File name after gzip decompression (`fa.tzf.gz` → `fa.tzf`).
  String get uncompressedName => fileName.endsWith('.gz')
      ? fileName.substring(0, fileName.length - 3)
      : fileName;
}

/// One ASR language pack plus the languages it can recognize.
class TinyAsrModel {
  /// Creates a language-pack description.
  const TinyAsrModel({
    required this.id,
    required this.displayName,
    required this.languages,
    required this.file,
    this.preferredLanguage,
  });

  /// Pack id, matching the `.tzf.gz` stem (`fa`, `en-ru-uk`, …).
  final String id;

  /// Human-readable name.
  final String displayName;

  /// Language codes this pack is intended for.
  final List<String> languages;

  /// Downloadable gzipped `.tzf` file.
  final TinyAsrModelFile file;

  /// Default recognition language when the caller does not pick one.
  final String? preferredLanguage;

  /// Language passed to TinyASR if the caller does not specify one.
  String get defaultLanguage => preferredLanguage ?? languages.first;
}

/// Curated catalog of official TinyASR models.
class TinyAsrModels {
  TinyAsrModels._();

  /// Shared Silero VAD (`silero_vad.onnx.gz`). Required to load any ASR pack.
  static const vad = TinyAsrModelFile(
    fileName: 'silero_vad.onnx.gz',
    sha256: '4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13',
    bytes: 1936861,
  );

  /// Optional paragraph / line-break model (`tinypar.tpar.gz`).
  static const tinypar = TinyAsrModelFile(
    fileName: 'tinypar.tpar.gz',
    sha256: 'cc84c450dd4e4fd84932e09f1e4154cced22ce2026a2e949d26ceeca072a4d50',
    bytes: 714826,
  );

  /// Optional spoken language identification model (`tinylid.bin.gz`).
  static const tinylid = TinyAsrModelFile(
    fileName: 'tinylid.bin.gz',
    sha256: '40237963d6012b31ac8a62a3efe887f0a1a1a07ed6dd99bf0b3e48b739029876',
    bytes: 3877996,
  );

  /// Persian (Farsi) pack. Dedicated `fa.tzf.gz`.
  static const fa = TinyAsrModel(
    id: 'fa',
    displayName: 'Persian',
    languages: ['fa'],
    preferredLanguage: 'fa',
    file: TinyAsrModelFile(
      fileName: 'fa.tzf.gz',
      sha256:
          '88dce8f9af55e337f325834222808017fe5764a35e5a8ac52375b4779808e71f',
      bytes: 35815690,
    ),
  );

  /// English / Russian / Ukrainian pack. Used as the default English model
  /// (the Hugging Face quick-start downloads this file).
  static const enRuUk = TinyAsrModel(
    id: 'en-ru-uk',
    displayName: 'English, Russian, Ukrainian',
    languages: ['en', 'ru', 'uk'],
    preferredLanguage: 'en',
    file: TinyAsrModelFile(
      fileName: 'en-ru-uk.tzf.gz',
      sha256:
          '5215d4e6c90b9c119f1267862d83833ba5b6ea9c28c5df4ebefe4265e26f2f53',
      bytes: 33400935,
    ),
  );

  /// English alias: same pack as [enRuUk].
  static const en = enRuUk;

  /// French / German pack (`fr-de.tzf.gz`).
  static const frDe = TinyAsrModel(
    id: 'fr-de',
    displayName: 'French, German',
    languages: ['fr', 'de'],
    preferredLanguage: 'de',
    file: TinyAsrModelFile(
      fileName: 'fr-de.tzf.gz',
      sha256:
          'bad824503ae2250abab9004e36e863746e540209e01200a2294314e185a6b226',
      bytes: 32274593,
    ),
  );

  /// German alias: same pack as [frDe].
  static const de = frDe;

  /// Every official ASR pack published under `models/*.tzf.gz`.
  static const List<TinyAsrModel> asr = [
    TinyAsrModel(
      id: 'am',
      displayName: 'Amharic',
      languages: ['am'],
      file: TinyAsrModelFile(
        fileName: 'am.tzf.gz',
        sha256:
            '51a75b6df8bdc1b1d220015c5a9849499dfe63b8e1c59b7e9d4fa5777f6bb827',
        bytes: 36730123,
      ),
    ),
    TinyAsrModel(
      id: 'ar',
      displayName: 'Arabic',
      languages: ['ar'],
      file: TinyAsrModelFile(
        fileName: 'ar.tzf.gz',
        sha256:
            'ab77dcb6a17fd2b4b0d0ecf1534f6b1147ab28dbabcd6e5a4c4340bdd5eeb4e3',
        bytes: 31288180,
      ),
    ),
    TinyAsrModel(
      id: 'be',
      displayName: 'Belarusian',
      languages: ['be'],
      file: TinyAsrModelFile(
        fileName: 'be.tzf.gz',
        sha256:
            '550c75a2e67f7d9a8f9a294a30d174ea3d4e6823035ce7905581f034c406f744',
        bytes: 36771925,
      ),
    ),
    TinyAsrModel(
      id: 'bg-sr-hr-bs-sl-mk',
      displayName:
          'Bulgarian, Serbian, Croatian, Bosnian, Slovenian, Macedonian',
      languages: ['bg', 'sr', 'hr', 'bs', 'sl', 'mk'],
      file: TinyAsrModelFile(
        fileName: 'bg-sr-hr-bs-sl-mk.tzf.gz',
        sha256:
            '5a0818f88129b4ca15a6e5684901329a056661d9b8b8025d69ac8bb242d9d189',
        bytes: 36792910,
      ),
    ),
    TinyAsrModel(
      id: 'bn',
      displayName: 'Bengali',
      languages: ['bn'],
      file: TinyAsrModelFile(
        fileName: 'bn.tzf.gz',
        sha256:
            'acf676cdf33b97072f83224a5af7af105f1a4d86d7e448b6a4afc5d387cba791',
        bytes: 35834382,
      ),
    ),
    TinyAsrModel(
      id: 'el',
      displayName: 'Greek',
      languages: ['el'],
      file: TinyAsrModelFile(
        fileName: 'el.tzf.gz',
        sha256:
            'd3f8672c1908d2bcc34c92ee33b32ea89deea0c0e94559b923d5b4a7f3cc2361',
        bytes: 35845004,
      ),
    ),
    TinyAsrModel(
      id: 'en-es-it-pt',
      displayName: 'English, Spanish, Italian, Portuguese',
      languages: ['en', 'es', 'it', 'pt'],
      preferredLanguage: 'en',
      file: TinyAsrModelFile(
        fileName: 'en-es-it-pt.tzf.gz',
        sha256:
            '7f2dcfcf16abd076769291aff538afa48ae08697c1ec69b90c7b9896f28b2e20',
        bytes: 32201841,
      ),
    ),
    TinyAsrModel(
      id: 'en-fa',
      displayName: 'English, Persian',
      languages: ['en', 'fa'],
      preferredLanguage: 'fa',
      file: TinyAsrModelFile(
        fileName: 'en-fa.tzf.gz',
        sha256:
            '026ec5da9f9eede7619f2c18e1fe2766a389dd6368f998572d2edc7cb9e36411',
        bytes: 30111631,
      ),
    ),
    TinyAsrModel(
      id: 'en-km',
      displayName: 'English, Khmer',
      languages: ['en', 'km'],
      preferredLanguage: 'km',
      file: TinyAsrModelFile(
        fileName: 'en-km.tzf.gz',
        sha256:
            '3c967ecf85208ef859f8610084df306b844f01a82f072aeda1413f960774d590',
        bytes: 30127841,
      ),
    ),
    enRuUk,
    fa,
    frDe,
    TinyAsrModel(
      id: 'gu-bn-pa-si-or-as',
      displayName: 'Gujarati, Bengali, Punjabi, Sinhala, Odia, Assamese',
      languages: ['gu', 'bn', 'pa', 'si', 'or', 'as'],
      file: TinyAsrModelFile(
        fileName: 'gu-bn-pa-si-or-as.tzf.gz',
        sha256:
            '5199fb8981ed019731d7baa1b078043607814b9c10ee76f0ef741a4583d9c83d',
        bytes: 38290793,
      ),
    ),
    TinyAsrModel(
      id: 'he',
      displayName: 'Hebrew',
      languages: ['he'],
      file: TinyAsrModelFile(
        fileName: 'he.tzf.gz',
        sha256:
            'dcda824d137c690816796803af6dfccaab82beb3a1d9387e446803b12aa2d365',
        bytes: 37799563,
      ),
    ),
    TinyAsrModel(
      id: 'hi-mr-ur',
      displayName: 'Hindi, Marathi, Urdu',
      languages: ['hi', 'mr', 'ur'],
      file: TinyAsrModelFile(
        fileName: 'hi-mr-ur.tzf.gz',
        sha256:
            'e3e961db0dfb0fc7508b70015280a1e7aae97d5a458840ca08b7d475e59a94ed',
        bytes: 31845582,
      ),
    ),
    TinyAsrModel(
      id: 'hu-fi-et',
      displayName: 'Hungarian, Finnish, Estonian',
      languages: ['hu', 'fi', 'et'],
      file: TinyAsrModelFile(
        fileName: 'hu-fi-et.tzf.gz',
        sha256:
            '1a9748a89206e1dd0d34111d36e9c26e6ce81118da9258287601adcaaebca353',
        bytes: 37774766,
      ),
    ),
    TinyAsrModel(
      id: 'id-ms',
      displayName: 'Indonesian, Malay',
      languages: ['id', 'ms'],
      file: TinyAsrModelFile(
        fileName: 'id-ms.tzf.gz',
        sha256:
            '5f4dc3a9a59b4ffbac3dfcef3cbd487c1859cb3967f38c1400e7a85230ae7eac',
        bytes: 31307736,
      ),
    ),
    TinyAsrModel(
      id: 'ja',
      displayName: 'Japanese',
      languages: ['ja'],
      file: TinyAsrModelFile(
        fileName: 'ja.tzf.gz',
        sha256:
            'a45ae9ceefd835f445129186d305162ee40a2c7603b2c8bd762e4a51cbb303d7',
        bytes: 38764152,
      ),
    ),
    TinyAsrModel(
      id: 'ka-hy',
      displayName: 'Georgian, Armenian',
      languages: ['ka', 'hy'],
      file: TinyAsrModelFile(
        fileName: 'ka-hy.tzf.gz',
        sha256:
            '28977ea8f4dae34968e1bc8f717dc8c34773fdbad97e5991c4fa369e22e5d73b',
        bytes: 36813389,
      ),
    ),
    TinyAsrModel(
      id: 'kk-ky',
      displayName: 'Kazakh, Kyrgyz',
      languages: ['kk', 'ky'],
      file: TinyAsrModelFile(
        fileName: 'kk-ky.tzf.gz',
        sha256:
            '9af0bc3bb49824d7c5e02a9f81118b19d5d8984af75479a8ab18e8e0ccc7bd12',
        bytes: 37766858,
      ),
    ),
    TinyAsrModel(
      id: 'ko',
      displayName: 'Korean',
      languages: ['ko'],
      file: TinyAsrModelFile(
        fileName: 'ko.tzf.gz',
        sha256:
            '90628502ceb88b0d06f7d47a0d01f2a2c5be7ff5df940050c8a58837396a24f0',
        bytes: 37771646,
      ),
    ),
    TinyAsrModel(
      id: 'ku',
      displayName: 'Kurdish',
      languages: ['ku-Kurmanji', 'ku-Sorani'],
      preferredLanguage: 'ku-Kurmanji',
      file: TinyAsrModelFile(
        fileName: 'ku.tzf.gz',
        sha256:
            '142e1985f19571e75761fecd7d40d27d67f6c21090e4245cdebbb28205b08ae8',
        bytes: 36787158,
      ),
    ),
    TinyAsrModel(
      id: 'lt-lv',
      displayName: 'Lithuanian, Latvian',
      languages: ['lt', 'lv'],
      file: TinyAsrModelFile(
        fileName: 'lt-lv.tzf.gz',
        sha256:
            '908d833e27a77289c20ff114b9567e45836d33eb7b79af037df649906b7d6991',
        bytes: 36807639,
      ),
    ),
    TinyAsrModel(
      id: 'mn',
      displayName: 'Mongolian',
      languages: ['mn'],
      file: TinyAsrModelFile(
        fileName: 'mn.tzf.gz',
        sha256:
            '4ad0c074a4996f2e7de27a96504b5967fb53dc218b1c701c7c7b34d87f50f295',
        bytes: 36715471,
      ),
    ),
    TinyAsrModel(
      id: 'my',
      displayName: 'Burmese',
      languages: ['my'],
      file: TinyAsrModelFile(
        fileName: 'my.tzf.gz',
        sha256:
            'd0deec7b8c745e5f66424c3b98e745d300b0c5f881372a040216dfcbdffda7ce',
        bytes: 35838550,
      ),
    ),
    TinyAsrModel(
      id: 'nl-sv-no-da-is-af',
      displayName: 'Dutch, Swedish, Norwegian, Danish, Icelandic, Afrikaans',
      languages: ['nl', 'sv', 'no', 'da', 'is', 'af'],
      file: TinyAsrModelFile(
        fileName: 'nl-sv-no-da-is-af.tzf.gz',
        sha256:
            'f3953e13b986071c11fc333ae6d9ca973fc0a67e9364fb5203e4ac7082e8d234',
        bytes: 38278216,
      ),
    ),
    TinyAsrModel(
      id: 'pl-cs-sk',
      displayName: 'Polish, Czech, Slovak',
      languages: ['pl', 'cs', 'sk'],
      file: TinyAsrModelFile(
        fileName: 'pl-cs-sk.tzf.gz',
        sha256:
            '66ecf9a7b787e9dc77e8b1eb56357e38f309101ea8c531825b34961f8da891fd',
        bytes: 31813763,
      ),
    ),
    TinyAsrModel(
      id: 'ro-sq',
      displayName: 'Romanian, Albanian',
      languages: ['ro', 'sq'],
      file: TinyAsrModelFile(
        fileName: 'ro-sq.tzf.gz',
        sha256:
            '3ded1e7a2330cf38ebabbf1521d90f91ab6f3c32fbf01be009910fc190546d91',
        bytes: 36809390,
      ),
    ),
    TinyAsrModel(
      id: 'ta-te-kn-ml',
      displayName: 'Tamil, Telugu, Kannada, Malayalam',
      languages: ['ta', 'te', 'kn', 'ml'],
      file: TinyAsrModelFile(
        fileName: 'ta-te-kn-ml.tzf.gz',
        sha256:
            '650a602c38c3472f0edc7aed79419fa059dc1b8887dc2e49e2333503add04853',
        bytes: 38749394,
      ),
    ),
    TinyAsrModel(
      id: 'tg',
      displayName: 'Tajik',
      languages: ['tg'],
      file: TinyAsrModelFile(
        fileName: 'tg.tzf.gz',
        sha256:
            '362f72d70df36b7c7dfeb78b440165d2c3035468dcb39eed0997aa371ebe2f69',
        bytes: 36742394,
      ),
    ),
    TinyAsrModel(
      id: 'th-lo',
      displayName: 'Thai, Lao',
      languages: ['th', 'lo'],
      file: TinyAsrModelFile(
        fileName: 'th-lo.tzf.gz',
        sha256:
            '0293cfe94a3a344c308365e348570427d6436f7bcc737da961d69eedc4c2b7d8',
        bytes: 36804870,
      ),
    ),
    TinyAsrModel(
      id: 'tk',
      displayName: 'Turkmen',
      languages: ['tk'],
      file: TinyAsrModelFile(
        fileName: 'tk.tzf.gz',
        sha256:
            '17c8a03f92f6a80f3d20536fea81b685b8fe801f7b2226c767cf0f27fb27c967',
        bytes: 36778359,
      ),
    ),
    TinyAsrModel(
      id: 'tr-az',
      displayName: 'Turkish, Azerbaijani',
      languages: ['tr', 'az'],
      file: TinyAsrModelFile(
        fileName: 'tr-az.tzf.gz',
        sha256:
            '8c24de3262e4615cb0734a32be7ebf9e48eaddf60d9a9bfd4f95d16bb0691a78',
        bytes: 31313496,
      ),
    ),
    TinyAsrModel(
      id: 'tt-ba',
      displayName: 'Tatar, Bashkir',
      languages: ['tt', 'ba'],
      file: TinyAsrModelFile(
        fileName: 'tt-ba.tzf.gz',
        sha256:
            '3417ec872ce7cd9fff0935534a01d788d05b66d5c3e1b6c84f2b46d020442052',
        bytes: 37754681,
      ),
    ),
    TinyAsrModel(
      id: 'uz',
      displayName: 'Uzbek',
      languages: ['uz-Latn', 'uz-Cyrl', 'uz'],
      preferredLanguage: 'uz-Latn',
      file: TinyAsrModelFile(
        fileName: 'uz.tzf.gz',
        sha256:
            '28593eb4d94907077162a508c3953913e25ee1ae7e1c49888812e86e4a955546',
        bytes: 34192838,
      ),
    ),
    TinyAsrModel(
      id: 'vi',
      displayName: 'Vietnamese',
      languages: ['vi'],
      file: TinyAsrModelFile(
        fileName: 'vi.tzf.gz',
        sha256:
            '57435cb0ccc03aabd571b15fe550dcb5474f7abc75d4e7f541aaa7d5cf6d25fe',
        bytes: 36794068,
      ),
    ),
    TinyAsrModel(
      id: 'yue',
      displayName: 'Cantonese',
      languages: ['yue'],
      file: TinyAsrModelFile(
        fileName: 'yue.tzf.gz',
        sha256:
            '8e7cce5aed5c546930259bb7f0eb5073b72194c2a403775b5b30e00c32fec29e',
        bytes: 39728127,
      ),
    ),
    TinyAsrModel(
      id: 'zh',
      displayName: 'Chinese',
      languages: ['zh'],
      file: TinyAsrModelFile(
        fileName: 'zh.tzf.gz',
        sha256:
            '533cd1ccf30fc6f4e0308dfa81f80f0323bacc51a927c1850a24e7a8e176bb59',
        bytes: 37248428,
      ),
    ),
  ];

  /// Looks up a pack by id (`fa`, `en-ru-uk`, …).
  static TinyAsrModel? byId(String id) {
    for (final model in asr) {
      if (model.id.toLowerCase() == id.trim().toLowerCase()) {
        return model;
      }
    }
    return null;
  }

  /// Picks a default pack for [language].
  ///
  /// Persian uses the dedicated `fa` pack. English uses `en-ru-uk`. Other
  /// languages prefer a dedicated pack when one exists, otherwise the first
  /// multilingual pack that lists the code.
  static TinyAsrModel forLanguage(String language) {
    final code = language.trim();
    if (code.isEmpty) {
      throw ArgumentError.value(language, 'language', 'Language code is empty');
    }
    final lower = code.toLowerCase();
    if (lower == 'fa' || lower == 'fas' || lower == 'per') {
      return fa;
    }
    if (lower == 'en' || lower == 'eng') {
      return enRuUk;
    }
    for (final model in asr) {
      if (model.id.toLowerCase() == lower) {
        return model;
      }
    }
    TinyAsrModel? dedicated;
    TinyAsrModel? shared;
    for (final model in asr) {
      final hit = model.languages.any((item) => item.toLowerCase() == lower);
      if (!hit) {
        continue;
      }
      if (model.languages.length == 1) {
        dedicated = model;
        break;
      }
      shared ??= model;
    }
    final chosen = dedicated ?? shared;
    if (chosen == null) {
      throw ArgumentError.value(
        language,
        'language',
        'No TinyASR pack lists this language. See TinyAsrModels.asr.',
      );
    }
    return chosen;
  }
}

/// Local paths of a downloaded (and gunzipped) model set.
class TinyAsrModelFiles {
  /// Creates a set of on-disk model paths.
  const TinyAsrModelFiles({
    required this.model,
    required this.asrPath,
    required this.vadPath,
    this.paraPath,
    this.lidPath,
  });

  /// Catalog entry that was downloaded.
  final TinyAsrModel model;

  /// Uncompressed `.tzf` recognizer.
  final String asrPath;

  /// Uncompressed `silero_vad.onnx`.
  final String vadPath;

  /// Optional uncompressed `.tpar` paragraph model.
  final String? paraPath;

  /// Optional uncompressed `tinylid.bin`.
  final String? lidPath;
}

/// Progress of a model download.
class TinyAsrDownloadProgress {
  /// Creates a progress snapshot.
  const TinyAsrDownloadProgress({
    required this.fileName,
    required this.receivedBytes,
    required this.totalBytes,
    required this.stage,
  });

  /// File currently being fetched or decompressed.
  final String fileName;

  /// Bytes received so far for [fileName].
  final int receivedBytes;

  /// Total bytes if the server sent Content-Length, otherwise `null`.
  final int? totalBytes;

  /// `download`, `verify`, `decompress`, or `done`.
  final String stage;

  /// Fraction in \[0, 1\] when [totalBytes] is known.
  double? get fraction {
    final total = totalBytes;
    if (total == null || total <= 0) {
      return null;
    }
    return (receivedBytes / total).clamp(0.0, 1.0);
  }
}
