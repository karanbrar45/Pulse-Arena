import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pulse_arena_client/pulse_arena_client.dart';

import '../../core/client.dart';
import '../../core/constants.dart';
import '../../core/links.dart';
import '../../core/session_store.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../providers/host_controller.dart';
import '../../providers/player_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/pulse_background.dart';
import '../host/host_setup_screen.dart';
import '../host/host_stage_screen.dart';
import '../join/join_screen.dart';
import '../player/player_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _codeController = TextEditingController();
  bool _checking = false;
  String? _error;
  PlayerSession? _savedPlayer;
  HostSession? _savedHost;

  @override
  void initState() {
    super.initState();
    _loadSaved();
    // Opened from the QR code: go straight to the room.
    final launchCode = codeFromLaunchUrl();
    if (launchCode != null) {
      _codeController.text = launchCode;
      WidgetsBinding.instance.addPostFrameCallback((_) => _openFromLink(launchCode));
    }
  }

  Future<void> _loadSaved() async {
    final player = await SessionStore.loadPlayer();
    final host = await SessionStore.loadHost();
    if (!mounted) return;
    setState(() {
      _savedPlayer = player;
      _savedHost = host;
    });
  }

  Future<void> _openFromLink(String code) async {
    // Same room as last time on this phone: rejoin without typing anything.
    final restored = await ref.read(playerProvider.notifier).restore(onlyForCode: code);
    if (!mounted) return;
    if (restored) {
      _goToPlayer();
    } else {
      await _join(code);
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _join([String? fromLink]) async {
    final code = (fromLink ?? _codeController.text).trim().toUpperCase();
    if (code.length != 4) {
      setState(() => _error = 'Room codes have 4 letters.');
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final snapshot = await client.arena.snapshot(code);
      if (!mounted) return;
      if (snapshot.phase == RoomPhase.ended) {
        setState(() => _error = 'That game has ended. Ask the host for a new code.');
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => JoinScreen(code: snapshot.code, roomTitle: snapshot.title),
        ),
      );
      _loadSaved();
    } on ArenaException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Could not reach the server. Check your internet.');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _rejoinSaved() async {
    final ok = await ref.read(playerProvider.notifier).restore();
    if (!mounted) return;
    if (ok) {
      _goToPlayer();
    } else {
      showMessage(context, 'That room is no longer running.');
      await SessionStore.clearPlayer();
      _loadSaved();
    }
  }

  void _goToPlayer() {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PlayerScreen()));
  }

  Future<void> _backToHostRoom() async {
    final session = await ref.read(hostProvider.notifier).restore();
    if (!mounted) return;
    if (session == null) {
      showMessage(context, 'That room is no longer running.');
      _loadSaved();
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const HostStageScreen()),
    );
    _loadSaved();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      body: PulseBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 12),
                    Text(
                      'PulseArena',
                      textAlign: TextAlign.center,
                      style: textTheme.displayMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'One room. Every phone. One heartbeat.',
                      textAlign: TextAlign.center,
                      style: textTheme.titleMedium?.copyWith(color: AppColors.textDim),
                    ),
                    const SizedBox(height: 36),
                    Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Join a game', style: textTheme.titleLarge),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _codeController,
                            textAlign: TextAlign.center,
                            textCapitalization: TextCapitalization.characters,
                            maxLength: 4,
                            autocorrect: false,
                            enableSuggestions: false,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(RegExp('[a-zA-Z]')),
                              _UpperCaseFormatter(),
                            ],
                            style: textTheme.headlineLarge?.copyWith(
                              letterSpacing: 14,
                              fontWeight: FontWeight.w800,
                            ),
                            decoration: InputDecoration(
                              hintText: 'CODE',
                              counterText: '',
                              errorText: _error,
                              errorMaxLines: 3,
                            ),
                            onSubmitted: (_) => _join(),
                          ),
                          const SizedBox(height: 14),
                          FilledButton(
                            onPressed: _checking ? null : () => _join(),
                            child: _checking
                                ? const SizedBox.square(
                                    dimension: 22,
                                    child: CircularProgressIndicator(strokeWidth: 3),
                                  )
                                : const Text('Join'),
                          ),
                          if (_savedPlayer != null) ...[
                            const SizedBox(height: 10),
                            TextButton.icon(
                              onPressed: _rejoinSaved,
                              icon: Text(_savedPlayer!.avatar),
                              label: Text(
                                'Rejoin ${_savedPlayer!.roomCode} as ${_savedPlayer!.nickname}',
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => const HostSetupScreen()),
                        );
                        _loadSaved();
                      },
                      icon: const Icon(Icons.cast),
                      label: const Text('Host on the big screen'),
                    ),
                    if (_savedHost != null) ...[
                      const SizedBox(height: 10),
                      TextButton.icon(
                        onPressed: _backToHostRoom,
                        icon: const Icon(Icons.replay),
                        label: Text('Back to your room ${_savedHost!.roomCode}'),
                      ),
                    ],
                    const SizedBox(height: 28),
                    const Text(
                      'Built with Flutter + Serverpod. Voice by Gnani.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textDim, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}
