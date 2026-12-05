import 'package:json_annotation/json_annotation.dart';

import 'expiry_status.dart';
import 'json_converters.dart';

part 'driver.g.dart';

@JsonEnum(fieldRename: FieldRename.screamingSnake)
enum DriverStatus {
  active('ACTIVE', 'Active'),
  inactive('INACTIVE', 'Inactive'),
  onLeave('ON_LEAVE', 'On leave'),
  suspended('SUSPENDED', 'Suspended');

  const DriverStatus(this.wire, this.label);
  final String wire;
  final String label;
}

/// A driver, in both directions.
///
/// The licence verdict is the backend's: `licenceExpiryStatus` and
/// `daysUntilLicenceExpiry` are derived from the date against the configured
/// warning window, so the client never recomputes them from
/// `licenceExpiryDate`. If it did, a window change on the server would leave
/// the two disagreeing on the same screen.
@JsonSerializable()
class Driver {
  const Driver({
    this.id,
    required this.fullName,
    required this.phone,
    required this.licenceNumber,
    this.licenceExpiryDate,
    this.licenceExpiryStatus,
    this.daysUntilLicenceExpiry,
    this.nationalId,
    this.dateOfBirth,
    this.email,
    this.address,
    this.joiningDate,
    this.hasPhoto = false,
    this.photoUpdatedAt,
    this.status = DriverStatus.active,
    this.createdAt,
    this.updatedAt,
  });

  @JsonKey(includeToJson: false)
  final int? id;

  final String fullName;
  final String phone;
  final String licenceNumber;

  @NullableLocalDateConverter()
  final DateTime? licenceExpiryDate;

  @JsonKey(includeToJson: false)
  final DocumentExpiryStatus? licenceExpiryStatus;

  /// Negative once the licence has lapsed; null when no date was recorded.
  @JsonKey(includeToJson: false)
  final int? daysUntilLicenceExpiry;

  final String? nationalId;

  @NullableLocalDateConverter()
  final DateTime? dateOfBirth;

  final String? email;
  final String? address;

  @NullableLocalDateConverter()
  final DateTime? joiningDate;

  @JsonKey(includeToJson: false)
  final bool hasPhoto;

  @JsonKey(includeToJson: false)
  final DateTime? photoUpdatedAt;

  final DriverStatus status;

  @JsonKey(includeToJson: false)
  final DateTime? createdAt;

  @JsonKey(includeToJson: false)
  final DateTime? updatedAt;

  /// Whether this driver's licence is something the fleet office must act on.
  bool get licenceNeedsAttention =>
      licenceExpiryStatus?.needsAttention ?? false;

  factory Driver.fromJson(Map<String, dynamic> json) => _$DriverFromJson(json);

  Map<String, dynamic> toJson() => _$DriverToJson(this);

  Driver copyWith({
    int? id,
    String? fullName,
    String? phone,
    String? licenceNumber,
    DateTime? licenceExpiryDate,
    DocumentExpiryStatus? licenceExpiryStatus,
    int? daysUntilLicenceExpiry,
    String? nationalId,
    DateTime? dateOfBirth,
    String? email,
    String? address,
    DateTime? joiningDate,
    bool? hasPhoto,
    DateTime? photoUpdatedAt,
    DriverStatus? status,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Driver(
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
      phone: phone ?? this.phone,
      licenceNumber: licenceNumber ?? this.licenceNumber,
      licenceExpiryDate: licenceExpiryDate ?? this.licenceExpiryDate,
      licenceExpiryStatus: licenceExpiryStatus ?? this.licenceExpiryStatus,
      daysUntilLicenceExpiry:
          daysUntilLicenceExpiry ?? this.daysUntilLicenceExpiry,
      nationalId: nationalId ?? this.nationalId,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      email: email ?? this.email,
      address: address ?? this.address,
      joiningDate: joiningDate ?? this.joiningDate,
      hasPhoto: hasPhoto ?? this.hasPhoto,
      photoUpdatedAt: photoUpdatedAt ?? this.photoUpdatedAt,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
