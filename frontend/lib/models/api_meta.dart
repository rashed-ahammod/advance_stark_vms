import 'package:json_annotation/json_annotation.dart';

import 'vehicle.dart';

part 'api_meta.g.dart';

/// What the backend will accept, asked rather than assumed.
///
/// Every enum the UI offers, every field a list can be sorted by, every size
/// limit and the expiry warning window come from here. The alternative is a
/// hard-coded copy in the client that drifts: a sort option the backend dropped
/// becomes a `400` the user cannot explain, and an upload limit raised on the
/// server stays low in the app until somebody remembers to edit it.
///
/// Fetched once per session and cached.
@JsonSerializable()
class ApiMeta {
  const ApiMeta({
    required this.enums,
    required this.vehicleStatusTransitions,
    required this.lists,
    required this.limits,
  });

  final MetaEnums enums;

  /// Which statuses each status may move to, from the backend's own table.
  final Map<VehicleStatus, List<VehicleStatus>> vehicleStatusTransitions;

  final MetaLists lists;
  final MetaLimits limits;

  factory ApiMeta.fromJson(Map<String, dynamic> json) =>
      _$ApiMetaFromJson(json);

  Map<String, dynamic> toJson() => _$ApiMetaToJson(this);
}

/// The allowed values, as the wire spells them. Kept as strings on purpose: if
/// the backend adds a vehicle type this client does not know, a string list
/// still renders, where a list of Dart enums would fail to parse.
@JsonSerializable()
class MetaEnums {
  const MetaEnums({
    required this.vehicleType,
    required this.fuelType,
    required this.vehicleStatus,
    required this.driverStatus,
    required this.documentType,
    required this.maintenanceType,
    required this.expiryStatus,
    required this.alertType,
    required this.alertSeverity,
  });

  final List<String> vehicleType;
  final List<String> fuelType;
  final List<String> vehicleStatus;
  final List<String> driverStatus;
  final List<String> documentType;
  final List<String> maintenanceType;
  final List<String> expiryStatus;
  final List<String> alertType;
  final List<String> alertSeverity;

  factory MetaEnums.fromJson(Map<String, dynamic> json) =>
      _$MetaEnumsFromJson(json);

  Map<String, dynamic> toJson() => _$MetaEnumsToJson(this);
}

@JsonSerializable()
class MetaLists {
  const MetaLists({
    required this.vehicles,
    required this.drivers,
    required this.documents,
    required this.maintenance,
    required this.assignments,
  });

  final ListMeta vehicles;
  final ListMeta drivers;
  final ListMeta documents;
  final ListMeta maintenance;
  final ListMeta assignments;

  factory MetaLists.fromJson(Map<String, dynamic> json) =>
      _$MetaListsFromJson(json);

  Map<String, dynamic> toJson() => _$MetaListsToJson(this);
}

/// How one list may be sorted. An unknown `sortBy` is a `400`, never a silently
/// ignored parameter, so the sort menu is built from this.
@JsonSerializable()
class ListMeta {
  const ListMeta({
    required this.sortableFields,
    required this.defaultSortBy,
    required this.defaultSortDir,
  });

  final List<String> sortableFields;
  final String defaultSortBy;
  final String defaultSortDir;

  factory ListMeta.fromJson(Map<String, dynamic> json) =>
      _$ListMetaFromJson(json);

  Map<String, dynamic> toJson() => _$ListMetaToJson(this);
}

@JsonSerializable()
class MetaLimits {
  const MetaLimits({
    required this.maxPageSize,
    required this.defaultPageSize,
    required this.maxDocumentSizeBytes,
    required this.maxDocumentSize,
    required this.allowedDocumentContentTypes,
    required this.maxPhotoSizeBytes,
    required this.maxPhotoSize,
    required this.allowedPhotoContentTypes,
    required this.maxExportRows,
    required this.documentExpiryWarningDays,
  });

  final int maxPageSize;
  final int defaultPageSize;

  final int maxDocumentSizeBytes;

  /// The same limit spelled for people - `10MB` - so a refusal can quote it.
  final String maxDocumentSize;

  final List<String> allowedDocumentContentTypes;

  final int maxPhotoSizeBytes;
  final String maxPhotoSize;
  final List<String> allowedPhotoContentTypes;

  /// An export larger than this is refused rather than cut short, so the UI
  /// can warn before asking for one.
  final int maxExportRows;

  /// How many days ahead counts as expiring soon.
  final int documentExpiryWarningDays;

  factory MetaLimits.fromJson(Map<String, dynamic> json) =>
      _$MetaLimitsFromJson(json);

  Map<String, dynamic> toJson() => _$MetaLimitsToJson(this);
}
