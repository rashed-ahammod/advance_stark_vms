import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/api_config.dart';
import '../models/driver_assignment.dart';
import '../models/page_response.dart';
import '../repositories/api_exception.dart';
import 'api_providers.dart';
import 'driver_providers.dart' show driverListProvider;
import 'vehicle_overview_providers.dart' show vehicleOverviewProvider;
import 'vehicle_providers.dart' show SortDir, vehicleListProvider;

/// What the assignment history is asking the server for.
///
/// Every field is a query parameter on `GET /api/assignments`. [active] is
/// three-valued rather than a flag: null asks for the whole history, true for
/// the spells still running - the fleet's current assignments - and false for
/// the ones that have ended.
@immutable
class AssignmentQuery {
  const AssignmentQuery({
    this.search,
    this.vehicleId,
    this.driverId,
    this.active,
    this.from,
    this.to,
    this.sortBy,
    this.sortDir,
  });

  final String? search;

  /// Set when the history was opened from one vehicle or one driver, so their
  /// spells are answered by this screen rather than a second one.
  final int? vehicleId;
  final int? driverId;

  final bool? active;

  final DateTime? from;
  final DateTime? to;

  final String? sortBy;
  final SortDir? sortDir;

  /// How many filters are narrowing the history. The two ends of the range
  /// count as one: a reader thinks of it as one choice.
  int get activeFilters =>
      [search, vehicleId, driverId, active].where((v) => v != null).length +
      ((from != null || to != null) ? 1 : 0);

  bool get isNarrowed => activeFilters > 0;

  AssignmentQuery copyWith({
    String? search,
    int? vehicleId,
    int? driverId,
    bool? active,
    DateTime? from,
    DateTime? to,
    String? sortBy,
    SortDir? sortDir,
    bool clearSearch = false,
    bool clearVehicle = false,
    bool clearDriver = false,
    bool clearActive = false,
    bool clearFrom = false,
    bool clearTo = false,
  }) {
    return AssignmentQuery(
      search: clearSearch ? null : (search ?? this.search),
      vehicleId: clearVehicle ? null : (vehicleId ?? this.vehicleId),
      driverId: clearDriver ? null : (driverId ?? this.driverId),
      active: clearActive ? null : (active ?? this.active),
      from: clearFrom ? null : (from ?? this.from),
      to: clearTo ? null : (to ?? this.to),
      sortBy: sortBy ?? this.sortBy,
      sortDir: sortDir ?? this.sortDir,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is AssignmentQuery &&
        other.search == search &&
        other.vehicleId == vehicleId &&
        other.driverId == driverId &&
        other.active == active &&
        other.from == from &&
        other.to == to &&
        other.sortBy == sortBy &&
        other.sortDir == sortDir;
  }

  @override
  int get hashCode => Object.hash(
    search,
    vehicleId,
    driverId,
    active,
    from,
    to,
    sortBy,
    sortDir,
  );
}

class AssignmentQueryNotifier extends Notifier<AssignmentQuery> {
  @override
  AssignmentQuery build() => const AssignmentQuery();

  void setSearch(String? text) {
    final trimmed = text?.trim();
    state = (trimmed == null || trimmed.isEmpty)
        ? state.copyWith(clearSearch: true)
        : state.copyWith(search: trimmed);
  }

  void setVehicle(int? vehicleId) {
    state = vehicleId == null
        ? state.copyWith(clearVehicle: true)
        : state.copyWith(vehicleId: vehicleId);
  }

  void setDriver(int? driverId) {
    state = driverId == null
        ? state.copyWith(clearDriver: true)
        : state.copyWith(driverId: driverId);
  }

  void setActive(bool? active) {
    state = active == null
        ? state.copyWith(clearActive: true)
        : state.copyWith(active: active);
  }

  /// One end at a time, unlike the maintenance list.
  ///
  /// The assignment endpoint places no condition on the two bounds: they are
  /// independent predicates on the day a spell began, and a `to` before a
  /// `from` is answered with an empty history rather than refused. So there is
  /// no refused pair to avoid sending, and picking one end need not disturb
  /// the other.
  void setFrom(DateTime? from) {
    state = from == null
        ? state.copyWith(clearFrom: true)
        : state.copyWith(from: from);
  }

  void setTo(DateTime? to) {
    state = to == null
        ? state.copyWith(clearTo: true)
        : state.copyWith(to: to);
  }

  void setSort(String field, SortDir direction) {
    state = state.copyWith(sortBy: field, sortDir: direction);
  }

  void clearFilters() {
    state = AssignmentQuery(sortBy: state.sortBy, sortDir: state.sortDir);
  }
}

final assignmentQueryProvider =
    NotifierProvider<AssignmentQueryNotifier, AssignmentQuery>(
      AssignmentQueryNotifier.new,
    );

/// The spells loaded so far, and whether the server has more.
@immutable
class AssignmentList {
  const AssignmentList({
    required this.spells,
    required this.hasNext,
    required this.total,
    required this.nextPage,
    this.loadingMore = false,
    this.moreFailure,
  });

  final List<DriverAssignment> spells;
  final bool hasNext;
  final int total;
  final int nextPage;
  final bool loadingMore;
  final ApiException? moreFailure;

  bool get isEmpty => spells.isEmpty;

  AssignmentList copyWith({
    List<DriverAssignment>? spells,
    bool? hasNext,
    int? total,
    int? nextPage,
    bool? loadingMore,
    ApiException? moreFailure,
    bool clearFailure = false,
  }) {
    return AssignmentList(
      spells: spells ?? this.spells,
      hasNext: hasNext ?? this.hasNext,
      total: total ?? this.total,
      nextPage: nextPage ?? this.nextPage,
      loadingMore: loadingMore ?? this.loadingMore,
      moreFailure: clearFailure ? null : (moreFailure ?? this.moreFailure),
    );
  }
}

/// The fleet's assignment history.
///
/// The history itself is read-only: the backend has no endpoint that creates,
/// edits or deletes a spell, so a row here can only be read. What this
/// notifier offers besides reading is the two acts that *write* history -
/// handing a vehicle to a driver, and taking it back - and both of those go
/// through the vehicle, which is where the backend put them.
///
/// Both reload rather than patching a row: assigning closes one spell and
/// opens another, and the server stamps both moments, so what the new rows say
/// is its to decide.
class AssignmentListNotifier extends AsyncNotifier<AssignmentList> {
  static const int _pageSize = ApiConfig.defaultPageSize;

  @override
  Future<AssignmentList> build() async {
    final query = ref.watch(assignmentQueryProvider);
    final page = await _fetch(query, 0);
    return AssignmentList(
      spells: page.content,
      hasNext: page.hasNext,
      total: page.totalElements,
      nextPage: 1,
    );
  }

  Future<PageResponse<DriverAssignment>> _fetch(
    AssignmentQuery query,
    int page,
  ) {
    return ref
        .read(assignmentRepositoryProvider)
        .getAssignments(
          page: page,
          size: _pageSize,
          search: query.search,
          vehicleId: query.vehicleId,
          driverId: query.driverId,
          active: query.active,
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
    final query = ref.read(assignmentQueryProvider);

    try {
      final page = await _fetch(query, current.nextPage);
      final held = state.value ?? current;
      state = AsyncData(
        AssignmentList(
          spells: [...held.spells, ...page.content],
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

  /// Hands a vehicle to a driver, which opens a spell.
  ///
  /// If the vehicle was held by somebody else, the backend closes that spell
  /// first, so one act writes two rows. Handing it to the driver who already
  /// holds it writes nothing at all - the backend treats that as a no-op
  /// rather than cutting a continuous stretch of driving in two.
  Future<void> assign(int vehicleId, int driverId) async {
    await ref
        .read(vehicleRepositoryProvider)
        .assignDriver(vehicleId, driverId);
    _reloadEverythingThisChanged(vehicleId);
  }

  /// Takes a vehicle back, which closes its open spell.
  Future<void> release(int vehicleId) async {
    await ref.read(vehicleRepositoryProvider).unassignDriver(vehicleId);
    _reloadEverythingThisChanged(vehicleId);
  }

  /// One act, several readers. Assigning moves the vehicle's status and the
  /// driver's at once, so the lists showing either are stale too; they reload
  /// only if something is still listening to them.
  void _reloadEverythingThisChanged(int vehicleId) {
    ref.invalidate(vehicleListProvider);
    ref.invalidate(driverListProvider);
    ref.invalidate(vehicleOverviewProvider(vehicleId));
    ref.invalidateSelf();
  }

  void refresh() => ref.invalidateSelf();
}

final assignmentListProvider =
    AsyncNotifierProvider<AssignmentListNotifier, AssignmentList>(
      AssignmentListNotifier.new,
    );

/// One vehicle's spells, newest first.
///
/// By `vehicleId` on the fleet endpoint, because that is the only way the
/// backend offers: there is no `/vehicles/{id}/assignments`. A vehicle that
/// has been deleted therefore answers with an empty history rather than a 404,
/// its spells having gone with it.
final vehicleSpellsProvider = FutureProvider.autoDispose
    .family<PageResponse<DriverAssignment>, VehicleSpellsRef>((ref, request) {
      return ref.read(assignmentRepositoryProvider).getAssignments(
        vehicleId: request.vehicleId,
        size: request.size,
      );
    });

@immutable
class VehicleSpellsRef {
  const VehicleSpellsRef(
    this.vehicleId, {
    this.size = ApiConfig.defaultPageSize,
  });

  final int vehicleId;
  final int size;

  @override
  bool operator ==(Object other) =>
      other is VehicleSpellsRef &&
      other.vehicleId == vehicleId &&
      other.size == size;

  @override
  int get hashCode => Object.hash(vehicleId, size);
}
