import 'package:dio/dio.dart';

import '../config/api_config.dart';
import '../models/driver_assignment.dart';
import '../models/json_converters.dart';
import '../models/page_response.dart';
import '../network/assignment_api.dart';
import 'error_mapper.dart';
import 'query.dart';

/// Who held which vehicle and when.
///
/// Read-only on purpose: a spell is opened by assigning a driver to a vehicle
/// and closed by releasing them, both through [VehicleRepository]. Nothing
/// here can edit history.
class AssignmentRepository {
  const AssignmentRepository(this._api);

  final AssignmentApi _api;

  Future<PageResponse<DriverAssignment>> getAssignments({
    int page = 0,
    int size = ApiConfig.defaultPageSize,
    String? search,
    int? vehicleId,
    int? driverId,
    bool? active,
    DateTime? from,
    DateTime? to,
    String? sortBy,
    String? sortDir,
  }) async {
    try {
      return await _api.getAssignments(
        page: page,
        size: size,
        search: trimmedOrNull(search),
        vehicleId: vehicleId,
        driverId: driverId,
        active: active,
        from: from == null ? null : apiDay(from),
        to: to == null ? null : apiDay(to),
        sortBy: sortBy,
        sortDir: sortDir,
      );
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'assignment');
    }
  }
}
