import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/models/expiry_status.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/driver_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';
import 'package:stark_vms_app/screens/driver_detail_screen.dart';
import 'package:stark_vms_app/screens/drivers_screen.dart';
import 'package:stark_vms_app/widgets/driver_row.dart';
import 'package:stark_vms_app/widgets/empty_state.dart';
import 'package:stark_vms_app/widgets/error_view.dart';
import 'package:stark_vms_app/widgets/loading_skeletons.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

/// The sortable fields the backend reports for drivers, with one it reports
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
    "drivers": {
      "sortableFields": ["id", "fullName", "licenceExpiryDate", "unheardOf"],
      "defaultSortBy": "id", "defaultSortDir": "desc"
    },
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

String driverJson(int id) {
  return '''
{
  "id": $id, "fullName": "Rahim Uddin $id",
  "phone": "0171000${id.toString().padLeft(4, '0')}",
  "licenceNumber": "DL-$id",
  "licenceExpiryDate": "2027-10-01", "licenceExpiryStatus": "VALID",
  "daysUntilLicenceExpiry": 300,
  "nationalId": "199000000$id", "dateOfBirth": "1990-02-11",
  "email": "rahim$id@example.com", "address": "Mirpur, Dhaka",
  "joiningDate": "2021-03-01",
  "hasPhoto": false, "photoUpdatedAt": null, "status": "ACTIVE",
  "createdAt": "2026-11-01T09:00:00", "updatedAt": "2026-12-01T09:00:00"
}''';
}

String pageJson(Iterable<int> ids, {bool hasNext = false, int? total}) {
  return '{"content":[${ids.map(driverJson).join(',')}],'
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
      if (request.path.endsWith('/drivers') && request.method == 'GET')
        request.queryParameters,
  ];

  Future<ProviderContainer> pumpList(
    WidgetTester tester, {
    ResponseBody Function(RequestOptions)? drivers,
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
      // One driver's own page: the detail pane asks for these three.
      if (options.path.endsWith('/vehicle')) {
        return emptyResponse(statusCode: 204);
      }
      if (options.path.contains('/assignments')) {
        return jsonResponse('{"content":[],"hasNext":false,"totalElements":0}');
      }
      if (RegExp(r'/drivers/\d+$').hasMatch(options.path)) {
        return jsonResponse(driverJson(2));
      }
      return (drivers ?? (_) => jsonResponse(pageJson(const [1, 2, 3])))(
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
        child: ShadApp(theme: AppTheme.light(), home: const DriversScreen()),
      ),
    );
    await tester.pump();
    return ProviderScope.containerOf(
      tester.element(find.byType(DriversScreen)),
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
      expect(find.text('Loading the drivers'), findsOneWidget);

      await settle(tester);
    });
  });

  group('the count above the list', () {
    testWidgets("is the server's total, not the number of rows loaded", (
      tester,
    ) async {
      await pumpList(
        tester,
        drivers: (_) => jsonResponse(
          pageJson(List.generate(20, (i) => i + 1), hasNext: true, total: 96),
        ),
      );
      await settle(tester);

      expect(find.text('96 drivers'), findsOneWidget);
    });

    testWidgets('says that a filter is narrowing it', (tester) async {
      final container = await pumpList(
        tester,
        drivers: (_) => jsonResponse(pageJson(const [1], total: 5)),
      );
      await settle(tester);

      container
          .read(driverQueryProvider.notifier)
          .setLicenceExpiryStatus(DocumentExpiryStatus.expired);
      await settle(tester);

      expect(find.text('5 drivers match this filter'), findsOneWidget);
    });

    testWidgets('counts one driver in the singular', (tester) async {
      await pumpList(
        tester,
        drivers: (_) => jsonResponse(pageJson(const [1], total: 1)),
      );
      await settle(tester);

      expect(find.text('1 driver'), findsOneWidget);
    });
  });

  group('the toolbar', () {
    testWidgets('every control it offers is a query parameter', (tester) async {
      final container = await pumpList(tester);
      await settle(tester);

      container.read(driverQueryProvider.notifier)
        ..setStatus(DriverStatus.onLeave)
        ..setLicenceExpiryStatus(DocumentExpiryStatus.expiringSoon)
        ..setAssigned(false);
      await settle(tester);

      expect(listQueries().last['status'], 'ON_LEAVE');
      expect(listQueries().last['licenceExpiryStatus'], 'EXPIRING_SOON');
      expect(listQueries().last['assigned'], false);
    });

    testWidgets('the sort offers the fields the backend reports, and nothing '
        'else', (tester) async {
      await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Sort: Recently added'));
      await tester.pumpAndSettle();

      // From `GET /api/meta`, which reports the backend's own SORTABLE_FIELDS.
      expect(find.text('Name'), findsOneWidget);
      expect(find.text('Licence expiry'), findsOneWidget);
      // A field the server reports that this screen has no wording for is
      // still offered under its own name rather than hidden.
      expect(find.text('unheardOf'), findsOneWidget);
      // `phone` is sortable on the backend, but this meta response does not
      // list it, and the client does not invent it.
      expect(find.text('Phone'), findsNothing);
    });

    testWidgets('choosing a field sorts on the server, not in the client', (
      tester,
    ) async {
      await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Sort: Recently added'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Licence expiry'));
      await settle(tester);

      expect(listQueries().last['sortBy'], 'licenceExpiryDate');
      // The direction stays as the server's default until it is turned around.
      expect(listQueries().last['sortDir'], 'desc');
    });

    testWidgets('the direction button turns the list around', (tester) async {
      await pumpList(tester);
      await settle(tester);

      await tester.tap(find.byIcon(LucideIcons.arrowDown));
      await settle(tester);

      expect(listQueries().last['sortDir'], 'asc');
      expect(listQueries().last['sortBy'], 'id');
    });

    testWidgets('clearing the filters says how many it is clearing', (
      tester,
    ) async {
      final container = await pumpList(tester);
      await settle(tester);

      container.read(driverQueryProvider.notifier)
        ..setStatus(DriverStatus.active)
        ..setAssigned(true);
      await settle(tester);

      expect(find.text('Clear 2 filters'), findsOneWidget);

      await tester.tap(find.text('Clear 2 filters'));
      await settle(tester);

      expect(container.read(driverQueryProvider).isNarrowed, isFalse);
    });
  });

  group('when there is nothing to show', () {
    testWidgets('an empty fleet office invites a first driver', (tester) async {
      await pumpList(
        tester,
        drivers: (_) => jsonResponse(pageJson(const [])),
      );
      await settle(tester);

      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('No drivers yet'), findsOneWidget);
    });

    testWidgets('a filter that matches nobody says so, and offers a way back', (
      tester,
    ) async {
      final container = await pumpList(
        tester,
        drivers: (options) => jsonResponse(
          pageJson(options.queryParameters.containsKey('status')
              ? const []
              : const [1, 2]),
        ),
      );
      await settle(tester);

      container.read(driverQueryProvider.notifier).setStatus(
        DriverStatus.suspended,
      );
      await settle(tester);

      // Two different emptinesses: nobody on file, and nobody matching.
      expect(find.text('No driver matches'), findsOneWidget);

      await tester.tap(find.text('Clear filters'));
      await settle(tester);

      expect(find.byType(DriverRow), findsNWidgets(2));
    });
  });

  group('when the list cannot be loaded', () {
    testWidgets("it says the server's own sentence, and offers a retry", (
      tester,
    ) async {
      var attempts = 0;
      await pumpList(
        tester,
        drivers: (_) {
          attempts++;
          if (attempts == 1) {
            return jsonResponse(
              '{"status":500,"error":"Internal Server Error",'
              '"message":"The driver list could not be read"}',
              statusCode: 500,
            );
          }
          return jsonResponse(pageJson(const [1, 2]));
        },
      );
      await settle(tester);

      expect(find.byType(ErrorView), findsOneWidget);
      expect(find.text('The driver list could not be read'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await settle(tester);

      expect(find.byType(DriverRow), findsNWidgets(2));
    });
  });

  group('paging', () {
    testWidgets('a short list has no tail at all', (tester) async {
      await pumpList(tester);
      await settle(tester);

      expect(find.text('Load more'), findsNothing);
      expect(find.byType(DriverRow), findsNWidgets(3));
    });

    testWidgets('more rows are asked for by page, and appended', (
      tester,
    ) async {
      await pumpList(
        tester,
        drivers: (options) {
          final page = options.queryParameters['page'] as int;
          return jsonResponse(
            page == 0
                ? pageJson(const [1, 2, 3], hasNext: true, total: 5)
                : pageJson(const [4, 5], total: 5),
          );
        },
      );
      await settle(tester);

      expect(find.text('Load more'), findsOneWidget);

      await tester.tap(find.text('Load more'));
      await settle(tester);

      expect(listQueries().last['page'], 1);
      expect(find.byType(DriverRow), findsNWidgets(5));
      expect(find.text('Load more'), findsNothing);
    });

    testWidgets('a failed next page keeps the rows already read', (
      tester,
    ) async {
      await pumpList(
        tester,
        drivers: (options) {
          if (options.queryParameters['page'] == 1) {
            return jsonResponse(
              '{"status":503,"error":"Service Unavailable",'
              '"message":"The next page could not be read"}',
              statusCode: 503,
            );
          }
          return jsonResponse(pageJson(const [1, 2, 3], hasNext: true, total: 9));
        },
      );
      await settle(tester);

      await tester.tap(find.text('Load more'));
      await settle(tester);

      expect(find.byType(DriverRow), findsNWidgets(3));
      expect(find.text('The next page could not be read'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });
  });

  group('opening a driver', () {
    testWidgets('a wide window opens them beside the list', (tester) async {
      await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Rahim Uddin 2'));
      await settle(tester);

      // The list is still there: the pane is beside it, not over it.
      expect(find.byType(DriverRow), findsNWidgets(3));
      expect(find.byType(DriverDetailScreen), findsOneWidget);
    });

    testWidgets('a phone opens them as a page of their own', (tester) async {
      await pumpList(tester, size: const Size(390, 844));
      await settle(tester);

      await tester.tap(find.text('Rahim Uddin 2'));
      await settle(tester);

      expect(find.byType(DriverDetailScreen), findsOneWidget);
      // The list is behind the pushed page, not beside it.
      expect(find.byType(DriverRow), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('closing the pane leaves the list as it was', (tester) async {
      final container = await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Rahim Uddin 2'));
      await settle(tester);
      expect(container.read(selectedDriverProvider), 2);

      await tester.tap(find.byIcon(LucideIcons.x).first);
      await settle(tester);

      expect(container.read(selectedDriverProvider), isNull);
      expect(find.byType(DriverDetailScreen), findsNothing);
      expect(find.byType(DriverRow), findsNWidgets(3));
    });
  });

  testWidgets('the whole screen fits a phone', (tester) async {
    await pumpList(tester, size: const Size(390, 844));
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(DriverRow), findsNWidgets(3));
  });
}
