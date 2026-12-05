import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/api_config.dart';
import '../models/maintenance_record.dart';
import '../models/page_response.dart';
import '../repositories/api_exception.dart';
import 'api_providers.dart';
import 'vehicle_providers.dart' show SortDir;

/// What the maintenance list is asking the server for.
///
/// Every field is a query parameter on `GET /api/maintenance`, the fleet-wide
/// read-only view. The date range is half-open on purpose, because the backend
/// allows it: "everything since March" needs only [from].
@immutable
class MaintenanceQuery {
  const MaintenanceQuery({
    this.search,
    this.maintenanceType,
    this.vehicleId,
    this.from,
    this.to,
    this.sortBy,
    this.sortDir,
  });

  final String? search;
  final MaintenanceType? maintenanceType;

  /// Set when the list was opened from one vehicle, so its history is answered
  /// by the same screen rather than a second one.
  final int? vehicleId;

  final DateTime? from;
  final DateTime? to;

  final String? sortBy;
  final SortDir? sortDir;

  /// How many filters are narrowing the list. The two ends of the range count
  /// as one: a reader thinks of it as one choice.
  int get activeFilters =>
      [search, maintenanceType, vehicleId].where((v) => v != null).length +
      ((from != null || to != null) ? 1 : 0);

  bool get isNarrowed => activeFilters > 0;

  MaintenanceQuery copyWith({
    String? search,
    MaintenanceType? maintenanceType,
    int? vehicleId,
    DateTime? from,
    DateTime? to,
    String? sortBy,
    SortDir? sortDir,
    bool clearSearch = false,
    bool clearType = false,
    bool clearVehicle = false,
    bool clearRange = false,
  }) {
    return MaintenanceQuery(
      search: clearSearch ? null : (search ?? this.search),
      maintenanceType: clearType
          ? null
          : (maintenanceType ?? this.maintenanceType),
      vehicleId: clearVehicle ? null : (vehicleId ?? this.vehicleId),
      from: clearRange ? null : (from ?? this.from),
      to: clearRange ? null : (to ?? this.to),
      sortBy: sortBy ?? this.sortBy,
      sortDir: sortDir ?? this.sortDir,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is MaintenanceQuery &&
        other.search == search &&
        other.maintenanceType == maintenanceType &&
        other.vehicleId == vehicleId &&
        other.from == from &&
        other.to == to &&
        other.sortBy == sortBy &&
        other.sortDir == sortDir;
  }

  @override
  int get hashCode =>
      Object.hash(search, maintenanceType, vehicleId, from, to, sortBy, sortDir);
}

class MaintenanceQueryNotifier extends Notifier<MaintenanceQuery> {
  @override
  MaintenanceQuery build() => const MaintenanceQuery();

  void setSearch(String? text) {
    final trimmed = text?.trim();
    state = (trimmed == null || trimmed.isEmpty)
        ? state.copyWith(clearSearch: true)
        : state.copyWith(search: trimmed);
  }

  void setMaintenanceType(MaintenanceType? type) {
    state = type == null
        ? state.copyWith(clearType: true)
        : state.copyWith(maintenanceType: type);
  }

  void setVehicle(int? vehicleId) {
    state = vehicleId == null
        ? state.copyWith(clearVehicle: true)
        : state.copyWith(vehicleId: vehicleId);
  }

  /// Both ends at once, because the backend refuses a `to` before a `from` and
  /// setting them one at a time would send that refused pair on the way
  /// through.
  void setRange({DateTime? from, DateTime? to}) {
    if (from == null && to == null) {
      state = state.copyWith(clearRange: true);
      return;
    }
    state = MaintenanceQuery(
      search: state.search,
      maintenanceType: state.maintenanceType,
      vehicleId: state.vehicleId,
      from: from,
      to: to,
      sortBy: state.sortBy,
      sortDir: state.sortDir,
    );
  }

  void setSort(String field, SortDir direction) {
    state = state.copyWith(sortBy: field, sortDir: direction);
  }

  void clearFilters() {
    state = MaintenanceQuery(sortBy: state.sortBy, sortDir: state.sortDir);
  }
}

final maintenanceQueryProvider =
    NotifierProvider<MaintenanceQueryNotifier, MaintenanceQuery>(
      MaintenanceQueryNotifier.new,
    );

/// The rows loaded so far, and whether the server has more.
@immutable
class MaintenanceList {
  const MaintenanceList({
    required this.records,
    required this.hasNext,
    required this.total,
    required this.nextPage,
    this.loadingMore = false,
    this.moreFailure,
  });

  final List<MaintenanceRecord> records;
  final bool hasNext;
  final int total;
  final int nextPage;
  final bool loadingMore;
  final ApiException? moreFailure;

  bool get isEmpty => records.isEmpty;

  MaintenanceList copyWith({
    List<MaintenanceRecord>? records,
    bool? hasNext,
    int? total,
    int? nextPage,
    bool? loadingMore,
    ApiException? moreFailure,
    bool clearFailure = false,
  }) {
    return MaintenanceList(
      records: records ?? this.records,
      hasNext: hasNext ?? this.hasNext,
      total: total ?? this.total,
      nextPage: nextPage ?? this.nextPage,
      loadingMore: loadingMore ?? this.loadingMore,
      moreFailure: clearFailure ? null : (moreFailure ?? this.moreFailure),
    );
  }
}

/// The fleet's services, and every change one row can make.
///
/// Reading is fleet-wide; writing goes through the vehicle the work was done
/// to, because that is where the backend put it - which is why recording and
/// editing both take a vehicle id.
class MaintenanceListNotifier extends AsyncNotifier<MaintenanceList> {
  static const int _pageSize = ApiConfig.defaultPageSize;

  @override
  Future<MaintenanceList> build() async {
    final query = ref.watch(maintenanceQueryProvider);
    final page = await _fetch(query, 0);
    return MaintenanceList(
      records: page.content,
      hasNext: page.hasNext,
      total: page.totalElements,
      nextPage: 1,
    );
  }

  Future<PageResponse<MaintenanceRecord>> _fetch(
    MaintenanceQuery query,
    int page,
  ) {
    return ref
        .read(maintenanceRepositoryProvider)
        .getRecords(
          page: page,
          size: _pageSize,
          search: query.search,
          maintenanceType: query.maintenanceType,
          vehicleId: query.vehicleId,
          from: query.from,
          to: query.to,
          sortBy: query.sortBy,
          sortDir: query.sortDir?.wire,
        );
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasNext || current.loadingMore) {
      return;
    }

    state = AsyncData(current.copyWith(loadingMore: true, clearFailure: true));
    final query = ref.read(maintenanceQueryProvider);

    try {
      final page = await _fetch(query, current.nextPage);
      final held = state.value ?? current;
      state = AsyncData(
        MaintenanceList(
          records: [...held.records, ...page.content],
          hasNext: page.hasNext,
          total: page.totalElements,
          nextPage: current.nextPage + 1,
        ),
      );
    } on ApiException catch (failure) {
      state = AsyncData(
        (state.value ?? current).copyWith(
          loadingMore: false,
          moreFailure: failure,
        ),
      );
    }
  }

  /// Records a service.
  ///
  /// Reloads rather than inserting the row: the list is ordered by service
  /// date, so where a service belongs is the server's to decide - and a
  /// reading above the vehicle's odometer moves the vehicle too, which is why
  /// anything showing that vehicle is invalidated as well.
  Future<MaintenanceRecord> create(
    int vehicleId,
    MaintenanceRecord record,
  ) async {
    final created = await ref
        .read(maintenanceRepositoryProvider)
        .create(vehicleId, record);
    ref.invalidateSelf();
    return created;
  }

  Future<MaintenanceRecord> save(
    int vehicleId,
    int recordId,
    MaintenanceRecord record,
  ) async {
    final saved = await ref
        .read(maintenanceRepositoryProvider)
        .update(vehicleId, recordId, record);
    ref.invalidateSelf();
    return saved;
  }

  /// Deleting a service leaves the vehicle's odometer where it is. The backend
  /// never winds it back, and this client does not pretend otherwise.
  Future<void> delete(int vehicleId, int recordId) async {
    await ref.read(maintenanceRepositoryProvider).delete(vehicleId, recordId);
    final current = state.value;
    if (current == null) {
      return;
    }
    state = AsyncData(
      current.copyWith(
        records: [
          for (final record in current.records)
            if (record.id != recordId) record,
        ],
        total: (current.total - 1).clamp(0, current.total),
      ),
    );
  }

  void refresh() => ref.invalidateSelf();
}

final maintenanceListProvider =
    AsyncNotifierProvider<MaintenanceListNotifier, MaintenanceList>(
      MaintenanceListNotifier.new,
    );

/// One vehicle's history, newest service first.
///
/// The vehicle-scoped endpoint rather than the fleet list narrowed to a
/// vehicle: it is the one the backend documents for this, and it answers 404
/// for a vehicle that is gone, which is a different answer from an empty list.
final vehicleHistoryProvider = FutureProvider.autoDispose
    .family<PageResponse<MaintenanceRecord>, VehicleHistoryRef>((
      ref,
      request,
    ) {
      return ref
          .read(maintenanceRepositoryProvider)
          .getVehicleHistory(request.vehicleId, size: request.size);
    });

@immutable
class VehicleHistoryRef {
  const VehicleHistoryRef(
    this.vehicleId, {
    this.size = ApiConfig.defaultPageSize,
  });

  final int vehicleId;
  final int size;

  @override
  bool operator ==(Object other) =>
      other is VehicleHistoryRef &&
      other.vehicleId == vehicleId &&
      other.size == size;

  @override
  int get hashCode => Object.hash(vehicleId, size);
}
