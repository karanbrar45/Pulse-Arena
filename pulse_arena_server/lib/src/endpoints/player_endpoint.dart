import 'package:serverpod/serverpod.dart';

import '../arena/arena_hub.dart';
import '../generated/protocol.dart';

/// Everything a player's phone can do. Players are anonymous: a nickname,
/// an emoji and a private token that proves which player a phone is.
class PlayerEndpoint extends Endpoint {
  ArenaHub get _hub => ArenaHub.instance;

  Future<PlayerSession> join(
    Session session,
    String code,
    String nickname,
    String avatar,
  ) =>
      _hub.join(session, code, nickname, avatar);

  /// Restores a player after a refresh or a lost connection.
  Future<PlayerSession> rejoin(
    Session session,
    String code,
    int playerId,
    String playerToken,
  ) =>
      _hub.rejoin(session, code, playerId, playerToken);

  Future<void> answer(
    Session session,
    String code,
    int playerId,
    String playerToken,
    int choiceIndex,
  ) =>
      _hub.answer(session, code, playerId, playerToken, choiceIndex);

  /// A batch of tug-of-war taps.
  Future<void> tap(
    Session session,
    String code,
    int playerId,
    String playerToken,
    int count,
  ) =>
      _hub.tap(session, code, playerId, playerToken, count);

  Future<void> react(
    Session session,
    String code,
    int playerId,
    String playerToken,
    String emoji,
  ) =>
      _hub.react(session, code, playerId, playerToken, emoji);
}
