import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/formats.dart';
import '../models/vehicle.dart';
import 'app_card.dart';
import 'status_chip.dart';

/// One vehicle, as it reads in a list.
///
/// The number leads, because it is what a fleet manager says out loud and what
/// every paper names. The photo does not appear here: reading one takes an
/// authenticated request per vehicle, so a page of twenty rows would be twenty
/// image requests for a thumbnail nobody identifies a truck by. The overview
/// screen, where there is one vehicle and room to show it, is where the photo
/// belongs - and in its place the row shows the type, which is the one thing
/// an icon can say at that size.
class VehicleRow extends StatelessWidget {
  const VehicleRow({
    required this.vehicle,
    super.key,
    this.onTap,
    this.onActions,
    this.selected = false,
  });

  final Vehicle vehicle;
  final VoidCallback? onTap;

  /// Opens the actions for this vehicle. Separate from [onTap] so that
  /// reaching the actions never means first opening something else.
  final VoidCallback? onActions;

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final surfaces = context.surfaces;
    final texts = context.texts;

    final identity = Row(
      children: [
        _TypeTile(type: vehicle.vehicleType),
        const SizedBox(width: Gap.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                vehicle.vehicleNumber,
                style: texts.p.copyWith(fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                _description(vehicle),
                style: texts.muted,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );

    final driver = _Detail(
      icon: vehicle.hasAssignedDriver ? LucideIcons.user : LucideIcons.userX,
      // The free-text contact name is shown when nobody is formally assigned,
      // because the backend keeps it for exactly that case - but it is marked
      // as a contact rather than passed off as an assignment.
      label: switch (vehicle) {
        Vehicle(hasAssignedDriver: true, driverName: final name?) => name,
        Vehicle(driverName: final name?) when name.trim().isNotEmpty =>
          '$name (contact)',
        _ => 'No driver',
      },
      muted: !vehicle.hasAssignedDriver,
    );

    final odometer = _Detail(
      icon: LucideIcons.gauge,
      label: Fmt.kilometres(vehicle.currentOdometer),
      muted: vehicle.currentOdometer == null,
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
              semanticLabel: 'Actions for ${vehicle.vehicleNumber}',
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
          '${vehicle.vehicleNumber}, ${vehicle.displayName}, '
          '${vehicle.status.label}',
      child: layout.isCompact
          // On a phone the details go under the name rather than beside it:
          // four columns in 390 points leaves each of them a few letters.
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: identity),
                    actions,
                  ],
                ),
                const SizedBox(height: Gap.sm),
                Row(
                  children: [
                    Expanded(child: driver),
                    StatusChip.vehicle(vehicle.status, dense: true),
                  ],
                ),
                const SizedBox(height: Gap.xs),
                odometer,
              ],
            )
          : Row(
              children: [
                Expanded(flex: 4, child: identity),
                const SizedBox(width: Gap.md),
                Expanded(flex: 3, child: driver),
                const SizedBox(width: Gap.md),
                Expanded(flex: 2, child: odometer),
                const SizedBox(width: Gap.md),
                SizedBox(
                  width: 132,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: StatusChip.vehicle(vehicle.status, dense: true),
                  ),
                ),
                actions,
              ],
            ),
    );
  }

  /// `Toyota Hiace · Microbus · 2019`, with the parts that are missing simply
  /// absent rather than filled in with a dash.
  static String _description(Vehicle vehicle) {
    return [
      vehicle.displayName,
      vehicle.vehicleType.label,
      if (vehicle.manufacturingYear != null) '${vehicle.manufacturingYear}',
      if (vehicle.fuelType != null) vehicle.fuelType!.label,
    ].join(' · ');
  }
}

/// Which icon stands for a kind of vehicle.
///
/// Public because the overview screen names the same thing, and two mappings
/// would eventually disagree. Shape only - never a colour, which in this app
/// means state.
extension VehicleTypeIcon on VehicleType {
  IconData get icon => switch (this) {
    VehicleType.car => LucideIcons.car,
    VehicleType.suv => LucideIcons.carFront,
    VehicleType.van => LucideIcons.caravan,
    VehicleType.microbus => LucideIcons.busFront,
    VehicleType.bus => LucideIcons.bus,
    VehicleType.truck => LucideIcons.truck,
    VehicleType.pickup => LucideIcons.tractor,
    VehicleType.motorcycle => LucideIcons.bike,
  };
}

/// The square that stands in for a photo, holding the type's icon.
class _TypeTile extends StatelessWidget {
  const _TypeTile({required this.type});

  final VehicleType type;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;

    return Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: surfaces.sunken,
        borderRadius: Corner.control,
        border: Border.all(color: surfaces.border),
      ),
      child: Icon(
        type.icon,
        size: Measure.iconMd,
        color: surfaces.inkMuted,
        // The icon is decoration beside a row that already names the type in
        // words, so it is not announced twice.
        semanticLabel: '',
      ),
    );
  }
}

/// A small icon-and-text pair, used for the secondary columns.
class _Detail extends StatelessWidget {
  const _Detail({required this.icon, required this.label, this.muted = false});

  final IconData icon;
  final String label;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final colour = muted ? surfaces.inkFaint : surfaces.inkMuted;

    return Row(
      children: [
        Icon(icon, size: Measure.iconSm, color: colour),
        const SizedBox(width: Gap.sm),
        Expanded(
          child: Text(
            label,
            style: context.texts.small.copyWith(color: colour),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
