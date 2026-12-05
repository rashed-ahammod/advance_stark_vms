import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/api_config.dart';
import '../models/page_response.dart';
import '../models/vehicle.dart';
import '../repositories/api_exception.dart';
import 'api_providers.dart';

/// Which way a sorted list runs. The wire spelling is what `sortDir` takes;
/// the backend accepts only these two and says so in a `400`.
enum SortDir {
  asc('asc', 'Ascending'),
  desc('desc', 'Descending');

  const SortDir(this.wire, this.label);

  final String wire;
  final String label;

  SortDir get opposite => this == asc ? desc : asc;
}

/// What the vehicle list is asking the server for.
///
/// Every field here is a query parameter, not a client-side predicate. The
/// difference matters: filtering a page of twenty rows in the app would hide
/// matches on page two and make the "N vehicles" line a lie, because the count
/// comes from the same query.
///
/// [sortBy] and [sortDir] are null until the reader chooses an order, which
/// leaves the order to the backend's own default rather than copying that
/// default into the client where it could drift.
@immutable
class VehicleQuery {
  const VehicleQuery({
    this.search,
    this.status,
    this.vehicleType,
    this.fuelType,
    this.assigned,
    this.sortBy,
    this.sortDir,
  });

  final String? search;
  final VehicleStatus? status;
  final VehicleType? vehicleType;
  final FuelType? fuelType;

  /// True for vehicles that have a driver, false for those that do not, null
  /// for "either".
  final bool? assigned;

  final String? sortBy;
  final SortDir? sortDir;

  /// How many filters are narrowing the list. The search box is counted too:
  /// a reader who has typed in it and scrolled away needs to know why the
  /// list is short.
  int get activeFilters => [
    search,
    status,
    vehicleType,
    fuelType,
    assigned,
  ].where((value) => value != null).length;

  bool get isNarrowed => activeFilters > 0;

  VehicleQuery copyWith({
    String? search,
    bool clearSearch = false,
    VehicleStatus? status,
    bool clearStatus = false,
    VehicleType? vehicleType,
    bool clearVehicleType = false,
    FuelType? fuelType,
    bool clearFuelType = false,
    bool? assigned,
    bool clearAssigned = false,
    String? sortBy,
    SortDir? sortDir,
  }) {
    return VehicleQuery(
      search: clearSearch ? null : (search ?? this.search),
      status: clearStatus ? null : (status ?? this.status),
      vehicleType: clearVehicleType ? null : (vehicleType ?? this.vehicleType),
      fuelType: clearFuelType ? null : (fuelType ?? this.fuelType),
      assigned: clearAssigned ? null : (assigned ?? this.assigned),
      sortBy: sortBy ?? this.sortBy,
      sortDir: sortDir ?? this.sortDir,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is VehicleQuery &&
      other.search == search &&
      other.status == status &&
      other.vehicleType == vehicleType &&
      other.fuelType == fuelType &&
      other.assigned == assigned &&
      other.sortBy == sortBy &&
      other.sortDir == sortDir;

  @override
  int get hashCode =>
      Object.hash(search, status, vehicleType, fuelType, assigned, sortBy, sortDir);
}

/// Holds the query, so changing a filter reloads the list exactly once.
///
/// [VehicleQuery] carries value equality for that reason: re-selecting the
/// status that is already chosen leaves the state identical, and a provider
/// watching it does not refetch.
class VehicleQueryNotifier extends Notifier<VehicleQuery> {
  @override
  VehicleQuery build() => const VehicleQuery();

  /// An empty box is no search at all; the repository drops it rather than
  /// asking the server to match the empty string.
  void setSearch(String? text) {
    final trimmed = text?.trim();
    state = (trimmed == null || trimmed.isEmpty)
        ? state.copyWith(clearSearch: true)
        : state.copyWith(search: trimmed);
  }

  /// Each setter takes null to mean "stop filtering by this", which is why
  /// none of them can be a plain assignment with a defaulted argument.
  void setStatus(VehicleStatus? status) {
    state = status == null
        ? state.copyWith(clearStatus: true)
        : state.copyWith(status: status);
  }

  void setVehicleType(VehicleType? type) {
    state = type == null
        ? state.copyWith(clearVehicleType: true)
        : state.copyWith(vehicleType: type);
  }

  void setFuelType(FuelType? fuel) {
    state = fuel == null
        ? state.copyWith(clearFuelType: true)
        : state.copyWith(fuelType: fuel);
  }

  void setAssigned(bool? assigned) {
    state = assigned == null
        ? state.copyWith(clearAssigned: true)
        : state.copyWith(assigned: assigned);
  }

  /// The field names come from `GET /api/meta`, so this takes a string: the
  /// list of sortable fields is the backend's, and an unknown one is a `400`
  /// rather than a silently ignored parameter.
  void setSort(String field, SortDir direction) {
    state = state.copyWith(sortBy: field, sortDir: direction);
  }

  /// Keeps the chosen order. Clearing the filters is about which rows are
  /// shown, and re-sorting the list at the same time would read as a bug.
  void clearFilters() {
    state = VehicleQuery(sortBy: state.sortBy, sortDir: state.sortDir);
  }
}

final vehicleQueryProvider =
    NotifierProvider<VehicleQueryNotifier, VehicleQuery>(
      VehicleQueryNotifier.new,
    );

/// The rows loaded so far, and whether the server has more.
///
/// There is no page count because the backend does not send one: it answers
/// `hasNext`, which is what an appended list actually needs and what lets a
/// filtered query skip a second count. [total] is `totalElements`, for the
/// line above the list.
@immutable
class VehicleList {
  const VehicleList({
    required this.vehicles,
    required this.hasNext,
    required this.total,
    required this.nextPage,
    this.loadingMore = false,
    this.moreFailure,
  });

  final List<Vehicle> vehicles;
  final bool hasNext;
  final int total;

  /// Which page to ask for next. Counted rather than worked out from the rows
  /// held: dividing the row count by the page size is only right while every
  /// page came back full, and a short page with more behind it would make the
  /// list ask for the same page again.
  final int nextPage;

  /// Set while the next page is in flight. Kept beside the rows rather than
  /// in the provider's own `AsyncValue` so that asking for more never blanks
  /// the rows already on screen.
  final bool loadingMore;

  /// Why the last "load more" failed. The rows already loaded are still good,
  /// so this is shown under them rather than in place of them.
  final ApiException? moreFailure;

  bool get isEmpty => vehicles.isEmpty;

  VehicleList copyWith({
    List<Vehicle>? vehicles,
    bool? hasNext,
    int? total,
    int? nextPage,
    bool? loadingMore,
    ApiException? moreFailure,
    bool clearFailure = false,
  }) {
    return VehicleList(
      vehicles: vehicles ?? this.vehicles,
      hasNext: hasNext ?? this.hasNext,
      total: total ?? this.total,
      nextPage: nextPage ?? this.nextPage,
      loadingMore: loadingMore ?? this.loadingMore,
      moreFailure: clearFailure ? null : (moreFailure ?? this.moreFailure),
    );
  }
}

/// The list itself: one page at a time, appended.
///
/// Every mutation a row offers goes through here too, so the list and the
/// server cannot disagree about what was just changed.
class VehicleListNotifier extends AsyncNotifier<VehicleList> {
  static const int _pageSize = ApiConfig.defaultPageSize;

  @override
  Future<VehicleList> build() async {
    // Watched, not read: a new query rebuilds this provider from page zero,
    // which is the only correct answer - page three of the old filter has
    // nothing to do with the new one.
    final query = ref.watch(vehicleQueryProvider);
    final page = await _fetch(query, 0);
    return VehicleList(
      vehicles: page.content,
      hasNext: page.hasNext,
      total: page.totalElements,
      nextPage: 1,
    );
  }

  Future<PageResponse<Vehicle>> _fetch(VehicleQuery query, int page) {
    return ref
        .read(vehicleRepositoryProvider)
        .getVehicles(
          page: page,
          size: _pageSize,
          search: query.search,
          status: query.status,
          vehicleType: query.vehicleType,
          fuelType: query.fuelType,
          assigned: query.assigned,
          sortBy: query.sortBy,
          sortDir: query.sortDir?.wire,
        );
  }

  /// Appends the next page.
  ///
  /// Offset paging means a row deleted on the server between two requests
  /// shifts the window by one, so every mutation this notifier performs
  /// reloads or repairs the list rather than leaving it to drift.
  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasNext || current.loadingMore) {
      return;
    }

    state = AsyncData(current.copyWith(loadingMore: true, clearFailure: true));
    final query = ref.read(vehicleQueryProvider);

    try {
      final page = await _fetch(query, current.nextPage);
      final held = state.value ?? current;
      state = AsyncData(
        VehicleList(
          vehicles: [...held.vehicles, ...page.content],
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

  /// Puts a changed vehicle back in the list.
  ///
  /// In place when the list's own query cannot have been affected, and a full
  /// reload when it can: a vehicle that has just become `IN_USE` does not
  /// belong in a list filtered to `AVAILABLE`, and showing it there would
  /// contradict the filter the reader set. Sorting counts too - a row sorted
  /// by the field that just changed may now belong somewhere else.
  void _replace(Vehicle updated, {required List<String> touched}) {
    final query = ref.read(vehicleQueryProvider);
    final filtered =
        (touched.contains('status') && query.status != null) ||
        (touched.contains('driver') &&
            (query.assigned != null));
    final reordered = query.sortBy != null && touched.contains(query.sortBy);

    if (filtered || reordered) {
      ref.invalidateSelf();
      return;
    }

    final current = state.value;
    if (current == null) {
      return;
    }
    state = AsyncData(
      current.copyWith(
        vehicles: [
          for (final vehicle in current.vehicles)
            vehicle.id == updated.id ? updated : vehicle,
        ],
      ),
    );
  }

  Future<Vehicle> changeStatus(int id, VehicleStatus status) async {
    final updated = await ref
        .read(vehicleRepositoryProvider)
        .changeStatus(id, status);
    _replace(updated, touched: const ['status']);
    return updated;
  }

  /// Assigning can change the status as well - the backend puts a vehicle on
  /// the road when it gets a driver - so both fields count as touched.
  Future<Vehicle> assignDriver(int id, int driverId) async {
    final updated = await ref
        .read(vehicleRepositoryProvider)
        .assignDriver(id, driverId);
    _replace(updated, touched: const ['driver', 'driverName', 'status']);
    return updated;
  }

  Future<Vehicle> unassignDriver(int id) async {
    final updated = await ref.read(vehicleRepositoryProvider).unassignDriver(id);
    _replace(updated, touched: const ['driver', 'driverName', 'status']);
    return updated;
  }

  /// Drops the row and the server's count by one, instead of reloading.
  ///
  /// The count is the server's own `totalElements` less the row it has just
  /// deleted, so the line above the list stays true without a second request.
  Future<void> delete(int id) async {
    await ref.read(vehicleRepositoryProvider).delete(id);
    final current = state.value;
    if (current == null) {
      return;
    }
    final remaining = [
      for (final vehicle in current.vehicles)
        if (vehicle.id != id) vehicle,
    ];
    state = AsyncData(
      current.copyWith(
        vehicles: remaining,
        total: (current.total - 1).clamp(0, current.total),
      ),
    );
  }

  /// A new vehicle reloads the list: where it lands depends on the sort, and
  /// putting it at the top would be a guess.
  Future<Vehicle> create(Vehicle vehicle) async {
    final created = await ref.read(vehicleRepositoryProvider).create(vehicle);
    ref.invalidateSelf();
    return created;
  }

  /// Likewise an edit: the number, the type and the fuel are all filterable
  /// and sortable, so any of them can move or exclude the row.
  Future<Vehicle> save(int id, Vehicle vehicle) async {
    final saved = await ref.read(vehicleRepositoryProvider).update(id, vehicle);
    ref.invalidateSelf();
    return saved;
  }

  /// Starts again from page one, keeping the query.
  void refresh() => ref.invalidateSelf();
}

final vehicleListProvider =
    AsyncNotifierProvider<VehicleListNotifier, VehicleList>(
      VehicleListNotifier.new,
    );

/// Which status moves are open for one vehicle, from the backend's own
/// transition table.
///
/// Asked rather than hard-coded: the table lives in `VehicleStatus` on the
/// server, and a menu built from a copy of it would offer a move the server
/// refuses the moment the table changed. Auto-disposed, because the answer is
/// only wanted while a menu is open and it is stale as soon as the status
/// changes.
final vehicleStatusInfoProvider = FutureProvider.autoDispose
    .family<VehicleStatusInfo, int>((ref, id) {
      return ref.watch(vehicleRepositoryProvider).getStatus(id);
    });
