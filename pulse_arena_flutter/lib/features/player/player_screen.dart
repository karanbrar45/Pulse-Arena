import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pulse_arena_client/pulse_arena_client.dart';

import '../../core/constants.dart';
import '../../core/server_clock.dart';
import '../../core/ui.dart';
import '../../providers/arena_controller.dart';
import '../../providers/player_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/countdown.dart';
import '../../widgets/leaderboard.dart';
import '../../widgets/option_tile.dart';
import '../../widgets/pulse_background.dart';
import '../../widgets/reaction_overlay.dart';
import '../../widgets/tug_rope.dart';

/// The player's phone. Everything on it reacts live to the host screen.
class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key});

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final session = ref.read(playerProvider).session;
      if (session == null) return;
      ref.read(arenaProvider.notifier).connect(
            session.roomCode,
            playerId: session.playerId,
            playerToken: session.playerToken,
          );
    });
  }

  Future<void> _leave() async {
    ref.read(arenaProvider.notifier).disconnect();
    await ref.read(playerProvider.notifier).leave();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final player = ref.watch(playerProvider);
    final arena = ref.watch(arenaProvider);
    final session = player.session;

    // Reset the tap counter whenever a new tug-of-war starts.
    ref.listen(arenaProvider.select((s) => (s.snapshot?.phase, s.snapshot?.round?.index)),
        (previous, next) {
      if (next.$1 == RoomPhase.tug && previous != next) {
        ref.read(playerProvider.notifier).resetTaps();
      }
      if (next.$1 != previous?.$1) HapticFeedback.mediumImpact();
    });
    ref.listen(playerProvider.select((p) => p.error), (_, error) {
      if (error == null) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error), backgroundColor: AppColors.danger));
      ref.read(playerProvider.notifier).clearError();
    });

    if (session == null) {
      return Scaffold(
        body: MessageView(
          emoji: '👋',
          title: 'You are not in a room',
          actionLabel: 'Back',
          onAction: () => Navigator.of(context).popUntil((r) => r.isFirst),
        ),
      );
    }

    final snapshot = arena.snapshot;
    PlayerView? me;
    for (final p in snapshot?.players ?? const <PlayerView>[]) {
      if (p.id == session.playerId) me = p;
    }

    Widget body;
    if (arena.status == LinkStatus.closed) {
      body = MessageView(
        emoji: '🚪',
        title: 'The host closed this room',
        body: 'Thanks for playing!',
        actionLabel: 'Home',
        onAction: _leave,
      );
    } else if (arena.status == LinkStatus.failed) {
      body = MessageView(
        emoji: '📡',
        title: arena.error ?? 'Lost the connection',
        actionLabel: 'Try again',
        onAction: () => ref.read(arenaProvider.notifier).retry(),
      );
    } else if (snapshot == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (me == null) {
      body = MessageView(
        emoji: '🙅',
        title: 'You were removed from this room',
        actionLabel: 'Home',
        onAction: _leave,
      );
    } else {
      body = _PhaseView(snapshot: snapshot, me: me, arena: arena, player: player, onLeave: _leave);
    }

    final team = me?.team ?? session.team;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Leave the game?'),
            content: const Text('Your score stays, and you can rejoin with the code.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Stay')),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Leave')),
            ],
          ),
        );
        if (leave == true && mounted) {
          ref.read(arenaProvider.notifier).disconnect();
          Navigator.of(this.context).popUntil((r) => r.isFirst);
        }
      },
      child: Scaffold(
        body: PulseBackground(
          tint: AppColors.team(team),
          child: SafeArea(
            child: Stack(
              children: [
                Column(
                  children: [
                    _TopBar(session: session, me: me, team: team),
                    Expanded(child: body),
                    if (snapshot != null && me != null && arena.status != LinkStatus.closed)
                      const _ReactionBar(),
                  ],
                ),
                const Positioned.fill(child: ReactionOverlay(scale: 0.8)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.session, required this.me, required this.team});

  final PlayerSession session;
  final PlayerView? me;
  final int team;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Row(
        children: [
          AvatarBubble(avatar: session.avatar, team: team, size: 44),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  session.nickname,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  AppColors.teamName(team),
                  style: TextStyle(color: AppColors.team(team), fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              TweenAnimationBuilder<int>(
                tween: IntTween(begin: 0, end: me?.score ?? 0),
                duration: const Duration(milliseconds: 800),
                builder: (context, value, _) => Text(
                  '$value',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                ),
              ),
              const ConnectionPill(),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReactionBar extends ConsumerWidget {
  const _ReactionBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (final emoji in kReactions)
            Semantics(
              button: true,
              label: 'Send $emoji reaction',
              child: InkResponse(
                radius: 28,
                onTap: () {
                  HapticFeedback.selectionClick();
                  ref.read(playerProvider.notifier).react(emoji);
                },
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(emoji, style: const TextStyle(fontSize: 30)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PhaseView extends ConsumerWidget {
  const _PhaseView({
    required this.snapshot,
    required this.me,
    required this.arena,
    required this.player,
    required this.onLeave,
  });

  final RoomSnapshot snapshot;
  final PlayerView me;
  final ArenaState arena;
  final PlayerState player;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final round = snapshot.round;
    final Widget child = switch (snapshot.phase) {
      RoomPhase.lobby => _Lobby(snapshot: snapshot, me: me),
      RoomPhase.question when round != null => _Question(
          round: round,
          chosen: player.answers[round.index],
          liveCounts: arena.liveCounts,
          answered: arena.answeredCount,
          players: snapshot.players.length,
        ),
      RoomPhase.reveal when round != null => _Reveal(
          round: round,
          chosen: player.answers[round.index],
          me: me,
        ),
      RoomPhase.leaderboard => _Rank(snapshot: snapshot, me: me, title: 'Leaderboard'),
      RoomPhase.tug => _Tug(snapshot: snapshot, me: me, tug: arena.tug, myTaps: player.myTaps),
      RoomPhase.tugResult => _TugResult(tug: arena.tug ?? snapshot.tug, me: me),
      RoomPhase.ended => _Final(snapshot: snapshot, me: me, onLeave: onLeave),
      _ => const Center(child: CircularProgressIndicator()),
    };
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: KeyedSubtree(
        key: ValueKey('${snapshot.phase}-${round?.index}'),
        child: child,
      ),
    );
  }
}

class _Lobby extends StatelessWidget {
  const _Lobby({required this.snapshot, required this.me});

  final RoomSnapshot snapshot;
  final PlayerView me;

  @override
  Widget build(BuildContext context) {
    final teammates = snapshot.players.where((p) => p.team == me.team).length;
    return MessageView(
      emoji: me.avatar,
      title: "You're in!",
      body: 'Look at the big screen. ${snapshot.players.length} players here, '
          '$teammates on ${AppColors.teamName(me.team)}.\n\n'
          'Send reactions while you wait 👇',
    );
  }
}

class _Question extends ConsumerWidget {
  const _Question({
    required this.round,
    required this.chosen,
    required this.liveCounts,
    required this.answered,
    required this.players,
  });

  final RoundView round;
  final int? chosen;
  final List<int>? liveCounts;
  final int answered;
  final int players;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPoll = round.kind == RoundKind.poll;
    final total = liveCounts?.fold<int>(0, (a, b) => a + b) ?? 0;
    return Column(
      children: [
        CountdownBar(endsAt: round.endsAt, totalSeconds: round.timeLimitSeconds),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Text(
            round.prompt,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        Text(
          chosen == null
              ? (isPoll ? 'Vote now' : 'Faster answers score more')
              : 'Locked in · $answered of $players answered',
          style: const TextStyle(color: AppColors.textDim),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                for (var i = 0; i < round.options.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: OptionTile(
                        index: i,
                        text: round.options[i],
                        large: true,
                        look: chosen == null
                            ? OptionLook.normal
                            : (chosen == i ? OptionLook.selected : OptionLook.dimmed),
                        // Polls show live votes once you've voted.
                        count: isPoll && chosen != null && liveCounts != null && i < liveCounts!.length
                            ? liveCounts![i]
                            : null,
                        total: isPoll && chosen != null ? total : null,
                        onTap: chosen == null
                            ? () {
                                HapticFeedback.heavyImpact();
                                ref.read(playerProvider.notifier).answer(round.index, i);
                              }
                            : null,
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

class _Reveal extends StatelessWidget {
  const _Reveal({required this.round, required this.chosen, required this.me});

  final RoundView round;
  final int? chosen;
  final PlayerView me;

  @override
  Widget build(BuildContext context) {
    if (round.kind == RoundKind.poll) {
      final counts = round.counts ?? const <int>[];
      final total = counts.fold<int>(0, (a, b) => a + b);
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text('The room has spoken', style: Theme.of(context).textTheme.headlineSmall),
            if (me.lastPoints > 0)
              Text('+${me.lastPoints} for voting',
                  style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            for (var i = 0; i < round.options.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: OptionTile(
                  index: i,
                  text: round.options[i],
                  count: i < counts.length ? counts[i] : 0,
                  total: total,
                  look: chosen == i ? OptionLook.selected : OptionLook.normal,
                ),
              ),
          ],
        ),
      );
    }

    final correct = round.correctIndex;
    final (emoji, title) = chosen == null
        ? ('⏰', 'No answer this time')
        : chosen == correct
            ? ('✅', 'Correct!')
            : ('❌', 'Not this time');
    final correctText = correct != null && correct < round.options.length
        ? round.options[correct]
        : '';
    return MessageView(
      emoji: emoji,
      title: title,
      body: [
        if (me.lastPoints > 0) '+${me.lastPoints} points',
        if (me.streak >= 2) '🔥 ${me.streak} in a row!',
        if (chosen != correct && correctText.isNotEmpty) 'Answer: $correctText',
      ].join('\n'),
    );
  }
}

class _Rank extends StatelessWidget {
  const _Rank({required this.snapshot, required this.me, required this.title});

  final RoomSnapshot snapshot;
  final PlayerView me;
  final String title;

  @override
  Widget build(BuildContext context) {
    final rank = snapshot.players.indexWhere((p) => p.id == me.id) + 1;
    final ahead = rank > 1 ? snapshot.players[rank - 2] : null;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Text('#$rank', style: Theme.of(context).textTheme.displayLarge?.copyWith(fontWeight: FontWeight.w900)),
          Text('of ${snapshot.players.length}', style: const TextStyle(color: AppColors.textDim)),
          const SizedBox(height: 8),
          if (ahead != null)
            Text(
              '${ahead.score - me.score} points behind ${ahead.nickname}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            )
          else
            const Text('You are in the lead! 👑', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          Leaderboard(players: snapshot.players, limit: 5, highlightId: me.id),
        ],
      ),
    );
  }
}

class _Tug extends ConsumerWidget {
  const _Tug({
    required this.snapshot,
    required this.me,
    required this.tug,
    required this.myTaps,
  });

  final RoomSnapshot snapshot;
  final PlayerView me;
  final TugState? tug;
  final int myTaps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = AppColors.team(me.team);
    final state = tug ?? snapshot.tug;
    return CountdownBuilder(
      endsAt: state?.endsAt,
      builder: (context, left) {
        final untilStart = ServerClock.until(state?.startsAt);
        final waiting = untilStart > Duration.zero;
        final over = !waiting && left == Duration.zero;
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Text(
                waiting
                    ? 'Get ready… ${(untilStart.inMilliseconds / 1000).ceil()}'
                    : (over ? 'Time!' : '${(left.inMilliseconds / 1000).ceil()}s · PULL!'),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              TugRope(red: state?.red ?? 0, blue: state?.blue ?? 0, height: 70),
              const SizedBox(height: 12),
              Expanded(
                child: Center(
                  child: GestureDetector(
                    onTapDown: waiting || over
                        ? null
                        : (_) {
                            HapticFeedback.lightImpact();
                            ref.read(playerProvider.notifier).tap();
                          },
                    child: Semantics(
                      button: true,
                      label: 'Pull for ${AppColors.teamName(me.team)}',
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 80),
                        width: 240,
                        height: 240,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: waiting || over ? color.withValues(alpha: 0.3) : color,
                          boxShadow: [
                            BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 40, spreadRadius: 4),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('TAP', style: TextStyle(fontSize: 52, fontWeight: FontWeight.w900)),
                            Text('$myTaps pulls', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Text('You pull for ${AppColors.teamName(me.team)}',
                  style: TextStyle(color: color, fontWeight: FontWeight.w800)),
            ],
          ),
        );
      },
    );
  }
}

class _TugResult extends StatelessWidget {
  const _TugResult({required this.tug, required this.me});

  final TugState? tug;
  final PlayerView me;

  @override
  Widget build(BuildContext context) {
    final red = tug?.red ?? 0;
    final blue = tug?.blue ?? 0;
    final winner = red == blue ? -1 : (red > blue ? 0 : 1);
    final won = winner == me.team;
    return MessageView(
      emoji: winner == -1 ? '🤝' : (won ? '🏆' : '💪'),
      title: winner == -1 ? "It's a tie!" : '${AppColors.teamName(winner)} wins!',
      body: 'Red $red · Blue $blue'
          '${me.lastPoints > 0 ? '\n+${me.lastPoints} points for your team' : ''}',
    );
  }
}

class _Final extends StatelessWidget {
  const _Final({required this.snapshot, required this.me, required this.onLeave});

  final RoomSnapshot snapshot;
  final PlayerView me;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final rank = snapshot.players.indexWhere((p) => p.id == me.id) + 1;
    final emoji = switch (rank) { 1 => '🥇', 2 => '🥈', 3 => '🥉', _ => '🎉' };
    return MessageView(
      emoji: emoji,
      title: 'You finished #$rank of ${snapshot.players.length}',
      body: '${me.score} points. Thanks for playing!',
      actionLabel: 'Done',
      onAction: onLeave,
    );
  }
}
