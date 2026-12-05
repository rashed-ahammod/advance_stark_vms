import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/config/api_config.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/models/expiry_status.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/driver_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/vehicle_providers.dart' show SortDir;
import 'package:stark_vms_app/repositories/api_exception.dart';
import 'package:stark_vms_app/repositories/session_store.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

/// One driver as the backend sends them.
String driverJson(
  int id, {
  String? name,
  String status = 'ACTIVE',
  String licence = 'VALID',
  int? daysLeft = 300,
  String? expiry = '2027-10-01',
}) {
  return '''
{
  "id": $id, "fullName": "${name ?? 'Rahim Uddin $id'}",
  "phone": "0171000${id.toString().padLeft(4, '0')}",
  "licenceNumber": "DL-$id",
  "licenceExpiryDate": ${expiry == null ? 'null' : '"$expiry"'},
  "licenceExpiryStatus": "$licence",
  "daysUntilLicenceExpiry": ${daysLeft ?? 'null'},
  "nationalId": "19900000000$id", "dateOfBirth": "1990-02-11",
  "email": "rahim$id@example.com", "address": "Mirpur, Dhaka",
  "joiningDate": "2021-03-01",
  "hasPhoto": false, "photoUpdatedAt": null,
  "status": "$status",
  "createdAt": "2026-11-01T09:00:00", "updatedAt": "2026-12-01T09:00:00"
}''';
}

String driverPageJson(
  Iterable<int> ids, {
  required bool hasNext,
  required int total,
}) {
  return '{"content":[${ids.map((id) => driverJson(id)).join(',')}],'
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
    container.listen(driverListProvider, (_, _) {});
    return container;
  }

  group('the query', () {
    test('two identical queries are the same value, so nothing refetches', () {
      const first = DriverQuery(
        status: DriverStatus.active,
        licenceExpiryStatus: DocumentExpiryStatus.expired,
      );
      const second = DriverQuery(
        status: DriverStatus.active,
        licenceExpiryStatus: DocumentExpiryStatus.expired,
      );

      expect(first, second);
      expect(first.hashCode, second.hashCode);
    });

    test('the filter count includes the search, and drives the empty state', () {
      const query = DriverQuery(
        search: 'rahim',
        status: DriverStatus.active,
        licenceExpiryStatus: DocumentExpiryStatus.expiringSoon,
        assigned: false,
      );

      expect(query.activeFilters, 4);
      expect(query.isNarrowed, isTrue);
      expect(const DriverQuery().isNarrowed, isFalse);
    });

    test('an empty search box is no search at all', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(driverQueryProvider.notifier);

      notifier.setSearch(' rahim  ');
      expect(container.read(driverQueryProvider).search, 'rahim');

      notifier.setSearch('   ');
      expect(container.read(driverQueryProvider).search, isNull);
    });

    test('clearing the filters keeps the chosen order', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(driverQueryProvider.notifier)
        ..setSort('fullName', SortDir.asc)
        ..setLicenceExpiryStatus(DocumentExpiryStatus.expired)
        ..setAssigned(false);

      notifier.clearFilters();

      final query = container.read(driverQueryProvider);
      expect(query.licenceExpiryStatus, isNull);
      expect(query.assigned, isNull);
      expect(query.sortBy, 'fullName');
      expect(query.sortDir, SortDir.asc);
    });
  });

  group('what goes out on the wire', () {
    test('every filter is a query parameter, and nothing else is sent',
        () async {
      final container = await containerWith(
        (_) => jsonResponse(driverPageJson(const [1], hasNext: false, total: 1)),
      );

      container.read(driverQueryProvider.notifier)
        ..setSearch('rahim')
        ..setStatus(DriverStatus.onLeave)
        ..setLicenceExpiryStatus(DocumentExpiryStatus.expiringSoon)
        ..setAssigned(false)
        ..setSort('licenceExpiryDate', SortDir.asc);

      await container.read(driverListProvider.future);

      expect(queryOf(adapter.lastRequest), {
        'page': 0,
        'size': ApiConfig.defaultPageSize,
        'search': 'rahim',
        'status': 'ON_LEAVE',
        'licenceExpiryStatus': 'EXPIRING_SOON',
        'assigned': false,
        'sortBy': 'licenceExpiryDate',
        'sortDir': 'asc',
      });
    });

    test('an unchosen order sends no sort at all', () async {
      final container = await containerWith(
        (_) => jsonResponse(driverPageJson(const [1], hasNext: false, total: 1)),
      );

      await container.read(driverListProvider.future);

      expect(queryOf(adapter.lastRequest).containsKey('sortBy'), isFalse);
      expect(queryOf(adapter.lastRequest).containsKey('sortDir'), isFalse);
    });
  });

  group('paging', () {
    test('the next page is appended, and the page index follows the pages',
        () async {
      final container = await containerWith((options) {
        final page = options.queryParameters['page'] as int;
        return jsonResponse(
          page == 0
              ? driverPageJson(
                  List.generate(ApiConfig.defaultPageSize, (i) => i + 1),
                  hasNext: true,
                  total: 23,
                )
              : driverPageJson(const [21, 22, 23], hasNext: false, total: 23),
        );
      });

      final first = await container.read(driverListProvider.future);
      expect(first.drivers, hasLength(ApiConfig.defaultPageSize));

      await container.read(driverListProvider.notifier).loadMore();
      final grown = container.read(driverListProvider).value!;

      expect(grown.drivers, hasLength(23));
      expect(grown.hasNext, isFalse);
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
          driverPageJson(
            List.generate(ApiConfig.defaultPageSize, (i) => i + 1),
            hasNext: true,
            total: 40,
          ),
        );
      });

      await container.read(driverListProvider.future);
      await container.read(driverListProvider.notifier).loadMore();

      final list = container.read(driverListProvider).value!;
      expect(list.drivers, hasLength(ApiConfig.defaultPageSize));
      expect(list.moreFailure, isA<ApiException>());
      expect(list.hasNext, isTrue);
      expect(list.loadingMore, isFalse);
    });

    test('a changed filter starts again from the first page', () async {
      final container = await containerWith(
        (_) => jsonResponse(
          driverPageJson(
            List.generate(ApiConfig.defaultPageSize, (i) => i + 1),
            hasNext: true,
            total: 40,
          ),
        ),
      );

      await container.read(driverListProvider.future);
      await container.read(driverListProvider.notifier).loadMore();

      container
          .read(driverQueryProvider.notifier)
          .setStatus(DriverStatus.suspended);
      await container.read(driverListProvider.future);

      expect(adapter.requests.last.queryParameters['page'], 0);
    });
  });

  group('a change to one driver', () {
    test('repaints its own row when the list cannot have moved', () async {
      final container = await containerWith((options) {
        if (options.method == 'PUT') {
          return jsonResponse(driverJson(2, status: 'SUSPENDED'));
        }
        return jsonResponse(
          driverPageJson(const [1, 2, 3], hasNext: false, total: 3),
        );
      });

      final list = await container.read(driverListProvider.future);
      final before = adapter.requests.length;

      await container
          .read(driverListProvider.notifier)
          .changeStatus(list.drivers[1], DriverStatus.suspended);

      final after = container.read(driverListProvider).value!;
      expect(after.drivers[1].status, DriverStatus.suspended);
      expect(after.drivers, hasLength(3));
      expect(adapter.requests, hasLength(before + 1));
    });

    test('reloads the list when the filter it is under could exclude it',
        () async {
      final container = await containerWith((options) {
        if (options.method == 'PUT') {
          return jsonResponse(driverJson(2, status: 'SUSPENDED'));
        }
        return jsonResponse(
          driverPageJson(const [1, 2, 3], hasNext: false, total: 3),
        );
      });

      container.read(driverQueryProvider.notifier).setStatus(DriverStatus.active);
      final list = await container.read(driverListProvider.future);
      final before = adapter.requests.length;

      await container
          .read(driverListProvider.notifier)
          .changeStatus(list.drivers[1], DriverStatus.suspended);
      await container.read(driverListProvider.future);

      // A suspended driver does not belong in a list filtered to the active
      // ones, and the count above the rows would be wrong too.
      expect(adapter.requests.length, greaterThan(before + 1));
      expect(adapter.requests.last.method, 'GET');
    });

    test('a status change sends the whole driver back, not just the status',
        () async {
      final container = await containerWith((options) {
        if (options.method == 'PUT') {
          return jsonResponse(driverJson(1, status: 'ON_LEAVE'));
        }
        return jsonResponse(
          driverPageJson(const [1], hasNext: false, total: 1),
        );
      });

      final list = await container.read(driverListProvider.future);
      await container
          .read(driverListProvider.notifier)
          .changeStatus(list.drivers.first, DriverStatus.onLeave);

      final body = adapter.requests.last.data as Map<String, dynamic>;
      // The update endpoint takes a full driver: a body carrying only the
      // status would blank the name and the licence the server already holds.
      expect(body['status'], 'ON_LEAVE');
      expect(body['fullName'], 'Rahim Uddin 1');
      expect(body['licenceNumber'], 'DL-1');
    });

    test('a delete drops the row and the count, without a reload', () async {
      final container = await containerWith((options) {
        if (options.method == 'DELETE') {
          return emptyResponse();
        }
        return jsonResponse(
          driverPageJson(const [1, 2, 3], hasNext: false, total: 3),
        );
      });

      await container.read(driverListProvider.future);
      final before = adapter.requests.length;

      await container.read(driverListProvider.notifier).delete(2);

      final list = container.read(driverListProvider).value!;
      expect(list.drivers.map((d) => d.id), [1, 3]);
      expect(list.total, 2);
      expect(adapter.requests, hasLength(before + 1));
    });

    test("a refused delete is thrown with the backend's own sentence",
        () async {
      final container = await containerWith((options) {
        if (options.method == 'DELETE') {
          return jsonResponse(
            '{"status":409,"error":"Conflict","message":'
            '"Driver is currently assigned to vehicle DHAKA-GA-11-2222"}',
            statusCode: 409,
          );
        }
        return jsonResponse(
          driverPageJson(const [1], hasNext: false, total: 1),
        );
      });

      await container.read(driverListProvider.future);

      await expectLater(
        container.read(driverListProvider.notifier).delete(1),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            contains('DHAKA-GA-11-2222'),
          ),
        ),
      );
      // The row is still there: the server refused, so the list did not lie.
      expect(container.read(driverListProvider).value!.drivers, hasLength(1));
    });
  });

  group("one driver's own page", () {
    test('the vehicle endpoint answering 204 is read as "holds none", not as '
        'a failure', () async {
      final container = await containerWith((options) {
        if (options.path.endsWith('/vehicle')) {
          return emptyResponse(statusCode: 204);
        }
        return jsonResponse(driverJson(7));
      });
      container.listen(driverVehicleProvider(7), (_, _) {});

      expect(await container.read(driverVehicleProvider(7).future), isNull);
    });

    test('the spells are asked for newest first', () async {
      final container = await containerWith(
        (_) => jsonResponse('{"content":[],"hasNext":false,"totalElements":0}'),
      );
      container.listen(driverSpellsProvider(7), (_, _) {});

      await container.read(driverSpellsProvider(7).future);

      final query = queryOf(adapter.lastRequest);
      expect(query['driverId'], 7);
      expect(query['sortBy'], 'assignedAt');
      expect(query['sortDir'], 'desc');
    });
  });
}
