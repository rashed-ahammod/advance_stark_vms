import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/api_config.dart';
import '../models/driver.dart';
import '../models/driver_assignment.dart';
import '../models/expiry_status.dart';
import '../models/page_response.dart';
import '../models/vehicle.dart';
import '../repositories/api_exception.dart';
import 'api_providers.dart';
import 'vehicle_providers.dart' show SortDir;

/// What the driver list is asking the server for.
///
/// Every field is a query parameter, for the same reason as the vehicle list:
/// the rows on screen are one page of a larger set, and a filter applied here
/// would hide the matches on page two while the count above the list - the
/// server's `totalElements` for this very query - went on counting them.
@immutable
class DriverQuery {
  const DriverQuery({
    this.search,
    this.status,
    this.licenceExpiryStatus,
    this.assigned,
    this.sortBy,
    this.sortDir,
  });

  final String? search;
  final DriverStatus? status;

  /// The licence's own expiry state. A licence is a dated paper like any
  /// other, and the backend classifies it with the same rule and the same
  /// warning window as a vehicle's papers - which is why this filter exists
  /// at all and is not something the client works out.
  final DocumentExpiryStatus? licenceExpiryStatus;

  /// True for drivers who hold a vehicle, false for those who do not, null
  /// for either.
  final bool? assigned;

  final String? sortBy;
  final SortDir? sortDir;

  int get activeFilters => [
    search,
    status,
    licenceExpiryStatus,
    assigned,
  ].where((value) => value != null).length;

  bool get isNarrowed => activeFilters > 0;

  DriverQuery copyWith({
    String? search,
    bool clearSearch = false,
    DriverStatus? status,
    bool clearStatus = false,
    DocumentExpiryStatus? licenceExpiryStatus,
    bool clearLicence = false,
    bool? assigned,
    bool clearAssigned = false,
    String? sortBy,
    SortDir? sortDir,
  }) {
    return DriverQuery(
      search: clearSearch ? null : (search ?? this.search),
      status: clearStatus ? null : (status ?? this.status),
      licenceExpiryStatus: clearLicence
          ? null
          : (licenceExpiryStatus ?? this.licenceExpiryStatus),
      assigned: clearAssigned ? null : (assigned ?? this.assigned),
      sortBy: sortBy ?? this.sortBy,
      sortDir: sortDir ?? this.sortDir,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DriverQuery &&
      other.search == search &&
      other.status == status &&
      other.licenceExpiryStatus == licenceExpiryStatus &&
      other.assigned == assigned &&
      other.sortBy == sortBy &&
      other.sortDir == sortDir;

  @override
  int get hashCode => Object.hash(
    search,
    status,
    licenceExpiryStatus,
    assigned,
    sortBy,
    sortDir,
  );
}

class DriverQueryNotifier extends Notifier<DriverQuery> {
  @override
  DriverQuery build() => const DriverQuery();

  void setSearch(String? text) {
    final trimmed = text?.trim();
    state = (trimmed == null || trimmed.isEmpty)
        ? state.copyWith(clearSearch: true)
        : state.copyWith(search: trimmed);
  }

  void setStatus(DriverStatus? status) {
    state = status == null
        ? state.copyWith(clearStatus: true)
        : state.copyWith(status: status);
  }

  void setLicenceExpiryStatus(DocumentExpiryStatus? status) {
    state = status == null
        ? state.copyWith(clearLicence: true)
        : state.copyWith(licenceExpiryStatus: status);
  }

  void setAssigned(bool? assigned) {
    state = assigned == null
        ? state.copyWith(clearAssigned: true)
        : state.copyWith(assigned: assigned);
  }

  void setSort(String field, SortDir direction) {
    state = state.copyWith(sortBy: field, sortDir: direction);
  }

  void clearFilters() {
    state = DriverQuery(sortBy: state.sortBy, sortDir: state.sortDir);
  }
}

final driverQueryProvider = NotifierProvider<DriverQueryNotifier, DriverQuery>(
  DriverQueryNotifier.new,
);

/// The rows loaded so far, and whether the server has more.
@immutable
class DriverList {
  const DriverList({
    required this.drivers,
    required this.hasNext,
    required this.total,
    required this.nextPage,
    this.loadingMore = false,
    this.moreFailure,
  });

  final List<Driver> drivers;
  final bool hasNext;
  final int total;

  /// Counted rather than derived from the rows held; see [VehicleList] for why
  /// dividing by the page size is not the same thing.
  final int nextPage;

  final bool loadingMore;
  final ApiException? moreFailure;

  bool get isEmpty => drivers.isEmpty;

  DriverList copyWith({
    List<Driver>? drivers,
    bool? hasNext,
    int? total,
    int? nextPage,
    bool? loadingMore,
    ApiException? moreFailure,
    bool clearFailure = false,
  }) {
    return DriverList(
      drivers: drivers ?? this.drivers,
      hasNext: hasNext ?? this.hasNext,
      total: total ?? this.total,
      nextPage: nextPage ?? this.nextPage,
      loadingMore: loadingMore ?? this.loadingMore,
      moreFailure: clearFailure ? null : (moreFailure ?? this.moreFailure),
    );
  }
}

/// The list itself, and every change a driver's row can make.
class DriverListNotifier extends AsyncNotifier<DriverList> {
  static const int _pageSize = ApiConfig.defaultPageSize;

  @override
  Future<DriverList> build() async {
    final query = ref.watch(driverQueryProvider);
    final page = await _fetch(query, 0);
    return DriverList(
      drivers: page.content,
      hasNext: page.hasNext,
      total: page.totalElements,
      nextPage: 1,
    );
  }

  Future<PageResponse<Driver>> _fetch(DriverQuery query, int page) {
    return ref
        .read(driverRepositoryProvider)
        .getDrivers(
          page: page,
          size: _pageSize,
          search: query.search,
          status: query.status,
          licenceExpiryStatus: query.licenceExpiryStatus,
          assigned: query.assigned,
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
    final query = ref.read(driverQueryProvider);

    try {
      final page = await _fetch(query, current.nextPage);
      final held = state.value ?? current;
      state = AsyncData(
        DriverList(
          drivers: [...held.drivers, ...page.content],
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

  /// Puts a changed driver back in the list: in place when the query cannot
  /// have been affected, and a full reload when it can. A driver who has just
  /// been suspended does not belong in a list filtered to the active ones.
  void _replace(Driver updated, {required List<String> touched}) {
    final query = ref.read(driverQueryProvider);
    final filtered =
        (touched.contains('status') && query.status != null) ||
        (touched.contains('licenceExpiryDate') &&
            query.licenceExpiryStatus != null);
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
        drivers: [
          for (final driver in current.drivers)
            driver.id == updated.id ? updated : driver,
        ],
      ),
    );
  }

  /// A driver's status is written through the ordinary update, because the
  /// backend has no separate endpoint for it and no transition table either:
  /// unlike a vehicle, a driver may go from any state to any other. Which is
  /// why this sends the whole driver back with one field changed, rather than
  /// asking the server what moves are allowed.
  Future<Driver> changeStatus(Driver driver, DriverStatus status) async {
    final saved = await ref
        .read(driverRepositoryProvider)
        .update(driver.id!, driver.copyWith(status: status));
    _replace(saved, touched: const ['status']);
    return saved;
  }

  /// Refused while the driver holds a vehicle, in the backend's own words:
  /// deleting them would leave that vehicle pointing at nobody. Their spells
  /// in the history survive, with the recorded name kept.
  Future<void> delete(int id) async {
    await ref.read(driverRepositoryProvider).delete(id);
    final current = state.value;
    if (current == null) {
      return;
    }
    state = AsyncData(
      current.copyWith(
        drivers: [
          for (final driver in current.drivers)
            if (driver.id != id) driver,
        ],
        total: (current.total - 1).clamp(0, current.total),
      ),
    );
  }

  Future<Driver> create(Driver driver) async {
    final created = await ref.read(driverRepositoryProvider).create(driver);
    ref.invalidateSelf();
    return created;
  }

  Future<Driver> save(int id, Driver driver) async {
    final saved = await ref.read(driverRepositoryProvider).update(id, driver);
    ref.invalidateSelf();
    return saved;
  }

  void refresh() => ref.invalidateSelf();
}

final driverListProvider = AsyncNotifierProvider<DriverListNotifier, DriverList>(
  DriverListNotifier.new,
);

/// Which driver the detail pane is showing. Null when none is open.
class SelectedDriverNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void open(int id) {
    if (state != id) {
      state = id;
    }
  }

  void close() {
    if (state != null) {
      state = null;
    }
  }
}

final selectedDriverProvider = NotifierProvider<SelectedDriverNotifier, int?>(
  SelectedDriverNotifier.new,
);

/// One driver, for their own page.
///
/// There is no overview endpoint for a driver, so the page asks for the three
/// things it shows rather than pretending one request covers them: the
/// driver, the vehicle they hold, and their spells. Each is shown as it
/// arrives, and a failure in one does not take the others down.
final driverProvider = FutureProvider.autoDispose.family<Driver, int>((
  ref,
  id,
) {
  return ref.watch(driverRepositoryProvider).getDriver(id);
});

/// The vehicle this driver holds, or null for nobody.
///
/// Null is an answer, not a failure: the endpoint returns `204 No Content`
/// when the driver holds nothing, which a client can tell apart from a driver
/// who does not exist without reading an error body.
final driverVehicleProvider = FutureProvider.autoDispose
    .family<Vehicle?, int>((ref, id) {
      return ref.watch(driverRepositoryProvider).getAssignedVehicle(id);
    });

/// This driver's spells, newest first - the open one included.
final driverSpellsProvider = FutureProvider.autoDispose
    .family<PageResponse<DriverAssignment>, int>((ref, id) {
      return ref.watch(assignmentRepositoryProvider).getAssignments(
        driverId: id,
        sortBy: 'assignedAt',
        sortDir: SortDir.desc.wire,
      );
    });

/// Reloads everything one driver's page shows.
extension DriverPageRefresh on WidgetRef {
  void refreshDriver(int id) {
    invalidate(driverProvider(id));
    invalidate(driverVehicleProvider(id));
    invalidate(driverSpellsProvider(id));
  }
}
