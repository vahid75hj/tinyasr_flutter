import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tinyasr_flutter/src/worker_interface.dart';
import 'package:tinyasr_flutter/tinyasr_flutter.dart';

void main() {
  test('selects the expected backend for the current runtime', () {
    if (kIsWeb) {
      expect(tinyAsrBackendName, 'wasm');
    } else {
      expect(tinyAsrBackendName, 'ffi');
    }
  });

  test('TinyAsrPartialResult joins committed and partial cleanly', () {
    const onlyCommitted = TinyAsrPartialResult(
      committed: 'Hello world',
      partial: '',
      committedWords: [],
      partialWords: [],
    );
    expect(onlyCommitted.text, 'Hello world');

    const onlyPartial = TinyAsrPartialResult(
      committed: '',
      partial: 'testing',
      committedWords: [],
      partialWords: [],
    );
    expect(onlyPartial.text, 'testing');

    const both = TinyAsrPartialResult(
      committed: 'Hello',
      partial: 'world',
      committedWords: [],
      partialWords: [],
    );
    expect(both.text, 'Hello world');
  });

  test('TinyAsrStreamEvent handles unknown event types and empty JSON', () {
    expect(TinyAsrStreamEvent.parseJson(''), isEmpty);
    expect(TinyAsrStreamEvent.parseJson('[]'), isEmpty);
    final events = TinyAsrStreamEvent.parseJson(
      '[{"type":"future_event","foo":123}]',
    );
    expect(events, hasLength(1));
    expect(events.first, isA<TinyAsrUnknownEvent>());
  });
}
