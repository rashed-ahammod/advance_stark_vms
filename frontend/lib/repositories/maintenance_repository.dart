import 'package:dio/dio.dart';

import '../config/api_config.dart';
import '../models/json_converters.dart';
import '../models/maintenance_record.dart';
import '../models/page_response.dart';
import '../network/maintenance_api.dart';
import 'error_mapper.dart';
import 'query.dart';

/// Services, by vehicle and across the fleet.
class MaintenanceRepository {
  const MaintenanceRepository(this._api);

  final MaintenanceApi _api;

  /// [from] and [to] are calendar days; they are formatted here, because a
  /// `DateTime` handed to Dio would carry a time of day the backend refuses.
  Future<PageResponse<MaintenanceRecord>> getRecords({
    int page = 0,
    int size = ApiConfig.defaultPageSize,
    String? search,
    MaintenanceType? maintenanceType,
    int? vehicleId,
    DateTime? from,
    DateTime? to,
    String? sortBy,
    String? sortDir,
  }) async {
    try {
      return await _api.getRecords(
        page: page,
        size: size,
        search: trimmedOrNull(search),
        maintenanceType: maintenanceType?.wire,
        vehicleId: vehicleId,
        from: from == null ? null : apiDay(from),
        to: to == null ? null : apiDay(to),
        sortBy: sortBy,
        sortDir: sortDir,
      );
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'service record');
    }
  }

  Future<PageResponse<MaintenanceRecord>> getVehicleHistory(
    int vehicleId, {
    int page = 0,
    int size = ApiConfig.defaultPageSize,
    String? sortBy,
    String? sortDir,
  }) async {
    try {
      return await _api.getVehicleHistory(
        vehicleId,
        page: page,
        size: size,
        sortBy: sortBy,
        sortDir: sortDir,
      );
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'service record');
    }
  }

  Future<MaintenanceRecord> getRecord(int vehicleId, int recordId) async {
    try {
      return await _api.getRecord(vehicleId, recordId);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'service record');
    }
  }

  /// An odometer reading above the vehicle's current one moves the vehicle
  /// forward; one at or below it is recorded on the service and changes
  /// nothing else. Services are often typed in weeks late, and taking the
  /// latest entry as the current reading would wind the vehicle back.
  Future<MaintenanceRecord> create(
    int vehicleId,
    MaintenanceRecord record,
  ) async {
    try {
      return await _api.createRecord(vehicleId, record);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'service record');
    }
  }

  Future<MaintenanceRecord> update(
    int vehicleId,
    int recordId,
    MaintenanceRecord record,
  ) async {
    try {
      return await _api.updateRecord(vehicleId, recordId, record);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'service record');
    }
  }

  Future<void> delete(int vehicleId, int recordId) async {
    try {
      await _api.deleteRecord(vehicleId, recordId);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'service record');
    }
  }
}
