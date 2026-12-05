import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/config/api_config.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/vehicle_providers.dart';
import 'package:stark_vms_app/repositories/api_exception.dart';
import 'package:stark_vms_app/repositories/session_store.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

/// One vehicle as the backend sends it.
String vehicleJson(int id, {String? number, String status = 'AVAILABLE', int? driverId}) {
  return '''
{
  "id": $id, "vehicleNumber": "${number ?? 'DHAKA-GA-$id'}",
  "vehicleType": "TRUCK", "brand": "Toyota", "model": "Hiace",
  "manufacturingYear": 2019, "color": "White", "fuelType": "DIESEL",
  "seatingCapacity": 12, "currentOdometer": 84000,
  "hasPhoto": false, "photoUpdatedAt": null,
  "driverId": ${driverId ?? 'null'},
  "driverName": ${driverId == null ? 'null' : '"Rahim Uddin"'},
  "driverPhone": ${driverId == null ? 'null' : '"01710000000"'},
  "status": "$status",
  "createdAt": "2026-11-01T09:00:00", "updatedAt": "2026-12-01T09:00:00"
}''';
}

String pageJson(Iterable<int> ids, {required bool hasNext, required int total}) {
  return '{"content":[${ids.map((id) => vehicleJson(id)).join(',')}],'
      '"hasNext":$hasNext,"totalElements":$total}';
}

void main() {
  late HiveFixture hive;
  late RecordingAdapter adapter;

  setUp(() async {
    hive = await HiveFixture.create();
  });

  tearDown(() async {
    await hive.dispose();
  });

  Future<ProviderContainer> containerWith(
    ResponseBody Function(RequestOptions) responder,
  ) async {
    final sessionBox = await hive.open(SessionStore.boxName);
    adapter = RecordingAdapter(responder);

    final container = ProviderContainer(
      retry: retryOnlyWhenUnanswered,
      overrides: [
        sessionBoxProvider.overrideWithValue(sessionBox),
        dioProvider.overrideWith((ref) {
          final dio = createDioClient(
            readToken: () => null,
            onUnauthorized: () {},
          );
          dio.httpClientAdapter = adapter;
          return dio;
        }),
      ],
    );
    addTearDown(container.dispose);
    // Riverpod 3 disposes a provider nothing is listening to, which would
    // abandon the request the list has just started.
    container.listen(vehicleListProvider, (_, _) {});
    return container;
  }

  group('the query', () {
    test('two identical queries are the same value, so nothing refetches', () {
      const first = VehicleQuery(status: VehicleStatus.available, search: 'bus');
      const second = VehicleQuery(status: VehicleStatus.available, search: 'bus');

      // Value equality is the whole mechanism: the list provider watches this,
      // and re-choosing the status already chosen must not start a request.
      expect(first, second);
      expect(first.hashCode, second.hashCode);
    });

    test('a filter is cleared by null, not by a sentinel value', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(vehicleQueryProvider.notifier);

      notifier.setStatus(VehicleStatus.inUse);
      expect(container.read(vehicleQueryProvider).status, VehicleStatus.inUse);

      notifier.setStatus(null);
      expect(container.read(vehicleQueryProvider).status, isNull);
    });

    test('an empty search box is no search at all', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(vehicleQueryProvider.notifier);

      notifier.setSearch('  hiace ');
      expect(container.read(vehicleQueryProvider).search, 'hiace');

      notifier.setSearch('   ');
      expect(container.read(vehicleQueryProvider).search, isNull);
    });

    test('the filter count includes the search, and drives the empty state', () {
      const query = VehicleQuery(
        search: 'bus',
        status: VehicleStatus.available,
        assigned: true,
      );

      expect(query.activeFilters, 3);
      expect(query.isNarrowed, isTrue);
      expect(const VehicleQuery().isNarrowed, isFalse);
    });

    test('clearing the filters keeps the chosen order', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(vehicleQueryProvider.notifier);

      notifier.setSort('vehicleNumber', SortDir.asc);
      notifier.setStatus(VehicleStatus.inactive);
      notifier.clearFilters();

      final query = container.read(vehicleQueryProvider);
      expect(query.status, isNull);
      // Re-sorting the list while clearing the filters would read as a bug.
      expect(query.sortBy, 'vehicleNumber');
      expect(query.sortDir, SortDir.asc);
    });
  });

  group('what goes out on the wire', () {
    test('every filter is a query parameter, and nothing else is sent', () async {
      final container = await containerWith(
        (_) => jsonResponse(pageJson(const [1], hasNext: false, total: 1)),
      );

      container.read(vehicleQueryProvider.notifier)
        ..setSearch('hiace')
        ..setStatus(VehicleStatus.inUse)
        ..setVehicleType(VehicleType.microbus)
        ..setFuelType(FuelType.diesel)
        ..setAssigned(true)
        ..setSort('vehicleNumber', SortDir.asc);

      await container.read(vehicleListProvider.future);

      expect(queryOf(adapter.lastRequest), {
        'page': 0,
        'size': ApiConfig.defaultPageSize,
        'search': 'hiace',
        'status': 'IN_USE',
        'vehicleType': 'MICROBUS',
        'fuelType': 'DIESEL',
        'assigned': true,
        'sortBy': 'vehicleNumber',
        'sortDir': 'asc',
      });
    });

    test('an unchosen order sends no sort at all', () async {
      final container = await containerWith(
        (_) => jsonResponse(pageJson(const [1], hasNext: false, total: 1)),
      );

      await container.read(vehicleListProvider.future);

      // The backend applies its own default. Copying that default into the
      // client is how a list ends up sorted differently from the server's own.
      expect(queryOf(adapter.lastRequest).containsKey('sortBy'), isFalse);
      expect(queryOf(adapter.lastRequest).containsKey('sortDir'), isFalse);
    });
  });

  group('paging', () {
    test('the next page is appended, and the page index follows the rows',
        () async {
      final container = await containerWith((options) {
        final page = options.queryParameters['page'] as int;
        return jsonResponse(
          page == 0
              ? pageJson(
                  List.generate(ApiConfig.defaultPageSize, (i) => i + 1),
                  hasNext: true,
                  total: 25,
                )
              : pageJson(const [21, 22, 23, 24, 25], hasNext: false, total: 25),
        );
      });

      final first = await container.read(vehicleListProvider.future);
      expect(first.vehicles, hasLength(ApiConfig.defaultPageSize));
      expect(first.hasNext, isTrue);

      await container.read(vehicleListProvider.notifier).loadMore();
      final grown = container.read(vehicleListProvider).value!;

      expect(grown.vehicles, hasLength(25));
      expect(grown.hasNext, isFalse);
      expect(adapter.requests.last.queryParameters['page'], 1);
      // The rows already read stay where they were.
      expect(grown.vehicles.first.id, 1);
      expect(grown.vehicles.last.id, 25);
    });

    test('asking for more when there is no more does not ask', () async {
      final container = await containerWith(
        (_) => jsonResponse(pageJson(const [1], hasNext: false, total: 1)),
      );

      await container.read(vehicleListProvider.future);
      final before = adapter.requests.length;

      await container.read(vehicleListProvider.notifier).loadMore();

      expect(adapter.requests, hasLength(before));
    });

    test('a failed next page keeps the rows already read', () async {
      final container = await containerWith((options) {
        if (options.queryParameters['page'] == 1) {
          return jsonResponse(
            '{"status":500,"error":"Internal Server Error",'
            '"message":"Something broke"}',
            statusCode: 500,
          );
        }
        return jsonResponse(
          pageJson(
            List.generate(ApiConfig.defaultPageSize, (i) => i + 1),
            hasNext: true,
            total: 40,
          ),
        );
      });

      await container.read(vehicleListProvider.future);
      await container.read(vehicleListProvider.notifier).loadMore();

      final list = container.read(vehicleListProvider).value!;
      // The twenty rows that did arrive are still good; only the tail failed.
      expect(list.vehicles, hasLength(ApiConfig.defaultPageSize));
      expect(list.moreFailure, isA<ApiException>());
      expect(list.hasNext, isTrue);
      expect(list.loadingMore, isFalse);
    });

    test('a changed filter starts again from the first page', () async {
      final container = await containerWith(
        (_) => jsonResponse(
          pageJson(
            List.generate(ApiConfig.defaultPageSize, (i) => i + 1),
            hasNext: true,
            total: 40,
          ),
        ),
      );

      await container.read(vehicleListProvider.future);
      await container.read(vehicleListProvider.notifier).loadMore();

      container.read(vehicleQueryProvider.notifier).setStatus(
        VehicleStatus.maintenance,
      );
      await container.read(vehicleListProvider.future);

      // Page three of the old filter has nothing to do with the new one.
      expect(adapter.requests.last.queryParameters['page'], 0);
      expect(
        container.read(vehicleListProvider).value!.vehicles,
        hasLength(ApiConfig.defaultPageSize),
      );
    });
  });

  group('a change to one vehicle', () {
    test('repaints its own row when the list cannot have moved', () async {
      final container = await containerWith((options) {
        if (options.method == 'PUT') {
          return jsonResponse(vehicleJson(2, status: 'MAINTENANCE'));
        }
        return jsonResponse(pageJson(const [1, 2, 3], hasNext: false, total: 3));
      });

      await container.read(vehicleListProvider.future);
      final listRequests = adapter.requests.length;

      await container
          .read(vehicleListProvider.notifier)
          .changeStatus(2, VehicleStatus.maintenance);

      final list = container.read(vehicleListProvider).value!;
      expect(list.vehicles[1].status, VehicleStatus.maintenance);
      expect(list.vehicles, hasLength(3));
      // One request for the change, and no reload behind it.
      expect(adapter.requests, hasLength(listRequests + 1));
    });

    test('reloads the list when the filter it is under could exclude it',
        () async {
      final container = await containerWith((options) {
        if (options.method == 'PUT') {
          return jsonResponse(vehicleJson(2, status: 'MAINTENANCE'));
        }
        return jsonResponse(pageJson(const [1, 2, 3], hasNext: false, total: 3));
      });

      container.read(vehicleQueryProvider.notifier).setStatus(
        VehicleStatus.available,
      );
      await container.read(vehicleListProvider.future);
      final before = adapter.requests.length;

      await container
          .read(vehicleListProvider.notifier)
          .changeStatus(2, VehicleStatus.maintenance);
      await container.read(vehicleListProvider.future);

      // A vehicle that has just gone into maintenance does not belong in a
      // list filtered to the available ones.
      expect(adapter.requests.length, greaterThan(before + 1));
      expect(adapter.requests.last.method, 'GET');
    });

    test('reloads when the list is sorted by the field that changed', () async {
      final container = await containerWith((options) {
        if (options.method == 'PUT') {
          return jsonResponse(vehicleJson(2, status: 'MAINTENANCE'));
        }
        return jsonResponse(pageJson(const [1, 2, 3], hasNext: false, total: 3));
      });

      container.read(vehicleQueryProvider.notifier).setSort('status', SortDir.asc);
      await container.read(vehicleListProvider.future);
      final before = adapter.requests.length;

      await container
          .read(vehicleListProvider.notifier)
          .changeStatus(2, VehicleStatus.maintenance);
      await container.read(vehicleListProvider.future);

      expect(adapter.requests.length, greaterThan(before + 1));
    });

    test('a delete drops the row and the count, without a reload', () async {
      final container = await containerWith((options) {
        if (options.method == 'DELETE') {
          return emptyResponse();
        }
        return jsonResponse(pageJson(const [1, 2, 3], hasNext: false, total: 3));
      });

      await container.read(vehicleListProvider.future);
      final before = adapter.requests.length;

      await container.read(vehicleListProvider.notifier).delete(2);

      final list = container.read(vehicleListProvider).value!;
      expect(list.vehicles.map((v) => v.id), [1, 3]);
      // The server's own total, less the row it has just deleted.
      expect(list.total, 2);
      expect(adapter.requests, hasLength(before + 1));
    });

    test('a refused change is thrown with the backend\'s own sentence',
        () async {
      final container = await containerWith((options) {
        if (options.method == 'PUT') {
          return jsonResponse(
            '{"status":400,"error":"Bad Request","message":'
            '"A vehicle cannot be set to IN_USE without an assigned driver"}',
            statusCode: 400,
          );
        }
        return jsonResponse(pageJson(const [1], hasNext: false, total: 1));
      });

      await container.read(vehicleListProvider.future);

      await expectLater(
        container
            .read(vehicleListProvider.notifier)
            .changeStatus(1, VehicleStatus.inUse),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            contains('without an assigned driver'),
          ),
        ),
      );
      // And the row is untouched: nothing changed on the server.
      expect(
        container.read(vehicleListProvider).value!.vehicles.single.status,
        VehicleStatus.available,
      );
    });
  });

  group('the allowed moves', () {
    test('come from the backend, not from a table in the client', () async {
      final container = await containerWith((options) {
        if (options.path.endsWith('/status')) {
          return jsonResponse('''
{
  "vehicleId": 1, "vehicleNumber": "DHAKA-GA-1", "status": "AVAILABLE",
  "allowedTransitions": ["IN_USE", "MAINTENANCE"],
  "driverAssigned": false
}''');
        }
        return jsonResponse(pageJson(const [1], hasNext: false, total: 1));
      });

      container.listen(vehicleStatusInfoProvider(1), (_, _) {});
      final info = await container.read(vehicleStatusInfoProvider(1).future);

      expect(info.allowedTransitions, [
        VehicleStatus.inUse,
        VehicleStatus.maintenance,
      ]);
      // The flag the sheet uses to hold "In use" shut with a reason on it,
      // rather than sending a move the backend will refuse.
      expect(info.driverAssigned, isFalse);
    });
  });
}
