import 'ui.dart';

/// Must match the server's Rules.avatars and Rules.reactions.
const kAvatars = [
  '🦁', '🐯', '🦊', '🐼', '🐸', '🐙', '🦄', '🐝',
  '🦉', '🐧', '🐬', '🦖', '🐢', '🦜', '🐨', '🐻',
];

const kReactions = ['🔥', '👏', '😂', '😮', '❤️', '🎉'];

/// Languages Gnani narrates in.
const kLanguages = {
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

const kOptionLetters = ['A', 'B', 'C', 'D'];

abstract final class AppColors {
  static const background = Color(0xFF0A0C1B);
  static const surface = Color(0xFF151935);
  static const surfaceHigh = Color(0xFF1F2547);
  static const outline = Color(0xFF2E3563);
  static const text = Color(0xFFF4F5FF);
  static const textDim = Color(0xFFA3A8CC);
  static const accent = Color(0xFF8B7CFF);
  static const accentHot = Color(0xFFFF4FD8);
  static const success = Color(0xFF2BD99F);
  static const danger = Color(0xFFFF5C7A);
  static const gold = Color(0xFFFFC145);
  static const silver = Color(0xFFC9D1E8);
  static const bronze = Color(0xFFE09A62);

  /// Answer tiles A, B, C, D. Each pairs a color with a letter, so color is
  /// never the only cue.
  static const options = [
    Color(0xFFFF5C7A),
    Color(0xFF3DA9FC),
    Color(0xFFFFB238),
    Color(0xFF2BD99F),
  ];

  static const teamRed = Color(0xFFFF4D6D);
  static const teamBlue = Color(0xFF4D8BFF);

  static Color team(int team) => team == 0 ? teamRed : teamBlue;
  static String teamName(int team) => team == 0 ? 'Team Red' : 'Team Blue';
}
