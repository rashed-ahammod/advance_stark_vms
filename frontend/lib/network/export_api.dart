import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

part 'export_api.g.dart';

/// CSV of any list, with the filters that list is showing.
///
/// Each one answers with bytes and a `Content-Disposition` naming the file, so
/// the response is taken whole rather than parsed. An export larger than the
/// backend's row limit is **refused** with a `400` that says how many rows it
/// would have been - never silently cut short - and that refusal arrives as
/// JSON on the same endpoint, which is why the repository must look at the
/// content type before trusting the bytes.
@RestApi()
abstract class ExportApi {
  factory ExportApi(Dio dio, {String? baseUrl}) = _ExportApi;

  @GET('/export/vehicles')
  @DioResponseType(ResponseType.bytes)
  Future<HttpResponse<List<int>>> exportVehicles({
    @Query('search') String? search,
    @Query('status') String? status,
    @Query('vehicleType') String? vehicleType,
    @Query('fuelType') String? fuelType,
    @Query('driverId') int? driverId,
    @Query('assigned') bool? assigned,
    @Query('sortBy') String? sortBy,
    @Query('sortDir') String? sortDir,
  });

  @GET('/export/drivers')
  @DioResponseType(ResponseType.bytes)
  Future<HttpResponse<List<int>>> exportDrivers({
    @Query('search') String? search,
    @Query('status') String? status,
    @Query('licenceExpiryStatus') String? licenceExpiryStatus,
    @Query('assigned') bool? assigned,
    @Query('sortBy') String? sortBy,
    @Query('sortDir') String? sortDir,
  });

  @GET('/export/documents')
  @DioResponseType(ResponseType.bytes)
  Future<HttpResponse<List<int>>> exportDocuments({
    @Query('search') String? search,
    @Query('documentType') String? documentType,
    @Query('expiryStatus') String? expiryStatus,
    @Query('vehicleId') int? vehicleId,
    @Query('archived') bool? archived,
    @Query('sortBy') String? sortBy,
    @Query('sortDir') String? sortDir,
  });

  @GET('/export/maintenance')
  @DioResponseType(ResponseType.bytes)
  Future<HttpResponse<List<int>>> exportMaintenance({
    @Query('search') String? search,
    @Query('maintenanceType') String? maintenanceType,
    @Query('vehicleId') int? vehicleId,
    @Query('from') String? from,
    @Query('to') String? to,
    @Query('sortBy') String? sortBy,
    @Query('sortDir') String? sortDir,
  });

  @GET('/export/assignments')
  @DioResponseType(ResponseType.bytes)
  Future<HttpResponse<List<int>>> exportAssignments({
    @Query('search') String? search,
    @Query('vehicleId') int? vehicleId,
    @Query('driverId') int? driverId,
    @Query('active') bool? active,
    @Query('from') String? from,
    @Query('to') String? to,
    @Query('sortBy') String? sortBy,
    @Query('sortDir') String? sortDir,
  });
}
