import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/models/maintenance_record.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/maintenance_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';
import 'package:stark_vms_app/screens/maintenance_screen.dart';
import 'package:stark_vms_app/widgets/empty_state.dart';
import 'package:stark_vms_app/widgets/error_view.dart';
import 'package:stark_vms_app/widgets/loading_skeletons.dart';
import 'package:stark_vms_app/widgets/maintenance_row.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

/// The sortable fields the backend reports for services, with one it reports
/// that this screen has no wording for.
const _metaBody = '''
{
  "enums": {
    "vehicleType": ["CAR"], "fuelType": ["PETROL"],
    "vehicleStatus": ["AVAILABLE"], "driverStatus": ["ACTIVE"],
    "documentType": ["INSURANCE"], "maintenanceType": ["OIL_CHANGE"],
    "expiryStatus": ["VALID"], "alertType": ["DOCUMENT_EXPIRED"],
    "alertSeverity": ["CRITICAL"]
  },
  "vehicleStatusTransitions": {"AVAILABLE": ["IN_USE"]},
  "lists": {
    "vehicles": {"sortableFields":["id"],"defaultSortBy":"id","defaultSortDir":"desc"},
    "drivers": {"sortableFields":["id"],"defaultSortBy":"id","defaultSortDir":"desc"},
    "documents": {"sortableFields":["expiryDate"],"defaultSortBy":"expiryDate","defaultSortDir":"asc"},
    "maintenance": {
      "sortableFields": ["serviceDate", "cost", "vehicleNumber", "unheardOf"],
      "defaultSortBy": "serviceDate", "defaultSortDir": "desc"
    },
    "assignments": {"sortableFields":["assignedAt"],"defaultSortBy":"assignedAt","defaultSortDir":"desc"}
  },
  "limits": {
    "maxPageSize": 100, "defaultPageSize": 20,
    "maxDocumentSizeBytes": 5242880, "maxDocumentSize": "5 MB",
    "allowedDocumentContentTypes": ["application/pdf"],
    "maxPhotoSizeBytes": 2097152, "maxPhotoSize": "2 MB",
    "allowedPhotoContentTypes": ["image/jpeg"],
    "maxExportRows": 10000, "documentExpiryWarningDays": 30
  }
}
''';

String recordJson(int id) {
  return '''
{
  "id": $id, "vehicleId": 4, "vehicleNumber": "DHAKA-GA-4",
  "serviceDate": "2026-11-20", "maintenanceType": "OIL_CHANGE",
  "cost": 4500, "workshopName": "Rahman Motors",
  "workshopContact": "01710000000", "odometerReading": 84000,
  "nextServiceDate": "2027-02-20", "notes": null,
  "createdAt": "2026-11-20T09:00:00", "updatedAt": "2026-11-20T09:00:00"
}''';
}

String pageJson(Iterable<int> ids, {bool hasNext = false, int? total}) {
  return '{"content":[${ids.map(recordJson).join(',')}],'
      '"hasNext":$hasNext,"totalElements":${total ?? ids.length}}';
}

void main() {
  late HiveFixture hive;
  late Box<dynamic> sessionBox;
  late Box<dynamic> prefsBox;
  late RecordingAdapter adapter;

  setUp(() async {
    hive = await HiveFixture.create();
    sessionBox = await hive.open(SessionStore.boxName);
    prefsBox = await hive.open(PrefsStore.boxName);
  });

  tearDown(() async {
    await hive.dispose();
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  List<Map<String, dynamic>> listQueries() => [
    for (final request in adapter.requests)
      if (request.path == '/maintenance' && request.method == 'GET')
        request.queryParameters,
  ];

  Future<ProviderContainer> pumpList(
    WidgetTester tester, {
    ResponseBody Function(RequestOptions)? records,
    Size size = const Size(1400, 1000),
  }) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = size;
    view.devicePixelRatio = 1;

    adapter = RecordingAdapter((options) {
      if (options.path.contains('/meta')) {
        return jsonResponse(_metaBody);
      }
      return (records ?? (_) => jsonResponse(pageJson(const [1, 2, 3])))(
        options,
      );
    });

    await tester.pumpWidget(
      ProviderScope(
        retry: retryOnlyWhenUnanswered,
        overrides: [
          sessionBoxProvider.overrideWithValue(sessionBox),
          prefsBoxProvider.overrideWithValue(prefsBox),
          dioProvider.overrideWith((ref) {
            final dio = createDioClient(
              readToken: () => ref.read(sessionStoreProvider).token,
              onUnauthorized: () => ref.read(sessionStoreProvider).clear(),
            );
            dio.httpClientAdapter = adapter;
            return dio;
          }),
        ],
        child: ShadApp(
          theme: AppTheme.light(),
          home: const MaintenanceScreen(),
        ),
      ),
    );
    await tester.pump();
    return ProviderScope.containerOf(
      tester.element(find.byType(MaintenanceScreen)),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 120));
    });
    await tester.pump();
    await tester.pumpAndSettle(const Duration(milliseconds: 20));
  }

  group('while it loads', () {
    testWidgets('it shows the shape of a list, not a spinner', (tester) async {
      await pumpList(tester);

      expect(find.byType(ListSkeleton), findsOneWidget);
      expect(find.text('Loading the services'), findsOneWidget);

      await settle(tester);
    });
  });

  group('the count above the list', () {
    testWidgets("is the server's total, not the number of rows loaded", (
      tester,
    ) async {
      await pumpList(
        tester,
        records: (_) => jsonResponse(
          pageJson(List.generate(20, (i) => i + 1), hasNext: true, total: 410),
        ),
      );
      await settle(tester);

      expect(find.text('410 services'), findsOneWidget);
    });

    testWidgets('counts one service in the singular', (tester) async {
      await pumpList(
        tester,
        records: (_) => jsonResponse(pageJson(const [1], total: 1)),
      );
      await settle(tester);

      expect(find.text('1 service'), findsOneWidget);
    });

    testWidgets('a date range counts as one filter, not two', (tester) async {
      final container = await pumpList(
        tester,
        records: (_) => jsonResponse(pageJson(const [1], total: 6)),
      );
      await settle(tester);

      container.read(maintenanceQueryProvider.notifier).setRange(
        from: DateTime(2026, 3, 1),
        to: DateTime(2026, 6, 30),
      );
      await settle(tester);

      expect(find.text('6 services match this filter'), findsOneWidget);
    });
  });

  group('the toolbar', () {
    testWidgets('every control it offers is a query parameter', (tester) async {
      final container = await pumpList(tester);
      await settle(tester);

      container.read(maintenanceQueryProvider.notifier)
        ..setMaintenanceType(MaintenanceType.brakeService)
        ..setVehicle(4)
        ..setRange(from: DateTime(2026, 3, 1), to: DateTime(2026, 6, 30));
      await settle(tester);

      expect(listQueries().last['maintenanceType'], 'BRAKE_SERVICE');
      expect(listQueries().last['vehicleId'], 4);
      expect(listQueries().last['from'], '2026-03-01');
      expect(listQueries().last['to'], '2026-06-30');
    });

    testWidgets('a range with only one end is sent as it is', (tester) async {
      final container = await pumpList(tester);
      await settle(tester);

      container
          .read(maintenanceQueryProvider.notifier)
          .setRange(from: DateTime(2026, 3, 1));
      await settle(tester);

      // The backend allows a half-open range, so the client does not invent
      // the other end.
      expect(listQueries().last['from'], '2026-03-01');
      expect(listQueries().last.containsKey('to'), isFalse);
    });

    testWidgets('the sort offers the fields the backend reports, and nothing '
        'else', (tester) async {
      await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Sort: Service date'));
      await tester.pumpAndSettle();

      expect(find.text('Cost'), findsOneWidget);
      expect(find.text('Vehicle'), findsOneWidget);
      // Reported but unworded here: offered under the server's own name.
      expect(find.text('unheardOf'), findsOneWidget);
      // Sortable on the backend, but not in this meta response.
      expect(find.text('Odometer'), findsNothing);
    });

    testWidgets('the default order is the backend\'s: newest service first', (
      tester,
    ) async {
      await pumpList(tester);
      await settle(tester);

      expect(listQueries().first.containsKey('sortBy'), isFalse);
      expect(find.text('Sort: Service date'), findsOneWidget);
      expect(find.byIcon(LucideIcons.arrowDown), findsOneWidget);
    });

    testWidgets('choosing a field sorts on the server', (tester) async {
      await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Sort: Service date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cost'));
      await settle(tester);

      expect(listQueries().last['sortBy'], 'cost');
      expect(listQueries().last['sortDir'], 'desc');
    });

    testWidgets('there is no overdue filter, because the server has none', (
      tester,
    ) async {
      await pumpList(tester);
      await settle(tester);

      // Whether a service is due is a fact about a vehicle's newest record;
      // a filter invented here would disagree with the dashboard.
      expect(find.text('Overdue'), findsNothing);
      expect(find.text('Due soon'), findsNothing);
    });

    testWidgets('a list narrowed to one vehicle offers the way back out', (
      tester,
    ) async {
      final container = await pumpList(tester);
      await settle(tester);

      container.read(maintenanceQueryProvider.notifier).setVehicle(4);
      await settle(tester);

      await tester.tap(find.text('All vehicles'));
      await settle(tester);

      expect(container.read(maintenanceQueryProvider).vehicleId, isNull);
    });

    testWidgets('clearing the filters says how many it is clearing', (
      tester,
    ) async {
      final container = await pumpList(tester);
      await settle(tester);

      container.read(maintenanceQueryProvider.notifier)
        ..setMaintenanceType(MaintenanceType.inspection)
        ..setRange(from: DateTime(2026, 1, 1));
      await settle(tester);

      expect(find.text('Clear 2 filters'), findsOneWidget);

      await tester.tap(find.text('Clear 2 filters'));
      await settle(tester);

      expect(container.read(maintenanceQueryProvider).isNarrowed, isFalse);
    });
  });

  group('when there is nothing to show', () {
    testWidgets('an empty history invites a first service', (tester) async {
      await pumpList(tester, records: (_) => jsonResponse(pageJson(const [])));
      await settle(tester);

      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('No services yet'), findsOneWidget);
    });

    testWidgets('a filter that matches nothing blames the range first', (
      tester,
    ) async {
      final container = await pumpList(
        tester,
        records: (options) => jsonResponse(
          pageJson(
            options.queryParameters.containsKey('from')
                ? const []
                : const [1, 2],
          ),
        ),
      );
      await settle(tester);

      container
          .read(maintenanceQueryProvider.notifier)
          .setRange(from: DateTime(2030, 1, 1));
      await settle(tester);

      expect(find.text('No service matches'), findsOneWidget);
      expect(
        find.textContaining('narrow date range is the usual reason'),
        findsOneWidget,
      );

      await tester.tap(find.text('Clear filters'));
      await settle(tester);

      expect(find.byType(MaintenanceRow), findsNWidgets(2));
    });
  });

  group('when the list cannot be loaded', () {
    testWidgets("it says the server's own sentence, and offers a retry", (
      tester,
    ) async {
      var attempts = 0;
      await pumpList(
        tester,
        records: (_) {
          attempts++;
          if (attempts == 1) {
            return jsonResponse(
              '{"status":500,"error":"Internal Server Error",'
              '"message":"The services could not be read"}',
              statusCode: 500,
            );
          }
          return jsonResponse(pageJson(const [1, 2]));
        },
      );
      await settle(tester);

      expect(find.byType(ErrorView), findsOneWidget);
      expect(find.text('The services could not be read'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await settle(tester);

      expect(find.byType(MaintenanceRow), findsNWidgets(2));
    });

    testWidgets('a range the backend refuses is said in its own words', (
      tester,
    ) async {
      await pumpList(
        tester,
        records: (options) {
          if (options.queryParameters.containsKey('to')) {
            return jsonResponse(
              '{"status":400,"error":"Bad Request",'
              '"message":"\'to\' must not be before \'from\'"}',
              statusCode: 400,
            );
          }
          return jsonResponse(pageJson(const [1]));
        },
      );
      await settle(tester);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaintenanceScreen)),
      );
      container.read(maintenanceQueryProvider.notifier).setRange(
        from: DateTime(2026, 6, 1),
        to: DateTime(2026, 1, 1),
      );
      await settle(tester);

      expect(find.textContaining('must not be before'), findsOneWidget);
    });
  });

  group('paging', () {
    testWidgets('a short list has no tail at all', (tester) async {
      await pumpList(tester);
      await settle(tester);

      expect(find.text('Load more'), findsNothing);
      expect(find.byType(MaintenanceRow), findsNWidgets(3));
    });

    testWidgets('more rows are asked for by page, and appended', (
      tester,
    ) async {
      await pumpList(
        tester,
        records: (options) {
          final page = options.queryParameters['page'] as int;
          return jsonResponse(
            page == 0
                ? pageJson(const [1, 2, 3], hasNext: true, total: 5)
                : pageJson(const [4, 5], total: 5),
          );
        },
      );
      await settle(tester);

      await tester.tap(find.text('Load more'));
      await settle(tester);

      expect(listQueries().last['page'], 1);
      expect(find.byType(MaintenanceRow), findsNWidgets(5));
    });

    testWidgets('a failed next page keeps the rows already read', (
      tester,
    ) async {
      await pumpList(
        tester,
        records: (options) {
          if (options.queryParameters['page'] == 1) {
            return jsonResponse(
              '{"status":503,"error":"Service Unavailable",'
              '"message":"The next page could not be read"}',
              statusCode: 503,
            );
          }
          return jsonResponse(
            pageJson(const [1, 2, 3], hasNext: true, total: 9),
          );
        },
      );
      await settle(tester);

      await tester.tap(find.text('Load more'));
      await settle(tester);

      expect(find.byType(MaintenanceRow), findsNWidgets(3));
      expect(find.text('The next page could not be read'), findsOneWidget);
    });
  });

  group('recording a service', () {
    testWidgets('starts by asking which vehicle was serviced', (tester) async {
      await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Record service').first);
      await settle(tester);

      // A service has no fleet-wide home: it belongs to one vehicle.
      expect(find.text('Which vehicle was serviced?'), findsOneWidget);
    });
  });

  testWidgets('the whole screen fits a phone', (tester) async {
    await pumpList(tester, size: const Size(390, 844));
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(MaintenanceRow), findsNWidgets(3));
  });
}
