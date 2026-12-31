import 'dart:convert';

/// Parses a JSON array of TinyASR word objects.
List<TinyAsrWord> parseTinyAsrWords(String json) {
  final decoded = jsonDecode(json);
  if (decoded is! List) {
    return const [];
  }
  return [
    for (final item in decoded)
      if (item is Map<String, dynamic>) TinyAsrWord.fromJson(item),
  ];
}

/// One recognized word with timestamps in seconds.
class TinyAsrWord {
  /// Creates a word.
  const TinyAsrWord({
    required this.text,
    required this.start,
    required this.end,
    this.join = false,
  });

  /// Word text, including punctuation when the model emitted it.
  final String text;

  /// Start time in seconds from the beginning of the audio.
  final double start;

  /// End time in seconds from the beginning of the audio.
  final double end;

  /// When true, this token is written without a leading space.
  final bool join;

  /// Parses a `{"text","start","end","join"?}` object from the C API.
  factory TinyAsrWord.fromJson(Map<String, dynamic> json) {
    return TinyAsrWord(
      text: json['text'] as String? ?? '',
      start: (json['start'] as num?)?.toDouble() ?? 0,
      end: (json['end'] as num?)?.toDouble() ?? 0,
      join: json['join'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    'text': text,
    'start': start,
    'end': end,
    if (join) 'join': true,
  };
}

/// Joins [words] using TinyASR `join` flags.
String joinTinyAsrWords(Iterable<TinyAsrWord> words) {
  final buffer = StringBuffer();
  var first = true;
  for (final word in words) {
    if (word.text == '\n' || word.text == '\n\n') {
      buffer.write(word.text);
      first = true;
      continue;
    }
    if (!first && !word.join) {
      buffer.write(' ');
    }
    buffer.write(word.text);
    first = false;
  }
  return buffer.toString();
}

/// Final transcription of a file or a finished stream.
class TinyAsrResult {
  /// Creates a transcription result.
  const TinyAsrResult({
    required this.text,
    required this.words,
    required this.language,
    this.elapsed,
  });

  /// Full punctuated transcript.
  final String text;

  /// Words with timestamps.
  final List<TinyAsrWord> words;

  /// Language code used for recognition.
  final String language;

  /// Wall-clock time spent in native inference, if measured.
  final Duration? elapsed;
}

/// Streaming event from `tinyasr_session_push` / `tinyasr_session_finish`.
sealed class TinyAsrStreamEvent {
  const TinyAsrStreamEvent();

  /// Parses the JSON array returned by the C API.
  static List<TinyAsrStreamEvent> parseJson(String json) {
    if (json.trim().isEmpty) {
      return const [];
    }
    final decoded = jsonDecode(json);
    if (decoded is! List) {
      return const [];
    }
    return [
      for (final item in decoded)
        if (item is Map<String, dynamic>) parseOne(item),
    ];
  }

  /// Parses a single event object.
  static TinyAsrStreamEvent parseOne(Map<String, dynamic> json) {
    switch (json['type'] as String? ?? '') {
      case 'commit':
        return TinyAsrCommitEvent(_words(json['words']));
      case 'replace':
        return TinyAsrReplaceEvent(_words(json['words']));
      case 'partial':
        return TinyAsrPartialEvent(
          open: _words(json['open']),
          tail: _words(json['tail']),
        );
      case 'eou':
        return TinyAsrEouEvent(
          at: (json['at'] as num?)?.toDouble() ?? 0,
          probability: (json['p'] as num?)?.toDouble() ?? 0,
        );
      default:
        return TinyAsrUnknownEvent(json);
    }
  }

  static List<TinyAsrWord> _words(Object? raw) {
    if (raw is! List) {
      return const [];
    }
    return [
      for (final item in raw)
        if (item is Map<String, dynamic>) TinyAsrWord.fromJson(item),
    ];
  }
}

/// Final words appended to the transcript.
class TinyAsrCommitEvent extends TinyAsrStreamEvent {
  /// Creates a commit event.
  const TinyAsrCommitEvent(this.words);

  /// Newly finalized words.
  final List<TinyAsrWord> words;
}

/// Replaces all committed words (paragraph formatting at finish).
class TinyAsrReplaceEvent extends TinyAsrStreamEvent {
  /// Creates a replace event.
  const TinyAsrReplaceEvent(this.words);

  /// Full replacement transcript words.
  final List<TinyAsrWord> words;
}

/// Non-final words; replace the previous partial.
class TinyAsrPartialEvent extends TinyAsrStreamEvent {
  /// Creates a partial event.
  const TinyAsrPartialEvent({required this.open, required this.tail});

  /// Full-context re-decode of the open sentence.
  final List<TinyAsrWord> open;

  /// Streaming tail after the re-decode.
  final List<TinyAsrWord> tail;

  /// Combined partial words.
  List<TinyAsrWord> get words => [...open, ...tail];
}

/// End-of-turn probability at a pause.
class TinyAsrEouEvent extends TinyAsrStreamEvent {
  /// Creates an end-of-turn event.
  const TinyAsrEouEvent({required this.at, required this.probability});

  /// Time in seconds.
  final double at;

  /// P(speaker finished). Values above 0.5 end the sentence.
  final double probability;
}

/// Forward-compatible holder for unknown event types.
class TinyAsrUnknownEvent extends TinyAsrStreamEvent {
  /// Creates an unknown event.
  const TinyAsrUnknownEvent(this.raw);

  /// Original JSON object.
  final Map<String, dynamic> raw;
}

/// Live partial / committed text derived from stream events.
class TinyAsrPartialResult {
  /// Creates a snapshot of streaming text.
  const TinyAsrPartialResult({
    required this.committed,
    required this.partial,
    required this.committedWords,
    required this.partialWords,
  });

  /// Finalized text so far.
  final String committed;

  /// Unstable text of the open sentence.
  final String partial;

  /// Finalized words.
  final List<TinyAsrWord> committedWords;

  /// Unstable words.
  final List<TinyAsrWord> partialWords;

  /// Combined display text.
  String get text {
    if (committed.isEmpty) {
      return partial;
    }
    if (partial.isEmpty) {
      return committed;
    }
    return '$committed $partial';
  }
}

/// Result of optional tinylid language detection.
class TinyAsrLanguageGuess {
  /// Creates a language guess.
  const TinyAsrLanguageGuess({
    required this.language,
    required this.probability,
  });

  /// Detected language code.
  final String language;

  /// Probability among the candidates.
  final double probability;
}
