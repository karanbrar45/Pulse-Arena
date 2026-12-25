import '../generated/protocol.dart';
import 'rules.dart';

/// Turns a spoken transcript into a round.
///
/// The host can say, in English, Hindi or Punjabi:
///   "What is the capital of Punjab? Options: Chandigarh, Amritsar,
///    Ludhiana or Patiala. The answer is Chandigarh."
///   "पंजाब की राजधानी क्या है? विकल्प चंडीगढ़, अमृतसर या लुधियाना।
///    सही जवाब चंडीगढ़"
/// With a correct answer it becomes a quiz, without one a poll. With fewer
/// than two options the host fills them in before saving.
abstract final class VoiceParser {
  static final _optionMarker = RegExp(
    // "Option A ..." is a labelled option, not the marker, so skip those.
    r'(?:\b(?:the\s+)?(?:options?|choices?)\b(?!\s+[a-d1-4]\b)(?:\s+(?:are|is))?\s*:?)'
    r'|(?:विकल्प(?:\s+(?:हैं|है))?\s*:?)'
    r'|(?:ਵਿਕਲਪ(?:\s+(?:ਹਨ|ਹੈ))?\s*:?)',
    caseSensitive: false,
    unicode: true,
  );

  static final _answerMarker = RegExp(
    r'(?:\b(?:the\s+)?(?:correct\s+answer|right\s+answer|answer)\b(?:\s+is)?\s*:?)'
    r'|(?:सही\s+(?:जवाब|उत्तर)(?:\s+है)?\s*:?)'
    r'|(?:ਸਹੀ\s+(?:ਜਵਾਬ|ਉੱਤਰ)(?:\s+ਹੈ)?\s*:?)',
    caseSensitive: false,
    unicode: true,
  );

  /// Commas, semicolons, sentence ends and the words "or" / "and" in
  /// English, Hindi and Punjabi.
  static final _splitter = RegExp(
    r'\s*[,،;|।]\s*|\.\s+|\s+(?:or|and|या|और|ਜਾਂ|ਅਤੇ)\s+',
    caseSensitive: false,
    unicode: true,
  );

  static final _leadingLabel = RegExp(
    r'^(?:option\s+[a-d1-4]\s*[).:-]?\s+|[a-d1-4]\s*[).:-]\s+)',
    caseSensitive: false,
  );

  static final _endPunctuation = RegExp(r'[\s.,:;!।]+$');

  static VoiceDraft parse(String transcript, String? languageCode) {
    var text = transcript.trim();

    String? answerText;
    final answerMatch = _answerMarker.firstMatch(text);
    if (answerMatch != null && answerMatch.start > 0) {
      answerText = _clean(text.substring(answerMatch.end));
      text = text.substring(0, answerMatch.start).trim();
    }

    var prompt = text;
    var optionsText = '';
    final optionMatch = _optionMarker.firstMatch(text);
    if (optionMatch != null && optionMatch.start > 0) {
      prompt = text.substring(0, optionMatch.start);
      optionsText = text.substring(optionMatch.end);
    } else {
      final question = text.lastIndexOf('?');
      if (question > 0 && question < text.length - 1) {
        prompt = text.substring(0, question + 1);
        optionsText = text.substring(question + 1);
      }
    }

    prompt = _clean(prompt);
    if (prompt.isNotEmpty && !RegExp(r'[?!.।]$').hasMatch(prompt)) {
      prompt = '$prompt?';
    }
    prompt = Rules.cleanText(prompt, maxLength: Rules.maxPromptLength);

    final options = <String>[];
    for (final raw in optionsText.split(_splitter)) {
      final option = Rules.cleanText(
        _clean(raw.trim().replaceFirst(_leadingLabel, '')),
        maxLength: Rules.maxOptionLength,
      );
      if (option.isEmpty) continue;
      if (options.any((o) => o.toLowerCase() == option.toLowerCase())) continue;
      options.add(option);
      if (options.length == 4) break;
    }

    final correctIndex =
        answerText == null ? null : _matchAnswer(answerText, options);

    return VoiceDraft(
      transcript: transcript,
      languageCode: languageCode,
      kind: correctIndex != null ? RoundKind.quiz : RoundKind.poll,
      prompt: prompt,
      options: options,
      correctIndex: correctIndex,
    );
  }

  static String _clean(String value) =>
      value.trim().replaceAll(_endPunctuation, '').trim();

  static int? _matchAnswer(String answer, List<String> options) {
    if (options.isEmpty) return null;
    final a = _normalize(answer);
    if (a.isEmpty) return null;

    for (var i = 0; i < options.length; i++) {
      if (_normalize(options[i]) == a) return i;
    }
    for (var i = 0; i < options.length; i++) {
      final o = _normalize(options[i]);
      if (o.isNotEmpty && (a.contains(o) || o.contains(a))) return i;
    }

    // "option b", "b", "the second one", "number 2".
    const letters = ['a', 'b', 'c', 'd'];
    const ordinals = ['first', 'second', 'third', 'fourth'];
    const numbers = ['1', '2', '3', '4'];
    final words = a.split(' ');
    for (var i = 0; i < options.length; i++) {
      if (words.contains(letters[i]) && words.length <= 3) return i;
      if (words.contains(ordinals[i]) || words.contains(numbers[i])) return i;
    }
    return null;
  }

  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}\s]', unicode: true), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
