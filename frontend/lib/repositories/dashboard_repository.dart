import 'package:dio/dio.dart';

import '../config/api_config.dart';
import '../models/dashboard_summary.dart';
import '../models/fleet_alert.dart';
import '../models/page_response.dart';
import '../network/dashboard_api.dart';
import 'error_mapper.dart';

/// The dashboard counts and the feed of what needs attention.
class DashboardRepository {
  const DashboardRepository(this._api);

  final DashboardApi _api;

  Future<DashboardSummary> getSummary() async {
    try {
      return await _api.getSummary();
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'dashboard');
    }
  }

  /// There is no vehicle filter here by design: one vehicle's alerts arrive
  /// with its overview, already counted against the same day.
  Future<PageResponse<FleetAlert>> getAlerts({
    int page = 0,
    int size = ApiConfig.defaultPageSize,
    AlertSeverity? severity,
    AlertType? type,
  }) async {
    try {
      return await _api.getAlerts(
        page: page,
        size: size,
        severity: severity?.wire,
        type: type?.wire,
      );
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'alert');
    }
  }
}
