import 'dart:math';

import '../generated/protocol.dart';

/// Game rules, limits and input validation for PulseArena.
///
/// Everything a player or host sends goes through here before it reaches the
/// database, so the server never trusts the client.
abstract final class Rules {
  /// Letters that are easy to read off a projector and say out loud
  /// (no I, L or O, which look like 1 and 0).
  static const codeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ';
  static const codeLength = 4;

  static const maxPlayers = 200;
  static const maxRounds = 30;
  static const maxPromptLength = 200;
  static const maxOptionLength = 60;
  static const maxNicknameLength = 16;
  static const maxTitleLength = 60;

  static const minTimeLimit = 5;
  static const maxTimeLimit = 60;
  static const defaultTimeLimit = 20;
  static const tugSeconds = 15;

  /// Players see a 3-2-1 countdown before the rope starts moving.
  static const tugCountdown = Duration(seconds: 3);

  /// How often tug-of-war totals are pushed to every screen.
  static const tugTick = Duration(milliseconds: 120);

  /// Phones batch taps; a batch may hold at most this many pulls.
  static const maxTapsPerBatch = 8;
  static const minTapInterval = Duration(milliseconds: 150);
  static const minReactInterval = Duration(milliseconds: 350);

  /// Answers that arrive just after the timer (network delay) still count.
  static const answerGrace = Duration(milliseconds: 800);

  /// Extra time before the server closes a round, so the last tick renders.
  static const timerSlack = Duration(milliseconds: 300);

  /// Ended rooms are deleted after this, so the experience stays temporary.
  static const endedRoomTtl = Duration(minutes: 30);

  /// Rooms that were abandoned without ending are deleted after this.
  static const staleRoomTtl = Duration(hours: 6);

  static const pollPoints = 100;
  static const tugWinPoints = 400;
  static const tugTiePoints = 200;

  /// About 9 seconds of 16 kHz mono WAV. Keeps uploads under Serverpod's
  /// default 512 KB request limit after encoding.
  static const maxVoiceBytes = 300 * 1024;
  static const maxSpeakLength = 400;

  static const avatars = [
    '🦁', '🐯', '🦊', '🐼', '🐸', '🐙', '🦄', '🐝',
    '🦉', '🐧', '🐬', '🦖', '🐢', '🦜', '🐨', '🐻',
  ];

  static const reactions = ['🔥', '👏', '😂', '😮', '❤️', '🎉'];

  /// Languages Gnani can narrate in. Code to display name.
  static const languages = {
    'en-IN': 'English',
    'hi-IN': 'हिन्दी Hindi',
    'pa-IN': 'ਪੰਜਾਬੀ Punjabi',
    'bn-IN': 'বাংলা Bengali',
    'ta-IN': 'தமிழ் Tamil',
    'te-IN': 'తెలుగు Telugu',
    'kn-IN': 'ಕನ್ನಡ Kannada',
    'ml-IN': 'മലയാളം Malayalam',
    'mr-IN': 'मराठी Marathi',
    'gu-IN': 'ગુજરાતી Gujarati',
  };

  /// Quiz points: 500 to 1000 depending on speed, plus 100 per correct
  /// answer in a row before this one (up to 300).
  static int quizPoints({
    required int msTaken,
    required int limitMs,
    required int streakBefore,
  }) {
    final safeLimit = max(limitMs, 1);
    final fraction = min(max(msTaken / safeLimit, 0.0), 1.0);
    final speed = 500 + (500 * (1 - fraction)).round();
    final bonus = min(streakBefore, 3) * 100;
    return speed + bonus;
  }

  static String normalizeCode(String raw) =>
      raw.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z]'), '');

  static String normalizeLanguage(String raw) =>
      languages.containsKey(raw) ? raw : 'en-IN';

  /// Trims, removes control characters and collapses whitespace.
  static String cleanText(
    String raw, {
    required int maxLength,
    String fallback = '',
  }) {
    final cleaned = raw
        .replaceAll(RegExp(r'[\u0000-\u001F\u007F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return fallback;
    final runes = cleaned.runes.toList();
    if (runes.length <= maxLength) return cleaned;
    return String.fromCharCodes(runes.take(maxLength)).trim();
  }

  static String cleanNickname(String raw) {
    final nickname = cleanText(raw, maxLength: maxNicknameLength);
    if (nickname.isEmpty) {
      throw ArenaException(message: 'Pick a nickname first.');
    }
    return nickname;
  }

  /// Validates and normalizes one round. Throws [ArenaException] with a
  /// message the host can act on.
  static RoundDraft validateRound(RoundDraft draft, int position) {
    final label = 'Round ${position + 1}';
    final prompt = cleanText(draft.prompt, maxLength: maxPromptLength);

    if (draft.kind == RoundKind.tug) {
      return RoundDraft(
        kind: RoundKind.tug,
        prompt: prompt.isEmpty ? 'Tug of war! Tap as fast as you can!' : prompt,
        options: const ['Team Red', 'Team Blue'],
        correctIndex: null,
        timeLimitSeconds: tugSeconds,
      );
    }

    if (prompt.isEmpty) {
      throw ArenaException(message: '$label needs a question.');
    }
    final options = draft.options
        .map((o) => cleanText(o, maxLength: maxOptionLength))
        .where((o) => o.isNotEmpty)
        .toList();
    if (options.length < 2 || options.length > 4) {
      throw ArenaException(message: '$label needs 2 to 4 options.');
    }
    final lowered = options.map((o) => o.toLowerCase()).toSet();
    if (lowered.length != options.length) {
      throw ArenaException(message: '$label has the same option twice.');
    }

    int? correctIndex;
    if (draft.kind == RoundKind.quiz) {
      final index = draft.correctIndex;
      if (index == null || index < 0 || index >= options.length) {
        throw ArenaException(message: '$label needs a correct answer.');
      }
      correctIndex = index;
    }

    final seconds = min(
      max(draft.timeLimitSeconds, minTimeLimit),
      maxTimeLimit,
    );

    return RoundDraft(
      kind: draft.kind,
      prompt: prompt,
      options: options,
      correctIndex: correctIndex,
      timeLimitSeconds: seconds,
    );
  }

  static List<RoundDraft> validateDeck(List<RoundDraft> drafts) {
    if (drafts.length > maxRounds) {
      throw ArenaException(message: 'A room can have at most $maxRounds rounds.');
    }
    return [
      for (var i = 0; i < drafts.length; i++) validateRound(drafts[i], i),
    ];
  }
}
