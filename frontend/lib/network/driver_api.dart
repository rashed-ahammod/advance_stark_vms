import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

import '../models/driver.dart';
import '../models/page_response.dart';
import '../models/vehicle.dart';

part 'driver_api.g.dart';

/// Drivers, and the one vehicle a driver may be holding.
@RestApi()
abstract class DriverApi {
  factory DriverApi(Dio dio, {String? baseUrl}) = _DriverApi;

  /// `licenceExpiryStatus` filters on the backend's derived verdict, so
  /// "show me the lapsed licences" needs no date arithmetic here.
  @GET('/drivers')
  Future<PageResponse<Driver>> getDrivers({
    @Query('page') int page = 0,
    @Query('size') int size = 20,
    @Query('search') String? search,
    @Query('status') String? status,
    @Query('licenceExpiryStatus') String? licenceExpiryStatus,
    @Query('assigned') bool? assigned,
    @Query('sortBy') String? sortBy,
    @Query('sortDir') String? sortDir,
  });

  @GET('/drivers/{id}')
  Future<Driver> getDriver(@Path('id') int id);

  /// The vehicle this driver holds. Answers `204` when they hold none, which
  /// the repository turns into null rather than an error.
  @GET('/drivers/{id}/vehicle')
  Future<HttpResponse<Vehicle?>> getAssignedVehicle(@Path('id') int id);

  @POST('/drivers')
  Future<Driver> createDriver(@Body() Driver driver);

  @PUT('/drivers/{id}')
  Future<Driver> updateDriver(@Path('id') int id, @Body() Driver driver);

  /// Deleting a driver keeps their spells: each one already carries the name
  /// it was opened with, so a vehicle's history stays readable.
  @DELETE('/drivers/{id}')
  Future<void> deleteDriver(@Path('id') int id);
}
