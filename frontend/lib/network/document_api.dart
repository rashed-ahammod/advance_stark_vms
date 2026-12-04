import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

import '../models/page_response.dart';
import '../models/vehicle_document.dart';

part 'document_api.g.dart';

/// A vehicle's papers, and the fleet-wide view of all of them.
///
/// Uploading and renewing are multipart: the scan is the `file` part and the
/// rest of the fields travel beside it as form fields, which is how the
/// backend binds them. Renewing takes no `documentType` - it inherits the type
/// of the paper it replaces, so a renewal cannot quietly change what the
/// document is.
@RestApi()
abstract class DocumentApi {
  factory DocumentApi(Dio dio, {String? baseUrl}) = _DocumentApi;

  /// Papers across the whole fleet. `archived` defaults to false on the
  /// backend, so the lapsed count never includes a paper a renewal replaced.
  @GET('/documents')
  Future<PageResponse<VehicleDocument>> getDocuments({
    @Query('page') int page = 0,
    @Query('size') int size = 20,
    @Query('search') String? search,
    @Query('documentType') String? documentType,
    @Query('expiryStatus') String? expiryStatus,
    @Query('vehicleId') int? vehicleId,
    @Query('archived') bool? archived,
    @Query('sortBy') String? sortBy,
    @Query('sortDir') String? sortDir,
  });

  /// One vehicle's papers: those in force, or its archive.
  @GET('/vehicles/{vehicleId}/documents')
  Future<PageResponse<VehicleDocument>> getVehicleDocuments(
    @Path('vehicleId') int vehicleId, {
    @Query('page') int page = 0,
    @Query('size') int size = 20,
    @Query('archived') bool? archived,
  });

  @GET('/vehicles/{vehicleId}/documents/{documentId}')
  Future<VehicleDocument> getDocument(
    @Path('vehicleId') int vehicleId,
    @Path('documentId') int documentId,
  );

  /// The scan itself. Bytes, with the content type and the original file name
  /// in the headers, so it is only fetched when somebody opens the document.
  @GET('/vehicles/{vehicleId}/documents/{documentId}/file')
  @DioResponseType(ResponseType.bytes)
  Future<HttpResponse<List<int>>> downloadFile(
    @Path('vehicleId') int vehicleId,
    @Path('documentId') int documentId,
  );

  @POST('/vehicles/{vehicleId}/documents')
  @MultiPart()
  Future<VehicleDocument> upload(
    @Path('vehicleId') int vehicleId,
    @Part(name: 'file') MultipartFile file,
    @Part(name: 'documentType') String documentType, {
    @Part(name: 'documentNumber') String? documentNumber,
    @Part(name: 'issueDate') String? issueDate,
    @Part(name: 'expiryDate') String? expiryDate,
    @Part(name: 'notes') String? notes,
  });

  /// Renewing leaves the old paper in place, marked archived and pointing at
  /// this new one, so the trail survives and the expired count still counts
  /// only papers in force.
  @POST('/vehicles/{vehicleId}/documents/{documentId}/renew')
  @MultiPart()
  Future<VehicleDocument> renew(
    @Path('vehicleId') int vehicleId,
    @Path('documentId') int documentId,
    @Part(name: 'file') MultipartFile file, {
    @Part(name: 'documentNumber') String? documentNumber,
    @Part(name: 'issueDate') String? issueDate,
    @Part(name: 'expiryDate') String? expiryDate,
    @Part(name: 'notes') String? notes,
  });

  /// Correcting the details of a paper already on file, without replacing the
  /// scan. Sent as JSON, unlike the upload.
  @PUT('/vehicles/{vehicleId}/documents/{documentId}')
  Future<VehicleDocument> updateDocument(
    @Path('vehicleId') int vehicleId,
    @Path('documentId') int documentId,
    @Body() Map<String, dynamic> body,
  );

  @DELETE('/vehicles/{vehicleId}/documents/{documentId}')
  Future<void> deleteDocument(
    @Path('vehicleId') int vehicleId,
    @Path('documentId') int documentId,
  );
}
