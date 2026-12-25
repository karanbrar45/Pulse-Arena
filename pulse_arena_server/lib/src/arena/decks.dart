import '../generated/protocol.dart';

/// Ready-made decks, so a host can start a great session in one tap.
abstract final class Decks {
  /// The stage demo: quiz, live poll, tug of war, then a finale.
  /// About 3 minutes with a few rounds skipped.
  static List<RoundDraft> demo() => [
        RoundDraft(
          kind: RoundKind.poll,
          prompt: 'Warm-up: what keeps you going at a hackathon?',
          options: ['Chai', 'Coffee', 'Pure adrenaline', 'Snacks'],
          timeLimitSeconds: 15,
        ),
        RoundDraft(
          kind: RoundKind.quiz,
          prompt: 'Serverpod lets you write your backend in which language?',
          options: ['Go', 'Dart', 'Kotlin', 'Rust'],
          correctIndex: 1,
          timeLimitSeconds: 15,
        ),
        RoundDraft(
          kind: RoundKind.tug,
          prompt: 'Team Red vs Team Blue. Tap as fast as you can!',
          options: ['Team Red', 'Team Blue'],
          timeLimitSeconds: 15,
        ),
        RoundDraft(
          kind: RoundKind.quiz,
          prompt: 'Chandrayaan-3 made India the first country to land near '
              'which part of the Moon?',
          options: ['The equator', 'The south pole', 'The north pole', 'The far side'],
          correctIndex: 1,
          timeLimitSeconds: 15,
        ),
        RoundDraft(
          kind: RoundKind.quiz,
          prompt: 'Which Indian city is called the Silicon Valley of India?',
          options: ['Hyderabad', 'Pune', 'Bengaluru', 'Chennai'],
          correctIndex: 2,
          timeLimitSeconds: 15,
        ),
        RoundDraft(
          kind: RoundKind.quiz,
          prompt: 'How many players does a cricket team have on the field?',
          options: ['9', '10', '11', '12'],
          correctIndex: 2,
          timeLimitSeconds: 12,
        ),
        RoundDraft(
          kind: RoundKind.poll,
          prompt: 'Final vote: how was this live demo?',
          options: ['🔥 Loved it', '👍 Solid', '🤔 Needs work'],
          timeLimitSeconds: 15,
        ),
      ];

  /// A short classroom deck: good for a teacher checking understanding.
  static List<RoundDraft> classroom() => [
        RoundDraft(
          kind: RoundKind.poll,
          prompt: 'How confident do you feel about today\'s topic?',
          options: ['Very', 'Somewhat', 'Not yet'],
          timeLimitSeconds: 15,
        ),
        RoundDraft(
          kind: RoundKind.quiz,
          prompt: 'What is 15% of 200?',
          options: ['15', '20', '30', '35'],
          correctIndex: 2,
          timeLimitSeconds: 20,
        ),
        RoundDraft(
          kind: RoundKind.quiz,
          prompt: 'Which planet is closest to the Sun?',
          options: ['Venus', 'Mercury', 'Mars', 'Earth'],
          correctIndex: 1,
          timeLimitSeconds: 15,
        ),
        RoundDraft(
          kind: RoundKind.tug,
          prompt: 'Brain break! Team Red vs Team Blue.',
          options: ['Team Red', 'Team Blue'],
          timeLimitSeconds: 15,
        ),
      ];

  static List<RoundDraft> byName(String name) => switch (name) {
        'classroom' => classroom(),
        _ => demo(),
      };
}
