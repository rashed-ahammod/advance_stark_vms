// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'api_meta.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ApiMeta _$ApiMetaFromJson(Map<String, dynamic> json) => ApiMeta(
  enums: MetaEnums.fromJson(json['enums'] as Map<String, dynamic>),
  vehicleStatusTransitions:
      (json['vehicleStatusTransitions'] as Map<String, dynamic>).map(
        (k, e) => MapEntry(
          $enumDecode(_$VehicleStatusEnumMap, k),
          (e as List<dynamic>)
              .map((e) => $enumDecode(_$VehicleStatusEnumMap, e))
              .toList(),
        ),
      ),
  lists: MetaLists.fromJson(json['lists'] as Map<String, dynamic>),
  limits: MetaLimits.fromJson(json['limits'] as Map<String, dynamic>),
);

Map<String, dynamic> _$ApiMetaToJson(ApiMeta instance) => <String, dynamic>{
  'enums': instance.enums.toJson(),
  'vehicleStatusTransitions': instance.vehicleStatusTransitions.map(
    (k, e) => MapEntry(
      _$VehicleStatusEnumMap[k]!,
      e.map((e) => _$VehicleStatusEnumMap[e]!).toList(),
    ),
  ),
  'lists': instance.lists.toJson(),
  'limits': instance.limits.toJson(),
};

const _$VehicleStatusEnumMap = {
  VehicleStatus.available: 'AVAILABLE',
  VehicleStatus.inUse: 'IN_USE',
  VehicleStatus.maintenance: 'MAINTENANCE',
  VehicleStatus.inactive: 'INACTIVE',
};

MetaEnums _$MetaEnumsFromJson(Map<String, dynamic> json) => MetaEnums(
  vehicleType: (json['vehicleType'] as List<dynamic>)
      .map((e) => e as String)
      .toList(),
  fuelType: (json['fuelType'] as List<dynamic>)
      .map((e) => e as String)
      .toList(),
  vehicleStatus: (json['vehicleStatus'] as List<dynamic>)
      .map((e) => e as String)
      .toList(),
  driverStatus: (json['driverStatus'] as List<dynamic>)
      .map((e) => e as String)
      .toList(),
  documentType: (json['documentType'] as List<dynamic>)
      .map((e) => e as String)
      .toList(),
  maintenanceType: (json['maintenanceType'] as List<dynamic>)
      .map((e) => e as String)
      .toList(),
  expiryStatus: (json['expiryStatus'] as List<dynamic>)
      .map((e) => e as String)
      .toList(),
  alertType: (json['alertType'] as List<dynamic>)
      .map((e) => e as String)
      .toList(),
  alertSeverity: (json['alertSeverity'] as List<dynamic>)
      .map((e) => e as String)
      .toList(),
);

Map<String, dynamic> _$MetaEnumsToJson(MetaEnums instance) => <String, dynamic>{
  'vehicleType': instance.vehicleType,
  'fuelType': instance.fuelType,
  'vehicleStatus': instance.vehicleStatus,
  'driverStatus': instance.driverStatus,
  'documentType': instance.documentType,
  'maintenanceType': instance.maintenanceType,
  'expiryStatus': instance.expiryStatus,
  'alertType': instance.alertType,
  'alertSeverity': instance.alertSeverity,
};

MetaLists _$MetaListsFromJson(Map<String, dynamic> json) => MetaLists(
  vehicles: ListMeta.fromJson(json['vehicles'] as Map<String, dynamic>),
  drivers: ListMeta.fromJson(json['drivers'] as Map<String, dynamic>),
  documents: ListMeta.fromJson(json['documents'] as Map<String, dynamic>),
  maintenance: ListMeta.fromJson(json['maintenance'] as Map<String, dynamic>),
  assignments: ListMeta.fromJson(json['assignments'] as Map<String, dynamic>),
);

Map<String, dynamic> _$MetaListsToJson(MetaLists instance) => <String, dynamic>{
  'vehicles': instance.vehicles.toJson(),
  'drivers': instance.drivers.toJson(),
  'documents': instance.documents.toJson(),
  'maintenance': instance.maintenance.toJson(),
  'assignments': instance.assignments.toJson(),
};

ListMeta _$ListMetaFromJson(Map<String, dynamic> json) => ListMeta(
  sortableFields: (json['sortableFields'] as List<dynamic>)
      .map((e) => e as String)
      .toList(),
  defaultSortBy: json['defaultSortBy'] as String,
  defaultSortDir: json['defaultSortDir'] as String,
);

Map<String, dynamic> _$ListMetaToJson(ListMeta instance) => <String, dynamic>{
  'sortableFields': instance.sortableFields,
  'defaultSortBy': instance.defaultSortBy,
  'defaultSortDir': instance.defaultSortDir,
};

MetaLimits _$MetaLimitsFromJson(Map<String, dynamic> json) => MetaLimits(
  maxPageSize: (json['maxPageSize'] as num).toInt(),
  defaultPageSize: (json['defaultPageSize'] as num).toInt(),
  maxDocumentSizeBytes: (json['maxDocumentSizeBytes'] as num).toInt(),
  maxDocumentSize: json['maxDocumentSize'] as String,
  allowedDocumentContentTypes:
      (json['allowedDocumentContentTypes'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
  maxPhotoSizeBytes: (json['maxPhotoSizeBytes'] as num).toInt(),
  maxPhotoSize: json['maxPhotoSize'] as String,
  allowedPhotoContentTypes: (json['allowedPhotoContentTypes'] as List<dynamic>)
      .map((e) => e as String)
      .toList(),
  maxExportRows: (json['maxExportRows'] as num).toInt(),
  documentExpiryWarningDays: (json['documentExpiryWarningDays'] as num).toInt(),
);

Map<String, dynamic> _$MetaLimitsToJson(MetaLimits instance) =>
    <String, dynamic>{
      'maxPageSize': instance.maxPageSize,
      'defaultPageSize': instance.defaultPageSize,
      'maxDocumentSizeBytes': instance.maxDocumentSizeBytes,
      'maxDocumentSize': instance.maxDocumentSize,
      'allowedDocumentContentTypes': instance.allowedDocumentContentTypes,
      'maxPhotoSizeBytes': instance.maxPhotoSizeBytes,
      'maxPhotoSize': instance.maxPhotoSize,
      'allowedPhotoContentTypes': instance.allowedPhotoContentTypes,
      'maxExportRows': instance.maxExportRows,
      'documentExpiryWarningDays': instance.documentExpiryWarningDays,
    };
