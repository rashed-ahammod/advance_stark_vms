// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'driver_assignment.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

DriverAssignment _$DriverAssignmentFromJson(Map<String, dynamic> json) =>
    DriverAssignment(
      id: (json['id'] as num).toInt(),
      vehicleId: (json['vehicleId'] as num).toInt(),
      vehicleNumber: json['vehicleNumber'] as String,
      driverId: (json['driverId'] as num?)?.toInt(),
      driverName: json['driverName'] as String,
      assignedAt: DateTime.parse(json['assignedAt'] as String),
      releasedAt: json['releasedAt'] == null
          ? null
          : DateTime.parse(json['releasedAt'] as String),
      active: json['active'] as bool,
      days: (json['days'] as num).toInt(),
    );

Map<String, dynamic> _$DriverAssignmentToJson(DriverAssignment instance) =>
    <String, dynamic>{
      'id': instance.id,
      'vehicleId': instance.vehicleId,
      'vehicleNumber': instance.vehicleNumber,
      'driverId': ?instance.driverId,
      'driverName': instance.driverName,
      'assignedAt': instance.assignedAt.toIso8601String(),
      'releasedAt': ?instance.releasedAt?.toIso8601String(),
      'active': instance.active,
      'days': instance.days,
    };
