import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

import '../models/dashboard_summary.dart';
import '../models/fleet_alert.dart';
import '../models/page_response.dart';

part 'dashboard_api.g.dart';

/// The dashboard: the counts, and the feed of what needs attention.
@RestApi()
abstract class DashboardApi {
  factory DashboardApi(Dio dio, {String? baseUrl}) = _DashboardApi;

  /// Every figure counted against one day on the backend, so no two tiles can
  /// disagree about what today is.
  @GET('/dashboard/summary')
  Future<DashboardSummary> getSummary();

  /// Lapsed papers, lapsed licences and overdue services merged into one list,
  /// worst first. There is no `vehicleId` filter by design - one vehicle's
  /// share comes with its overview.
  @GET('/dashboard/alerts')
  Future<PageResponse<FleetAlert>> getAlerts({
    @Query('page') int page = 0,
    @Query('size') int size = 20,
    @Query('severity') String? severity,
    @Query('type') String? type,
  });
}
