import 'package:json_annotation/json_annotation.dart';

import 'json_converters.dart';

part 'dashboard_summary.g.dart';

/// The whole dashboard in one response.
///
/// Every figure is counted in the database against one `asOf` day, so no two
/// tiles on screen can disagree about what "today" is - which is what would
/// happen if each tile fetched its own count a moment apart, or if the client
/// counted from a page of rows it happens to have loaded.
@JsonSerializable()
class DashboardSummary {
  const DashboardSummary({
    required this.asOf,
    required this.vehicles,
    required this.drivers,
    required this.documents,
    required this.maintenance,
  });

  @LocalDateConverter()
  final DateTime asOf;

  final VehicleSummary vehicles;
  final DriverSummary drivers;
  final DocumentSummary documents;
  final MaintenanceSummary maintenance;

  factory DashboardSummary.fromJson(Map<String, dynamic> json) =>
      _$DashboardSummaryFromJson(json);

  Map<String, dynamic> toJson() => _$DashboardSummaryToJson(this);
}

@JsonSerializable()
class VehicleSummary {
  const VehicleSummary({
    required this.total,
    required this.active,
    required this.available,
    required this.inUse,
    required this.underMaintenance,
    required this.inactive,
    required this.withDriver,
    required this.withoutDriver,
  });

  final int total;

  /// Everything but the inactive ones - the fleet that can actually work.
  final int active;

  final int available;
  final int inUse;
  final int underMaintenance;
  final int inactive;
  final int withDriver;
  final int withoutDriver;

  factory VehicleSummary.fromJson(Map<String, dynamic> json) =>
      _$VehicleSummaryFromJson(json);

  Map<String, dynamic> toJson() => _$VehicleSummaryToJson(this);
}

@JsonSerializable()
class DriverSummary {
  const DriverSummary({
    required this.total,
    required this.active,
    required this.onLeave,
    required this.suspended,
    required this.inactive,
    required this.assigned,
    required this.unassigned,
    required this.licences,
  });

  final int total;
  final int active;
  final int onLeave;
  final int suspended;
  final int inactive;
  final int assigned;
  final int unassigned;
  final LicenceSummary licences;

  factory DriverSummary.fromJson(Map<String, dynamic> json) =>
      _$DriverSummaryFromJson(json);

  Map<String, dynamic> toJson() => _$DriverSummaryToJson(this);
}

@JsonSerializable()
class LicenceSummary {
  const LicenceSummary({
    required this.expired,
    required this.expiringSoon,
    required this.valid,
    required this.noExpiry,
    required this.warningDays,
  });

  final int expired;
  final int expiringSoon;
  final int valid;

  /// Drivers with no licence date recorded - a gap to fill, not a clean bill.
  final int noExpiry;

  /// How many days ahead counts as "expiring soon". Configured on the backend,
  /// reported here so the UI can say "within 30 days" without guessing.
  final int warningDays;

  factory LicenceSummary.fromJson(Map<String, dynamic> json) =>
      _$LicenceSummaryFromJson(json);

  Map<String, dynamic> toJson() => _$LicenceSummaryToJson(this);
}

@JsonSerializable()
class DocumentSummary {
  const DocumentSummary({
    required this.total,
    required this.expired,
    required this.expiringSoon,
    required this.valid,
    required this.noExpiry,
    required this.archived,
    required this.warningDays,
  });

  /// Papers in force. The archived ones are counted separately and are not part
  /// of this total, so renewing a lapsed paper lowers the expired figure.
  final int total;

  final int expired;
  final int expiringSoon;
  final int valid;
  final int noExpiry;
  final int archived;
  final int warningDays;

  factory DocumentSummary.fromJson(Map<String, dynamic> json) =>
      _$DocumentSummaryFromJson(json);

  Map<String, dynamic> toJson() => _$DocumentSummaryToJson(this);
}

@JsonSerializable()
class MaintenanceSummary {
  const MaintenanceSummary({
    required this.totalRecords,
    this.totalCost,
    required this.recordsLast30Days,
    this.costLast30Days,
    this.lastServiceDate,
    required this.dueInNext30Days,
  });

  final int totalRecords;

  @JsonKey(fromJson: costFromJson)
  final double? totalCost;

  final int recordsLast30Days;

  @JsonKey(fromJson: costFromJson)
  final double? costLast30Days;

  @NullableLocalDateConverter()
  final DateTime? lastServiceDate;

  /// Services planned within the next month, counting only each vehicle's
  /// newest record - an old plan a later service superseded is not due.
  final int dueInNext30Days;

  factory MaintenanceSummary.fromJson(Map<String, dynamic> json) =>
      _$MaintenanceSummaryFromJson(json);

  Map<String, dynamic> toJson() => _$MaintenanceSummaryToJson(this);
}
