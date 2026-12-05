import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/api_config.dart';
import '../models/dashboard_summary.dart';
import '../models/fleet_alert.dart';
import '../models/page_response.dart';
import 'api_providers.dart';

/// The counts. One request for the whole dashboard, which is the point of the
/// endpoint: every figure is counted against the same day on the server, so no
/// two tiles can disagree about what today is.
final dashboardSummaryProvider = FutureProvider<DashboardSummary>(
  (ref) => ref.watch(dashboardRepositoryProvider).getSummary(),
);

/// Which alerts the feed is showing.
///
/// Severity only. A type filter exists on the endpoint, but the dashboard's
/// question is "what needs attention", and the answer is not usefully narrowed
/// to papers-but-not-services; the sections themselves are where you go to
/// work through one kind.
@immutable
class AlertQuery {
  const AlertQuery({this.severity, this.size = ApiConfig.defaultPageSize});

  final AlertSeverity? severity;

  /// How many rows are asked for. Grows when the reader asks for more, which
  /// is cheaper than paging a feed that is meant to be read top-down and is
  /// usually short.
  final int size;

  AlertQuery copyWith({AlertSeverity? severity, bool clearSeverity = false, int? size}) {
    return AlertQuery(
      severity: clearSeverity ? null : (severity ?? this.severity),
      size: size ?? this.size,
    );
  }
}

class AlertQueryNotifier extends Notifier<AlertQuery> {
  @override
  AlertQuery build() => const AlertQuery();

  /// Null clears the filter, which is why this cannot be a plain setter with a
  /// nullable argument defaulting to the current value.
  void setSeverity(AlertSeverity? severity) {
    state = severity == null
        ? state.copyWith(clearSeverity: true, size: ApiConfig.defaultPageSize)
        : AlertQuery(severity: severity);
  }

  /// Asks for another page's worth, up to the largest page the backend will
  /// serve - it refuses anything over 100, and a client that asked for 200
  /// would get a 400 rather than a longer list.
  void showMore() {
    final next = state.size + ApiConfig.defaultPageSize;
    state = state.copyWith(size: next.clamp(0, ApiConfig.maxPageSize));
  }

  bool get canShowMore => state.size < ApiConfig.maxPageSize;
}

final alertQueryProvider = NotifierProvider<AlertQueryNotifier, AlertQuery>(
  AlertQueryNotifier.new,
);

/// The feed itself, for the current filter.
final fleetAlertsProvider = FutureProvider<PageResponse<FleetAlert>>((ref) {
  final query = ref.watch(alertQueryProvider);
  return ref.watch(dashboardRepositoryProvider).getAlerts(
    severity: query.severity,
    size: query.size,
  );
});

/// Reloads everything the dashboard shows, in one go.
///
/// Both together on purpose: the counts and the feed are two views of the same
/// day, and refreshing one would leave a tile saying three papers have lapsed
/// beside a feed that lists four.
extension DashboardRefresh on WidgetRef {
  void refreshDashboard() {
    invalidate(dashboardSummaryProvider);
    invalidate(fleetAlertsProvider);
  }
}
