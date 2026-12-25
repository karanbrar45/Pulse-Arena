/// Corrects for the difference between the phone's clock and the server's,
/// so every countdown on every device ends at the same moment.
abstract final class ServerClock {
  static Duration _offset = Duration.zero;

  static void sync(DateTime serverTime) {
    _offset = serverTime.toUtc().difference(DateTime.now().toUtc());
  }

  static DateTime now() => DateTime.now().toUtc().add(_offset);

  /// Time left until [moment], never negative.
  static Duration until(DateTime? moment) {
    if (moment == null) return Duration.zero;
    final left = moment.toUtc().difference(now());
    return left.isNegative ? Duration.zero : left;
  }
}
