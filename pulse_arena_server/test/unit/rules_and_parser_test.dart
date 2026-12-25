import 'package:pulse_arena_server/src/arena/rules.dart';
import 'package:pulse_arena_server/src/arena/voice_parser.dart';
import 'package:pulse_arena_server/src/generated/protocol.dart';
import 'package:test/test.dart';

void main() {
  group('Rules.quizPoints', () {
    test('an instant answer scores 1000, a last-second one 500', () {
      expect(Rules.quizPoints(msTaken: 0, limitMs: 15000, streakBefore: 0), 1000);
      expect(Rules.quizPoints(msTaken: 15000, limitMs: 15000, streakBefore: 0), 500);
    });

    test('streak bonus is 100 per previous correct answer, up to 300', () {
      expect(Rules.quizPoints(msTaken: 15000, limitMs: 15000, streakBefore: 1), 600);
      expect(Rules.quizPoints(msTaken: 15000, limitMs: 15000, streakBefore: 9), 800);
    });
  });

  group('Rules.validateRound', () {
    test('a quiz without a correct answer is rejected', () {
      expect(
        () => Rules.validateRound(
          RoundDraft(
            kind: RoundKind.quiz,
            prompt: 'Q?',
            options: ['a', 'b'],
            timeLimitSeconds: 20,
          ),
          0,
        ),
        throwsA(isA<ArenaException>()),
      );
    });

    test('empty options are dropped and time limits are clamped', () {
      final round = Rules.validateRound(
        RoundDraft(
          kind: RoundKind.poll,
          prompt: '  Best snack?  ',
          options: ['Samosa', '  ', 'Pakora'],
          timeLimitSeconds: 999,
        ),
        0,
      );
      expect(round.prompt, 'Best snack?');
      expect(round.options, ['Samosa', 'Pakora']);
      expect(round.timeLimitSeconds, Rules.maxTimeLimit);
    });

    test('tug of war always has two fixed teams', () {
      final round = Rules.validateRound(
        RoundDraft(kind: RoundKind.tug, prompt: '', options: [], timeLimitSeconds: 3),
        0,
      );
      expect(round.options, ['Team Red', 'Team Blue']);
      expect(round.timeLimitSeconds, Rules.tugSeconds);
    });

    test('codes are normalized', () {
      expect(Rules.normalizeCode(' kx-qp '), 'KXQP');
    });
  });

  group('VoiceParser', () {
    test('English quiz with options and answer', () {
      final d = VoiceParser.parse(
        'What is the capital of Punjab? Options: Chandigarh, Amritsar, '
        'Ludhiana or Patiala. The answer is Chandigarh.',
        'en-IN',
      );
      expect(d.kind, RoundKind.quiz);
      expect(d.prompt, 'What is the capital of Punjab?');
      expect(d.options, ['Chandigarh', 'Amritsar', 'Ludhiana', 'Patiala']);
      expect(d.correctIndex, 0);
    });

    test('a question without an answer becomes a poll', () {
      final d = VoiceParser.parse(
        'Which is the best food in Patiala? Options are chole bhature, kulcha and lassi.',
        'en-IN',
      );
      expect(d.kind, RoundKind.poll);
      expect(d.options, ['chole bhature', 'kulcha', 'lassi']);
    });

    test('Hindi', () {
      final d = VoiceParser.parse(
        'पंजाब की राजधानी क्या है? विकल्प चंडीगढ़, अमृतसर या लुधियाना। सही जवाब चंडीगढ़',
        'hi-IN',
      );
      expect(d.options, ['चंडीगढ़', 'अमृतसर', 'लुधियाना']);
      expect(d.correctIndex, 0);
    });

    test('Punjabi', () {
      final d = VoiceParser.parse(
        'ਪੰਜਾਬ ਦੀ ਰਾਜਧਾਨੀ ਕੀ ਹੈ? ਵਿਕਲਪ ਚੰਡੀਗੜ੍ਹ, ਅੰਮ੍ਰਿਤਸਰ ਜਾਂ ਲੁਧਿਆਣਾ। ਸਹੀ ਜਵਾਬ ਚੰਡੀਗੜ੍ਹ',
        'pa-IN',
      );
      expect(d.options.length, 3);
      expect(d.correctIndex, 0);
    });

    test('labelled options and a letter answer', () {
      final d = VoiceParser.parse(
        'Which language does Flutter use? Option A Dart, option B Java. '
        'The correct answer is option A',
        'en-IN',
      );
      expect(d.options, ['Dart', 'Java']);
      expect(d.correctIndex, 0);
    });
  });
}
