// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'fleet_alert.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

FleetAlert _$FleetAlertFromJson(Map<String, dynamic> json) => FleetAlert(
  type: $enumDecode(_$AlertTypeEnumMap, json['type']),
  severity: $enumDecode(_$AlertSeverityEnumMap, json['severity']),
  vehicleId: (json['vehicleId'] as num?)?.toInt(),
  vehicleNumber: json['vehicleNumber'] as String?,
  driverId: (json['driverId'] as num?)?.toInt(),
  driverName: json['driverName'] as String?,
  referenceId: (json['referenceId'] as num?)?.toInt(),
  referenceType: json['referenceType'] as String?,
  dueDate: const NullableLocalDateConverter().fromJson(
    json['dueDate'] as String?,
  ),
  daysRemaining: (json['daysRemaining'] as num).toInt(),
);

Map<String, dynamic> _$FleetAlertToJson(FleetAlert instance) =>
    <String, dynamic>{
      'type': _$AlertTypeEnumMap[instance.type]!,
      'severity': _$AlertSeverityEnumMap[instance.severity]!,
      'vehicleId': ?instance.vehicleId,
      'vehicleNumber': ?instance.vehicleNumber,
      'driverId': ?instance.driverId,
      'driverName': ?instance.driverName,
      'referenceId': ?instance.referenceId,
      'referenceType': ?instance.referenceType,
      'dueDate': ?const NullableLocalDateConverter().toJson(instance.dueDate),
      'daysRemaining': instance.daysRemaining,
    };

const _$AlertTypeEnumMap = {
  AlertType.documentExpired: 'DOCUMENT_EXPIRED',
  AlertType.documentExpiring: 'DOCUMENT_EXPIRING',
  AlertType.licenceExpired: 'LICENCE_EXPIRED',
  AlertType.licenceExpiring: 'LICENCE_EXPIRING',
  AlertType.maintenanceOverdue: 'MAINTENANCE_OVERDUE',
  AlertType.maintenanceDue: 'MAINTENANCE_DUE',
};

const _$AlertSeverityEnumMap = {
  AlertSeverity.critical: 'CRITICAL',
  AlertSeverity.warning: 'WARNING',
};
