import 'package:dio/dio.dart';

import '../config/api_config.dart';
import '../models/page_response.dart';
import '../models/vehicle.dart';
import '../models/vehicle_overview.dart';
import '../network/vehicle_api.dart';
import 'error_mapper.dart';
import 'query.dart';

/// Vehicles. Filters are taken as enums and spelled for the wire here, so no
/// screen has to know that "in use" goes out as `IN_USE`.
class VehicleRepository {
  const VehicleRepository(this._api);

  final VehicleApi _api;

  Future<PageResponse<Vehicle>> getVehicles({
    int page = 0,
    int size = ApiConfig.defaultPageSize,
    String? search,
    VehicleStatus? status,
    VehicleType? vehicleType,
    FuelType? fuelType,
    int? driverId,
    bool? assigned,
    String? sortBy,
    String? sortDir,
  }) async {
    try {
      return await _api.getVehicles(
        page: page,
        size: size,
        search: trimmedOrNull(search),
        status: status?.wire,
        vehicleType: vehicleType?.wire,
        fuelType: fuelType?.wire,
        driverId: driverId,
        assigned: assigned,
        sortBy: sortBy,
        sortDir: sortDir,
      );
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'vehicle');
    }
  }

  Future<Vehicle> getVehicle(int id) async {
    try {
      return await _api.getVehicle(id);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'vehicle');
    }
  }

  /// Everything the detail screen shows, in one request.
  Future<VehicleOverview> getOverview(int id) async {
    try {
      return await _api.getOverview(id);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'vehicle');
    }
  }

  Future<Vehicle> create(Vehicle vehicle) async {
    try {
      return await _api.createVehicle(vehicle);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'vehicle');
    }
  }

  Future<Vehicle> update(int id, Vehicle vehicle) async {
    try {
      return await _api.updateVehicle(id, vehicle);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'vehicle');
    }
  }

  /// Deleting takes the vehicle's papers, services and photo with it, and
  /// detaches its past spells rather than erasing them.
  Future<void> delete(int id) async {
    try {
      await _api.deleteVehicle(id);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'vehicle');
    }
  }

  Future<VehicleStatusInfo> getStatus(int id) async {
    try {
      return await _api.getStatus(id);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'vehicle');
    }
  }

  /// A move the backend's table forbids comes back as a `409` whose message
  /// names the statuses, which is what the UI shows.
  Future<Vehicle> changeStatus(int id, VehicleStatus status) async {
    try {
      return await _api.changeStatus(id, status.wire);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'vehicle');
    }
  }

  Future<Vehicle> assignDriver(int id, int driverId) async {
    try {
      return await _api.assignDriver(id, driverId);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'assignment');
    }
  }

  Future<Vehicle> unassignDriver(int id) async {
    try {
      return await _api.unassignDriver(id);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'assignment');
    }
  }
}
