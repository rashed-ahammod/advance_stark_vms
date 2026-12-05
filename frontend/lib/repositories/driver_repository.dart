import 'package:dio/dio.dart';

import '../config/api_config.dart';
import '../models/driver.dart';
import '../models/expiry_status.dart';
import '../models/page_response.dart';
import '../models/vehicle.dart';
import '../network/driver_api.dart';
import 'error_mapper.dart';
import 'query.dart';

/// Drivers, and the vehicle one may be holding.
class DriverRepository {
  const DriverRepository(this._api);

  final DriverApi _api;

  Future<PageResponse<Driver>> getDrivers({
    int page = 0,
    int size = ApiConfig.defaultPageSize,
    String? search,
    DriverStatus? status,
    DocumentExpiryStatus? licenceExpiryStatus,
    bool? assigned,
    String? sortBy,
    String? sortDir,
  }) async {
    try {
      return await _api.getDrivers(
        page: page,
        size: size,
        search: trimmedOrNull(search),
        status: status?.wire,
        licenceExpiryStatus: licenceExpiryStatus?.wire,
        assigned: assigned,
        sortBy: sortBy,
        sortDir: sortDir,
      );
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'driver');
    }
  }

  Future<Driver> getDriver(int id) async {
    try {
      return await _api.getDriver(id);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'driver');
    }
  }

  /// Null when this driver holds nothing - the backend answers `204`, which is
  /// an answer rather than a failure.
  Future<Vehicle?> getAssignedVehicle(int id) async {
    try {
      final response = await _api.getAssignedVehicle(id);
      return response.data;
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'driver');
    }
  }

  Future<Driver> create(Driver driver) async {
    try {
      return await _api.createDriver(driver);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'driver');
    }
  }

  Future<Driver> update(int id, Driver driver) async {
    try {
      return await _api.updateDriver(id, driver);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'driver');
    }
  }

  /// Their past spells survive this, carrying the name they were opened with.
  Future<void> delete(int id) async {
    try {
      await _api.deleteDriver(id);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'driver');
    }
  }
}
