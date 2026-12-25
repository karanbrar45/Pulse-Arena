import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pulse_arena_client/pulse_arena_client.dart';

import '../core/constants.dart';
import '../core/ui.dart';
import '../providers/arena_controller.dart';

/// Emoji reactions from every phone float up over this widget.
class ReactionOverlay extends ConsumerStatefulWidget {
  const ReactionOverlay({super.key, this.showNames = false, this.scale = 1});

  final bool showNames;
  final double scale;

  @override
  ConsumerState<ReactionOverlay> createState() => _ReactionOverlayState();
}

class _Floater {
  _Floater(this.id, this.reaction, this.x, this.drift);

  final int id;
  final ReactionView reaction;
  final double x;
  final double drift;
}

class _ReactionOverlayState extends ConsumerState<ReactionOverlay> {
  final _random = Random();
  final _floaters = <_Floater>[];
  StreamSubscription<ReactionView>? _subscription;
  int _nextId = 0;

  @override
  void initState() {
    super.initState();
    _subscription = ref.read(arenaProvider.notifier).reactions.listen(_add);
  }

  void _add(ReactionView reaction) {
    if (!mounted) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    setState(() {
      if (_floaters.length > 40) _floaters.removeAt(0);
      _floaters.add(
        _Floater(
          _nextId++,
          reaction,
          0.05 + _random.nextDouble() * 0.9,
          (_random.nextDouble() - 0.5) * 0.12,
        ),
      );
    });
  }

  void _remove(int id) {
    if (!mounted) return;
    setState(() => _floaters.removeWhere((f) => f.id == id));
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          children: [
            for (final f in _floaters)
              TweenAnimationBuilder<double>(
                key: ValueKey(f.id),
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 2600),
                curve: Curves.easeOut,
                onEnd: () => _remove(f.id),
                builder: (context, t, child) => Positioned(
                  left: (f.x + f.drift * t) * constraints.maxWidth - 30,
                  top: constraints.maxHeight * (0.92 - 0.75 * t),
                  child: Opacity(
                    opacity: t < 0.75 ? 1 : (1 - (t - 0.75) / 0.25),
                    child: Transform.scale(scale: 0.6 + 0.6 * min(t * 4, 1), child: child),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(f.reaction.emoji, style: TextStyle(fontSize: 44 * widget.scale)),
                    if (widget.showNames)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.team(f.reaction.team).withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          f.reaction.nickname,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
