// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'dashboard_summary.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

DashboardSummary _$DashboardSummaryFromJson(Map<String, dynamic> json) =>
    DashboardSummary(
      asOf: const LocalDateConverter().fromJson(json['asOf'] as String),
      vehicles: VehicleSummary.fromJson(
        json['vehicles'] as Map<String, dynamic>,
      ),
      drivers: DriverSummary.fromJson(json['drivers'] as Map<String, dynamic>),
      documents: DocumentSummary.fromJson(
        json['documents'] as Map<String, dynamic>,
      ),
      maintenance: MaintenanceSummary.fromJson(
        json['maintenance'] as Map<String, dynamic>,
      ),
    );

Map<String, dynamic> _$DashboardSummaryToJson(DashboardSummary instance) =>
    <String, dynamic>{
      'asOf': const LocalDateConverter().toJson(instance.asOf),
      'vehicles': instance.vehicles.toJson(),
      'drivers': instance.drivers.toJson(),
      'documents': instance.documents.toJson(),
      'maintenance': instance.maintenance.toJson(),
    };

VehicleSummary _$VehicleSummaryFromJson(Map<String, dynamic> json) =>
    VehicleSummary(
      total: (json['total'] as num).toInt(),
      active: (json['active'] as num).toInt(),
      available: (json['available'] as num).toInt(),
      inUse: (json['inUse'] as num).toInt(),
      underMaintenance: (json['underMaintenance'] as num).toInt(),
      inactive: (json['inactive'] as num).toInt(),
      withDriver: (json['withDriver'] as num).toInt(),
      withoutDriver: (json['withoutDriver'] as num).toInt(),
    );

Map<String, dynamic> _$VehicleSummaryToJson(VehicleSummary instance) =>
    <String, dynamic>{
      'total': instance.total,
      'active': instance.active,
      'available': instance.available,
      'inUse': instance.inUse,
      'underMaintenance': instance.underMaintenance,
      'inactive': instance.inactive,
      'withDriver': instance.withDriver,
      'withoutDriver': instance.withoutDriver,
    };

DriverSummary _$DriverSummaryFromJson(Map<String, dynamic> json) =>
    DriverSummary(
      total: (json['total'] as num).toInt(),
      active: (json['active'] as num).toInt(),
      onLeave: (json['onLeave'] as num).toInt(),
      suspended: (json['suspended'] as num).toInt(),
      inactive: (json['inactive'] as num).toInt(),
      assigned: (json['assigned'] as num).toInt(),
      unassigned: (json['unassigned'] as num).toInt(),
      licences: LicenceSummary.fromJson(
        json['licences'] as Map<String, dynamic>,
      ),
    );

Map<String, dynamic> _$DriverSummaryToJson(DriverSummary instance) =>
    <String, dynamic>{
      'total': instance.total,
      'active': instance.active,
      'onLeave': instance.onLeave,
      'suspended': instance.suspended,
      'inactive': instance.inactive,
      'assigned': instance.assigned,
      'unassigned': instance.unassigned,
      'licences': instance.licences.toJson(),
    };

LicenceSummary _$LicenceSummaryFromJson(Map<String, dynamic> json) =>
    LicenceSummary(
      expired: (json['expired'] as num).toInt(),
      expiringSoon: (json['expiringSoon'] as num).toInt(),
      valid: (json['valid'] as num).toInt(),
      noExpiry: (json['noExpiry'] as num).toInt(),
      warningDays: (json['warningDays'] as num).toInt(),
    );

Map<String, dynamic> _$LicenceSummaryToJson(LicenceSummary instance) =>
    <String, dynamic>{
      'expired': instance.expired,
      'expiringSoon': instance.expiringSoon,
      'valid': instance.valid,
      'noExpiry': instance.noExpiry,
      'warningDays': instance.warningDays,
    };

DocumentSummary _$DocumentSummaryFromJson(Map<String, dynamic> json) =>
    DocumentSummary(
      total: (json['total'] as num).toInt(),
      expired: (json['expired'] as num).toInt(),
      expiringSoon: (json['expiringSoon'] as num).toInt(),
      valid: (json['valid'] as num).toInt(),
      noExpiry: (json['noExpiry'] as num).toInt(),
      archived: (json['archived'] as num).toInt(),
      warningDays: (json['warningDays'] as num).toInt(),
    );

Map<String, dynamic> _$DocumentSummaryToJson(DocumentSummary instance) =>
    <String, dynamic>{
      'total': instance.total,
      'expired': instance.expired,
      'expiringSoon': instance.expiringSoon,
      'valid': instance.valid,
      'noExpiry': instance.noExpiry,
      'archived': instance.archived,
      'warningDays': instance.warningDays,
    };

MaintenanceSummary _$MaintenanceSummaryFromJson(Map<String, dynamic> json) =>
    MaintenanceSummary(
      totalRecords: (json['totalRecords'] as num).toInt(),
      totalCost: costFromJson(json['totalCost'] as num?),
      recordsLast30Days: (json['recordsLast30Days'] as num).toInt(),
      costLast30Days: costFromJson(json['costLast30Days'] as num?),
      lastServiceDate: const NullableLocalDateConverter().fromJson(
        json['lastServiceDate'] as String?,
      ),
      dueInNext30Days: (json['dueInNext30Days'] as num).toInt(),
    );

Map<String, dynamic> _$MaintenanceSummaryToJson(MaintenanceSummary instance) =>
    <String, dynamic>{
      'totalRecords': instance.totalRecords,
      'totalCost': ?instance.totalCost,
      'recordsLast30Days': instance.recordsLast30Days,
      'costLast30Days': ?instance.costLast30Days,
      'lastServiceDate': ?const NullableLocalDateConverter().toJson(
        instance.lastServiceDate,
      ),
      'dueInNext30Days': instance.dueInNext30Days,
    };
