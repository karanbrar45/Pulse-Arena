import 'package:pulse_arena_client/pulse_arena_client.dart';

import '../core/constants.dart';
import '../core/ui.dart';

/// Ranked players, with the points each just won.
class Leaderboard extends StatelessWidget {
  const Leaderboard({
    super.key,
    required this.players,
    this.limit = 8,
    this.highlightId,
    this.large = false,
  });

  final List<PlayerView> players;
  final int limit;
  final int? highlightId;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final shown = players.take(limit).toList();
    if (shown.isEmpty) {
      return const Center(child: Text('No players yet'));
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < shown.length; i++)
          TweenAnimationBuilder<double>(
            key: ValueKey(shown[i].id),
            tween: Tween(begin: 0, end: 1),
            duration: Duration(milliseconds: 350 + i * 90),
            curve: Curves.easeOutBack,
            builder: (context, t, child) => Opacity(
              opacity: t.clamp(0.0, 1.0).toDouble(),
              child: Transform.translate(offset: Offset(0, 24 * (1 - t)), child: child),
            ),
            child: _Row(
              rank: i + 1,
              player: shown[i],
              highlight: shown[i].id == highlightId,
              large: large,
            ),
          ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.rank,
    required this.player,
    required this.highlight,
    required this.large,
  });

  final int rank;
  final PlayerView player;
  final bool highlight;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final medal = switch (rank) {
      1 => AppColors.gold,
      2 => AppColors.silver,
      3 => AppColors.bronze,
      _ => AppColors.textDim,
    };
    final text = large
        ? Theme.of(context).textTheme.headlineSmall
        : Theme.of(context).textTheme.titleMedium;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: EdgeInsets.symmetric(horizontal: 18, vertical: large ? 14 : 10),
      decoration: BoxDecoration(
        color: highlight ? AppColors.accent.withValues(alpha: 0.35) : AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: highlight ? AppColors.accent : AppColors.outline,
          width: highlight ? 2 : 1,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: large ? 48 : 36,
            child: Text(
              '$rank',
              style: text?.copyWith(color: medal, fontWeight: FontWeight.w800),
            ),
          ),
          Text(player.avatar, style: TextStyle(fontSize: large ? 32 : 24)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              player.nickname,
              style: text?.copyWith(fontWeight: FontWeight.w700),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (player.streak >= 2) ...[
            Text('🔥${player.streak}', style: text),
            const SizedBox(width: 12),
          ],
          if (player.lastPoints > 0) ...[
            Text(
              '+${player.lastPoints}',
              style: text?.copyWith(color: AppColors.success, fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 16),
          ],
          Text(
            '${player.score}',
            style: text?.copyWith(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

/// The final top three.
class Podium extends StatelessWidget {
  const Podium({super.key, required this.players});

  final List<PlayerView> players;

  @override
  Widget build(BuildContext context) {
    final top = players.take(3).toList();
    if (top.isEmpty) return const SizedBox.shrink();
    // Order on stage: 2nd, 1st, 3rd.
    final order = [if (top.length > 1) 1, 0, if (top.length > 2) 2];
    const heights = [220.0, 160.0, 120.0];
    const colors = [AppColors.gold, AppColors.silver, AppColors.bronze];
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final i in order)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Duration(milliseconds: 600 + (2 - i) * 500),
              curve: Curves.easeOutBack,
              builder: (context, t, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Opacity(
                    opacity: t.clamp(0.0, 1.0).toDouble(),
                    child: Column(
                      children: [
                        Text(top[i].avatar, style: const TextStyle(fontSize: 56)),
                        Text(
                          top[i].nickname,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text('${top[i].score} pts',
                            style: const TextStyle(color: AppColors.textDim)),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                  Container(
                    width: 150,
                    height: heights[i] * t.clamp(0.0, 1.2).toDouble(),
                    alignment: Alignment.topCenter,
                    padding: const EdgeInsets.only(top: 12),
                    decoration: BoxDecoration(
                      color: colors[i],
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                    ),
                    child: Text(
                      '${i + 1}',
                      style: Theme.of(context).textTheme.displaySmall?.copyWith(
                            color: AppColors.background,
                            fontWeight: FontWeight.w900,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
