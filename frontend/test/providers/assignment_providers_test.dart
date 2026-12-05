import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/config/api_config.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/assignment_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/vehicle_providers.dart' show SortDir;
import 'package:stark_vms_app/repositories/api_exception.dart';
import 'package:stark_vms_app/repositories/session_store.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

/// One spell as the backend sends it. `days` is the server's own count, so the
/// tests never work it out from the dates either.
String spellJson(
  int id, {
  int vehicleId = 4,
  int? driverId = 7,
  String driverName = 'Rahim Uddin',
  String assignedAt = '2026-11-01T09:00:00',
  String? releasedAt = '2026-11-21T17:00:00',
  int days = 20,
}) {
  return '''
{
  "id": $id, "vehicleId": $vehicleId, "vehicleNumber": "DHAKA-GA-$vehicleId",
  "driverId": ${driverId ?? 'null'}, "driverName": "$driverName",
  "assignedAt": "$assignedAt",
  "releasedAt": ${releasedAt == null ? 'null' : '"$releasedAt"'},
  "active": ${releasedAt == null}, "days": $days
}''';
}

String spellPageJson(
  Iterable<int> ids, {
  required bool hasNext,
  required int total,
}) {
  return '{"content":[${ids.map((id) => spellJson(id)).join(',')}],'
      '"hasNext":$hasNext,"totalElements":$total}';
}

const _vehicleJson = '''
{
  "id": 4, "vehicleNumber": "DHAKA-GA-4", "vehicleType": "TRUCK",
  "brand": "Tata", "model": "LPT", "status": "IN_USE",
  "driverId": 7, "driverName": "Rahim Uddin"
}''';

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
    container.listen(assignmentListProvider, (_, _) {});
    return container;
  }

  List<Map<String, dynamic>> listQueries() => [
    for (final request in adapter.requests)
      if (request.path == '/assignments') request.queryParameters,
  ];

  group('the query', () {
    test('two identical queries are the same value, so nothing refetches', () {
      final first = AssignmentQuery(
        active: true,
        from: DateTime(2026, 3, 1),
      );
      final second = AssignmentQuery(
        active: true,
        from: DateTime(2026, 3, 1),
      );

      expect(first, second);
      expect(first.hashCode, second.hashCode);
    });

    test('the two ends of the range count as one filter', () {
      final query = AssignmentQuery(
        from: DateTime(2026, 3, 1),
        to: DateTime(2026, 6, 30),
      );

      expect(query.activeFilters, 1);
      expect(query.isNarrowed, isTrue);
    });

    test('either end may be set without disturbing the other', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(assignmentQueryProvider.notifier)
        ..setFrom(DateTime(2026, 3, 1))
        ..setTo(DateTime(2026, 6, 30));

      // Unlike the maintenance list: the assignment endpoint places no
      // condition on the pair, so there is no refused combination to avoid
      // sending and no reason to make one end clear the other.
      notifier.setFrom(DateTime(2026, 4, 1));
      final query = container.read(assignmentQueryProvider);
      expect(query.from, DateTime(2026, 4, 1));
      expect(query.to, DateTime(2026, 6, 30));

      notifier.setFrom(null);
      expect(container.read(assignmentQueryProvider).from, isNull);
      expect(container.read(assignmentQueryProvider).to, DateTime(2026, 6, 30));
    });

    test('"any spell" is a third state, not a flag left off', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(assignmentQueryProvider.notifier)
        ..setActive(false);

      expect(container.read(assignmentQueryProvider).active, isFalse);
      expect(container.read(assignmentQueryProvider).activeFilters, 1);

      notifier.setActive(null);
      expect(container.read(assignmentQueryProvider).active, isNull);
      expect(container.read(assignmentQueryProvider).activeFilters, 0);
    });

    test('clearing the filters keeps the order the reader chose', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(assignmentQueryProvider.notifier)
        ..setSort('driverName', SortDir.asc)
        ..setSearch('rahim')
        ..setVehicle(4)
        ..setDriver(7)
        ..setActive(true)
        ..setFrom(DateTime(2026, 1, 1));

      expect(container.read(assignmentQueryProvider).activeFilters, 5);

      notifier.clearFilters();
      final query = container.read(assignmentQueryProvider);
      expect(query.isNarrowed, isFalse);
      expect(query.sortBy, 'driverName');
      expect(query.sortDir, SortDir.asc);
    });
  });

  group('reading the history', () {
    test('the first page asks with the server\'s own parameter names',
        () async {
      final container = await containerWith(
        (_) => jsonResponse(spellPageJson(const [1, 2], hasNext: false, total: 2)),
      );
      await container.read(assignmentListProvider.future);

      final query = listQueries().single;
      expect(query['page'], 0);
      expect(query['size'], ApiConfig.defaultPageSize);
      // Nothing was narrowed, so nothing is sent: an absent parameter does not
      // narrow anything at the backend either.
      expect(query.containsKey('search'), isFalse);
      expect(query.containsKey('active'), isFalse);
      expect(query.containsKey('vehicleId'), isFalse);
      expect(query.containsKey('driverId'), isFalse);
    });

    test('no order is asked for until one is chosen', () async {
      final container = await containerWith(
        (_) => jsonResponse(spellPageJson(const [1], hasNext: false, total: 1)),
      );
      await container.read(assignmentListProvider.future);

      // The backend's own default is newest spell first; sending it would be
      // this client restating a rule it does not own.
      expect(listQueries().single.containsKey('sortBy'), isFalse);
      expect(listQueries().single.containsKey('sortDir'), isFalse);
    });

    test('every filter travels, with the dates as plain days', () async {
      final container = await containerWith(
        (_) => jsonResponse(spellPageJson(const [1], hasNext: false, total: 1)),
      );
      await container.read(assignmentListProvider.future);

      container.read(assignmentQueryProvider.notifier)
        ..setSearch('  rahim  ')
        ..setVehicle(4)
        ..setDriver(7)
        ..setActive(true)
        ..setFrom(DateTime(2026, 3, 1))
        ..setTo(DateTime(2026, 6, 30))
        ..setSort('vehicleNumber', SortDir.asc);
      await container.read(assignmentListProvider.future);

      final query = listQueries().last;
      expect(query['search'], 'rahim');
      expect(query['vehicleId'], 4);
      expect(query['driverId'], 7);
      expect(query['active'], true);
      // Days, not timestamps: a DateTime handed to Dio would carry a time the
      // backend refuses.
      expect(query['from'], '2026-03-01');
      expect(query['to'], '2026-06-30');
      expect(query['sortBy'], 'vehicleNumber');
      expect(query['sortDir'], 'asc');
    });

    test('a range reading backwards is sent as asked, and answered empty',
        () async {
      final container = await containerWith((options) {
        final from = options.queryParameters['from'] as String?;
        final to = options.queryParameters['to'] as String?;
        final backwards = from != null && to != null && to.compareTo(from) < 0;
        return jsonResponse(
          backwards
              ? '{"content":[],"hasNext":false,"totalElements":0}'
              : spellPageJson(const [1], hasNext: false, total: 1),
        );
      });
      await container.read(assignmentListProvider.future);

      container.read(assignmentQueryProvider.notifier)
        ..setFrom(DateTime(2026, 6, 1))
        ..setTo(DateTime(2026, 1, 1));
      final list = await container.read(assignmentListProvider.future);

      // The backend validates no relation between the two bounds, so this is
      // an empty answer rather than a refusal - which is why the empty state
      // names the range.
      expect(list.spells, isEmpty);
      expect(list.total, 0);
    });

    test('the count is the server\'s total, not the rows loaded', () async {
      final container = await containerWith(
        (_) => jsonResponse(
          spellPageJson(const [1, 2, 3], hasNext: true, total: 410),
        ),
      );
      final list = await container.read(assignmentListProvider.future);

      expect(list.spells.length, 3);
      expect(list.total, 410);
      expect(list.hasNext, isTrue);
    });

    test('a spell whose driver is gone still reads, under the recorded name',
        () async {
      final container = await containerWith(
        (_) => jsonResponse(
          '{"content":[${spellJson(1, driverId: null, driverName: 'Karim Mia')}],'
          '"hasNext":false,"totalElements":1}',
        ),
      );
      final list = await container.read(assignmentListProvider.future);

      final spell = list.spells.single;
      expect(spell.driverId, isNull);
      expect(spell.driverName, 'Karim Mia');
    });

    test('an open spell has no release date and the server calls it active',
        () async {
      final container = await containerWith(
        (_) => jsonResponse(
          '{"content":[${spellJson(1, releasedAt: null, days: 12)}],'
          '"hasNext":false,"totalElements":1}',
        ),
      );
      final list = await container.read(assignmentListProvider.future);

      final spell = list.spells.single;
      expect(spell.releasedAt, isNull);
      expect(spell.active, isTrue);
      expect(spell.days, 12);
    });
  });

  group('paging', () {
    test('more rows are asked for by page and appended', () async {
      final container = await containerWith((options) {
        final page = options.queryParameters['page'] as int;
        return jsonResponse(
          page == 0
              ? spellPageJson(const [1, 2], hasNext: true, total: 4)
              : spellPageJson(const [3, 4], hasNext: false, total: 4),
        );
      });
      await container.read(assignmentListProvider.future);

      await container.read(assignmentListProvider.notifier).loadMore();

      final list = container.read(assignmentListProvider).value!;
      expect(list.spells.map((s) => s.id), [1, 2, 3, 4]);
      expect(list.hasNext, isFalse);
      expect(listQueries().last['page'], 1);
    });

    test('a failed next page keeps the rows already read', () async {
      final container = await containerWith((options) {
        if (options.queryParameters['page'] == 1) {
          return jsonResponse(
            '{"status":503,"error":"Service Unavailable",'
            '"message":"The next page could not be read"}',
            statusCode: 503,
          );
        }
        return jsonResponse(
          spellPageJson(const [1, 2], hasNext: true, total: 9),
        );
      });
      await container.read(assignmentListProvider.future);

      await container.read(assignmentListProvider.notifier).loadMore();

      final list = container.read(assignmentListProvider).value!;
      expect(list.spells.map((s) => s.id), [1, 2]);
      expect(list.moreFailure?.message, 'The next page could not be read');
      expect(list.loadingMore, isFalse);
    });

    test('asking for more when there is none makes no request', () async {
      final container = await containerWith(
        (_) => jsonResponse(spellPageJson(const [1], hasNext: false, total: 1)),
      );
      await container.read(assignmentListProvider.future);

      await container.read(assignmentListProvider.notifier).loadMore();

      expect(listQueries(), hasLength(1));
    });
  });

  group('writing history', () {
    test('handing a vehicle over goes through the vehicle, then reloads',
        () async {
      final container = await containerWith((options) {
        if (options.method == 'PUT') {
          return jsonResponse(_vehicleJson);
        }
        return jsonResponse(
          spellPageJson(const [1], hasNext: false, total: 1),
        );
      });
      await container.read(assignmentListProvider.future);

      await container.read(assignmentListProvider.notifier).assign(4, 7);
      await container.read(assignmentListProvider.future);

      final writes = [
        for (final request in adapter.requests)
          if (request.method != 'GET') request,
      ];
      // The assignment endpoint is read-only; the act lives on the vehicle.
      expect(writes.single.path, '/vehicles/4/driver/7');
      expect(writes.single.method, 'PUT');
      // Reloaded rather than patched: assigning closes one spell and opens
      // another, and the server stamps both moments.
      expect(listQueries(), hasLength(2));
    });

    test('taking a vehicle back goes through the vehicle, then reloads',
        () async {
      final container = await containerWith((options) {
        if (options.method == 'DELETE') {
          return jsonResponse(_vehicleJson);
        }
        return jsonResponse(
          spellPageJson(const [1], hasNext: false, total: 1),
        );
      });
      await container.read(assignmentListProvider.future);

      await container.read(assignmentListProvider.notifier).release(4);
      await container.read(assignmentListProvider.future);

      final writes = [
        for (final request in adapter.requests)
          if (request.method != 'GET') request,
      ];
      expect(writes.single.path, '/vehicles/4/driver');
      expect(writes.single.method, 'DELETE');
      expect(listQueries(), hasLength(2));
    });

    test('a refusal is raised as the server wrote it, and nothing reloads',
        () async {
      final container = await containerWith((options) {
        if (options.method == 'PUT') {
          return jsonResponse(
            '{"status":400,"error":"Bad Request",'
            '"message":"Driver 7 already holds vehicle DHAKA-GA-9"}',
            statusCode: 400,
          );
        }
        return jsonResponse(
          spellPageJson(const [1], hasNext: false, total: 1),
        );
      });
      await container.read(assignmentListProvider.future);

      await expectLater(
        container.read(assignmentListProvider.notifier).assign(4, 7),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            'Driver 7 already holds vehicle DHAKA-GA-9',
          ),
        ),
      );

      // Nothing changed, so nothing is re-read.
      expect(listQueries(), hasLength(1));
      expect(container.read(assignmentListProvider).value!.spells, hasLength(1));
    });
  });

  group('one vehicle\'s spells', () {
    test('are asked for by vehicleId, with no order of their own', () async {
      final container = await containerWith(
        (_) => jsonResponse(spellPageJson(const [1], hasNext: false, total: 1)),
      );
      container.listen(vehicleSpellsProvider(const VehicleSpellsRef(4)), (_, _) {});
      await container.read(
        vehicleSpellsProvider(const VehicleSpellsRef(4)).future,
      );

      final query = listQueries().firstWhere((q) => q['vehicleId'] == 4);
      expect(query['vehicleId'], 4);
      // The backend has no /vehicles/{id}/assignments, and its default order
      // is already newest first.
      expect(query.containsKey('sortBy'), isFalse);
    });

    test('the same vehicle and size is the same request', () {
      expect(
        const VehicleSpellsRef(4),
        const VehicleSpellsRef(4),
      );
      expect(
        const VehicleSpellsRef(4).hashCode,
        const VehicleSpellsRef(4).hashCode,
      );
      expect(const VehicleSpellsRef(4), isNot(const VehicleSpellsRef(5)));
    });
  });
}
