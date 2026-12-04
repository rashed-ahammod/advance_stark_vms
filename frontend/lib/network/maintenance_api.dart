import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

import '../models/maintenance_record.dart';
import '../models/page_response.dart';

part 'maintenance_api.g.dart';

/// Services: one vehicle's history, and the fleet's.
///
/// `from` and `to` are calendar days in `yyyy-MM-dd`; the repository formats
/// them, because a `DateTime` stringified by Dio would carry a time the
/// backend refuses.
@RestApi()
abstract class MaintenanceApi {
  factory MaintenanceApi(Dio dio, {String? baseUrl}) = _MaintenanceApi;

  @GET('/maintenance')
  Future<PageResponse<MaintenanceRecord>> getRecords({
    @Query('page') int page = 0,
    @Query('size') int size = 20,
    @Query('search') String? search,
    @Query('maintenanceType') String? maintenanceType,
    @Query('vehicleId') int? vehicleId,
    @Query('from') String? from,
    @Query('to') String? to,
    @Query('sortBy') String? sortBy,
    @Query('sortDir') String? sortDir,
  });

  @GET('/vehicles/{vehicleId}/maintenance')
  Future<PageResponse<MaintenanceRecord>> getVehicleHistory(
    @Path('vehicleId') int vehicleId, {
    @Query('page') int page = 0,
    @Query('size') int size = 20,
    @Query('sortBy') String? sortBy,
    @Query('sortDir') String? sortDir,
  });

  @GET('/vehicles/{vehicleId}/maintenance/{recordId}')
  Future<MaintenanceRecord> getRecord(
    @Path('vehicleId') int vehicleId,
    @Path('recordId') int recordId,
  );

  /// Recording a service can also move the vehicle's odometer forward; the
  /// backend refuses a reading below the one it holds.
  @POST('/vehicles/{vehicleId}/maintenance')
  Future<MaintenanceRecord> createRecord(
    @Path('vehicleId') int vehicleId,
    @Body() MaintenanceRecord record,
  );

  @PUT('/vehicles/{vehicleId}/maintenance/{recordId}')
  Future<MaintenanceRecord> updateRecord(
    @Path('vehicleId') int vehicleId,
    @Path('recordId') int recordId,
    @Body() MaintenanceRecord record,
  );

  @DELETE('/vehicles/{vehicleId}/maintenance/{recordId}')
  Future<void> deleteRecord(
    @Path('vehicleId') int vehicleId,
    @Path('recordId') int recordId,
  );
}
