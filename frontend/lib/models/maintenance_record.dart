import 'package:json_annotation/json_annotation.dart';

import 'json_converters.dart';

part 'maintenance_record.g.dart';

@JsonEnum(fieldRename: FieldRename.screamingSnake)
enum MaintenanceType {
  routineService('Routine service'),
  oilChange('Oil change'),
  tyreChange('Tyre change'),
  brakeService('Brake service'),
  engineRepair('Engine repair'),
  bodyRepair('Body repair'),
  electrical('Electrical'),
  acService('AC service'),
  inspection('Inspection'),
  accidentRepair('Accident repair'),
  other('Other');

  const MaintenanceType(this.label);
  final String label;
}

/// One service on one vehicle.
///
/// `nextServiceDate` is a plan made at the time of this service, not a standing
/// fact about the vehicle: once a newer service is recorded, the older plan is
/// history. The backend's due and overdue figures count only each vehicle's
/// newest record for exactly that reason, and the client reads those figures
/// rather than scanning records itself.
@JsonSerializable()
class MaintenanceRecord {
  const MaintenanceRecord({
    this.id,
    this.vehicleId,
    this.vehicleNumber,
    required this.serviceDate,
    required this.maintenanceType,
    this.cost,
    this.workshopName,
    this.workshopContact,
    this.odometerReading,
    this.nextServiceDate,
    this.notes,
    this.createdAt,
    this.updatedAt,
  });

  @JsonKey(includeToJson: false)
  final int? id;

  /// The vehicle is in the URL when a record is written, so it is never sent in
  /// the body; it comes back in every response so a fleet-wide list can name it.
  @JsonKey(includeToJson: false)
  final int? vehicleId;

  @JsonKey(includeToJson: false)
  final String? vehicleNumber;

  @LocalDateConverter()
  final DateTime serviceDate;

  final MaintenanceType maintenanceType;

  @JsonKey(fromJson: costFromJson)
  final double? cost;

  final String? workshopName;
  final String? workshopContact;
  final int? odometerReading;

  @NullableLocalDateConverter()
  final DateTime? nextServiceDate;

  final String? notes;

  @JsonKey(includeToJson: false)
  final DateTime? createdAt;

  @JsonKey(includeToJson: false)
  final DateTime? updatedAt;

  factory MaintenanceRecord.fromJson(Map<String, dynamic> json) =>
      _$MaintenanceRecordFromJson(json);

  Map<String, dynamic> toJson() => _$MaintenanceRecordToJson(this);

  MaintenanceRecord copyWith({
    int? id,
    int? vehicleId,
    String? vehicleNumber,
    DateTime? serviceDate,
    MaintenanceType? maintenanceType,
    double? cost,
    String? workshopName,
    String? workshopContact,
    int? odometerReading,
    DateTime? nextServiceDate,
    String? notes,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return MaintenanceRecord(
      id: id ?? this.id,
      vehicleId: vehicleId ?? this.vehicleId,
      vehicleNumber: vehicleNumber ?? this.vehicleNumber,
      serviceDate: serviceDate ?? this.serviceDate,
      maintenanceType: maintenanceType ?? this.maintenanceType,
      cost: cost ?? this.cost,
      workshopName: workshopName ?? this.workshopName,
      workshopContact: workshopContact ?? this.workshopContact,
      odometerReading: odometerReading ?? this.odometerReading,
      nextServiceDate: nextServiceDate ?? this.nextServiceDate,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
