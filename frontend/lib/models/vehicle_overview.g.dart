// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vehicle_overview.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

VehicleOverview _$VehicleOverviewFromJson(Map<String, dynamic> json) =>
    VehicleOverview(
      asOf: const LocalDateConverter().fromJson(json['asOf'] as String),
      vehicle: Vehicle.fromJson(json['vehicle'] as Map<String, dynamic>),
      driver: json['driver'] == null
          ? null
          : Driver.fromJson(json['driver'] as Map<String, dynamic>),
      documents: DocumentOverview.fromJson(
        json['documents'] as Map<String, dynamic>,
      ),
      maintenance: MaintenanceOverview.fromJson(
        json['maintenance'] as Map<String, dynamic>,
      ),
      assignments: AssignmentOverview.fromJson(
        json['assignments'] as Map<String, dynamic>,
      ),
      alerts: (json['alerts'] as List<dynamic>)
          .map((e) => FleetAlert.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$VehicleOverviewToJson(VehicleOverview instance) =>
    <String, dynamic>{
      'asOf': const LocalDateConverter().toJson(instance.asOf),
      'vehicle': instance.vehicle.toJson(),
      'driver': ?instance.driver?.toJson(),
      'documents': instance.documents.toJson(),
      'maintenance': instance.maintenance.toJson(),
      'assignments': instance.assignments.toJson(),
      'alerts': instance.alerts.map((e) => e.toJson()).toList(),
    };

DocumentOverview _$DocumentOverviewFromJson(Map<String, dynamic> json) =>
    DocumentOverview(
      total: (json['total'] as num).toInt(),
      expired: (json['expired'] as num).toInt(),
      expiringSoon: (json['expiringSoon'] as num).toInt(),
      valid: (json['valid'] as num).toInt(),
      noExpiry: (json['noExpiry'] as num).toInt(),
      archived: (json['archived'] as num).toInt(),
      warningDays: (json['warningDays'] as num).toInt(),
      nextToExpire: json['nextToExpire'] == null
          ? null
          : VehicleDocument.fromJson(
              json['nextToExpire'] as Map<String, dynamic>,
            ),
    );

Map<String, dynamic> _$DocumentOverviewToJson(DocumentOverview instance) =>
    <String, dynamic>{
      'total': instance.total,
      'expired': instance.expired,
      'expiringSoon': instance.expiringSoon,
      'valid': instance.valid,
      'noExpiry': instance.noExpiry,
      'archived': instance.archived,
      'warningDays': instance.warningDays,
      'nextToExpire': ?instance.nextToExpire?.toJson(),
    };

MaintenanceOverview _$MaintenanceOverviewFromJson(Map<String, dynamic> json) =>
    MaintenanceOverview(
      totalRecords: (json['totalRecords'] as num).toInt(),
      totalCost: costFromJson(json['totalCost'] as num?),
      lastService: json['lastService'] == null
          ? null
          : MaintenanceRecord.fromJson(
              json['lastService'] as Map<String, dynamic>,
            ),
      nextServiceDate: const NullableLocalDateConverter().fromJson(
        json['nextServiceDate'] as String?,
      ),
      daysUntilNextService: (json['daysUntilNextService'] as num?)?.toInt(),
    );

Map<String, dynamic> _$MaintenanceOverviewToJson(
  MaintenanceOverview instance,
) => <String, dynamic>{
  'totalRecords': instance.totalRecords,
  'totalCost': ?instance.totalCost,
  'lastService': ?instance.lastService?.toJson(),
  'nextServiceDate': ?const NullableLocalDateConverter().toJson(
    instance.nextServiceDate,
  ),
  'daysUntilNextService': ?instance.daysUntilNextService,
};

AssignmentOverview _$AssignmentOverviewFromJson(Map<String, dynamic> json) =>
    AssignmentOverview(
      total: (json['total'] as num).toInt(),
      current: json['current'] == null
          ? null
          : DriverAssignment.fromJson(json['current'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$AssignmentOverviewToJson(AssignmentOverview instance) =>
    <String, dynamic>{
      'total': instance.total,
      'current': ?instance.current?.toJson(),
    };
