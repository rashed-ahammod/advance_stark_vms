@Tags(['live'])
library;

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/models/fleet_alert.dart';
import 'package:stark_vms_app/models/maintenance_record.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/dashboard_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';
import 'package:stark_vms_app/screens/dashboard_screen.dart';
import 'package:stark_vms_app/widgets/stat_tile.dart';

import '../hive_fixture.dart';

/// The dashboard against the running backend.
///
/// Off unless `VMS_LIVE=1`. What only this can prove: that the summary
/// endpoint's shape is the one the screen reads, that every figure it names
/// exists, and that the page renders an empty fleet - the state a fresh
/// install is in, where every count is zero and a client that divided by a
/// total would break.
void main() {
  final username = Platform.environment['ADMIN_USERNAME'];
  final password = Platform.environment['ADMIN_PASSWORD'];
  final skip = Platform.environment['VMS_LIVE'] == '1'
      ? null
      : 'set VMS_LIVE=1, with the backend running, to include this';

  late HiveFixture hive;
  late Box<dynamic> sessionBox;
  late Box<dynamic> prefsBox;

  group('the dashboard against the running backend', () {
    setUpAll(() {
      // The widget-test binding answers real requests with an empty 400
      // unless the override is removed; see `live_login_test.dart`.
      HttpOverrides.global = null;
    });

    setUp(() async {
      hive = await HiveFixture.create();
      sessionBox = await hive.open(SessionStore.boxName);
      prefsBox = await hive.open(PrefsStore.boxName);
    });

    tearDown(() async {
      await hive.dispose();
    });

    testWidgets('loads real figures and a real feed', (tester) async {
      final view =
          TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      view.physicalSize = const Size(1400, 1400);
      view.devicePixelRatio = 1;
      addTearDown(view.resetPhysicalSize);
      addTearDown(view.resetDevicePixelRatio);

      late ProviderContainer container;

      await tester.runAsync(() async {
        container = ProviderContainer(
          retry: retryOnlyWhenUnanswered,
          overrides: [
            sessionBoxProvider.overrideWithValue(sessionBox),
            prefsBoxProvider.overrideWithValue(prefsBox),
          ],
        );
        addTearDown(container.dispose);

        // A real sign-in first: every dashboard request carries the token the
        // server issued, and a stale one would come back 401.
        final session = await container
            .read(authRepositoryProvider)
            .login(username!, password!);
        await container
            .read(sessionStoreProvider)
            .save(
              token: session.token,
              user: session.user,
              expiresInSeconds: session.expiresIn,
            );

        // Both dashboard requests are made here, in the real zone. One
        // started from inside `pumpWidget` sits in the binding's fake-async
        // zone instead, where it never completes and then reports a
        // connection timeout the moment a pump advances the fake clock.
        //
        // The listeners are not decoration either: Riverpod 3 disposes a
        // provider nothing is listening to, so reading `.future` on its own
        // abandons the request it has just started.
        container.listen(dashboardSummaryProvider, (_, _) {});
        container.listen(fleetAlertsProvider, (_, _) {});
        await container.read(dashboardSummaryProvider.future);
        await container.read(fleetAlertsProvider.future);
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: ShadApp(
            theme: AppTheme.light(),
            home: const DashboardScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle(const Duration(milliseconds: 20));

      final summary = container.read(dashboardSummaryProvider).value;
      expect(summary, isNotNull, reason: 'the summary did not load');

      // The server's own day, and the four blocks the screen reads.
      expect(summary!.asOf.isAfter(DateTime(2020)), isTrue);
      expect(summary.vehicles.total, greaterThanOrEqualTo(0));
      expect(summary.documents.warningDays, greaterThan(0));
      expect(summary.drivers.licences.warningDays, greaterThan(0));

      // The four tiles are on screen, with the figures the server sent.
      expect(find.byType(StatTile), findsNWidgets(4));
      expect(
        find.text('${summary.vehicles.total}'),
        findsWidgets,
        reason: 'the vehicle count is not on screen',
      );

      final alerts = container.read(fleetAlertsProvider).value;
      expect(alerts, isNotNull, reason: 'the alerts feed did not load');
      expect(alerts!.content.length, lessThanOrEqualTo(20));

      // An empty fleet is the state a fresh install is in, and the page has
      // to render it without dividing by a total of zero.
      expect(tester.takeException(), isNull);
    });

    testWidgets('a real overdue service reaches the feed and the figures', (
      tester,
    ) async {
      final view =
          TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      view.physicalSize = const Size(1400, 1400);
      view.devicePixelRatio = 1;
      addTearDown(view.resetPhysicalSize);
      addTearDown(view.resetDevicePixelRatio);

      late ProviderContainer container;
      int? vehicleId;

      await tester.runAsync(() async {
        container = ProviderContainer(
          retry: retryOnlyWhenUnanswered,
          overrides: [
            sessionBoxProvider.overrideWithValue(sessionBox),
            prefsBoxProvider.overrideWithValue(prefsBox),
          ],
        );
        addTearDown(container.dispose);

        final session = await container
            .read(authRepositoryProvider)
            .login(username!, password!);
        await container
            .read(sessionStoreProvider)
            .save(
              token: session.token,
              user: session.user,
              expiresInSeconds: session.expiresIn,
            );

        // Data of its own, cleaned up at the end, so the test says nothing
        // about whatever else is in the database.
        final vehicle = await container
            .read(vehicleRepositoryProvider)
            .create(
              Vehicle(
                vehicleNumber: 'TEST-DASH-${DateTime.now().millisecondsSinceEpoch}',
                vehicleType: VehicleType.truck,
                brand: 'Test',
                model: 'Dashboard',
              ),
            );
        vehicleId = vehicle.id;

        // A service whose next date is in the past: the backend derives
        // "overdue" from the date, so this is the real path rather than a
        // flag the test sets.
        final today = DateTime.now();
        await container
            .read(maintenanceRepositoryProvider)
            .create(
              vehicle.id!,
              MaintenanceRecord(
                serviceDate: today.subtract(const Duration(days: 120)),
                maintenanceType: MaintenanceType.oilChange,
                nextServiceDate: today.subtract(const Duration(days: 9)),
              ),
            );

        container.listen(dashboardSummaryProvider, (_, _) {});
        container.listen(fleetAlertsProvider, (_, _) {});
        await container.read(dashboardSummaryProvider.future);
        await container.read(fleetAlertsProvider.future);
      });

      addTearDown(() async {
        if (vehicleId != null) {
          // Deleting the vehicle takes its services with it.
          await container.read(vehicleRepositoryProvider).delete(vehicleId!);
        }
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: ShadApp(
            theme: AppTheme.light(),
            home: const DashboardScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle(const Duration(milliseconds: 20));

      final alerts = container.read(fleetAlertsProvider).value!;
      final mine = alerts.content.where(
        (alert) => alert.vehicleId == vehicleId,
      );
      expect(mine, isNotEmpty, reason: 'the overdue service is not in the feed');
      expect(mine.first.type, AlertType.maintenanceOverdue);
      expect(mine.first.severity, AlertSeverity.critical);
      // The backend counted the days, and they are in the past.
      expect(mine.first.daysRemaining, lessThan(0));

      // And the screen says it in words the reader can act on.
      expect(find.text('Oil change overdue'), findsWidgets);
      // The row says how late, counted by the server, with the date beside it.
      expect(
        find.textContaining('overdue by ${-mine.first.daysRemaining} days'),
        findsWidgets,
      );
      expect(
        container.read(dashboardSummaryProvider).value!.vehicles.total,
        greaterThan(0),
      );
    });
  }, skip: skip);
}
