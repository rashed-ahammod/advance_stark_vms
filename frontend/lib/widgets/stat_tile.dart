import 'package:flutter/widgets.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import 'app_card.dart';
import 'tone_icon.dart';

/// One figure, named, with the one thing worth saying about it.
///
/// The figure is the biggest thing in the tile and the label the smallest,
/// because a dashboard is read by jumping between numbers and only then
/// reading what they are. The number counts up to its new value over
/// [Motion.slow]: on a dashboard that refreshes, a figure that slides from 12
/// to 9 tells the reader *that something changed*, which a figure that simply
/// swaps does not.
///
/// The number wears tabular figures, so a row of tiles has its digits on the
/// same vertical rhythm.
class StatTile extends StatelessWidget {
  const StatTile({
    required this.label,
    required this.value,
    super.key,
    this.unit,
    this.caption,
    this.tone,
    this.toneLabel,
    this.icon,
    this.onTap,
    this.animate = true,
  });

  /// What the number is. Short: two or three words.
  final String label;

  final num value;

  /// 'km', 'BDT' - set beside the figure, smaller, in muted ink.
  final String? unit;

  /// One line under the figure: the context that stops it being a bare number.
  final String? caption;

  /// Colours the figure's accompanying mark when the number *is* a state - 3
  /// expired papers is critical, 40 available vehicles is good. Left null the
  /// tile is entirely neutral, which is right for a plain count.
  final Tone? tone;

  /// What the tone means here, in words. Required in practice whenever [tone]
  /// is set: the colour never travels alone.
  final String? toneLabel;

  /// The subject's own icon - a car, a wrench, a paper.
  final IconData? icon;

  final VoidCallback? onTap;

  /// Off for a tile built in a test or rendered to an image, where an
  /// animation only adds a frame to wait for.
  final bool animate;

  @override
  Widget build(BuildContext context) {
    assert(
      tone == null || toneLabel != null,
      'A toned StatTile needs a toneLabel: colour alone is not a state.',
    );

    final texts = context.texts;
    final surfaces = context.surfaces;
    final toneColors = tone == null ? null : context.toneColors(tone!);

    return AppCard(
      onTap: onTap,
      semanticLabel: '$label: $value${unit == null ? '' : ' $unit'}'
          '${toneLabel == null ? '' : ', $toneLabel'}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label.toUpperCase(),
                  style: texts.muted.copyWith(
                    color: surfaces.inkMuted,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                    fontSize: 11,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (icon != null)
                Icon(icon, size: Measure.iconMd, color: surfaces.inkFaint),
            ],
          ),
          const SizedBox(height: Gap.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              _Figure(value: value, animate: animate),
              if (unit != null) ...[
                const SizedBox(width: Gap.xs + 2),
                Text(
                  unit!,
                  style: texts.small.copyWith(color: surfaces.inkMuted),
                ),
              ],
            ],
          ),
          if (toneColors != null && toneLabel != null) ...[
            const SizedBox(height: Gap.sm),
            Row(
              children: [
                Icon(
                  tone!.icon,
                  size: Measure.iconSm,
                  color: toneColors.accent,
                ),
                const SizedBox(width: Gap.xs + 2),
                Flexible(
                  child: Text(
                    toneLabel!,
                    style: texts.muted.copyWith(
                      color: toneColors.onTint,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
          if (caption != null) ...[
            const SizedBox(height: Gap.sm),
            Text(
              caption!,
              style: texts.muted.copyWith(color: surfaces.inkFaint),
              maxLines: 2,
            ),
          ],
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.animate});

  final num value;
  final bool animate;

  /// Integers stay integers. Counting a vehicle count through 12.4 would be
  /// nonsense, so only a value that is already fractional shows a decimal.
  String _format(double current) {
    if (value is int || value == value.roundToDouble()) {
      return current.round().toString();
    }
    return current.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final style = AppTheme.figure(color: context.surfaces.ink);
    if (!animate) {
      return Text(_format(value.toDouble()), style: style);
    }
    return TweenAnimationBuilder<double>(
      // A begin of zero, so the figure also rolls up the first time the tile
      // is painted - without it `TweenAnimationBuilder` shows the initial
      // value outright and only animates later changes, and a dashboard's
      // first paint is exactly when the movement is worth having.
      tween: Tween<double>(begin: 0, end: value.toDouble()),
      duration: Motion.slow,
      curve: Motion.value,
      builder: (context, current, _) => Text(_format(current), style: style),
    );
  }
}
