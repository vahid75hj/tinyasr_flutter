import 'package:flutter_test/flutter_test.dart';
import 'package:tinyasr_flutter/tinyasr_flutter.dart';

void main() {
  test(
    'catalog includes Persian, English, and German packs with verified URLs',
    () {
      expect(TinyAsrModels.fa.id, 'fa');
      expect(TinyAsrModels.fa.defaultLanguage, 'fa');
      expect(TinyAsrModels.fa.file.uncompressedName, 'fa.tzf');

      expect(TinyAsrModels.en.id, 'en-ru-uk');
      expect(TinyAsrModels.en.defaultLanguage, 'en');
      expect(TinyAsrModels.en.languages, contains('en'));

      expect(TinyAsrModels.de.id, 'fr-de');
      expect(TinyAsrModels.frDe.languages, containsAll(['fr', 'de']));
      expect(TinyAsrModels.de.defaultLanguage, 'de');

      expect(TinyAsrModels.byId('fa'), TinyAsrModels.fa);
      expect(TinyAsrModels.byId('FR-DE'), TinyAsrModels.frDe);
      expect(TinyAsrModels.byId('nonexistent'), isNull);

      expect(TinyAsrModels.forLanguage('fa'), TinyAsrModels.fa);
      expect(TinyAsrModels.forLanguage('en'), TinyAsrModels.en);
      expect(TinyAsrModels.forLanguage('de'), TinyAsrModels.frDe);
      expect(TinyAsrModels.forLanguage('fr'), TinyAsrModels.frDe);
      expect(
        () => TinyAsrModels.forLanguage('xx-unknown'),
        throwsArgumentError,
      );
    },
  );

  test(
    'every ASR pack has unique id, Hugging Face models/ URL, and valid sha256',
    () {
      final ids = <String>{};
      final hex64 = RegExp(r'^[0-9a-f]{64}$');

      for (final model in TinyAsrModels.asr) {
        expect(ids.add(model.id), isTrue, reason: 'duplicate id ${model.id}');
        expect(model.languages, isNotEmpty);
        expect(
          model.file.url,
          startsWith(
            'https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/models/',
          ),
        );
        expect(model.file.fileName, endsWith('.tzf.gz'));
        expect(model.file.uncompressedName, endsWith('.tzf'));
        expect(model.file.bytes, greaterThan(1000000));
        expect(hex64.hasMatch(model.file.sha256), isTrue);
      }

      for (final extra in [
        TinyAsrModels.vad,
        TinyAsrModels.tinypar,
        TinyAsrModels.tinylid,
      ]) {
        expect(hex64.hasMatch(extra.sha256), isTrue);
        expect(extra.bytes, greaterThan(100000));
      }
    },
  );
}
