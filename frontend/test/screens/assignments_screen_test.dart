import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/assignment_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';
import 'package:stark_vms_app/screens/assignments_screen.dart';
import 'package:stark_vms_app/widgets/assignment_row.dart';
import 'package:stark_vms_app/widgets/empty_state.dart';
import 'package:stark_vms_app/widgets/error_view.dart';
import 'package:stark_vms_app/widgets/loading_skeletons.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

/// The sortable fields the backend reports for spells, with one it reports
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
    "maintenance": {"sortableFields":["serviceDate"],"defaultSortBy":"serviceDate","defaultSortDir":"desc"},
    "assignments": {
      "sortableFields": ["assignedAt", "driverName", "vehicleNumber", "unheardOf"],
      "defaultSortBy": "assignedAt", "defaultSortDir": "desc"
    }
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

String spellJson(int id, {String? releasedAt = '2026-11-21T17:00:00'}) {
  return '''
{
  "id": $id, "vehicleId": 4, "vehicleNumber": "DHAKA-GA-4",
  "driverId": 7, "driverName": "Rahim Uddin",
  "assignedAt": "2026-11-01T09:00:00",
  "releasedAt": ${releasedAt == null ? 'null' : '"$releasedAt"'},
  "active": ${releasedAt == null}, "days": 20
}''';
}

String pageJson(Iterable<int> ids, {bool hasNext = false, int? total}) {
  return '{"content":[${ids.map((id) => spellJson(id)).join(',')}],'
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
      if (request.path == '/assignments' && request.method == 'GET')
        request.queryParameters,
  ];

  Future<ProviderContainer> pumpList(
    WidgetTester tester, {
    ResponseBody Function(RequestOptions)? spells,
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
      return (spells ?? (_) => jsonResponse(pageJson(const [1, 2, 3])))(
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
          home: const AssignmentsScreen(),
        ),
      ),
    );
    await tester.pump();
    return ProviderScope.containerOf(
      tester.element(find.byType(AssignmentsScreen)),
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
      expect(find.text('Loading the history'), findsOneWidget);

      await settle(tester);
    });
  });

  group('the count above the list', () {
    testWidgets("is the server's total, not the number of rows loaded", (
      tester,
    ) async {
      await pumpList(
        tester,
        spells: (_) => jsonResponse(
          pageJson(List.generate(20, (i) => i + 1), hasNext: true, total: 410),
        ),
      );
      await settle(tester);

      expect(find.text('410 spells'), findsOneWidget);
    });

    testWidgets('counts one spell in the singular', (tester) async {
      await pumpList(
        tester,
        spells: (_) => jsonResponse(pageJson(const [1], total: 1)),
      );
      await settle(tester);

      expect(find.text('1 spell'), findsOneWidget);
    });

    testWidgets('a date range counts as one filter, not two', (tester) async {
      final container = await pumpList(
        tester,
        spells: (_) => jsonResponse(pageJson(const [1], total: 6)),
      );
      await settle(tester);

      container.read(assignmentQueryProvider.notifier)
        ..setFrom(DateTime(2026, 3, 1))
        ..setTo(DateTime(2026, 6, 30));
      await settle(tester);

      expect(find.text('6 spells match this filter'), findsOneWidget);
    });
  });

  group('the toolbar', () {
    testWidgets('every control it offers is a query parameter', (tester) async {
      final container = await pumpList(tester);
      await settle(tester);

      container.read(assignmentQueryProvider.notifier)
        ..setActive(true)
        ..setVehicle(4)
        ..setDriver(7)
        ..setFrom(DateTime(2026, 3, 1))
        ..setTo(DateTime(2026, 6, 30));
      await settle(tester);

      expect(listQueries().last['active'], true);
      expect(listQueries().last['vehicleId'], 4);
      expect(listQueries().last['driverId'], 7);
      expect(listQueries().last['from'], '2026-03-01');
      expect(listQueries().last['to'], '2026-06-30');
    });

    testWidgets('"handed back" asks for the finished spells, not for none', (
      tester,
    ) async {
      await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Any spell'));
      await tester.pumpAndSettle();
      // By the option, not by the word: the rows wear the same word on their
      // own chips, which is the copy agreeing with itself rather than a clash.
      await tester.tap(find.widgetWithText(ShadOption<bool>, 'Handed back'));
      await settle(tester);

      // false is a question the backend answers, not an absent parameter.
      expect(listQueries().last['active'], false);
    });

    testWidgets('one end of the range may be set without the other', (
      tester,
    ) async {
      final container = await pumpList(tester);
      await settle(tester);

      container.read(assignmentQueryProvider.notifier).setFrom(
        DateTime(2026, 3, 1),
      );
      await settle(tester);

      expect(listQueries().last['from'], '2026-03-01');
      expect(listQueries().last.containsKey('to'), isFalse);
    });

    testWidgets('the sort offers the fields the backend reports, and nothing '
        'else', (tester) async {
      await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Sort: Taken'));
      await tester.pumpAndSettle();

      Finder option(String label) =>
          find.widgetWithText(ShadOption<String>, label);

      expect(option('Driver'), findsOneWidget);
      expect(option('Vehicle'), findsOneWidget);
      // Reported but unworded here: offered under the server's own name.
      expect(option('unheardOf'), findsOneWidget);
      // Sortable on the backend, but not in this meta response.
      expect(option('Handed back'), findsNothing);
    });

    testWidgets("the default order is the backend's: newest spell first", (
      tester,
    ) async {
      await pumpList(tester);
      await settle(tester);

      expect(listQueries().first.containsKey('sortBy'), isFalse);
      expect(find.text('Sort: Taken'), findsOneWidget);
      expect(find.byIcon(LucideIcons.arrowDown), findsOneWidget);
    });

    testWidgets('choosing a field sorts on the server', (tester) async {
      await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Sort: Taken'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ShadOption<String>, 'Driver'));
      await settle(tester);

      expect(listQueries().last['sortBy'], 'driverName');
      expect(listQueries().last['sortDir'], 'desc');
    });

    testWidgets('a history narrowed to one vehicle offers the way back out', (
      tester,
    ) async {
      final container = await pumpList(tester);
      await settle(tester);

      container.read(assignmentQueryProvider.notifier).setVehicle(4);
      await settle(tester);

      await tester.tap(find.text('All vehicles'));
      await settle(tester);

      expect(container.read(assignmentQueryProvider).vehicleId, isNull);
    });

    testWidgets('a history narrowed to one driver offers the way back out', (
      tester,
    ) async {
      final container = await pumpList(tester);
      await settle(tester);

      container.read(assignmentQueryProvider.notifier).setDriver(7);
      await settle(tester);

      await tester.tap(find.text('All drivers'));
      await settle(tester);

      expect(container.read(assignmentQueryProvider).driverId, isNull);
    });

    testWidgets('clearing the filters says how many it is clearing', (
      tester,
    ) async {
      final container = await pumpList(tester);
      await settle(tester);

      container.read(assignmentQueryProvider.notifier)
        ..setActive(true)
        ..setFrom(DateTime(2026, 1, 1));
      await settle(tester);

      expect(find.text('Clear 2 filters'), findsOneWidget);

      await tester.tap(find.text('Clear 2 filters'));
      await settle(tester);

      expect(container.read(assignmentQueryProvider).isNarrowed, isFalse);
    });
  });

  group('the rows', () {
    testWidgets('narrowed to one vehicle, the rows stop repeating it', (
      tester,
    ) async {
      final container = await pumpList(tester);
      await settle(tester);

      expect(
        tester.widget<AssignmentRow>(find.byType(AssignmentRow).first)
            .showVehicle,
        isTrue,
      );

      container.read(assignmentQueryProvider.notifier).setVehicle(4);
      await settle(tester);

      expect(
        tester.widget<AssignmentRow>(find.byType(AssignmentRow).first)
            .showVehicle,
        isFalse,
      );
    });

    testWidgets('a row opens the spell it is about', (tester) async {
      await pumpList(
        tester,
        spells: (_) => jsonResponse(pageJson(const [1], total: 1)),
      );
      await settle(tester);

      await tester.tap(find.byType(AssignmentRow).first);
      await settle(tester);

      expect(find.text('Go to'), findsOneWidget);
    });
  });

  group('when there is nothing to show', () {
    testWidgets('an empty history invites a first handover', (tester) async {
      await pumpList(tester, spells: (_) => jsonResponse(pageJson(const [])));
      await settle(tester);

      expect(find.byType(EmptyState), findsOneWidget);
      expect(
        find.text('No vehicle has been handed over yet'),
        findsOneWidget,
      );
    });

    testWidgets('a filter that matches nothing names the backwards range', (
      tester,
    ) async {
      final container = await pumpList(
        tester,
        spells: (options) => jsonResponse(
          pageJson(
            options.queryParameters.containsKey('from')
                ? const []
                : const [1, 2],
          ),
        ),
      );
      await settle(tester);

      container
          .read(assignmentQueryProvider.notifier)
          .setFrom(DateTime(2030, 1, 1));
      await settle(tester);

      expect(find.text('No spell matches'), findsOneWidget);
      // The backend validates nothing between the two bounds, so a backwards
      // range is an empty answer rather than a refusal; the reader is told.
      expect(
        find.textContaining('reads backwards matches nothing'),
        findsOneWidget,
      );

      await tester.tap(find.text('Clear filters'));
      await settle(tester);

      expect(find.byType(AssignmentRow), findsNWidgets(2));
    });
  });

  group('when the history cannot be loaded', () {
    testWidgets("it says the server's own sentence, and offers a retry", (
      tester,
    ) async {
      var attempts = 0;
      await pumpList(
        tester,
        spells: (_) {
          attempts++;
          if (attempts == 1) {
            return jsonResponse(
              '{"status":500,"error":"Internal Server Error",'
              '"message":"The history could not be read"}',
              statusCode: 500,
            );
          }
          return jsonResponse(pageJson(const [1, 2]));
        },
      );
      await settle(tester);

      expect(find.byType(ErrorView), findsOneWidget);
      expect(find.text('The history could not be read'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await settle(tester);

      expect(find.byType(AssignmentRow), findsNWidgets(2));
    });
  });

  group('paging', () {
    testWidgets('a short history has no tail at all', (tester) async {
      await pumpList(tester);
      await settle(tester);

      expect(find.text('Load more'), findsNothing);
      expect(find.byType(AssignmentRow), findsNWidgets(3));
    });

    testWidgets('more rows are asked for by page, and appended', (
      tester,
    ) async {
      await pumpList(
        tester,
        spells: (options) {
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
      expect(find.byType(AssignmentRow), findsNWidgets(5));
    });

    testWidgets('a failed next page keeps the rows already read', (
      tester,
    ) async {
      await pumpList(
        tester,
        spells: (options) {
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

      expect(find.byType(AssignmentRow), findsNWidgets(3));
      expect(find.text('The next page could not be read'), findsOneWidget);
    });
  });

  group('handing a vehicle over', () {
    testWidgets('starts by asking which vehicle, because the endpoint is the '
        "vehicle's", (tester) async {
      await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Hand over a vehicle').first);
      await settle(tester);

      expect(find.text('Which vehicle is being handed over?'), findsOneWidget);
    });

    testWidgets('nothing here edits or deletes a spell', (tester) async {
      await pumpList(tester);
      await settle(tester);

      // The backend has no endpoint that rewrites history, so the page offers
      // no row actions at all - not a disabled one, and not a menu.
      expect(find.byIcon(LucideIcons.ellipsisVertical), findsNothing);
      expect(find.text('Delete spell'), findsNothing);
    });
  });

  testWidgets('the whole screen fits a phone', (tester) async {
    await pumpList(tester, size: const Size(390, 844));
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(AssignmentRow), findsNWidgets(3));
  });
}
