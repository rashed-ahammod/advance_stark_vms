import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/config/api_config.dart';
import 'package:stark_vms_app/models/maintenance_record.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/maintenance_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/vehicle_providers.dart' show SortDir;
import 'package:stark_vms_app/repositories/api_exception.dart';
import 'package:stark_vms_app/repositories/session_store.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

/// One service as the backend sends it.
String recordJson(
  int id, {
  int vehicleId = 4,
  String type = 'OIL_CHANGE',
  String serviceDate = '2026-11-20',
  String? nextServiceDate = '2027-02-20',
  num? cost = 4500,
  int? odometer = 84000,
  String? workshop = 'Rahman Motors',
}) {
  return '''
{
  "id": $id, "vehicleId": $vehicleId, "vehicleNumber": "DHAKA-GA-$vehicleId",
  "serviceDate": "$serviceDate", "maintenanceType": "$type",
  "cost": ${cost ?? 'null'},
  "workshopName": ${workshop == null ? 'null' : '"$workshop"'},
  "workshopContact": "01710000000",
  "odometerReading": ${odometer ?? 'null'},
  "nextServiceDate": ${nextServiceDate == null ? 'null' : '"$nextServiceDate"'},
  "notes": null,
  "createdAt": "2026-11-20T09:00:00", "updatedAt": "2026-11-20T09:00:00"
}''';
}

String recordPageJson(
  Iterable<int> ids, {
  required bool hasNext,
  required int total,
}) {
  return '{"content":[${ids.map((id) => recordJson(id)).join(',')}],'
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
    container.listen(maintenanceListProvider, (_, _) {});
    return container;
  }

  group('the query', () {
    test('two identical queries are the same value, so nothing refetches', () {
      final first = MaintenanceQuery(
        maintenanceType: MaintenanceType.oilChange,
        from: DateTime(2026, 3, 1),
      );
      final second = MaintenanceQuery(
        maintenanceType: MaintenanceType.oilChange,
        from: DateTime(2026, 3, 1),
      );

      expect(first, second);
      expect(first.hashCode, second.hashCode);
    });

    test('the two ends of the date range count as one filter', () {
      final query = MaintenanceQuery(
        from: DateTime(2026, 3, 1),
        to: DateTime(2026, 6, 30),
      );

      // A reader thinks of it as one choice, so the count beside the rows
      // says one.
      expect(query.activeFilters, 1);
      expect(query.isNarrowed, isTrue);
    });

    test('a half-open range is allowed, as the backend allows it', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container
          .read(maintenanceQueryProvider.notifier)
          .setRange(from: DateTime(2026, 3, 1));

      final query = container.read(maintenanceQueryProvider);
      expect(query.from, DateTime(2026, 3, 1));
      expect(query.to, isNull);
      expect(query.activeFilters, 1);
    });

    test('clearing both ends clears the range', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(maintenanceQueryProvider.notifier)
        ..setRange(from: DateTime(2026, 3, 1), to: DateTime(2026, 6, 30));

      notifier.setRange();

      expect(container.read(maintenanceQueryProvider).from, isNull);
      expect(container.read(maintenanceQueryProvider).to, isNull);
    });

    test('clearing the filters keeps the chosen order', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(maintenanceQueryProvider.notifier)
        ..setSort('cost', SortDir.desc)
        ..setMaintenanceType(MaintenanceType.engineRepair)
        ..setVehicle(4)
        ..setRange(from: DateTime(2026, 1, 1));

      notifier.clearFilters();

      final query = container.read(maintenanceQueryProvider);
      expect(query.maintenanceType, isNull);
      expect(query.vehicleId, isNull);
      expect(query.from, isNull);
      expect(query.sortBy, 'cost');
      expect(query.sortDir, SortDir.desc);
    });

    test('an empty search box is no search at all', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(maintenanceQueryProvider.notifier);

      notifier.setSearch(' Rahman ');
      expect(container.read(maintenanceQueryProvider).search, 'Rahman');

      notifier.setSearch('   ');
      expect(container.read(maintenanceQueryProvider).search, isNull);
    });
  });

  group('what goes out on the wire', () {
    test('every filter is a query parameter, and nothing else is sent',
        () async {
      final container = await containerWith(
        (_) => jsonResponse(recordPageJson(const [1], hasNext: false, total: 1)),
      );

      container.read(maintenanceQueryProvider.notifier)
        ..setSearch('Rahman')
        ..setMaintenanceType(MaintenanceType.brakeService)
        ..setVehicle(4)
        ..setRange(from: DateTime(2026, 3, 1), to: DateTime(2026, 6, 30))
        ..setSort('cost', SortDir.desc);

      await container.read(maintenanceListProvider.future);

      expect(queryOf(adapter.lastRequest), {
        'page': 0,
        'size': ApiConfig.defaultPageSize,
        'search': 'Rahman',
        'maintenanceType': 'BRAKE_SERVICE',
        'vehicleId': 4,
        // Plain days: a DateTime on the wire would carry a time of day the
        // backend refuses.
        'from': '2026-03-01',
        'to': '2026-06-30',
        'sortBy': 'cost',
        'sortDir': 'desc',
      });
    });

    test('the fleet-wide list is read, not one vehicle at a time', () async {
      final container = await containerWith(
        (_) => jsonResponse(recordPageJson(const [1], hasNext: false, total: 1)),
      );

      await container.read(maintenanceListProvider.future);

      expect(adapter.lastRequest.path, '/maintenance');
    });

    test('an unchosen order sends no sort at all', () async {
      final container = await containerWith(
        (_) => jsonResponse(recordPageJson(const [1], hasNext: false, total: 1)),
      );

      await container.read(maintenanceListProvider.future);

      // The backend's own default is newest service first.
      expect(queryOf(adapter.lastRequest).containsKey('sortBy'), isFalse);
      expect(queryOf(adapter.lastRequest).containsKey('sortDir'), isFalse);
    });
  });

  group('paging', () {
    test('the next page is appended, and asked for by page', () async {
      final container = await containerWith((options) {
        final page = options.queryParameters['page'] as int;
        return jsonResponse(
          page == 0
              ? recordPageJson(
                  List.generate(ApiConfig.defaultPageSize, (i) => i + 1),
                  hasNext: true,
                  total: 21,
                )
              : recordPageJson(const [21], hasNext: false, total: 21),
        );
      });

      await container.read(maintenanceListProvider.future);
      await container.read(maintenanceListProvider.notifier).loadMore();

      final list = container.read(maintenanceListProvider).value!;
      expect(list.records, hasLength(21));
      expect(list.hasNext, isFalse);
      expect(adapter.requests.last.queryParameters['page'], 1);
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
          recordPageJson(
            List.generate(ApiConfig.defaultPageSize, (i) => i + 1),
            hasNext: true,
            total: 40,
          ),
        );
      });

      await container.read(maintenanceListProvider.future);
      await container.read(maintenanceListProvider.notifier).loadMore();

      final list = container.read(maintenanceListProvider).value!;
      expect(list.records, hasLength(ApiConfig.defaultPageSize));
      expect(list.moreFailure, isA<ApiException>());
      expect(list.hasNext, isTrue);
    });

    test('a changed filter starts again from the first page', () async {
      final container = await containerWith(
        (_) => jsonResponse(
          recordPageJson(
            List.generate(ApiConfig.defaultPageSize, (i) => i + 1),
            hasNext: true,
            total: 40,
          ),
        ),
      );

      await container.read(maintenanceListProvider.future);
      await container.read(maintenanceListProvider.notifier).loadMore();

      container
          .read(maintenanceQueryProvider.notifier)
          .setMaintenanceType(MaintenanceType.inspection);
      await container.read(maintenanceListProvider.future);

      expect(adapter.requests.last.queryParameters['page'], 0);
    });
  });

  group('recording a service', () {
    test('goes to the vehicle that was serviced, with the body the backend '
        'takes', () async {
      final container = await containerWith((options) {
        if (options.method == 'POST') {
          return jsonResponse(recordJson(9), statusCode: 201);
        }
        return jsonResponse(recordPageJson(const [1], hasNext: false, total: 1));
      });

      await container.read(maintenanceListProvider.future);

      await container.read(maintenanceListProvider.notifier).create(
        4,
        MaintenanceRecord(
          serviceDate: DateTime(2026, 11, 20),
          maintenanceType: MaintenanceType.oilChange,
          cost: 4500,
          workshopName: 'Rahman Motors',
          odometerReading: 84000,
          nextServiceDate: DateTime(2027, 2, 20),
        ),
      );

      final post = adapter.requests.firstWhere((r) => r.method == 'POST');
      // Scoped to the vehicle: there is no fleet-wide write.
      expect(post.path, '/vehicles/4/maintenance');

      final body = post.data as Map<String, dynamic>;
      expect(body['serviceDate'], '2026-11-20');
      expect(body['maintenanceType'], 'OIL_CHANGE');
      expect(body['cost'], 4500);
      expect(body['odometerReading'], 84000);
      expect(body['nextServiceDate'], '2027-02-20');
      // The vehicle is in the URL, so it is not in the body.
      expect(body.containsKey('vehicleId'), isFalse);
    });

    test('reloads the list rather than guessing where the service sorts',
        () async {
      final container = await containerWith((options) {
        if (options.method == 'POST') {
          return jsonResponse(recordJson(9), statusCode: 201);
        }
        return jsonResponse(recordPageJson(const [1], hasNext: false, total: 1));
      });

      await container.read(maintenanceListProvider.future);
      final before = adapter.requests.length;

      await container.read(maintenanceListProvider.notifier).create(
        4,
        MaintenanceRecord(
          serviceDate: DateTime(2026, 5, 1),
          maintenanceType: MaintenanceType.inspection,
        ),
      );
      await container.read(maintenanceListProvider.future);

      // The list is ordered by service date, and a slip typed in today can be
      // months old, so where it belongs is the server's to decide.
      expect(adapter.requests.length, greaterThan(before + 1));
      expect(adapter.requests.last.method, 'GET');
    });

    test('a next service before the service itself is refused in the '
        'backend\'s words', () async {
      final container = await containerWith((options) {
        if (options.method == 'POST') {
          return jsonResponse(
            '{"status":400,"error":"Bad Request","message":'
            '"Next service date must not be before the service date"}',
            statusCode: 400,
          );
        }
        return jsonResponse(recordPageJson(const [1], hasNext: false, total: 1));
      });

      await container.read(maintenanceListProvider.future);

      await expectLater(
        container.read(maintenanceListProvider.notifier).create(
          4,
          MaintenanceRecord(
            serviceDate: DateTime(2026, 11, 20),
            maintenanceType: MaintenanceType.oilChange,
            nextServiceDate: DateTime(2026, 1, 1),
          ),
        ),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            contains('must not be before the service date'),
          ),
        ),
      );
    });
  });

  group('correcting a service', () {
    test('sends the whole record back to the vehicle-scoped endpoint',
        () async {
      final container = await containerWith((options) {
        if (options.method == 'PUT') {
          return jsonResponse(recordJson(2, cost: 5200));
        }
        return jsonResponse(
          recordPageJson(const [1, 2, 3], hasNext: false, total: 3),
        );
      });

      final list = await container.read(maintenanceListProvider.future);
      final record = list.records[1];

      await container
          .read(maintenanceListProvider.notifier)
          .save(4, record.id!, record.copyWith(cost: 5200));

      final put = adapter.requests.firstWhere((r) => r.method == 'PUT');
      expect(put.path, '/vehicles/4/maintenance/2');
      final body = put.data as Map<String, dynamic>;
      expect(body['cost'], 5200);
      // The update endpoint takes a full record: a body with only the cost
      // would blank the date and the kind, which it requires.
      expect(body['serviceDate'], '2026-11-20');
      expect(body['maintenanceType'], 'OIL_CHANGE');
    });

    test('reloads, because the date or the odometer may have moved', () async {
      final container = await containerWith((options) {
        if (options.method == 'PUT') {
          return jsonResponse(recordJson(2, serviceDate: '2026-02-02'));
        }
        return jsonResponse(
          recordPageJson(const [1, 2, 3], hasNext: false, total: 3),
        );
      });

      final list = await container.read(maintenanceListProvider.future);
      final before = adapter.requests.length;

      await container.read(maintenanceListProvider.notifier).save(
        4,
        list.records[1].id!,
        list.records[1].copyWith(serviceDate: DateTime(2026, 2, 2)),
      );
      await container.read(maintenanceListProvider.future);

      expect(adapter.requests.length, greaterThan(before + 1));
    });
  });

  group('deleting a service', () {
    test('drops the row and the count, without a reload', () async {
      final container = await containerWith((options) {
        if (options.method == 'DELETE') {
          return emptyResponse();
        }
        return jsonResponse(
          recordPageJson(const [1, 2, 3], hasNext: false, total: 3),
        );
      });

      await container.read(maintenanceListProvider.future);
      final before = adapter.requests.length;

      await container.read(maintenanceListProvider.notifier).delete(4, 2);

      final list = container.read(maintenanceListProvider).value!;
      expect(list.records.map((r) => r.id), [1, 3]);
      expect(list.total, 2);
      // Nothing else changes: the odometer is not wound back, so there is
      // nothing to re-read.
      expect(adapter.requests, hasLength(before + 1));
      expect(
        adapter.requests.last.path,
        '/vehicles/4/maintenance/2',
      );
    });

    test('a record that is already gone keeps the list as it was', () async {
      final container = await containerWith((options) {
        if (options.method == 'DELETE') {
          return jsonResponse(
            '{"status":404,"error":"Not Found","message":'
            '"Maintenance record not found with id: 2"}',
            statusCode: 404,
          );
        }
        return jsonResponse(
          recordPageJson(const [1, 2, 3], hasNext: false, total: 3),
        );
      });

      await container.read(maintenanceListProvider.future);

      await expectLater(
        container.read(maintenanceListProvider.notifier).delete(4, 2),
        throwsA(isA<ApiException>()),
      );
      expect(
        container.read(maintenanceListProvider).value!.records,
        hasLength(3),
      );
    });
  });

  group("one vehicle's history", () {
    test('is read from the vehicle-scoped endpoint', () async {
      final container = await containerWith(
        (_) => jsonResponse(recordPageJson(const [1], hasNext: false, total: 1)),
      );
      const request = VehicleHistoryRef(4);
      container.listen(vehicleHistoryProvider(request), (_, _) {});

      await container.read(vehicleHistoryProvider(request).future);

      final scoped = adapter.requests.where(
        (r) => r.path == '/vehicles/4/maintenance',
      );
      expect(scoped, hasLength(1));
      // No sort asked for: the backend's own default is newest service first.
      expect(scoped.single.queryParameters.containsKey('sortBy'), isFalse);
    });
  });

  group('the cost', () {
    test('is read as a number however the backend spells it', () async {
      final container = await containerWith(
        (_) => jsonResponse(
          '{"content":[${recordJson(1, cost: 4500)},'
          '${recordJson(2, cost: null)}],'
          '"hasNext":false,"totalElements":2}',
        ),
      );

      final list = await container.read(maintenanceListProvider.future);

      // A money column comes back as a JSON number or a string depending on
      // the serialiser; the converter takes both, and null stays null rather
      // than becoming zero.
      expect(list.records.first.cost, 4500);
      expect(list.records.last.cost, isNull);
    });
  });
}
