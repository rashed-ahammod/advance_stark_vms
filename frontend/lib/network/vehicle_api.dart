import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

import '../models/page_response.dart';
import '../models/vehicle.dart';
import '../models/vehicle_overview.dart';

part 'vehicle_api.g.dart';

/// Vehicles: the list, one vehicle, its status, its driver and its overview.
///
/// Enum filters and the status in the path are passed as the strings the
/// backend spells them with. The alternative - letting Dio stringify a Dart
/// enum - would send `VehicleStatus.inUse` and earn a `400`.
@RestApi()
abstract class VehicleApi {
  factory VehicleApi(Dio dio, {String? baseUrl}) = _VehicleApi;

  /// A page of vehicles. Every filter is optional; an omitted one is not sent,
  /// and a `sortBy` the backend does not know is a `400` rather than a
  /// silently ignored parameter, which is why the sort menu is built from
  /// `/meta` instead of from a list written out here.
  @GET('/vehicles')
  Future<PageResponse<Vehicle>> getVehicles({
    @Query('page') int page = 0,
    @Query('size') int size = 20,
    @Query('search') String? search,
    @Query('status') String? status,
    @Query('vehicleType') String? vehicleType,
    @Query('fuelType') String? fuelType,
    @Query('driverId') int? driverId,
    @Query('assigned') bool? assigned,
    @Query('sortBy') String? sortBy,
    @Query('sortDir') String? sortDir,
  });

  @GET('/vehicles/{id}')
  Future<Vehicle> getVehicle(@Path('id') int id);

  /// One vehicle's whole screen in one request: the vehicle, its driver, its
  /// paper and service counts, its current spell and its alerts.
  @GET('/vehicles/{id}/overview')
  Future<VehicleOverview> getOverview(@Path('id') int id);

  @POST('/vehicles')
  Future<Vehicle> createVehicle(@Body() Vehicle vehicle);

  @PUT('/vehicles/{id}')
  Future<Vehicle> updateVehicle(@Path('id') int id, @Body() Vehicle vehicle);

  @DELETE('/vehicles/{id}')
  Future<void> deleteVehicle(@Path('id') int id);

  /// The current status and the moves open from it, as the backend's own
  /// transition table has them.
  @GET('/vehicles/{id}/status')
  Future<VehicleStatusInfo> getStatus(@Path('id') int id);

  /// The new status is a path segment, not a body: there is nothing else to
  /// send, and a move the table forbids is refused with `409`.
  @PUT('/vehicles/{id}/status/{status}')
  Future<Vehicle> changeStatus(
    @Path('id') int id,
    @Path('status') String status,
  );

  /// Assigning closes any spell the vehicle's previous holder had open and
  /// starts a new one, so the history needs no separate call.
  @PUT('/vehicles/{id}/driver/{driverId}')
  Future<Vehicle> assignDriver(
    @Path('id') int id,
    @Path('driverId') int driverId,
  );

  @DELETE('/vehicles/{id}/driver')
  Future<Vehicle> unassignDriver(@Path('id') int id);
}
