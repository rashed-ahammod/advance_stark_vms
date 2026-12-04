// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'maintenance_record.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

MaintenanceRecord _$MaintenanceRecordFromJson(Map<String, dynamic> json) =>
    MaintenanceRecord(
      id: (json['id'] as num?)?.toInt(),
      vehicleId: (json['vehicleId'] as num?)?.toInt(),
      vehicleNumber: json['vehicleNumber'] as String?,
      serviceDate: const LocalDateConverter().fromJson(
        json['serviceDate'] as String,
      ),
      maintenanceType: $enumDecode(
        _$MaintenanceTypeEnumMap,
        json['maintenanceType'],
      ),
      cost: costFromJson(json['cost'] as num?),
      workshopName: json['workshopName'] as String?,
      workshopContact: json['workshopContact'] as String?,
      odometerReading: (json['odometerReading'] as num?)?.toInt(),
      nextServiceDate: const NullableLocalDateConverter().fromJson(
        json['nextServiceDate'] as String?,
      ),
      notes: json['notes'] as String?,
      createdAt: json['createdAt'] == null
          ? null
          : DateTime.parse(json['createdAt'] as String),
      updatedAt: json['updatedAt'] == null
          ? null
          : DateTime.parse(json['updatedAt'] as String),
    );

Map<String, dynamic> _$MaintenanceRecordToJson(MaintenanceRecord instance) =>
    <String, dynamic>{
      'serviceDate': const LocalDateConverter().toJson(instance.serviceDate),
      'maintenanceType': _$MaintenanceTypeEnumMap[instance.maintenanceType]!,
      'cost': ?instance.cost,
      'workshopName': ?instance.workshopName,
      'workshopContact': ?instance.workshopContact,
      'odometerReading': ?instance.odometerReading,
      'nextServiceDate': ?const NullableLocalDateConverter().toJson(
        instance.nextServiceDate,
      ),
      'notes': ?instance.notes,
    };

const _$MaintenanceTypeEnumMap = {
  MaintenanceType.routineService: 'ROUTINE_SERVICE',
  MaintenanceType.oilChange: 'OIL_CHANGE',
  MaintenanceType.tyreChange: 'TYRE_CHANGE',
  MaintenanceType.brakeService: 'BRAKE_SERVICE',
  MaintenanceType.engineRepair: 'ENGINE_REPAIR',
  MaintenanceType.bodyRepair: 'BODY_REPAIR',
  MaintenanceType.electrical: 'ELECTRICAL',
  MaintenanceType.acService: 'AC_SERVICE',
  MaintenanceType.inspection: 'INSPECTION',
  MaintenanceType.accidentRepair: 'ACCIDENT_REPAIR',
  MaintenanceType.other: 'OTHER',
};
