import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/formats.dart';
import '../models/maintenance_record.dart';
import 'app_card.dart';

/// One service, as it reads in a list.
///
/// Two things it deliberately does not do. It prints no currency symbol,
/// because the backend names no currency anywhere - the figure is the figure
/// the office entered. And it passes no judgement on `nextServiceDate`: that
/// plan only stands while this is the vehicle's newest service, and a row
/// cannot know whether a later one has superseded it. The vehicle's own page
/// says whether a service is due, from the server's own count.
class MaintenanceRow extends StatelessWidget {
  const MaintenanceRow({
    required this.record,
    super.key,
    this.onTap,
    this.onActions,
    this.selected = false,
    this.showVehicle = true,
  });

  final MaintenanceRecord record;
  final VoidCallback? onTap;
  final VoidCallback? onActions;
  final bool selected;

  /// False on a vehicle's own page, where naming the vehicle on every row
  /// would repeat the heading.
  final bool showVehicle;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final surfaces = context.surfaces;
    final texts = context.texts;

    final identity = Row(
      children: [
        Icon(
          _icon(record.maintenanceType),
          size: Measure.iconMd,
          color: surfaces.inkMuted,
        ),
        const SizedBox(width: Gap.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                record.maintenanceType.label,
                style: texts.p.copyWith(fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                _description(record, showVehicle: showVehicle),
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

    final workshop = Row(
      children: [
        Icon(
          LucideIcons.store,
          size: Measure.iconSm,
          color: surfaces.inkMuted,
        ),
        const SizedBox(width: Gap.sm),
        Expanded(
          child: Text(
            record.workshopName?.trim().isNotEmpty == true
                ? record.workshopName!
                : 'No workshop recorded',
            style: texts.small.copyWith(color: surfaces.inkMuted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    // No symbol: the backend names no currency, and inventing one here would
    // be the client claiming something it was never told.
    final cost = Text(
      Fmt.amount(record.cost),
      style: texts.p.copyWith(
        fontWeight: FontWeight.w600,
        fontFeatures: AppTheme.numericFeatures,
        color: record.cost == null ? surfaces.inkFaint : surfaces.ink,
      ),
      maxLines: 1,
    );

    final next = Text(
      record.nextServiceDate == null
          ? 'No next service planned'
          : 'Next: ${Fmt.day(record.nextServiceDate)}',
      style: texts.small.copyWith(
        color: surfaces.inkMuted,
        fontFeatures: AppTheme.numericFeatures,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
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
              semanticLabel:
                  'Actions for the ${record.maintenanceType.label.toLowerCase()} '
                  'on ${Fmt.day(record.serviceDate)}',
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
          '${record.maintenanceType.label}, '
          '${Fmt.day(record.serviceDate)}'
          '${showVehicle ? ', ${record.vehicleNumber ?? 'unknown vehicle'}' : ''}',
      child: layout.isCompact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [Expanded(child: identity), actions]),
                const SizedBox(height: Gap.sm),
                Row(
                  children: [
                    Expanded(child: workshop),
                    const SizedBox(width: Gap.sm),
                    cost,
                  ],
                ),
                const SizedBox(height: Gap.xs),
                next,
              ],
            )
          : Row(
              children: [
                Expanded(flex: 4, child: identity),
                const SizedBox(width: Gap.md),
                Expanded(flex: 3, child: workshop),
                const SizedBox(width: Gap.md),
                Expanded(flex: 2, child: next),
                const SizedBox(width: Gap.md),
                SizedBox(
                  width: 96,
                  child: Align(alignment: Alignment.centerRight, child: cost),
                ),
                actions,
              ],
            ),
    );
  }

  /// When it was done, which vehicle, and what the odometer read - each part
  /// left out when the server did not send it.
  static String _description(
    MaintenanceRecord record, {
    required bool showVehicle,
  }) {
    return [
      Fmt.day(record.serviceDate),
      if (showVehicle && record.vehicleNumber != null) record.vehicleNumber!,
      if (record.odometerReading case final reading?)
        Fmt.kilometres(reading),
    ].join(' · ');
  }

  static IconData _icon(MaintenanceType type) => switch (type) {
    MaintenanceType.routineService => LucideIcons.wrench,
    MaintenanceType.oilChange => LucideIcons.droplet,
    MaintenanceType.tyreChange => LucideIcons.circleDot,
    MaintenanceType.brakeService => LucideIcons.discAlbum,
    MaintenanceType.engineRepair => LucideIcons.cog,
    MaintenanceType.bodyRepair => LucideIcons.hammer,
    MaintenanceType.electrical => LucideIcons.zap,
    MaintenanceType.acService => LucideIcons.snowflake,
    MaintenanceType.inspection => LucideIcons.clipboardCheck,
    MaintenanceType.accidentRepair => LucideIcons.triangleAlert,
    MaintenanceType.other => LucideIcons.wrench,
  };
}
