import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

import '../models/driver_assignment.dart';
import '../models/page_response.dart';

part 'assignment_api.g.dart';

/// Who held which vehicle and when.
///
/// Read-only: a spell is opened and closed through the vehicle's driver
/// endpoints, never written here. Filtering by `vehicleId` gives one vehicle's
/// history, by `driverId` one driver's, and `active` narrows to open spells.
@RestApi()
abstract class AssignmentApi {
  factory AssignmentApi(Dio dio, {String? baseUrl}) = _AssignmentApi;

  @GET('/assignments')
  Future<PageResponse<DriverAssignment>> getAssignments({
    @Query('page') int page = 0,
    @Query('size') int size = 20,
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
