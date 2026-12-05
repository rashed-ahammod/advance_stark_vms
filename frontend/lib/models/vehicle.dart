import 'package:json_annotation/json_annotation.dart';

part 'vehicle.g.dart';

@JsonEnum(fieldRename: FieldRename.screamingSnake)
enum VehicleType {
  car('CAR', 'Car'),
  suv('SUV', 'SUV'),
  van('VAN', 'Van'),
  microbus('MICROBUS', 'Microbus'),
  bus('BUS', 'Bus'),
  truck('TRUCK', 'Truck'),
  pickup('PICKUP', 'Pickup'),
  motorcycle('MOTORCYCLE', 'Motorcycle');

  const VehicleType(this.wire, this.label);

  /// How the backend spells it, for use as a query parameter.
  final String wire;

  final String label;
}

@JsonEnum(fieldRename: FieldRename.screamingSnake)
enum FuelType {
  petrol('PETROL', 'Petrol'),
  diesel('DIESEL', 'Diesel'),
  octane('OCTANE', 'Octane'),
  cng('CNG', 'CNG'),
  lpg('LPG', 'LPG'),
  hybrid('HYBRID', 'Hybrid'),
  electric('ELECTRIC', 'Electric');

  const FuelType(this.wire, this.label);
  final String wire;
  final String label;
}

/// Where a vehicle is in its working life.
///
/// The backend refuses a move it does not allow - `INACTIVE` straight to
/// `IN_USE`, for one - and `GET /api/vehicles/{id}/status` says which moves are
/// open right now. The UI asks rather than hard-coding the rules, so a change
/// on the backend cannot leave a stale menu behind.
@JsonEnum(fieldRename: FieldRename.screamingSnake)
enum VehicleStatus {
  available('AVAILABLE', 'Available'),
  inUse('IN_USE', 'In use'),
  maintenance('MAINTENANCE', 'In maintenance'),
  inactive('INACTIVE', 'Inactive');

  const VehicleStatus(this.wire, this.label);

  /// How the backend spells it. A status change puts this in the path, so it
  /// is needed beyond the JSON encoder.
  final String wire;

  final String label;
}

/// A vehicle, in both directions.
///
/// One class serves reading and writing, as in the base project. The fields the
/// backend computes are marked `includeToJson: false` so they are never sent
/// back: `hasPhoto` is not a column at all, and a `photoUpdatedAt` in the body
/// is ignored by design. `driverName` and `driverPhone` are *not* in that list -
/// they are writable free text for a vehicle with nobody formally assigned, and
/// the backend overrides them with the real driver's details when one is.
@JsonSerializable()
class Vehicle {
  const Vehicle({
    this.id,
    required this.vehicleNumber,
    required this.vehicleType,
    required this.brand,
    required this.model,
    this.manufacturingYear,
    this.color,
    this.fuelType,
    this.seatingCapacity,
    this.currentOdometer,
    this.hasPhoto = false,
    this.photoUpdatedAt,
    this.driverId,
    this.driverName,
    this.driverPhone,
    this.status = VehicleStatus.available,
    this.createdAt,
    this.updatedAt,
  });

  @JsonKey(includeToJson: false)
  final int? id;

  final String vehicleNumber;
  final VehicleType vehicleType;
  final String brand;
  final String model;
  final int? manufacturingYear;
  final String? color;
  final FuelType? fuelType;
  final int? seatingCapacity;

  /// Kilometres on the clock. Only ever moves forward; the backend refuses a
  /// reading below the one it holds.
  final int? currentOdometer;

  @JsonKey(includeToJson: false)
  final bool hasPhoto;

  /// When the photo was last replaced. The photo URL carries no version, so
  /// this is what tells the client its cached copy is stale.
  @JsonKey(includeToJson: false)
  final DateTime? photoUpdatedAt;

  /// The formally assigned driver, if any. Set through the assignment
  /// endpoints, not by writing to the vehicle.
  @JsonKey(includeToJson: false)
  final int? driverId;

  final String? driverName;
  final String? driverPhone;
  final VehicleStatus status;

  @JsonKey(includeToJson: false)
  final DateTime? createdAt;

  @JsonKey(includeToJson: false)
  final DateTime? updatedAt;

  /// How it reads in a list: `Toyota Hiace` rather than two separate columns.
  String get displayName => '$brand $model';

  bool get hasAssignedDriver => driverId != null;

  factory Vehicle.fromJson(Map<String, dynamic> json) =>
      _$VehicleFromJson(json);

  Map<String, dynamic> toJson() => _$VehicleToJson(this);

  Vehicle copyWith({
    int? id,
    String? vehicleNumber,
    VehicleType? vehicleType,
    String? brand,
    String? model,
    int? manufacturingYear,
    String? color,
    FuelType? fuelType,
    int? seatingCapacity,
    int? currentOdometer,
    bool? hasPhoto,
    DateTime? photoUpdatedAt,
    int? driverId,
    String? driverName,
    String? driverPhone,
    VehicleStatus? status,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Vehicle(
      id: id ?? this.id,
      vehicleNumber: vehicleNumber ?? this.vehicleNumber,
      vehicleType: vehicleType ?? this.vehicleType,
      brand: brand ?? this.brand,
      model: model ?? this.model,
      manufacturingYear: manufacturingYear ?? this.manufacturingYear,
      color: color ?? this.color,
      fuelType: fuelType ?? this.fuelType,
      seatingCapacity: seatingCapacity ?? this.seatingCapacity,
      currentOdometer: currentOdometer ?? this.currentOdometer,
      hasPhoto: hasPhoto ?? this.hasPhoto,
      photoUpdatedAt: photoUpdatedAt ?? this.photoUpdatedAt,
      driverId: driverId ?? this.driverId,
      driverName: driverName ?? this.driverName,
      driverPhone: driverPhone ?? this.driverPhone,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// The answer to "what can this vehicle become?".
///
/// `allowedTransitions` comes from the backend's own transition table, so the
/// status menu offers exactly the moves that will be accepted.
@JsonSerializable()
class VehicleStatusInfo {
  const VehicleStatusInfo({
    required this.vehicleId,
    required this.vehicleNumber,
    required this.status,
    required this.allowedTransitions,
    required this.driverAssigned,
  });

  final int vehicleId;
  final String vehicleNumber;
  final VehicleStatus status;
  final List<VehicleStatus> allowedTransitions;

  /// Why a move may be refused even though the table allows it: releasing a
  /// vehicle that somebody is still holding.
  final bool driverAssigned;

  factory VehicleStatusInfo.fromJson(Map<String, dynamic> json) =>
      _$VehicleStatusInfoFromJson(json);

  Map<String, dynamic> toJson() => _$VehicleStatusInfoToJson(this);
}
