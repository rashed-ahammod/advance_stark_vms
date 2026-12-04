// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'driver.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Driver _$DriverFromJson(Map<String, dynamic> json) => Driver(
  id: (json['id'] as num?)?.toInt(),
  fullName: json['fullName'] as String,
  phone: json['phone'] as String,
  licenceNumber: json['licenceNumber'] as String,
  licenceExpiryDate: const NullableLocalDateConverter().fromJson(
    json['licenceExpiryDate'] as String?,
  ),
  licenceExpiryStatus: $enumDecodeNullable(
    _$DocumentExpiryStatusEnumMap,
    json['licenceExpiryStatus'],
  ),
  daysUntilLicenceExpiry: (json['daysUntilLicenceExpiry'] as num?)?.toInt(),
  nationalId: json['nationalId'] as String?,
  dateOfBirth: const NullableLocalDateConverter().fromJson(
    json['dateOfBirth'] as String?,
  ),
  email: json['email'] as String?,
  address: json['address'] as String?,
  joiningDate: const NullableLocalDateConverter().fromJson(
    json['joiningDate'] as String?,
  ),
  hasPhoto: json['hasPhoto'] as bool? ?? false,
  photoUpdatedAt: json['photoUpdatedAt'] == null
      ? null
      : DateTime.parse(json['photoUpdatedAt'] as String),
  status:
      $enumDecodeNullable(_$DriverStatusEnumMap, json['status']) ??
      DriverStatus.active,
  createdAt: json['createdAt'] == null
      ? null
      : DateTime.parse(json['createdAt'] as String),
  updatedAt: json['updatedAt'] == null
      ? null
      : DateTime.parse(json['updatedAt'] as String),
);

Map<String, dynamic> _$DriverToJson(Driver instance) => <String, dynamic>{
  'fullName': instance.fullName,
  'phone': instance.phone,
  'licenceNumber': instance.licenceNumber,
  'licenceExpiryDate': ?const NullableLocalDateConverter().toJson(
    instance.licenceExpiryDate,
  ),
  'nationalId': ?instance.nationalId,
  'dateOfBirth': ?const NullableLocalDateConverter().toJson(
    instance.dateOfBirth,
  ),
  'email': ?instance.email,
  'address': ?instance.address,
  'joiningDate': ?const NullableLocalDateConverter().toJson(
    instance.joiningDate,
  ),
  'status': _$DriverStatusEnumMap[instance.status]!,
};

const _$DocumentExpiryStatusEnumMap = {
  DocumentExpiryStatus.noExpiry: 'NO_EXPIRY',
  DocumentExpiryStatus.valid: 'VALID',
  DocumentExpiryStatus.expiringSoon: 'EXPIRING_SOON',
  DocumentExpiryStatus.expired: 'EXPIRED',
};

const _$DriverStatusEnumMap = {
  DriverStatus.active: 'ACTIVE',
  DriverStatus.inactive: 'INACTIVE',
  DriverStatus.onLeave: 'ON_LEAVE',
  DriverStatus.suspended: 'SUSPENDED',
};
