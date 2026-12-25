import '../core/constants.dart';
import '../core/ui.dart';

enum OptionLook { normal, selected, correct, wrong, dimmed }

/// One answer option: a colored tile with a letter badge, used big on the
/// phone and on the host screen. With [count] it also shows a result bar.
class OptionTile extends StatelessWidget {
  const OptionTile({
    super.key,
    required this.index,
    required this.text,
    this.look = OptionLook.normal,
    this.count,
    this.total,
    this.onTap,
    this.large = false,
  });

  final int index;
  final String text;
  final OptionLook look;
  final int? count;
  final int? total;
  final VoidCallback? onTap;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.options[index % AppColors.options.length];
    final dimmed = look == OptionLook.dimmed || look == OptionLook.wrong;
    final share = (count != null && (total ?? 0) > 0) ? count! / total! : null;
    final textStyle = (large
            ? Theme.of(context).textTheme.headlineSmall
            : Theme.of(context).textTheme.titleLarge)
        ?.copyWith(fontWeight: FontWeight.w700, color: Colors.white);

    final tile = AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: dimmed ? color.withValues(alpha: 0.25) : color,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: look == OptionLook.correct || look == OptionLook.selected
              ? Colors.white
              : Colors.transparent,
          width: 4,
        ),
        boxShadow: [
          if (!dimmed)
            BoxShadow(
              color: color.withValues(alpha: look == OptionLook.correct ? 0.7 : 0.35),
              blurRadius: look == OptionLook.correct ? 30 : 14,
              offset: const Offset(0, 6),
            ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (share != null)
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerLeft,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: share),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) => FractionallySizedBox(
                    widthFactor: value.clamp(0.0, 1.0).toDouble(),
                    child: Container(color: Colors.white.withValues(alpha: 0.18)),
                  ),
                ),
              ),
            ),
          Padding(
            padding: EdgeInsets.all(large ? 20 : 14),
            child: Row(
              children: [
                Container(
                  width: large ? 48 : 38,
                  height: large ? 48 : 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    kOptionLetters[index % kOptionLetters.length],
                    style: textStyle,
                  ),
                ),
                SizedBox(width: large ? 18 : 12),
                Expanded(
                  child: Text(
                    text,
                    style: textStyle,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (count != null) ...[
                  const SizedBox(width: 10),
                  Text('$count', style: textStyle),
                ],
                if (look == OptionLook.correct) ...[
                  const SizedBox(width: 10),
                  Icon(Icons.check_circle, color: Colors.white, size: large ? 36 : 28),
                ],
                if (look == OptionLook.selected) ...[
                  const SizedBox(width: 10),
                  Icon(Icons.lock, color: Colors.white, size: large ? 32 : 24),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    return Semantics(
      button: onTap != null,
      label: 'Option ${kOptionLetters[index % 4]}: $text'
          '${count != null ? ', $count votes' : ''}'
          '${look == OptionLook.correct ? ', correct answer' : ''}',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: tile,
        ),
      ),
    );
  }
}
