import 'package:flutter_test/flutter_test.dart';
import 'package:tinyasr_flutter_example/main.dart';

void main() {
  testWidgets(
    'renders TinyASR example with Persian, English, and German chips',
    (tester) async {
      await tester.pumpWidget(const TinyAsrExampleApp());
      expect(find.text('TinyASR Offline Speech Recognition'), findsOneWidget);
      expect(find.text('Persian (فارسی)'), findsOneWidget);
      expect(find.text('English (English)'), findsOneWidget);
      expect(find.text('German (Deutsch)'), findsOneWidget);
    },
  );
}
