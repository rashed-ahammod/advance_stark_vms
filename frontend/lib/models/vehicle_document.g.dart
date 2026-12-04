// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vehicle_document.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

VehicleDocument _$VehicleDocumentFromJson(Map<String, dynamic> json) =>
    VehicleDocument(
      id: (json['id'] as num).toInt(),
      vehicleId: (json['vehicleId'] as num).toInt(),
      vehicleNumber: json['vehicleNumber'] as String,
      documentType: $enumDecode(_$DocumentTypeEnumMap, json['documentType']),
      documentNumber: json['documentNumber'] as String?,
      issueDate: const NullableLocalDateConverter().fromJson(
        json['issueDate'] as String?,
      ),
      expiryDate: const NullableLocalDateConverter().fromJson(
        json['expiryDate'] as String?,
      ),
      expiryStatus: $enumDecode(
        _$DocumentExpiryStatusEnumMap,
        json['expiryStatus'],
      ),
      daysUntilExpiry: (json['daysUntilExpiry'] as num?)?.toInt(),
      fileName: json['fileName'] as String?,
      contentType: json['contentType'] as String?,
      fileSize: (json['fileSize'] as num?)?.toInt(),
      notes: json['notes'] as String?,
      archived: json['archived'] as bool? ?? false,
      supersededById: (json['supersededById'] as num?)?.toInt(),
      uploadedAt: json['uploadedAt'] == null
          ? null
          : DateTime.parse(json['uploadedAt'] as String),
      updatedAt: json['updatedAt'] == null
          ? null
          : DateTime.parse(json['updatedAt'] as String),
    );

Map<String, dynamic> _$VehicleDocumentToJson(
  VehicleDocument instance,
) => <String, dynamic>{
  'id': instance.id,
  'vehicleId': instance.vehicleId,
  'vehicleNumber': instance.vehicleNumber,
  'documentType': _$DocumentTypeEnumMap[instance.documentType]!,
  'documentNumber': ?instance.documentNumber,
  'issueDate': ?const NullableLocalDateConverter().toJson(instance.issueDate),
  'expiryDate': ?const NullableLocalDateConverter().toJson(instance.expiryDate),
  'expiryStatus': _$DocumentExpiryStatusEnumMap[instance.expiryStatus]!,
  'daysUntilExpiry': ?instance.daysUntilExpiry,
  'fileName': ?instance.fileName,
  'contentType': ?instance.contentType,
  'fileSize': ?instance.fileSize,
  'notes': ?instance.notes,
  'archived': instance.archived,
  'supersededById': ?instance.supersededById,
  'uploadedAt': ?instance.uploadedAt?.toIso8601String(),
  'updatedAt': ?instance.updatedAt?.toIso8601String(),
};

const _$DocumentTypeEnumMap = {
  DocumentType.registration: 'REGISTRATION',
  DocumentType.taxToken: 'TAX_TOKEN',
  DocumentType.insurance: 'INSURANCE',
  DocumentType.fitnessCertificate: 'FITNESS_CERTIFICATE',
  DocumentType.routePermit: 'ROUTE_PERMIT',
  DocumentType.other: 'OTHER',
};

const _$DocumentExpiryStatusEnumMap = {
  DocumentExpiryStatus.noExpiry: 'NO_EXPIRY',
  DocumentExpiryStatus.valid: 'VALID',
  DocumentExpiryStatus.expiringSoon: 'EXPIRING_SOON',
  DocumentExpiryStatus.expired: 'EXPIRED',
};
