import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/formats.dart';
import '../models/fleet_alert.dart';
import '../models/maintenance_record.dart';
import '../models/vehicle_document.dart';
import 'status_chip.dart';

/// One line of the "needs attention" feed.
///
/// The backend sends no message text, and says so deliberately: turning a row
/// into a sentence is presentation. So the wording lives here, in one place,
/// and is built from the fields the API does send - what kind of thing it is,
/// which paper or service, whose vehicle, and how many days off the date is.
///
/// Three things are kept straight in the copy:
///
/// * **What** it is, named as the paper or service it actually is - "Insurance"
///   rather than "Document", because the reader's next action depends on it.
/// * **Whose**, so the row can be acted on without opening it.
/// * **How late**, from the day count the server worked out against its own
///   today. The app never subtracts dates itself.
class AlertRow extends StatelessWidget {
  const AlertRow({
    required this.alert,
    super.key,
    this.onTap,
    this.includeVehicle = true,
  });

  final FleetAlert alert;
  final VoidCallback? onTap;

  /// Whether the subject names the vehicle. False on a vehicle's own screen,
  /// where the page is already the vehicle - but the driver is still named,
  /// because a licence alert is about a person.
  final bool includeVehicle;

  /// What needs attention: the paper, the licence or the service, named.
  ///
  /// `referenceType` carries a `DocumentType` on a paper alert and a
  /// `MaintenanceType` on a service one - as the enum's own name, so it is
  /// matched against the wire values rather than prettied up by guesswork. An
  /// unknown value falls back to the alert type's own label instead of showing
  /// `AC_SERVICE` to a reader.
  static String headline(FleetAlert alert) {
    // The verb comes from the alert type, which already distinguishes lapsed
    // from approaching; the noun comes from the reference. Keeping them apart
    // means neither has to be guessed from the day count.
    final (noun, verb) = switch (alert.type) {
      AlertType.documentExpired => (_paper(alert), 'expired'),
      AlertType.documentExpiring => (_paper(alert), 'expiring'),
      AlertType.licenceExpired => ('Driving licence', 'expired'),
      AlertType.licenceExpiring => ('Driving licence', 'expiring'),
      AlertType.maintenanceOverdue => (_service(alert), 'overdue'),
      AlertType.maintenanceDue => (_service(alert), 'due'),
    };
    return '$noun $verb';
  }

  /// The paper's own name - "Insurance", not "Document" - because what the
  /// reader has to go and do depends on which paper it is.
  static String _paper(FleetAlert alert) =>
      _documentType(alert.referenceType)?.label ?? 'Paper';

  static String _service(FleetAlert alert) =>
      _maintenanceType(alert.referenceType)?.label ?? 'Service';

  /// Who or what it belongs to - the vehicle, the driver, or both.
  ///
  /// A licence alert for a driver holding no vehicle has no vehicle number,
  /// which is why this is built rather than assumed.
  static String subject(FleetAlert alert, {bool includeVehicle = true}) {
    final parts = <String>[
      if (includeVehicle && alert.vehicleNumber != null) alert.vehicleNumber!,
      if (alert.driverName != null) alert.driverName!,
    ];
    if (parts.isNotEmpty) {
      return parts.join(' · ');
    }
    // Nothing left to name. On a vehicle's own page that is simply the vehicle
    // itself; in the fleet feed it is an alert about a driver who holds no
    // vehicle, which is worth saying.
    return includeVehicle ? 'Unassigned' : 'This vehicle';
  }

  /// The one phrase that says what to do about it, and when.
  static String timing(FleetAlert alert) {
    final phrase = Fmt.overdueBy(alert.daysRemaining);
    if (alert.dueDate == null) {
      return phrase;
    }
    return '$phrase · ${Fmt.day(alert.dueDate)}';
  }

  static DocumentType? _documentType(String? wire) {
    for (final type in DocumentType.values) {
      if (type.wire == wire) {
        return type;
      }
    }
    return null;
  }

  static MaintenanceType? _maintenanceType(String? wire) {
    for (final type in MaintenanceType.values) {
      if (type.wire == wire) {
        return type;
      }
    }
    return null;
  }

  /// A shape per source, so papers, licences and services are told apart
  /// before a word is read - the severity colour says how bad, not what kind.
  static IconData icon(AlertType type) {
    if (type.isDocument) {
      return LucideIcons.fileText;
    }
    if (type.isLicence) {
      return LucideIcons.idCard;
    }
    return LucideIcons.wrench;
  }

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final surfaces = context.surfaces;
    final tone = alert.severity.tone;
    final colors = context.toneColors(tone);

    // On a phone the timing moves under the subject: beside the chip it
    // needs about 190 pixels for "overdue by 4 days - 1 Dec 2026", which a
    // 390-wide screen does not have once the icon and the chip are placed.
    final compact = Layout.of(context).isCompact;

    final timingLine = Text(
      timing(alert),
      style: texts.muted.copyWith(
        color: tone == Tone.critical ? colors.onTint : surfaces.inkMuted,
        fontFeatures: AppTheme.numericFeatures,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

    final row = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Gap.lg,
        vertical: Gap.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.tint,
              borderRadius: Corner.chip,
              border: Border.all(color: colors.border),
            ),
            child: Padding(
              padding: const EdgeInsets.all(Gap.sm),
              child: Icon(
                icon(alert.type),
                size: Measure.iconMd,
                color: colors.onTint,
              ),
            ),
          ),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headline(alert),
                  style: texts.small.copyWith(fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subject(alert, includeVehicle: includeVehicle),
                  style: texts.muted.copyWith(color: surfaces.inkMuted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (compact) ...[const SizedBox(height: 2), timingLine],
              ],
            ),
          ),
          const SizedBox(width: Gap.md),
          // The chip carries the severity's word and icon as well as its
          // colour; where there is room the timing sits under it.
          if (compact)
            StatusChip.severity(alert.severity, dense: true)
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                StatusChip.severity(alert.severity, dense: true),
                const SizedBox(height: 2),
                timingLine,
              ],
            ),
        ],
      ),
    );

    if (onTap == null) {
      return row;
    }
    return _Pressable(onTap: onTap!, child: row);
  }
}

/// A row that answers the pointer without becoming a card of its own.
class _Pressable extends StatefulWidget {
  const _Pressable({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: Motion.fast,
          curve: Motion.enter,
          color: _hovered
              ? context.surfaces.hover
              : const Color(0x00000000),
          child: widget.child,
        ),
      ),
    );
  }
}
