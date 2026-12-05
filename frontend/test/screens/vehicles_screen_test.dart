import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/providers/vehicle_providers.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';
import 'package:stark_vms_app/screens/vehicle_overview_screen.dart';
import 'package:stark_vms_app/screens/vehicles_screen.dart';
import 'package:stark_vms_app/widgets/empty_state.dart';
import 'package:stark_vms_app/widgets/error_view.dart';
import 'package:stark_vms_app/widgets/loading_skeletons.dart';
import 'package:stark_vms_app/widgets/vehicle_row.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

/// The sortable fields the backend reports for vehicles, trimmed to the ones
/// this screen's wording is tested on.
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
    "vehicles": {
      "sortableFields": ["id", "vehicleNumber", "currentOdometer", "unheardOf"],
      "defaultSortBy": "id", "defaultSortDir": "desc"
    },
    "drivers": {"sortableFields":["id"],"defaultSortBy":"id","defaultSortDir":"desc"},
    "documents": {"sortableFields":["expiryDate"],"defaultSortBy":"expiryDate","defaultSortDir":"asc"},
    "maintenance": {"sortableFields":["serviceDate"],"defaultSortBy":"serviceDate","defaultSortDir":"desc"},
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

/// Enough of an overview for the detail pane to render; the overview screen
/// has its own tests for what is in it.
const _overviewBody = '''
{
  "asOf": "2026-12-05",
  "vehicle": {
    "id": 2, "vehicleNumber": "DHAKA-GA-2", "vehicleType": "TRUCK",
    "brand": "Toyota", "model": "Hiace", "manufacturingYear": 2019,
    "color": "White", "fuelType": "DIESEL", "seatingCapacity": 12,
    "currentOdometer": 84000, "hasPhoto": false, "photoUpdatedAt": null,
    "driverId": null, "driverName": null, "driverPhone": null,
    "status": "AVAILABLE", "createdAt": null, "updatedAt": null
  },
  "driver": null,
  "documents": {
    "total": 0, "expired": 0, "expiringSoon": 0, "valid": 0, "noExpiry": 0,
    "archived": 0, "warningDays": 30, "nextToExpire": null
  },
  "maintenance": {
    "totalRecords": 0, "totalCost": null, "lastService": null,
    "nextServiceDate": null, "daysUntilNextService": null
  },
  "assignments": {"total": 0, "current": null},
  "alerts": []
}
''';

String vehicleJson(int id) {
  return '''
{
  "id": $id, "vehicleNumber": "DHAKA-GA-$id", "vehicleType": "TRUCK",
  "brand": "Toyota", "model": "Hiace", "manufacturingYear": 2019,
  "color": "White", "fuelType": "DIESEL", "seatingCapacity": 12,
  "currentOdometer": 84000, "hasPhoto": false, "photoUpdatedAt": null,
  "driverId": null, "driverName": null, "driverPhone": null,
  "status": "AVAILABLE",
  "createdAt": "2026-11-01T09:00:00", "updatedAt": "2026-12-01T09:00:00"
}''';
}

String pageJson(Iterable<int> ids, {bool hasNext = false, int? total}) {
  return '{"content":[${ids.map(vehicleJson).join(',')}],'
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

  /// The list requests that went out, in order, so a test can say what the
  /// server was asked for rather than only what was drawn.
  List<Map<String, dynamic>> listQueries() => [
    for (final request in adapter.requests)
      if (request.path.contains('/vehicles') && request.method == 'GET')
        request.queryParameters,
  ];

  Future<ProviderContainer> pumpList(
    WidgetTester tester, {
    ResponseBody Function(RequestOptions)? vehicles,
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
      if (options.path.contains('/overview')) {
        return jsonResponse(_overviewBody);
      }
      return (vehicles ?? (_) => jsonResponse(pageJson(const [1, 2, 3])))(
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
        child: ShadApp(theme: AppTheme.light(), home: const VehiclesScreen()),
      ),
    );
    await tester.pump();
    return ProviderScope.containerOf(
      tester.element(find.byType(VehiclesScreen)),
    );
  }

  /// The requests are real round trips, so real time has to pass.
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
      expect(find.text('Loading the fleet'), findsOneWidget);

      await settle(tester);
    });
  });

  group('the count above the list', () {
    testWidgets('is the server\'s total, not the number of rows loaded', (
      tester,
    ) async {
      await pumpList(
        tester,
        vehicles: (_) => jsonResponse(
          pageJson(List.generate(20, (i) => i + 1), hasNext: true, total: 180),
        ),
      );
      await settle(tester);

      // Twenty rows are on screen; the fleet is 180, and saying "20" would
      // make a paged list look like a small fleet.
      expect(find.text('180 vehicles'), findsOneWidget);
    });

    testWidgets('says that a filter is narrowing it', (tester) async {
      final container = await pumpList(
        tester,
        vehicles: (_) => jsonResponse(pageJson(const [1], total: 4)),
      );
      await settle(tester);

      container.read(vehicleQueryProvider.notifier).setStatus(
        VehicleStatus.inUse,
      );
      await settle(tester);

      expect(find.text('4 vehicles match this filter'), findsOneWidget);
    });

    testWidgets('one vehicle is not "1 vehicles"', (tester) async {
      await pumpList(
        tester,
        vehicles: (_) => jsonResponse(pageJson(const [1], total: 1)),
      );
      await settle(tester);

      expect(find.text('1 vehicle'), findsOneWidget);
    });
  });

  group('the rows', () {
    testWidgets('are the ones the server sent, in the order it sent them', (
      tester,
    ) async {
      await pumpList(tester);
      await settle(tester);

      expect(find.byType(VehicleRow), findsNWidgets(3));
      expect(find.text('DHAKA-GA-1'), findsOneWidget);
      expect(find.text('DHAKA-GA-3'), findsOneWidget);
    });
  });

  group('an empty list', () {
    testWidgets('on a fresh fleet invites the first vehicle', (tester) async {
      await pumpList(
        tester,
        vehicles: (_) => jsonResponse(pageJson(const [])),
      );
      await settle(tester);

      expect(find.text('No vehicles yet'), findsOneWidget);
      expect(find.widgetWithText(EmptyState, 'No vehicles yet'), findsOneWidget);
    });

    testWidgets('under a filter says it is the filter, and offers a way out', (
      tester,
    ) async {
      final container = await pumpList(
        tester,
        vehicles: (_) => jsonResponse(pageJson(const [])),
      );
      await settle(tester);

      container.read(vehicleQueryProvider.notifier).setSearch('nothing');
      await settle(tester);

      // Two quite different facts - an empty fleet and a filter that matches
      // nothing - and one wording for both would mislead on one of them.
      expect(find.text('No vehicle matches'), findsOneWidget);
      expect(find.text('Clear filters'), findsOneWidget);

      await tester.tap(find.text('Clear filters'));
      await settle(tester);

      expect(find.text('No vehicles yet'), findsOneWidget);
    });
  });

  group('when the list fails', () {
    testWidgets('it says what the server said, and offers a retry', (
      tester,
    ) async {
      var attempts = 0;
      await pumpList(
        tester,
        vehicles: (_) {
          attempts++;
          return jsonResponse(
            '{"status":500,"error":"Internal Server Error",'
            '"message":"Something broke on our side"}',
            statusCode: 500,
          );
        },
      );
      await settle(tester);

      expect(find.byType(ErrorView), findsOneWidget);
      expect(find.textContaining('Something broke on our side'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await settle(tester);

      expect(attempts, greaterThan(1));
    });
  });

  group('paging', () {
    testWidgets('the next page arrives as the end comes into view', (
      tester,
    ) async {
      await pumpList(
        tester,
        vehicles: (options) {
          final page = options.queryParameters['page'] as int;
          return jsonResponse(
            page == 0
                ? pageJson(
                    List.generate(20, (i) => i + 1),
                    hasNext: true,
                    total: 22,
                  )
                : pageJson(const [21, 22], total: 22),
          );
        },
        size: const Size(1400, 700),
      );
      await settle(tester);
      expect(find.byType(VehicleRow), findsWidgets);

      await tester.drag(find.byType(ListView), const Offset(0, -2000));
      await settle(tester);

      // Fetched without the reader having to ask, and appended rather than
      // replacing what they were reading.
      expect(listQueries().last['page'], 1);
      expect(find.text('DHAKA-GA-22'), findsOneWidget);
    });

    testWidgets('a list too short to scroll still offers the next page', (
      tester,
    ) async {
      await pumpList(
        tester,
        vehicles: (options) {
          final page = options.queryParameters['page'] as int;
          return jsonResponse(
            page == 0
                ? pageJson(const [1, 2], hasNext: true, total: 4)
                : pageJson(const [3, 4], total: 4),
          );
        },
      );
      await settle(tester);

      // The scroll listener never fires in a window nothing scrolls in, so
      // the button is what makes the rest reachable - by keyboard too.
      await tester.tap(find.text('Load more'));
      await settle(tester);

      expect(listQueries().last['page'], 1);
      expect(find.text('Load more'), findsNothing);
      expect(find.byType(VehicleRow), findsNWidgets(4));
    });
  });

  group('the sort control', () {
    testWidgets('offers the fields the backend reports, and nothing else', (
      tester,
    ) async {
      await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Sort: Recently added'));
      await tester.pumpAndSettle();

      // From `GET /api/meta`, which reports the backend's own SORTABLE_FIELDS.
      expect(find.text('Vehicle number'), findsOneWidget);
      expect(find.text('Odometer'), findsOneWidget);
      // A field the server reports that this screen has no wording for is
      // still offered under its own name rather than hidden.
      expect(find.text('unheardOf'), findsOneWidget);
      // And one it does not report is not invented here.
      expect(find.text('Seats'), findsNothing);
    });

    testWidgets('choosing a field sends it, with the direction', (
      tester,
    ) async {
      await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Sort: Recently added'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vehicle number'));
      await settle(tester);

      expect(listQueries().last['sortBy'], 'vehicleNumber');
      expect(listQueries().last['sortDir'], 'desc');
    });

    testWidgets('the direction button turns the list around', (tester) async {
      await pumpList(tester);
      await settle(tester);

      await tester.tap(find.byIcon(LucideIcons.arrowDown));
      await settle(tester);

      expect(listQueries().last['sortDir'], 'asc');
      expect(listQueries().last['sortBy'], 'id');
      expect(find.byIcon(LucideIcons.arrowUp), findsOneWidget);
    });
  });

  group('the filters', () {
    testWidgets('each one becomes a query parameter', (tester) async {
      await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Any status'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('In maintenance').last);
      await settle(tester);

      expect(listQueries().last['status'], 'MAINTENANCE');
      // Nothing is filtered in the app: the page comes back from the server
      // already narrowed, which is why the count can be trusted.
      expect(listQueries().last['page'], 0);
    });

    testWidgets('a clear button appears, counts the filters, and clears them', (
      tester,
    ) async {
      await pumpList(tester);
      await settle(tester);

      expect(find.textContaining('Clear 1 filter'), findsNothing);

      await tester.tap(find.text('Any type'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Truck').last);
      await settle(tester);

      expect(find.text('Clear 1 filter'), findsOneWidget);

      await tester.tap(find.text('Clear 1 filter'));
      await settle(tester);

      expect(listQueries().last.containsKey('vehicleType'), isFalse);
      expect(find.textContaining('Clear 1 filter'), findsNothing);
    });

    testWidgets('the driver filter asks the server, both ways round', (
      tester,
    ) async {
      await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Driver: any'));
      await tester.pumpAndSettle();
      // By the option, not by its text: "No driver" also appears on every
      // unassigned row behind the popover.
      await tester.tap(find.widgetWithText(ShadOption<bool>, 'Nobody assigned'));
      await settle(tester);

      expect(listQueries().last['assigned'], false);
    });
  });

  group('on a phone', () {
    testWidgets('the whole toolbar is still reachable', (tester) async {
      await pumpList(tester, size: const Size(390, 844));
      await settle(tester);

      // Wrapped, not scrolled sideways: a filter the reader cannot see is a
      // filter they will not know is on.
      expect(tester.takeException(), isNull);
      expect(find.text('Any status'), findsOneWidget);
      expect(find.byType(VehicleRow), findsNWidgets(3));
    });
  });

  group('opening a vehicle', () {
    testWidgets('shows it beside the list where there is room', (tester) async {
      await pumpList(tester, size: const Size(1500, 1000));
      await settle(tester);
      expect(find.byType(DetailPane), findsNothing);

      await tester.tap(find.text('DHAKA-GA-2'));
      await settle(tester);

      // The list stays: on a wide window, reading one vehicle should not cost
      // the place the reader had in the fleet.
      expect(find.byType(DetailPane), findsOneWidget);
      expect(find.byType(VehicleRow), findsNWidgets(3));
      expect(
        adapter.requests.where((r) => r.path.contains('/overview')),
        hasLength(1),
      );
    });

    testWidgets('marks the row the pane is showing', (tester) async {
      await pumpList(tester, size: const Size(1500, 1000));
      await settle(tester);

      await tester.tap(find.text('DHAKA-GA-2'));
      await settle(tester);

      final selected = tester
          .widgetList<VehicleRow>(find.byType(VehicleRow))
          .where((row) => row.selected);
      expect(selected, hasLength(1));
      expect(selected.single.vehicle.id, 2);
    });

    testWidgets('closing the pane gives the width back to the list', (
      tester,
    ) async {
      await pumpList(tester, size: const Size(1500, 1000));
      await settle(tester);

      await tester.tap(find.text('DHAKA-GA-2'));
      await settle(tester);
      await tester.tap(find.text('Close'));
      await settle(tester);

      expect(find.byType(DetailPane), findsNothing);
    });

    testWidgets('on a narrower window it is a page of its own', (tester) async {
      await pumpList(tester, size: const Size(900, 1000));
      await settle(tester);

      await tester.tap(find.text('DHAKA-GA-2'));
      await settle(tester);

      // No room for two readable columns, so the vehicle gets the window and
      // the back control the reader expects.
      expect(find.byType(DetailPane), findsNothing);
      expect(find.byType(VehicleOverviewScreen), findsOneWidget);
      expect(find.byType(VehicleRow), findsNothing);
    });

    testWidgets('on a phone too, and it comes back to the list', (
      tester,
    ) async {
      await pumpList(tester, size: const Size(390, 844));
      await settle(tester);

      await tester.tap(find.text('DHAKA-GA-2'));
      await settle(tester);
      expect(find.byType(VehicleOverviewScreen), findsOneWidget);

      await tester.tap(find.text('Close'));
      await settle(tester);

      expect(find.byType(VehicleOverviewScreen), findsNothing);
      expect(find.byType(VehicleRow), findsNWidgets(3));
    });
  });
}
