import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pulse_arena_client/pulse_arena_client.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/audio/speech_player.dart';
import '../../core/constants.dart';
import '../../core/links.dart';
import '../../core/server_clock.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../providers/arena_controller.dart';
import '../../providers/host_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/countdown.dart';
import '../../widgets/leaderboard.dart';
import '../../widgets/option_tile.dart';
import '../../widgets/pulse_background.dart';
import '../../widgets/reaction_overlay.dart';
import '../../widgets/tug_rope.dart';
import 'round_editor.dart';
import 'voice_question_sheet.dart';

/// The big screen: a projector, a TV or a laptop on stage.
/// Space or the right arrow key moves the game forward.
class HostStageScreen extends ConsumerStatefulWidget {
  const HostStageScreen({super.key});

  @override
  ConsumerState<HostStageScreen> createState() => _HostStageScreenState();
}

class _HostStageScreenState extends ConsumerState<HostStageScreen> {
  final _speech = SpeechPlayer();
  String? _lastNarrated;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final session = ref.read(hostProvider).session;
      if (session != null) ref.read(arenaProvider.notifier).connect(session.roomCode);
    });
  }

  @override
  void dispose() {
    _speech.dispose();
    super.dispose();
  }

  Future<void> _advance() async {
    final ok = await ref.read(hostProvider.notifier).advance();
    if (!ok && mounted) {
      final error = ref.read(hostProvider).error;
      if (error != null) showMessage(context, error, error: true);
    }
  }

  /// Reads each question aloud with Gnani when it opens, and the answer
  /// when it is revealed.
  Future<void> _narrate(RoomSnapshot snapshot) async {
    final round = snapshot.round;
    if (round == null) return;
    String? text;
    final key = '${snapshot.phase}-${round.index}';
    if (snapshot.phase == RoomPhase.question) {
      text = round.kind == RoundKind.poll
          ? '${round.prompt} Vote now.'
          : '${round.prompt} ${[
              for (var i = 0; i < round.options.length; i++) '${kOptionLetters[i]}: ${round.options[i]}.',
            ].join(' ')}';
    } else if (snapshot.phase == RoomPhase.reveal &&
        round.kind == RoundKind.quiz &&
        round.correctIndex != null &&
        round.correctIndex! < round.options.length) {
      text = 'The answer is ${round.options[round.correctIndex!]}.';
    } else if (snapshot.phase == RoomPhase.tug) {
      text = 'Tug of war! Team Red against Team Blue. Get ready to tap!';
    }
    if (text == null || key == _lastNarrated) return;
    _lastNarrated = key;
    final audio = await ref.read(hostProvider.notifier).speak(text);
    if (audio != null && mounted) await _speech.play(audio);
  }

  Future<void> _confirmKick(PlayerView player) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${player.nickname}?'),
        content: const Text('They leave the room and their score is deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok == true) await ref.read(hostProvider.notifier).kick(player.id);
  }

  Future<void> _menu(String action) async {
    final notifier = ref.read(hostProvider.notifier);
    switch (action) {
      case 'end':
        await notifier.endGame();
      case 'close':
        final sure = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Close the room?'),
            content: const Text(
              'Every phone is disconnected and all scores and answers are deleted now.',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Close room')),
            ],
          ),
        );
        if (sure != true) return;
        final closed = await notifier.closeRoom();
        if (closed && mounted) _exit();
      case 'leave':
        _exit();
    }
  }

  Future<void> _typeRound() async {
    final result = await showRoundEditor(context, liveRoom: true);
    if (result == null || !mounted) return;
    final ok = await ref
        .read(hostProvider.notifier)
        .addRound(result.round, playNext: result.playNext);
    if (!mounted) return;
    showMessage(
      context,
      ok
          ? (result.playNext ? 'Added. It plays next!' : 'Added to the end of the game.')
          : (ref.read(hostProvider).error ?? 'Could not add the round.'),
      error: !ok,
    );
  }

  void _exit() {
    ref.read(arenaProvider.notifier).disconnect();
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final host = ref.watch(hostProvider);
    final arena = ref.watch(arenaProvider);
    final session = host.session;

    ref.listen(arenaProvider.select((s) => s.snapshot), (_, snapshot) {
      if (snapshot != null && host.narrate && host.voiceEnabled) _narrate(snapshot);
    });

    if (session == null) {
      return Scaffold(
        body: MessageView(
          emoji: '🎬',
          title: 'No room open',
          actionLabel: 'Home',
          onAction: _exit,
        ),
      );
    }

    final snapshot = arena.snapshot;
    final phase = snapshot?.phase;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): _advance,
        const SingleActivator(LogicalKeyboardKey.arrowRight): _advance,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: PulseBackground(
            child: SafeArea(
              child: Stack(
                children: [
                  Column(
                    children: [
                      _Header(
                        session: session,
                        snapshot: snapshot,
                        host: host,
                        onVoice: () => showVoiceQuestionSheet(context),
                        onAddRound: _typeRound,
                        onToggleNarrate: () => ref.read(hostProvider.notifier).toggleNarrate(),
                        onMenu: _menu,
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 8),
                          child: switch (arena.status) {
                            LinkStatus.failed => MessageView(
                                emoji: '📡',
                                title: arena.error ?? 'Lost the connection',
                                actionLabel: 'Reconnect',
                                onAction: () => ref.read(arenaProvider.notifier).retry(),
                              ),
                            LinkStatus.closed => MessageView(
                                emoji: '🚪',
                                title: 'Room closed',
                                actionLabel: 'Home',
                                onAction: _exit,
                              ),
                            _ => snapshot == null
                                ? const Center(child: CircularProgressIndicator())
                                : AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 350),
                                    child: KeyedSubtree(
                                      key: ValueKey('$phase-${snapshot.round?.index}'),
                                      child: _StageBody(
                                        snapshot: snapshot,
                                        arena: arena,
                                        onKick: _confirmKick,
                                        onClose: () => _menu('close'),
                                      ),
                                    ),
                                  ),
                          },
                        ),
                      ),
                      if (snapshot != null && phase != RoomPhase.ended)
                        _Footer(snapshot: snapshot, busy: host.busy, onNext: _advance),
                    ],
                  ),
                  const Positioned.fill(child: ReactionOverlay(showNames: true, scale: 1.3)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.session,
    required this.snapshot,
    required this.host,
    required this.onVoice,
    required this.onAddRound,
    required this.onToggleNarrate,
    required this.onMenu,
  });

  final HostSession session;
  final RoomSnapshot? snapshot;
  final HostState host;
  final VoidCallback onVoice;
  final VoidCallback onAddRound;
  final VoidCallback onToggleNarrate;
  final ValueChanged<String> onMenu;

  @override
  Widget build(BuildContext context) {
    final players = snapshot?.players ?? const <PlayerView>[];
    final online = players.where((p) => p.online).length;
    final round = snapshot?.round;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 14, 16, 4),
      child: Row(
        children: [
          Flexible(
            child: Text(
              snapshot?.title ?? session.title,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 14),
          _Chip(icon: Icons.tag, label: session.roomCode),
          const SizedBox(width: 8),
          _Chip(icon: Icons.people_alt, label: '$online online'),
          if (round != null && snapshot!.roundCount > 0) ...[
            const SizedBox(width: 8),
            _Chip(icon: Icons.flag, label: 'Round ${round.index + 1}/${snapshot!.roundCount}'),
          ],
          const Spacer(),
          const ConnectionPill(),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Type a new question',
            onPressed: snapshot?.phase == RoomPhase.ended ? null : onAddRound,
            icon: const Icon(Icons.add_comment_outlined),
          ),
          if (host.voiceEnabled) ...[
            const SizedBox(width: 6),
            IconButton(
              tooltip: host.narrate ? 'Narration on' : 'Narration off',
              onPressed: onToggleNarrate,
              icon: Icon(host.narrate ? Icons.volume_up : Icons.volume_off),
            ),
            IconButton.filledTonal(
              tooltip: 'Ask a question by voice',
              onPressed: snapshot?.phase == RoomPhase.ended ? null : onVoice,
              icon: const Icon(Icons.mic),
            ),
          ],
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: onMenu,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'end', child: Text('Skip to final results')),
              PopupMenuItem(value: 'close', child: Text('Close room and delete data')),
              PopupMenuItem(value: 'leave', child: Text('Leave the stage (room keeps running)')),
            ],
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppColors.textDim),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.snapshot, required this.busy, required this.onNext});

  final RoomSnapshot snapshot;
  final bool busy;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final round = snapshot.round;
    final isLast = round == null || round.index + 1 >= snapshot.roundCount;
    final label = switch (snapshot.phase) {
      RoomPhase.lobby => 'Start game',
      RoomPhase.question => 'Reveal now',
      RoomPhase.reveal when round?.kind == RoundKind.quiz => 'Leaderboard',
      RoomPhase.reveal => isLast ? 'Final results' : 'Next round',
      RoomPhase.leaderboard => isLast ? 'Final results' : 'Next round',
      RoomPhase.tug => 'Stop now',
      RoomPhase.tugResult => 'Leaderboard',
      RoomPhase.ended => '',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 4, 28, 18),
      child: Row(
        children: [
          const Text(
            'Space or → to continue',
            style: TextStyle(color: AppColors.textDim),
          ),
          const Spacer(),
          FilledButton.icon(
            onPressed: busy ? null : onNext,
            style: FilledButton.styleFrom(
              minimumSize: const Size(220, 60),
              backgroundColor: AppColors.accentHot,
            ),
            icon: const Icon(Icons.play_arrow_rounded, size: 30),
            label: Text(label),
          ),
        ],
      ),
    );
  }
}

class _StageBody extends StatelessWidget {
  const _StageBody({
    required this.snapshot,
    required this.arena,
    required this.onKick,
    required this.onClose,
  });

  final RoomSnapshot snapshot;
  final ArenaState arena;
  final ValueChanged<PlayerView> onKick;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final round = snapshot.round;
    return switch (snapshot.phase) {
      RoomPhase.lobby => _Lobby(snapshot: snapshot, onKick: onKick),
      RoomPhase.question || RoomPhase.reveal when round != null => _QuestionStage(
          snapshot: snapshot,
          round: round,
          answered: arena.answeredCount,
          liveCounts: arena.liveCounts,
          revealed: snapshot.phase == RoomPhase.reveal,
        ),
      RoomPhase.leaderboard => _LeaderboardStage(snapshot: snapshot),
      RoomPhase.tug || RoomPhase.tugResult => _TugStage(
          snapshot: snapshot,
          tug: arena.tug ?? snapshot.tug,
          finished: snapshot.phase == RoomPhase.tugResult,
        ),
      RoomPhase.ended => _Ended(snapshot: snapshot, onClose: onClose),
      _ => const SizedBox.shrink(),
    };
  }
}

class _Lobby extends StatelessWidget {
  const _Lobby({required this.snapshot, required this.onKick});

  final RoomSnapshot snapshot;
  final ValueChanged<PlayerView> onKick;

  @override
  Widget build(BuildContext context) {
    final link = joinLink(snapshot.code);
    final textTheme = Theme.of(context).textTheme;
    final wide = MediaQuery.sizeOf(context).width > 900;

    final joinPanel = Panel(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Scan to join', style: textTheme.titleLarge),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: QrImageView(
              data: link,
              size: wide ? 260 : 200,
              backgroundColor: Colors.white,
              semanticsLabel: 'QR code to join room ${snapshot.code}',
            ),
          ),
          const SizedBox(height: 18),
          Text('or go to', style: textTheme.titleMedium?.copyWith(color: AppColors.textDim)),
          SelectableText(
            shortJoinAddress(snapshot.code),
            style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text('and enter', style: textTheme.titleMedium?.copyWith(color: AppColors.textDim)),
          Text(
            snapshot.code,
            style: textTheme.displayLarge?.copyWith(
              fontWeight: FontWeight.w900,
              letterSpacing: 18,
              color: AppColors.gold,
            ),
          ),
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: link));
              showMessage(context, 'Join link copied');
            },
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('Copy join link'),
          ),
        ],
      ),
    );

    final playersPanel = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          snapshot.players.isEmpty
              ? 'Waiting for players…'
              : '${snapshot.players.length} ${snapshot.players.length == 1 ? 'player' : 'players'} in the room',
          style: textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 4),
        Text(
          snapshot.roundCount == 0
              ? 'No rounds yet: tap the mic to ask the room a question.'
              : '${snapshot.roundCount} rounds ready. Tap a player to remove them.',
          style: const TextStyle(color: AppColors.textDim),
        ),
        const SizedBox(height: 20),
        Expanded(
          child: SingleChildScrollView(
            child: Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                for (final p in snapshot.players)
                  TweenAnimationBuilder<double>(
                    key: ValueKey(p.id),
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 500),
                    curve: Curves.elasticOut,
                    builder: (context, t, child) => Transform.scale(scale: t, child: child),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(40),
                      onTap: () => onKick(p),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(40),
                          border: Border.all(color: AppColors.team(p.team).withValues(alpha: 0.7)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AvatarBubble(avatar: p.avatar, team: p.team, size: 44, online: p.online),
                            const SizedBox(width: 10),
                            Text(p.nickname, style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );

    if (!wide) {
      return SingleChildScrollView(
        child: Column(children: [joinPanel, const SizedBox(height: 20), SizedBox(height: 400, child: playersPanel)]),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        joinPanel,
        const SizedBox(width: 32),
        Expanded(child: playersPanel),
      ],
    );
  }
}

class _QuestionStage extends StatelessWidget {
  const _QuestionStage({
    required this.snapshot,
    required this.round,
    required this.answered,
    required this.liveCounts,
    required this.revealed,
  });

  final RoomSnapshot snapshot;
  final RoundView round;
  final int answered;
  final List<int>? liveCounts;
  final bool revealed;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isPoll = round.kind == RoundKind.poll;
    final counts = revealed ? round.counts : (isPoll ? liveCounts : null);
    final total = counts?.fold<int>(0, (a, b) => a + b) ?? 0;
    final players = snapshot.players.length;
    final correct = round.correctIndex;
    final rightCount = revealed && correct != null && counts != null && correct < counts.length
        ? counts[correct]
        : null;

    OptionLook lookFor(int i) {
      if (!revealed || isPoll) return OptionLook.normal;
      return i == correct ? OptionLook.correct : OptionLook.dimmed;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                round.prompt,
                style: textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800, height: 1.15),
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 24),
            if (!revealed)
              CountdownRing(endsAt: round.endsAt, totalSeconds: round.timeLimitSeconds, size: 120)
            else
              Text(isPoll ? '📊' : '🎯', style: const TextStyle(fontSize: 80)),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Text(
              revealed
                  ? (isPoll
                      ? '$total votes'
                      : '${rightCount ?? 0} of $answered got it right')
                  : '$answered of $players answered',
              style: textTheme.titleLarge?.copyWith(color: AppColors.textDim),
            ),
            const SizedBox(width: 16),
            if (!revealed && players > 0)
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: (answered / players).clamp(0.0, 1.0).toDouble()),
                    duration: const Duration(milliseconds: 300),
                    builder: (context, v, _) => LinearProgressIndicator(
                      value: v,
                      minHeight: 12,
                      backgroundColor: AppColors.surfaceHigh,
                      color: AppColors.success,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth > 700 ? 2 : 1;
              final rows = (round.options.length / columns).ceil();
              final tileHeight = (constraints.maxHeight - (rows - 1) * 16) / rows;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  for (var i = 0; i < round.options.length; i++)
                    SizedBox(
                      width: (constraints.maxWidth - (columns - 1) * 16) / columns,
                      height: tileHeight.clamp(64.0, 200.0).toDouble(),
                      child: OptionTile(
                        index: i,
                        text: round.options[i],
                        large: true,
                        look: lookFor(i),
                        count: counts != null && i < counts.length ? counts[i] : null,
                        total: counts != null ? total : null,
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _LeaderboardStage extends StatelessWidget {
  const _LeaderboardStage({required this.snapshot});

  final RoomSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: SingleChildScrollView(
          child: Column(
            children: [
              Text(
                'Leaderboard',
                style: Theme.of(context).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 20),
              Leaderboard(players: snapshot.players, limit: 8, large: true),
            ],
          ),
        ),
      ),
    );
  }
}

class _TugStage extends StatelessWidget {
  const _TugStage({required this.snapshot, required this.tug, required this.finished});

  final RoomSnapshot snapshot;
  final TugState? tug;
  final bool finished;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final red = tug?.red ?? 0;
    final blue = tug?.blue ?? 0;
    final redPlayers = snapshot.players.where((p) => p.team == 0).length;
    final bluePlayers = snapshot.players.length - redPlayers;

    Widget side(String name, int pulls, int people, Color color, CrossAxisAlignment align) => Column(
          crossAxisAlignment: align,
          children: [
            Text(name, style: textTheme.headlineMedium?.copyWith(color: color, fontWeight: FontWeight.w900)),
            TweenAnimationBuilder<int>(
              tween: IntTween(end: pulls),
              duration: const Duration(milliseconds: 150),
              builder: (context, v, _) => Text(
                '$v',
                style: textTheme.displayLarge?.copyWith(fontWeight: FontWeight.w900),
              ),
            ),
            Text('$people players', style: const TextStyle(color: AppColors.textDim)),
          ],
        );

    return CountdownBuilder(
      endsAt: tug?.endsAt,
      builder: (context, left) {
        final untilStart = ServerClock.until(tug?.startsAt);
        final waiting = !finished && untilStart > Duration.zero;
        final winner = red == blue ? -1 : (red > blue ? 0 : 1);
        final headline = finished
            ? (winner == -1 ? "It's a tie!" : '${AppColors.teamName(winner)} wins!')
            : waiting
                ? '${(untilStart.inMilliseconds / 1000).ceil()}'
                : '${(left.inMilliseconds / 1000).ceil()}s · PULL!';
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              finished || waiting ? 'Tug of war' : (snapshot.round?.prompt ?? 'Tug of war'),
              style: textTheme.headlineSmall?.copyWith(color: AppColors.textDim),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              headline,
              style: textTheme.displayMedium?.copyWith(
                fontWeight: FontWeight.w900,
                color: finished && winner != -1 ? AppColors.team(winner) : null,
              ),
            ),
            const SizedBox(height: 28),
            TugRope(red: red, blue: blue, height: 160),
            const SizedBox(height: 28),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                side('Team Red', red, redPlayers, AppColors.teamRed, CrossAxisAlignment.start),
                side('Team Blue', blue, bluePlayers, AppColors.teamBlue, CrossAxisAlignment.end),
              ],
            ),
            if (finished && winner != -1)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text('+400 points for every winner', style: TextStyle(color: AppColors.success, fontSize: 18)),
              ),
          ],
        );
      },
    );
  }
}

class _Ended extends StatelessWidget {
  const _Ended({required this.snapshot, required this.onClose});

  final RoomSnapshot snapshot;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        children: [
          Text(
            'Final results',
            style: Theme.of(context).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          Text(
            '${snapshot.players.length} players played together',
            style: const TextStyle(color: AppColors.textDim, fontSize: 18),
          ),
          const SizedBox(height: 32),
          Podium(players: snapshot.players),
          const SizedBox(height: 32),
          OutlinedButton.icon(
            onPressed: onClose,
            icon: const Icon(Icons.delete_sweep_outlined),
            label: const Text('Close room and delete data'),
          ),
          const SizedBox(height: 8),
          const Text(
            'The room deletes itself 30 minutes after the game anyway.',
            style: TextStyle(color: AppColors.textDim),
          ),
        ],
      ),
    );
  }
}
