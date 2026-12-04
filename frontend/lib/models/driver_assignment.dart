import 'package:json_annotation/json_annotation.dart';

part 'driver_assignment.g.dart';

/// One spell of a driver holding a vehicle.
///
/// Read-only. A spell opens when a driver is assigned and closes when they are
/// released, so the history is a list of these rather than a single current
/// field. `driverId` is null for a spell whose driver has since been deleted:
/// the name was copied onto the spell when it opened, which is why the history
/// stays readable after the driver record is gone.
@JsonSerializable()
class DriverAssignment {
  const DriverAssignment({
    required this.id,
    required this.vehicleId,
    required this.vehicleNumber,
    this.driverId,
    required this.driverName,
    required this.assignedAt,
    this.releasedAt,
    required this.active,
    required this.days,
  });

  final int id;
  final int vehicleId;
  final String vehicleNumber;

  /// Null once the driver has been deleted; the spell itself remains.
  final int? driverId;

  final String driverName;
  final DateTime assignedAt;

  /// Null while the spell is still open.
  final DateTime? releasedAt;

  final bool active;

  /// Days held: counted to the release for a closed spell, to today for an
  /// open one. The backend counts it so an open spell does not drift by a day
  /// depending on the device's clock or time zone.
  final int days;

  factory DriverAssignment.fromJson(Map<String, dynamic> json) =>
      _$DriverAssignmentFromJson(json);

  Map<String, dynamic> toJson() => _$DriverAssignmentToJson(this);
}
