import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../config/api_config.dart';
import '../models/expiry_status.dart';
import '../models/json_converters.dart';
import '../models/page_response.dart';
import '../models/vehicle_document.dart';
import '../network/document_api.dart';
import 'downloaded_file.dart';
import 'error_mapper.dart';
import 'query.dart';

/// A vehicle's papers: the lists, the scans, and renewing one.
class DocumentRepository {
  const DocumentRepository(this._api);

  final DocumentApi _api;

  /// Across the fleet. `archived` left null means the backend's default, which
  /// is papers in force only - the lapsed count must not include a paper a
  /// renewal already replaced.
  Future<PageResponse<VehicleDocument>> getDocuments({
    int page = 0,
    int size = ApiConfig.defaultPageSize,
    String? search,
    DocumentType? documentType,
    DocumentExpiryStatus? expiryStatus,
    int? vehicleId,
    bool? archived,
    String? sortBy,
    String? sortDir,
  }) async {
    try {
      return await _api.getDocuments(
        page: page,
        size: size,
        search: trimmedOrNull(search),
        documentType: documentType?.wire,
        expiryStatus: expiryStatus?.wire,
        vehicleId: vehicleId,
        archived: archived,
        sortBy: sortBy,
        sortDir: sortDir,
      );
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'document');
    }
  }

  Future<PageResponse<VehicleDocument>> getVehicleDocuments(
    int vehicleId, {
    int page = 0,
    int size = ApiConfig.defaultPageSize,
    bool? archived,
  }) async {
    try {
      return await _api.getVehicleDocuments(
        vehicleId,
        page: page,
        size: size,
        archived: archived,
      );
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'document');
    }
  }

  Future<VehicleDocument> getDocument(int vehicleId, int documentId) async {
    try {
      return await _api.getDocument(vehicleId, documentId);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'document');
    }
  }

  /// The scan itself, fetched only when somebody opens it. The name comes back
  /// in a header, so a saved copy keeps the name it was uploaded under.
  Future<DownloadedFile> downloadFile(int vehicleId, int documentId) async {
    try {
      final response = await _api.downloadFile(vehicleId, documentId);
      return DownloadedFile.fromResponse(
        response.response,
        response.data,
        fallbackName: 'document-$documentId',
      );
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'document');
    }
  }

  /// Uploads a new paper with its scan.
  ///
  /// The size and type limits are the server's - they are reported by `/meta`
  /// so the UI can refuse an oversized file before spending the upload, but
  /// the server checks again regardless.
  Future<VehicleDocument> upload(
    int vehicleId, {
    required DocumentUpload details,
    required Uint8List fileBytes,
    required String fileName,
    String? contentType,
  }) async {
    try {
      return await _api.upload(
        vehicleId,
        _part(fileBytes, fileName, contentType),
        details.documentType.wire,
        documentNumber: trimmedOrNull(details.documentNumber),
        issueDate: _day(details.issueDate),
        expiryDate: _day(details.expiryDate),
        notes: trimmedOrNull(details.notes),
      );
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'document');
    }
  }

  /// Replaces a paper with its renewal.
  ///
  /// The old paper stays on file, marked archived and pointing at this new
  /// one, so the trail survives. The type is not sent: a renewal inherits it,
  /// which is why renewing cannot quietly turn an insurance into a tax token.
  Future<VehicleDocument> renew(
    int vehicleId,
    int documentId, {
    required DocumentUpload details,
    required Uint8List fileBytes,
    required String fileName,
    String? contentType,
  }) async {
    try {
      return await _api.renew(
        vehicleId,
        documentId,
        _part(fileBytes, fileName, contentType),
        documentNumber: trimmedOrNull(details.documentNumber),
        issueDate: _day(details.issueDate),
        expiryDate: _day(details.expiryDate),
        notes: trimmedOrNull(details.notes),
      );
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'document');
    }
  }

  /// Corrects the details of a paper already on file, leaving its scan alone.
  Future<VehicleDocument> update(
    int vehicleId,
    int documentId, {
    required DocumentUpload details,
  }) async {
    try {
      return await _api.updateDocument(vehicleId, documentId, {
        'documentType': details.documentType.wire,
        if (details.documentNumber != null)
          'documentNumber': trimmedOrNull(details.documentNumber),
        if (details.issueDate != null) 'issueDate': _day(details.issueDate),
        if (details.expiryDate != null) 'expiryDate': _day(details.expiryDate),
        if (details.notes != null) 'notes': trimmedOrNull(details.notes),
      });
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'document');
    }
  }

  Future<void> delete(int vehicleId, int documentId) async {
    try {
      await _api.deleteDocument(vehicleId, documentId);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'document');
    }
  }
}

MultipartFile _part(Uint8List bytes, String fileName, String? contentType) {
  return MultipartFile.fromBytes(
    bytes,
    filename: fileName,
    contentType: contentType == null ? null : DioMediaType.parse(contentType),
  );
}

String? _day(DateTime? value) => value == null ? null : apiDay(value);
