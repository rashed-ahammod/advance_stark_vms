import 'package:json_annotation/json_annotation.dart';

import 'driver.dart';
import 'driver_assignment.dart';
import 'fleet_alert.dart';
import 'json_converters.dart';
import 'maintenance_record.dart';
import 'vehicle.dart';
import 'vehicle_document.dart';

part 'vehicle_overview.g.dart';

/// One vehicle's whole screen in one response.
///
/// The detail screen would otherwise fire six requests - the vehicle, its
/// driver, its papers, its services, its spells, its alerts - and show them
/// arriving one by one, each counted against a slightly different moment. This
/// is composed on the backend from the same services those endpoints use, so
/// the counts agree with the lists and with the dashboard.
@JsonSerializable()
class VehicleOverview {
  const VehicleOverview({
    required this.asOf,
    required this.vehicle,
    this.driver,
    required this.documents,
    required this.maintenance,
    required this.assignments,
    required this.alerts,
  });

  @LocalDateConverter()
  final DateTime asOf;

  final Vehicle vehicle;

  /// The assigned driver, or null when nobody holds the vehicle.
  final Driver? driver;

  final DocumentOverview documents;
  final MaintenanceOverview maintenance;
  final AssignmentOverview assignments;

  /// This vehicle's share of the fleet feed, already sorted worst-first.
  final List<FleetAlert> alerts;

  bool get needsAttention => alerts.isNotEmpty;

  factory VehicleOverview.fromJson(Map<String, dynamic> json) =>
      _$VehicleOverviewFromJson(json);

  Map<String, dynamic> toJson() => _$VehicleOverviewToJson(this);
}

@JsonSerializable()
class DocumentOverview {
  const DocumentOverview({
    required this.total,
    required this.expired,
    required this.expiringSoon,
    required this.valid,
    required this.noExpiry,
    required this.archived,
    required this.warningDays,
    this.nextToExpire,
  });

  final int total;
  final int expired;
  final int expiringSoon;
  final int valid;
  final int noExpiry;
  final int archived;
  final int warningDays;

  /// The paper to renew first: the soonest expiry date among those in force.
  final VehicleDocument? nextToExpire;

  factory DocumentOverview.fromJson(Map<String, dynamic> json) =>
      _$DocumentOverviewFromJson(json);

  Map<String, dynamic> toJson() => _$DocumentOverviewToJson(this);
}

@JsonSerializable()
class MaintenanceOverview {
  const MaintenanceOverview({
    required this.totalRecords,
    this.totalCost,
    this.lastService,
    this.nextServiceDate,
    this.daysUntilNextService,
  });

  final int totalRecords;

  @JsonKey(fromJson: costFromJson)
  final double? totalCost;

  final MaintenanceRecord? lastService;

  /// The plan from the newest service, if it carried one.
  @NullableLocalDateConverter()
  final DateTime? nextServiceDate;

  /// Negative once the service is overdue.
  final int? daysUntilNextService;

  factory MaintenanceOverview.fromJson(Map<String, dynamic> json) =>
      _$MaintenanceOverviewFromJson(json);

  Map<String, dynamic> toJson() => _$MaintenanceOverviewToJson(this);
}

@JsonSerializable()
class AssignmentOverview {
  const AssignmentOverview({required this.total, this.current});

  /// Every spell this vehicle has had, closed ones included.
  final int total;

  /// The open spell, if somebody holds the vehicle now.
  final DriverAssignment? current;

  factory AssignmentOverview.fromJson(Map<String, dynamic> json) =>
      _$AssignmentOverviewFromJson(json);

  Map<String, dynamic> toJson() => _$AssignmentOverviewToJson(this);
}
