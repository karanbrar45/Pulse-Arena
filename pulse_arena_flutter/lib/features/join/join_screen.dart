import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../core/ui.dart';
import '../../providers/player_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/pulse_background.dart';
import '../player/player_screen.dart';

/// Nickname and avatar. No account, no email: anonymous by design.
class JoinScreen extends ConsumerStatefulWidget {
  const JoinScreen({super.key, required this.code, required this.roomTitle});

  final String code;
  final String roomTitle;

  @override
  ConsumerState<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends ConsumerState<JoinScreen> {
  final _nickname = TextEditingController();
  late String _avatar = kAvatars[Random().nextInt(kAvatars.length)];

  @override
  void dispose() {
    _nickname.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final ok = await ref
        .read(playerProvider.notifier)
        .join(widget.code, _nickname.text, _avatar);
    if (!mounted || !ok) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const PlayerScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = ref.watch(playerProvider);
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text('Room ${widget.code}'),
      ),
      extendBodyBehindAppBar: true,
      body: PulseBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        widget.roomTitle,
                        textAlign: TextAlign.center,
                        style: textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 20),
                      Center(child: Text(_avatar, style: const TextStyle(fontSize: 72))),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _nickname,
                        maxLength: 16,
                        textAlign: TextAlign.center,
                        textCapitalization: TextCapitalization.words,
                        style: textTheme.titleLarge,
                        decoration: const InputDecoration(
                          hintText: 'Your nickname',
                          counterText: '',
                        ),
                        onSubmitted: (_) => _join(),
                      ),
                      const SizedBox(height: 16),
                      Text('Pick your avatar', style: textTheme.titleSmall),
                      const SizedBox(height: 10),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final a in kAvatars)
                            Semantics(
                              button: true,
                              selected: a == _avatar,
                              label: 'Avatar $a',
                              child: InkWell(
                                onTap: () => setState(() => _avatar = a),
                                borderRadius: BorderRadius.circular(14),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  width: 52,
                                  height: 52,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: a == _avatar
                                        ? AppColors.accent.withValues(alpha: 0.35)
                                        : AppColors.surfaceHigh,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: a == _avatar ? AppColors.accent : Colors.transparent,
                                      width: 2,
                                    ),
                                  ),
                                  child: Text(a, style: const TextStyle(fontSize: 28)),
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (player.error != null) ...[
                        const SizedBox(height: 14),
                        Text(
                          player.error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.danger),
                        ),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: player.busy ? null : _join,
                        child: player.busy
                            ? const SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(strokeWidth: 3),
                              )
                            : const Text("Let's go"),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Just a nickname. No sign-up, nothing stored after the game.',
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
      ),
    );
  }
}
