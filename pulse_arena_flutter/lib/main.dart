import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/client.dart';
import 'core/theme.dart';
import 'core/ui.dart';
import 'features/home/home_screen.dart';

/// PulseArena: one room, every phone, one heartbeat.
///
/// The same Flutter app is the host's big screen and every player's phone.
/// Players usually open it in the browser by scanning the QR code, so
/// nobody has to install anything.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initClient();
  runApp(const ProviderScope(child: PulseArenaApp()));
}

class PulseArenaApp extends StatelessWidget {
  const PulseArenaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PulseArena',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const HomeScreen(),
    );
  }
}
