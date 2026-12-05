import 'package:flutter/widgets.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import '../models/driver.dart';
import '../models/expiry_status.dart';
import '../models/fleet_alert.dart';
import '../models/vehicle.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'tone_icon.dart';

/// A state, written out.
///
/// The chip is the app's smallest unit of meaning and the thing the fleet
/// manager's eye actually looks for, so it carries all three channels at once:
/// a tint, an icon and the word itself. Drop any one of them and the chip stops
/// working for somebody - the colour for a colourblind reader, the word for a
/// reader scanning fast, the icon for a greyscale print.
///
/// Every text colour here was measured against its own tint rather than
/// against the page: the weakest pair in the set clears 5.33:1, comfortably
/// past the 4.5:1 that small text needs.
class StatusChip extends StatelessWidget {
  const StatusChip({
    required this.label,
    required this.tone,
    super.key,
    this.icon,
    this.dense = false,
  });

  /// A vehicle's status, in the one colour that status wears app-wide.
  StatusChip.vehicle(VehicleStatus status, {Key? key, bool dense = false})
    : this(
        label: status.label,
        tone: status.tone,
        icon: _vehicleIcon(status),
        dense: dense,
        key: key,
      );

  StatusChip.driver(DriverStatus status, {Key? key, bool dense = false})
    : this(label: status.label, tone: status.tone, dense: dense, key: key);

  /// A paper's or a licence's expiry state.
  StatusChip.expiry(DocumentExpiryStatus status, {Key? key, bool dense = false})
    : this(label: status.label, tone: status.tone, dense: dense, key: key);

  StatusChip.severity(AlertSeverity severity, {Key? key, bool dense = false})
    : this(label: severity.label, tone: severity.tone, dense: dense, key: key);

  final String label;
  final Tone tone;

  /// Overrides the tone's own icon where a more specific one says more - a
  /// wrench for a vehicle in maintenance, say. The tone's icon is the default
  /// precisely so that no caller has to remember to pass one.
  final IconData? icon;

  /// For a chip inside a table row, where height is at a premium.
  final bool dense;

  static IconData? _vehicleIcon(VehicleStatus status) => switch (status) {
    VehicleStatus.maintenance => LucideIcons.wrench,
    VehicleStatus.inUse => LucideIcons.car,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.toneColors(tone);
    final style = (dense ? context.texts.muted : context.texts.small).copyWith(
      color: colors.onTint,
      fontWeight: FontWeight.w600,
      height: 1,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.tint,
        borderRadius: Corner.chip,
        border: Border.all(color: colors.border),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: dense ? Gap.sm - 2 : Gap.sm,
          vertical: dense ? Gap.xs - 1 : Gap.xs + 1,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon ?? tone.icon,
              size: dense ? Measure.iconSm - 2 : Measure.iconSm,
              color: colors.onTint,
            ),
            SizedBox(width: dense ? Gap.xs : Gap.xs + 2),
            // Flexible, so a chip in a narrow column shortens its word rather
            // than overflowing the row it sits in. The icon never shrinks:
            // that is the part that works without the word.
            Flexible(
              child: Text(
                label,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A tone's mark with no text of its own, for a legend row or a list leading
/// edge where the label is the next thing the reader hits anyway.
///
/// It is never the only carrier of the meaning: [semanticLabel] is required so
/// a screen reader announces the state even though nothing is written.
class ToneDot extends StatelessWidget {
  const ToneDot({
    required this.tone,
    required this.semanticLabel,
    super.key,
    this.size = 10,
  });

  final Tone tone;
  final String semanticLabel;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: context.toneColors(tone).accent,
            borderRadius: Corner.pill,
          ),
        ),
      ),
    );
  }
}
