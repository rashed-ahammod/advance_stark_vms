import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/models/fleet_alert.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/dashboard_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';
import 'package:stark_vms_app/screens/dashboard_screen.dart';
import 'package:stark_vms_app/widgets/alert_row.dart';
import 'package:stark_vms_app/widgets/choice_chips.dart';
import 'package:stark_vms_app/widgets/empty_state.dart';
import 'package:stark_vms_app/widgets/loading_skeletons.dart';
import 'package:stark_vms_app/widgets/error_view.dart';
import 'package:stark_vms_app/widgets/share_meter.dart';
import 'package:stark_vms_app/widgets/stat_tile.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

/// A summary shaped exactly like the backend's, so the screen is tested
/// against the response it will actually get.
String summaryJson({
  int expiredDocuments = 2,
  int dueServices = 3,
  int available = 40,
  int inUse = 12,
  int underMaintenance = 3,
  int inactive = 5,
  double? totalCost = 182500.5,
  String? lastServiceDate = '2026-11-28',
  int archived = 4,
}) {
  return '''
{
  "asOf": "2026-12-05",
  "vehicles": {
    "total": 60, "active": 55, "available": $available, "inUse": $inUse,
    "underMaintenance": $underMaintenance, "inactive": $inactive,
    "withDriver": 48, "withoutDriver": 12
  },
  "drivers": {
    "total": 52, "active": 44, "onLeave": 4, "suspended": 1, "inactive": 3,
    "assigned": 48, "unassigned": 4,
    "licences": {
      "expired": 1, "expiringSoon": 5, "valid": 44, "noExpiry": 2,
      "warningDays": 30
    }
  },
  "documents": {
    "total": 180, "expired": $expiredDocuments, "expiringSoon": 7,
    "valid": 160, "noExpiry": 11, "archived": $archived, "warningDays": 30
  },
  "maintenance": {
    "totalRecords": 310, "totalCost": ${totalCost ?? 'null'},
    "recordsLast30Days": 9, "costLast30Days": 24000,
    "lastServiceDate": ${lastServiceDate == null ? 'null' : '"$lastServiceDate"'},
    "dueInNext30Days": $dueServices
  }
}
''';
}

String alertsJson({int count = 2, bool hasNext = false, int total = 2}) {
  final rows = [
    for (var i = 0; i < count; i++)
      '''
{
  "type": "DOCUMENT_EXPIRED", "severity": "CRITICAL",
  "vehicleId": ${i + 1}, "vehicleNumber": "DHAKA-GA-11-${1000 + i}",
  "driverId": 7, "driverName": "Rahim Uddin",
  "referenceId": ${i + 1}, "referenceType": "INSURANCE",
  "dueDate": "2026-12-01", "daysRemaining": -4
}''',
  ];
  return '{"content":[${rows.join(',')}],"hasNext":$hasNext,'
      '"totalElements":$total}';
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

  /// The dashboard at a desktop width, with both of its requests answered.
  Future<ProviderContainer> pumpDashboard(
    WidgetTester tester, {
    String? summary,
    String? alerts,
    int summaryStatus = 200,
    int alertsStatus = 200,
    Size size = const Size(1400, 1200),
  }) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = size;
    view.devicePixelRatio = 1;

    adapter = RecordingAdapter((options) {
      if (options.path.contains('/dashboard/alerts')) {
        return jsonResponse(
          alerts ?? alertsJson(),
          statusCode: alertsStatus,
        );
      }
      return jsonResponse(
        summary ?? summaryJson(),
        statusCode: summaryStatus,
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
          home: const DashboardScreen(),
        ),
      ),
    );
    await tester.pump();
    return ProviderScope.containerOf(
      tester.element(find.byType(DashboardScreen)),
    );
  }

  /// The two requests are real round trips, so real time has to pass.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 120));
    });
    await tester.pump();
    // Then let the figures finish counting up. `pump` with a duration jumps
    // the clock but gives an implicit animation only one tick, which leaves
    // every tile reading zero.
    await tester.pumpAndSettle(const Duration(milliseconds: 20));
  }

  group('while it is loading', () {
    testWidgets('it shows the shape of what is coming, not a spinner', (
      tester,
    ) async {
      await pumpDashboard(tester);

      // Tiles in their places, so nothing moves when the figures land.
      expect(find.byType(StatTileSkeleton), findsNWidgets(4));
      expect(find.text('Counting the fleet'), findsOneWidget);
      expect(find.byType(StatTile), findsNothing);

      // Let the two requests land before the test ends, or their timers are
      // still pending when the binding checks.
      await settle(tester);
    });
  });

  group('once the figures arrive', () {
    testWidgets('the page says which day they were counted against', (
      tester,
    ) async {
      await pumpDashboard(tester);
      await settle(tester);

      // The server's own day, not the device's: every figure on the page was
      // counted against it.
      expect(
        find.text('The fleet as counted on 5 December 2026'),
        findsOneWidget,
      );
    });

    testWidgets('the counts are grouped and captioned', (tester) async {
      await pumpDashboard(tester);
      await settle(tester);

      expect(find.text('60'), findsWidgets);
      expect(find.text('48 hold a vehicle, 4 do not'), findsOneWidget);
      expect(find.text('7 more lapse within 30 days'), findsOneWidget);
      expect(find.text('Last service 28 Nov 2026'), findsOneWidget);
    });

    testWidgets('a lapsed paper is urgent, and says what to do', (
      tester,
    ) async {
      await pumpDashboard(tester);
      await settle(tester);

      expect(find.text('Renew these now'), findsOneWidget);
    });

    testWidgets('a fleet with nothing wrong is not coloured as if it were', (
      tester,
    ) async {
      // A separate test rather than a second pump: the same `ProviderScope`
      // element survives `pumpWidget`, so the providers would keep the
      // figures they already have and never ask again.
      await pumpDashboard(
        tester,
        summary: summaryJson(expiredDocuments: 0, dueServices: 0),
      );
      await settle(tester);

      expect(find.text('Renew these now'), findsNothing);
      expect(find.text('Everything in force'), findsOneWidget);
      expect(find.text('Nothing booked in'), findsOneWidget);
    });

    testWidgets('the fleet bar carries every status with its own label', (
      tester,
    ) async {
      await pumpDashboard(tester);
      await settle(tester);

      final meter = tester.widget<ShareMeter>(find.byType(ShareMeter));
      expect(meter.total, 60);
      expect(find.text('Available'), findsOneWidget);
      expect(find.text('In maintenance'), findsOneWidget);
      // Only one meter on the page: papers and licences are counted rows, not
      // a second bar, because their four buckets would put the green next to
      // the amber.
      expect(find.byType(ShareMeter), findsOneWidget);
    });

    testWidgets('papers and licences are counted side by side', (tester) async {
      await pumpDashboard(tester);
      await settle(tester);

      expect(find.text('Vehicle papers'), findsOneWidget);
      expect(find.text('Driving licences'), findsOneWidget);
      // Each bucket is named in words, by its own chip.
      expect(find.text('Expired'), findsOneWidget);
      expect(find.text('Expiring soon'), findsOneWidget);
      expect(find.text('No expiry date'), findsOneWidget);
      expect(
        find.text('4 replaced papers are archived and not counted here'),
        findsOneWidget,
      );
    });

    testWidgets('a cost is grouped, and never given a currency it was not '
        'sent with', (tester) async {
      await pumpDashboard(tester);
      await settle(tester);

      expect(find.text('182,500.5'), findsOneWidget);
      expect(find.textContaining('৳'), findsNothing);
      expect(find.textContaining(r'$'), findsNothing);
    });

    testWidgets('a service that was never costed shows a dash, not a zero', (
      tester,
    ) async {
      await pumpDashboard(tester, summary: summaryJson(totalCost: null));
      await settle(tester);

      expect(find.text('-'), findsWidgets);
    });

    testWidgets('a fleet with no service history says so', (tester) async {
      await pumpDashboard(tester, summary: summaryJson(lastServiceDate: null));
      await settle(tester);

      expect(find.text('No service recorded yet'), findsOneWidget);
    });
  });

  group('the alerts feed', () {
    testWidgets('lists what needs attention, with the backend count', (
      tester,
    ) async {
      await pumpDashboard(
        tester,
        alerts: alertsJson(count: 2, total: 2),
      );
      await settle(tester);

      expect(find.byType(AlertRow), findsNWidgets(2));
      expect(find.text('Insurance expired'), findsNWidgets(2));
      expect(find.text('2 of 2'), findsOneWidget);
    });

    testWidgets('an empty feed is good news, and reads like it', (
      tester,
    ) async {
      await pumpDashboard(tester, alerts: alertsJson(count: 0, total: 0));
      await settle(tester);

      expect(find.text('Nothing needs attention'), findsOneWidget);
      expect(find.byType(AlertRow), findsNothing);
    });

    testWidgets('the severity filter is sent to the server, not applied here', (
      tester,
    ) async {
      final container = await pumpDashboard(tester);
      await settle(tester);

      await tester.tap(find.text('Already lapsed'));
      await settle(tester);

      // Filtering in the client would be wrong twice over: the feed is paged,
      // so the rows it holds are not all of them, and the backend's own
      // ordering would be lost.
      expect(
        adapter.requests.any(
          (request) =>
              request.path.contains('/dashboard/alerts') &&
              request.queryParameters['severity'] == 'CRITICAL',
        ),
        isTrue,
      );
      expect(container.read(alertQueryProvider).severity?.wire, 'CRITICAL');
    });

    testWidgets('an empty filtered feed points back to the whole one', (
      tester,
    ) async {
      await pumpDashboard(tester, alerts: alertsJson(count: 0, total: 0));
      await settle(tester);
      await tester.tap(find.text('Coming up'));
      await settle(tester);

      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('Nothing in this list'), findsOneWidget);
    });

    testWidgets('"show more" asks the server for a longer page', (
      tester,
    ) async {
      final container = await pumpDashboard(
        tester,
        alerts: alertsJson(count: 2, hasNext: true, total: 48),
      );
      await settle(tester);

      expect(find.text('2 of 48'), findsOneWidget);
      await tester.tap(find.text('Show more'));
      await settle(tester);

      expect(container.read(alertQueryProvider).size, 40);
      expect(
        adapter.requests.last.queryParameters['size'],
        40,
      );
    });

    testWidgets('it never asks for more than the backend will serve', (
      tester,
    ) async {
      final container = await pumpDashboard(
        tester,
        alerts: alertsJson(count: 2, hasNext: true, total: 480),
      );
      await settle(tester);

      final notifier = container.read(alertQueryProvider.notifier);
      for (var i = 0; i < 10; i++) {
        notifier.showMore();
      }

      // 100 is the backend's maximum; asking for 200 would be answered with a
      // 400, not a longer list.
      expect(container.read(alertQueryProvider).size, 100);
      expect(notifier.canShowMore, isFalse);
    });

    testWidgets('clearing the filter also puts the page size back', (
      tester,
    ) async {
      final container = await pumpDashboard(
        tester,
        alerts: alertsJson(count: 2, hasNext: true, total: 48),
      );
      await settle(tester);
      container.read(alertQueryProvider.notifier).showMore();
      await settle(tester);

      await tester.tap(find.text('Everything'));
      await settle(tester);

      expect(container.read(alertQueryProvider).severity, isNull);
      expect(container.read(alertQueryProvider).size, 20);
    });
  });

  group('when the server cannot answer', () {
    testWidgets('the figures say so in the backend\'s words, and offer a retry',
        (tester) async {
      await pumpDashboard(
        tester,
        summary: '{"status":500,"error":"Internal Server Error",'
            '"message":"The database is not reachable."}',
        summaryStatus: 500,
      );
      await settle(tester);

      expect(find.text('The database is not reachable.'), findsOneWidget);
      expect(find.text('Try again'), findsWidgets);
      expect(find.text('The figures could not be loaded'), findsOneWidget);
    });

    testWidgets('a failed feed does not take the figures down with it', (
      tester,
    ) async {
      await pumpDashboard(
        tester,
        alerts: '{"status":500,"error":"Internal Server Error",'
            '"message":"Alerts could not be built."}',
        alertsStatus: 500,
      );
      await settle(tester);

      // The counts came from their own request, and are still worth showing.
      expect(find.byType(StatTile), findsNWidgets(4));
      expect(find.text('Alerts could not be built.'), findsOneWidget);
      expect(find.byType(ErrorView), findsOneWidget);
    });

    testWidgets('refresh asks for both halves again, so they stay one day', (
      tester,
    ) async {
      await pumpDashboard(tester);
      await settle(tester);
      final before = adapter.requests.length;

      await tester.tap(find.text('Refresh'));
      await settle(tester);

      final paths = adapter.requests
          .skip(before)
          .map((request) => request.path)
          .toList();
      expect(paths.any((path) => path.contains('/dashboard/summary')), isTrue);
      expect(paths.any((path) => path.contains('/dashboard/alerts')), isTrue);
    });
  });

  group('on a phone', () {
    testWidgets('the cards stack and the tiles halve', (tester) async {
      await pumpDashboard(tester, size: const Size(390, 1600));
      await settle(tester);

      expect(find.byType(StatTile), findsNWidgets(4));
      expect(find.byType(ShareMeter), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the filter chips', () {
    testWidgets('show which one is in force', (tester) async {
      await pumpDashboard(tester);
      await settle(tester);

      expect(find.byType(ChoiceChips<AlertSeverity?>), findsOneWidget);
      expect(find.text('Everything'), findsOneWidget);
      expect(find.text('Already lapsed'), findsOneWidget);
      expect(find.text('Coming up'), findsOneWidget);
    });
  });
}
