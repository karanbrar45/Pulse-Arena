import 'package:flutter/scheduler.dart';

import '../core/constants.dart';
import '../core/server_clock.dart';
import '../core/ui.dart';

/// Rebuilds every frame with the time left until [endsAt], using the
/// server clock so every screen agrees.
class CountdownBuilder extends StatefulWidget {
  const CountdownBuilder({
    super.key,
    required this.endsAt,
    required this.builder,
  });

  final DateTime? endsAt;
  final Widget Function(BuildContext context, Duration left) builder;

  @override
  State<CountdownBuilder> createState() => _CountdownBuilderState();
}

class _CountdownBuilderState extends State<CountdownBuilder>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _left = Duration.zero;

  @override
  void initState() {
    super.initState();
    _left = ServerClock.until(widget.endsAt);
    _ticker = createTicker((_) {
      final left = ServerClock.until(widget.endsAt);
      // Only rebuild when the shown tenth of a second changes.
      if (left.inMilliseconds ~/ 100 != _left.inMilliseconds ~/ 100) {
        setState(() => _left = left);
      }
    })
      ..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _left);
}

/// A ring that empties as time runs out, with the seconds in the middle.
class CountdownRing extends StatelessWidget {
  const CountdownRing({
    super.key,
    required this.endsAt,
    required this.totalSeconds,
    this.size = 96,
  });

  final DateTime? endsAt;
  final int totalSeconds;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CountdownBuilder(
      endsAt: endsAt,
      builder: (context, left) {
        final total = totalSeconds * 1000;
        final fraction = total == 0 ? 0.0 : (left.inMilliseconds / total).clamp(0.0, 1.0).toDouble();
        final seconds = (left.inMilliseconds / 1000).ceil();
        final color = seconds <= 5 ? AppColors.danger : AppColors.accent;
        return Semantics(
          label: '$seconds seconds left',
          child: SizedBox.square(
            dimension: size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: fraction,
                    strokeWidth: size * 0.09,
                    backgroundColor: AppColors.surfaceHigh,
                    color: color,
                  ),
                ),
                Text(
                  '$seconds',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                        fontSize: size * 0.38,
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// A thin bar along the top of the phone screen.
class CountdownBar extends StatelessWidget {
  const CountdownBar({
    super.key,
    required this.endsAt,
    required this.totalSeconds,
  });

  final DateTime? endsAt;
  final int totalSeconds;

  @override
  Widget build(BuildContext context) {
    return CountdownBuilder(
      endsAt: endsAt,
      builder: (context, left) {
        final total = totalSeconds * 1000;
        final fraction = total == 0 ? 0.0 : (left.inMilliseconds / total).clamp(0.0, 1.0).toDouble();
        return LinearProgressIndicator(
          value: fraction,
          minHeight: 6,
          backgroundColor: AppColors.surfaceHigh,
          color: fraction < 0.25 ? AppColors.danger : AppColors.accent,
        );
      },
    );
  }
}
