import 'package:json_annotation/json_annotation.dart';

import 'expiry_status.dart';
import 'json_converters.dart';

part 'vehicle_document.g.dart';

@JsonEnum(fieldRename: FieldRename.screamingSnake)
enum DocumentType {
  registration('REGISTRATION', 'Registration'),
  taxToken('TAX_TOKEN', 'Tax token'),
  insurance('INSURANCE', 'Insurance'),
  fitnessCertificate('FITNESS_CERTIFICATE', 'Fitness certificate'),
  routePermit('ROUTE_PERMIT', 'Route permit'),
  other('OTHER', 'Other');

  const DocumentType(this.wire, this.label);

  /// How the backend spells it. An upload sends this as a form field, which
  /// the JSON encoder never sees.
  final String wire;

  final String label;
}

/// A paper belonging to a vehicle, with the scan attached.
///
/// Read-only: a document is created and renewed through multipart uploads, with
/// the fields sent as form parts beside the file, so this class is never a
/// request body. The bytes are not here either - they live behind
/// `GET /api/vehicles/{id}/documents/{documentId}/file`, which is fetched only
/// when somebody opens the scan.
///
/// `archived` is the renewal trail: renewing a paper leaves the old one in
/// place with `supersededById` pointing at its replacement, so the history
/// survives and the fleet's expired count still only counts papers in force.
@JsonSerializable()
class VehicleDocument {
  const VehicleDocument({
    required this.id,
    required this.vehicleId,
    required this.vehicleNumber,
    required this.documentType,
    this.documentNumber,
    this.issueDate,
    this.expiryDate,
    required this.expiryStatus,
    this.daysUntilExpiry,
    this.fileName,
    this.contentType,
    this.fileSize,
    this.notes,
    this.archived = false,
    this.supersededById,
    this.uploadedAt,
    this.updatedAt,
  });

  final int id;
  final int vehicleId;
  final String vehicleNumber;
  final DocumentType documentType;
  final String? documentNumber;

  @NullableLocalDateConverter()
  final DateTime? issueDate;

  @NullableLocalDateConverter()
  final DateTime? expiryDate;

  final DocumentExpiryStatus expiryStatus;

  /// Negative once lapsed; null when the paper carries no expiry date.
  final int? daysUntilExpiry;

  final String? fileName;
  final String? contentType;
  final int? fileSize;
  final String? notes;

  /// True when a renewal replaced this paper.
  final bool archived;

  /// The paper that replaced this one, when archived.
  final int? supersededById;

  final DateTime? uploadedAt;
  final DateTime? updatedAt;

  bool get needsAttention => !archived && expiryStatus.needsAttention;

  factory VehicleDocument.fromJson(Map<String, dynamic> json) =>
      _$VehicleDocumentFromJson(json);

  Map<String, dynamic> toJson() => _$VehicleDocumentToJson(this);
}

/// The fields that travel beside the file when a document is uploaded or
/// renewed. Not a JSON body: each one becomes a form part, so this is a plain
/// holder the repository unpacks.
class DocumentUpload {
  const DocumentUpload({
    required this.documentType,
    this.documentNumber,
    this.issueDate,
    this.expiryDate,
    this.notes,
  });

  final DocumentType documentType;
  final String? documentNumber;
  final DateTime? issueDate;
  final DateTime? expiryDate;
  final String? notes;
}
