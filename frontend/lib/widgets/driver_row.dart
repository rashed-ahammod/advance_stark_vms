import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_theme.dart';
import '../config/design.dart';
import '../models/driver.dart';
import 'app_avatar.dart';
import 'app_card.dart';
import 'countdown_badge.dart';
import 'status_chip.dart';

/// One driver, as they read in a list.
///
/// The licence is given its own badge rather than being left to the row's
/// text: it is the one fact that stops a driver being given a vehicle, and the
/// backend refuses an assignment on it. The vehicle they hold is *not* shown -
/// the driver list does not carry it, and guessing from the `assigned` filter
/// would be inventing a fact the response does not contain. Their own page
/// asks for it.
class DriverRow extends StatelessWidget {
  const DriverRow({
    required this.driver,
    super.key,
    this.onTap,
    this.onActions,
    this.selected = false,
  });

  final Driver driver;
  final VoidCallback? onTap;
  final VoidCallback? onActions;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final surfaces = context.surfaces;
    final texts = context.texts;

    final identity = Row(
      children: [
        AppAvatar(name: driver.fullName, size: 42),
        const SizedBox(width: Gap.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                driver.fullName,
                style: texts.p.copyWith(fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                driver.phone,
                style: texts.muted.copyWith(
                  fontFeatures: AppTheme.numericFeatures,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );

    final licence = Row(
      children: [
        Icon(LucideIcons.idCard, size: Measure.iconSm, color: surfaces.inkMuted),
        const SizedBox(width: Gap.sm),
        Expanded(
          child: Text(
            driver.licenceNumber,
            style: texts.small.copyWith(
              color: surfaces.inkMuted,
              fontFeatures: AppTheme.numericFeatures,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    // Only when the server has an opinion: a driver with no expiry date on
    // file has no countdown, and a badge reading "no expiry" beside one
    // reading "expired" would flatten the difference.
    final expiry = driver.licenceExpiryStatus == null
        ? const SizedBox.shrink()
        : CountdownBadge(
            status: driver.licenceExpiryStatus!,
            days: driver.daysUntilLicenceExpiry,
            dense: true,
          );

    final actions = onActions == null
        ? const SizedBox.shrink()
        : ShadButton.ghost(
            width: Measure.tapTarget,
            height: Measure.tapTarget,
            padding: EdgeInsets.zero,
            onPressed: onActions,
            child: Icon(
              LucideIcons.ellipsisVertical,
              size: Measure.iconMd,
              color: surfaces.inkMuted,
              semanticLabel: 'Actions for ${driver.fullName}',
            ),
          );

    return AppCard(
      onTap: onTap,
      selected: selected,
      padding: const EdgeInsets.symmetric(
        horizontal: Gap.lg,
        vertical: Gap.md,
      ),
      semanticLabel:
          '${driver.fullName}, ${driver.phone}, ${driver.status.label}',
      child: layout.isCompact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [Expanded(child: identity), actions]),
                const SizedBox(height: Gap.sm),
                Row(
                  children: [
                    Expanded(child: licence),
                    StatusChip.driver(driver.status, dense: true),
                  ],
                ),
                if (driver.licenceExpiryStatus != null) ...[
                  const SizedBox(height: Gap.xs),
                  Align(alignment: Alignment.centerLeft, child: expiry),
                ],
              ],
            )
          : Row(
              children: [
                Expanded(flex: 4, child: identity),
                const SizedBox(width: Gap.md),
                Expanded(flex: 3, child: licence),
                const SizedBox(width: Gap.md),
                SizedBox(
                  width: 150,
                  child: Align(alignment: Alignment.centerLeft, child: expiry),
                ),
                const SizedBox(width: Gap.md),
                SizedBox(
                  width: 112,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: StatusChip.driver(driver.status, dense: true),
                  ),
                ),
                actions,
              ],
            ),
    );
  }
}
