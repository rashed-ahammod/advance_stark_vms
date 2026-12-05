import 'package:flutter/widgets.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import 'status_chip.dart';

/// One slice of a [ShareMeter].
@immutable
class Share {
  const Share({required this.tone, required this.label, required this.value});

  final Tone tone;

  /// The slice's name, shown in the legend. Never omitted: the meter's colours
  /// are not self-explanatory and are not meant to be.
  final String label;

  final int value;
}

/// How a fleet divides up, as one bar.
///
/// This is the form for "40 available, 12 in use, 3 in maintenance": parts of a
/// known whole, where the shares matter more than the exact counts and a pie
/// would make the reader compare angles. One bar does it in a tenth of the
/// height.
///
/// Three rules are enforced rather than left to the caller:
///
/// * **Order.** Segments are drawn in [AppPalette.meterOrder], never in the
///   order they were passed. That order is the one whose neighbours are
///   measurably distinct under red-green colour deficiency; good beside warning
///   is the pair that fails, so info is always between them.
/// * **Gaps.** A 2px gap of page colour separates neighbours, so two segments
///   never melt into one shape - the one thing that makes a stacked bar
///   unreadable.
/// * **A legend, always.** Each segment's name, mark and count, so nothing
///   here depends on telling two colours apart. The segments themselves are
///   not labelled in place: at 10px tall there is no room, and a legend reads
///   better than four rotated words.
class ShareMeter extends StatelessWidget {
  const ShareMeter({
    required this.shares,
    super.key,
    this.height = 10,
    this.showLegend = true,
    this.semanticsLabel,
  });

  final List<Share> shares;
  final double height;

  /// Off only where the same legend already sits beside the meter.
  final bool showLegend;

  final String? semanticsLabel;

  /// The gap between neighbours, in page colour. Two pixels: enough to read as
  /// a division at any size, small enough not to eat a thin share.
  static const double gap = 2;

  /// A share this thin would be invisible, so it is drawn at this width
  /// instead. A single overdue vehicle in a fleet of four hundred is exactly
  /// the thing the reader must not miss.
  static const double minSegment = 6;

  List<Share> get _ordered {
    final present = shares.where((share) => share.value > 0).toList();
    present.sort(
      (a, b) => AppPalette.meterOrder
          .indexOf(a.tone)
          .compareTo(AppPalette.meterOrder.indexOf(b.tone)),
    );
    return present;
  }

  int get total => shares.fold(0, (sum, share) => sum + share.value);

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final ordered = _ordered;
    final sum = total;

    final bar = ClipRRect(
      borderRadius: Corner.pill,
      child: SizedBox(
        height: height,
        child: sum == 0
            ? DecoratedBox(
                decoration: BoxDecoration(color: surfaces.track),
                child: const SizedBox.expand(),
              )
            : LayoutBuilder(
                builder: (context, constraints) => Row(
                  children: _segments(context, ordered, sum, constraints.maxWidth),
                ),
              ),
      ),
    );

    return Semantics(
      label: semanticsLabel,
      value: ordered
          .map((share) => '${share.label} ${share.value}')
          .join(', '),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          bar,
          if (showLegend && ordered.isNotEmpty) ...[
            const SizedBox(height: Gap.md),
            _Legend(shares: ordered, total: sum),
          ],
        ],
      ),
    );
  }

  List<Widget> _segments(
    BuildContext context,
    List<Share> ordered,
    int sum,
    double width,
  ) {
    // The gaps are taken out of the width before the shares are measured, so
    // the segments always add up to exactly the bar - no rounding sliver of
    // track showing at the right-hand end.
    final gaps = (ordered.length - 1) * gap;
    final usable = (width - gaps).clamp(0.0, double.infinity);

    final widths = <double>[
      for (final share in ordered)
        (usable * share.value / sum).clamp(minSegment, usable),
    ];
    // Clamping a thin share up has to come out of the others, or the row
    // overflows.
    final over = widths.fold<double>(0, (a, b) => a + b) - usable;
    if (over > 0) {
      final shrinkable = widths.where((w) => w > minSegment).length;
      if (shrinkable > 0) {
        for (var i = 0; i < widths.length; i++) {
          if (widths[i] > minSegment) {
            widths[i] = (widths[i] - over / shrinkable).clamp(
              minSegment,
              usable,
            );
          }
        }
      }
    }

    final children = <Widget>[];
    for (var i = 0; i < ordered.length; i++) {
      if (i > 0) {
        children.add(const SizedBox(width: gap));
      }
      children.add(
        AnimatedContainer(
          duration: Motion.base,
          curve: Motion.enter,
          width: widths[i],
          color: context.toneColors(ordered[i].tone).accent,
        ),
      );
    }
    return children;
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.shares, required this.total});

  final List<Share> shares;
  final int total;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final surfaces = context.surfaces;

    return Wrap(
      spacing: Gap.lg,
      runSpacing: Gap.sm,
      children: [
        for (final share in shares)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ToneDot(tone: share.tone, semanticLabel: share.label),
              const SizedBox(width: Gap.sm - 2),
              Text(
                share.label,
                style: texts.muted.copyWith(color: surfaces.inkMuted),
              ),
              const SizedBox(width: Gap.xs + 2),
              Text(
                '${share.value}',
                style: texts.muted.copyWith(
                  color: surfaces.ink,
                  fontWeight: FontWeight.w600,
                  fontFeatures: AppTheme.numericFeatures,
                ),
              ),
            ],
          ),
      ],
    );
  }
}
