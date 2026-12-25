import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants.dart';
import '../core/ui.dart';
import '../providers/arena_controller.dart';

/// A small live/reconnecting indicator.
class ConnectionPill extends ConsumerWidget {
  const ConnectionPill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(arenaProvider.select((s) => s.status));
    final (label, color) = switch (status) {
      LinkStatus.live => ('LIVE', AppColors.success),
      LinkStatus.connecting => ('Connecting', AppColors.gold),
      LinkStatus.reconnecting => ('Reconnecting', AppColors.gold),
      LinkStatus.closed => ('Closed', AppColors.textDim),
      LinkStatus.failed => ('Offline', AppColors.danger),
      LinkStatus.idle => ('Idle', AppColors.textDim),
    };
    return Semantics(
      label: 'Connection: $label',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.6)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

/// A rounded panel.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(20)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.outline),
      ),
      child: child,
    );
  }
}

/// Full-screen message with an optional action, for ended/closed/error states.
class MessageView extends StatelessWidget {
  const MessageView({
    super.key,
    required this.emoji,
    required this.title,
    this.body,
    this.actionLabel,
    this.onAction,
  });

  final String emoji;
  final String title;
  final String? body;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 64)),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            if (body != null) ...[
              const SizedBox(height: 10),
              Text(
                body!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textDim, fontSize: 16),
              ),
            ],
            if (actionLabel != null) ...[
              const SizedBox(height: 24),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// A pulsing avatar bubble.
class AvatarBubble extends StatelessWidget {
  const AvatarBubble({
    super.key,
    required this.avatar,
    required this.team,
    this.size = 56,
    this.online = true,
  });

  final String avatar;
  final int team;
  final double size;
  final bool online;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: online ? 1 : 0.4,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.team(team).withValues(alpha: 0.22),
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.team(team), width: 2.5),
        ),
        child: Text(avatar, style: TextStyle(fontSize: size * 0.5)),
      ),
    );
  }
}
