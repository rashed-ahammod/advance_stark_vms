import 'package:json_annotation/json_annotation.dart';

import 'json_converters.dart';

part 'fleet_alert.g.dart';

/// What kind of thing needs attention.
@JsonEnum(fieldRename: FieldRename.screamingSnake)
enum AlertType {
  documentExpired('DOCUMENT_EXPIRED', 'Paper expired'),
  documentExpiring('DOCUMENT_EXPIRING', 'Paper expiring'),
  licenceExpired('LICENCE_EXPIRED', 'Licence expired'),
  licenceExpiring('LICENCE_EXPIRING', 'Licence expiring'),
  maintenanceOverdue('MAINTENANCE_OVERDUE', 'Service overdue'),
  maintenanceDue('MAINTENANCE_DUE', 'Service due');

  const AlertType(this.wire, this.label);
  final String wire;
  final String label;

  /// Papers, licences and services - the three sources the feed merges.
  bool get isDocument =>
      this == AlertType.documentExpired || this == AlertType.documentExpiring;

  bool get isLicence =>
      this == AlertType.licenceExpired || this == AlertType.licenceExpiring;

  bool get isMaintenance =>
      this == AlertType.maintenanceOverdue || this == AlertType.maintenanceDue;
}

/// How urgent it is. The backend decides this from the date alone: a day
/// already past is critical, one still ahead is a warning.
@JsonEnum(fieldRename: FieldRename.screamingSnake)
enum AlertSeverity {
  critical('CRITICAL', 'Critical'),
  warning('WARNING', 'Warning');

  const AlertSeverity(this.wire, this.label);
  final String wire;
  final String label;
}

/// One line of the "what needs attention" feed.
///
/// The feed merges lapsed papers, lapsed licences and overdue services into one
/// list, sorted worst-first. `referenceId` and `referenceType` say what to open:
/// a document id, a driver's licence, or a maintenance record and its type.
@JsonSerializable()
class FleetAlert {
  const FleetAlert({
    required this.type,
    required this.severity,
    this.vehicleId,
    this.vehicleNumber,
    this.driverId,
    this.driverName,
    this.referenceId,
    this.referenceType,
    this.dueDate,
    required this.daysRemaining,
  });

  final AlertType type;
  final AlertSeverity severity;

  /// Null on a licence alert for a driver holding no vehicle.
  final int? vehicleId;
  final String? vehicleNumber;

  final int? driverId;
  final String? driverName;

  /// The row this alert came from - which document, driver or service record.
  final int? referenceId;
  final String? referenceType;

  @NullableLocalDateConverter()
  final DateTime? dueDate;

  /// Negative once the date has passed. Counted on the backend against its own
  /// today, so every row in the feed is measured from the same day.
  final int daysRemaining;

  bool get isCritical => severity == AlertSeverity.critical;

  factory FleetAlert.fromJson(Map<String, dynamic> json) =>
      _$FleetAlertFromJson(json);

  Map<String, dynamic> toJson() => _$FleetAlertToJson(this);
}
