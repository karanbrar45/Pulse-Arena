import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pulse_arena_client/pulse_arena_client.dart';

import '../core/client.dart';
import '../core/server_clock.dart';

enum LinkStatus { idle, connecting, live, reconnecting, closed, failed }

/// The live state of the room this device is looking at.
class ArenaState {
  const ArenaState({
    this.code,
    this.snapshot,
    this.answeredCount = 0,
    this.liveCounts,
    this.tug,
    this.status = LinkStatus.idle,
    this.error,
  });

  final String? code;
  final RoomSnapshot? snapshot;
  final int answeredCount;
  final List<int>? liveCounts;
  final TugState? tug;
  final LinkStatus status;
  final String? error;

  ArenaState copyWith({
    int? answeredCount,
    List<int>? liveCounts,
    TugState? tug,
    LinkStatus? status,
    String? error,
  }) {
    return ArenaState(
      code: code,
      snapshot: snapshot,
      answeredCount: answeredCount ?? this.answeredCount,
      liveCounts: liveCounts ?? this.liveCounts,
      tug: tug ?? this.tug,
      status: status ?? this.status,
      error: error ?? this.error,
    );
  }
}

/// Opens the room's live stream and keeps it open: if the network drops,
/// it reconnects with backoff, and the first event after reconnecting is a
/// full snapshot, so nothing is missed.
class ArenaController extends Notifier<ArenaState> {
  StreamSubscription<ArenaEvent>? _subscription;
  Timer? _retryTimer;
  final _reactions = StreamController<ReactionView>.broadcast();

  String? _code;
  int? _playerId;
  String? _playerToken;
  int _failures = 0;

  /// Emoji reactions, for the floating overlay.
  Stream<ReactionView> get reactions => _reactions.stream;

  @override
  ArenaState build() {
    ref.onDispose(() {
      _retryTimer?.cancel();
      _subscription?.cancel();
      _reactions.close();
    });
    return const ArenaState();
  }

  void connect(String code, {int? playerId, String? playerToken}) {
    if (_code == code &&
        _playerId == playerId &&
        (_subscription != null || _retryTimer != null)) {
      return;
    }
    disconnect();
    _code = code;
    _playerId = playerId;
    _playerToken = playerToken;
    _failures = 0;
    state = ArenaState(code: code, status: LinkStatus.connecting);
    _listen();
  }

  void disconnect() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _subscription?.cancel();
    _subscription = null;
    _code = null;
    _playerId = null;
    _playerToken = null;
    state = const ArenaState();
  }

  void _listen() {
    final code = _code;
    if (code == null) return;
    _retryTimer = null;
    _subscription?.cancel();
    _subscription = client.arena.watch(code, _playerId, _playerToken).listen(
          _onEvent,
          onError: _onError,
          onDone: _onDone,
          cancelOnError: true,
        );
  }

  void _onEvent(ArenaEvent event) {
    _failures = 0;
    switch (event.type) {
      case ArenaEventType.snapshot:
        final snapshot = event.snapshot;
        if (snapshot == null) return;
        ServerClock.sync(snapshot.serverTime);
        state = ArenaState(
          code: snapshot.code,
          snapshot: snapshot,
          answeredCount: snapshot.answeredCount,
          liveCounts: snapshot.round?.counts,
          tug: snapshot.tug,
          status: LinkStatus.live,
        );
      case ArenaEventType.progress:
        state = state.copyWith(
          answeredCount: event.answeredCount,
          liveCounts: event.liveCounts,
          status: LinkStatus.live,
        );
      case ArenaEventType.reaction:
        final reaction = event.reaction;
        if (reaction != null && !_reactions.isClosed) _reactions.add(reaction);
      case ArenaEventType.tug:
        state = state.copyWith(tug: event.tug, status: LinkStatus.live);
      case ArenaEventType.closed:
        _subscription?.cancel();
        _subscription = null;
        _code = null;
        state = ArenaState(
          code: state.code,
          snapshot: state.snapshot,
          status: LinkStatus.closed,
        );
    }
  }

  void _onError(Object error, StackTrace stackTrace) {
    _subscription = null;
    if (error is ArenaException) {
      // The room does not exist (any more). Retrying will not help.
      state = ArenaState(
        code: state.code,
        snapshot: state.snapshot,
        status: LinkStatus.failed,
        error: error.message,
      );
      return;
    }
    _scheduleRetry();
  }

  void _onDone() {
    _subscription = null;
    if (state.status == LinkStatus.closed || state.status == LinkStatus.failed) {
      return;
    }
    _scheduleRetry();
  }

  void _scheduleRetry() {
    if (_code == null) return;
    _failures++;
    if (_failures > 12) {
      state = state.copyWith(
        status: LinkStatus.failed,
        error: 'Lost the connection to the room. Check your internet.',
      );
      return;
    }
    state = state.copyWith(status: LinkStatus.reconnecting);
    final delayMs = min(8000, 400 * (1 << min(_failures, 5)));
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(milliseconds: delayMs), _listen);
  }

  /// Try again after a failure, from a button.
  void retry() {
    if (_code == null) {
      final code = state.code;
      if (code == null) return;
      _code = code;
    }
    _failures = 0;
    state = state.copyWith(status: LinkStatus.connecting);
    _listen();
  }
}

final arenaProvider = NotifierProvider<ArenaController, ArenaState>(
  ArenaController.new,
);
