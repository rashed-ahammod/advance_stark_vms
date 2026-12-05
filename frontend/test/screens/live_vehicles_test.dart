@Tags(['live'])
library;

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/meta_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/providers/vehicle_providers.dart';
import 'package:stark_vms_app/repositories/api_exception.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';
import 'package:stark_vms_app/screens/vehicles_screen.dart';
import 'package:stark_vms_app/widgets/vehicle_row.dart';

import '../hive_fixture.dart';

/// The vehicle list against the running backend.
///
/// Off unless `VMS_LIVE=1`. What only this can prove: that the filters and the
/// sort this screen sends are the ones the backend accepts, that its sortable
/// fields really come from `/api/meta`, that a status move obeys the server's
/// own transition table, and that the rules the sheets explain in words -
/// a vehicle needs a driver before it can go on the road, a driver holds one
/// vehicle at a time - are the backend's rules and not this client's idea of
/// them.
///
/// Everything it creates, it deletes.
void main() {
  final username = Platform.environment['ADMIN_USERNAME'];
  final password = Platform.environment['ADMIN_PASSWORD'];
  final skip = Platform.environment['VMS_LIVE'] == '1'
      ? null
      : 'set VMS_LIVE=1, with the backend running, to include this';

  late HiveFixture hive;
  late Box<dynamic> sessionBox;
  late Box<dynamic> prefsBox;

  group('the vehicle list against the running backend', () {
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
      final view =
          TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      view.resetPhysicalSize();
      view.resetDevicePixelRatio();
    });

    /// A signed-in container, with the list already loaded in the real zone.
    ///
    /// Requests started from inside `pumpWidget` sit in the binding's
    /// fake-async zone, where they never complete and then report a
    /// connection timeout the moment a pump advances the fake clock. The
    /// listeners are not decoration either: Riverpod 3 disposes a provider
    /// nothing is listening to, which abandons the request it has started.
    Future<ProviderContainer> signedIn(WidgetTester tester) async {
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
      });
      return container;
    }

    Future<void> load(WidgetTester tester, ProviderContainer container) async {
      await tester.runAsync(() async {
        container.listen(vehicleListProvider, (_, _) {});
        container.listen(apiMetaProvider, (_, _) {});
        await container.read(vehicleListProvider.future);
        await container.read(apiMetaProvider.future);
      });
    }

    testWidgets('a real vehicle reaches the list, and its filters hold', (
      tester,
    ) async {
      final view =
          TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      view.physicalSize = const Size(1400, 1200);
      view.devicePixelRatio = 1;

      final container = await signedIn(tester);
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final number = 'TEST-LIST-$stamp';
      int? vehicleId;

      await tester.runAsync(() async {
        final created = await container
            .read(vehicleRepositoryProvider)
            .create(
              Vehicle(
                vehicleNumber: number,
                vehicleType: VehicleType.truck,
                brand: 'Hino',
                model: 'Ranger',
                manufacturingYear: 2018,
                fuelType: FuelType.diesel,
                currentOdometer: 120000,
              ),
            );
        vehicleId = created.id;
        // A created vehicle starts available, whatever the body said.
        expect(created.status, VehicleStatus.available);
      });

      addTearDown(() async {
        if (vehicleId != null) {
          await container.read(vehicleRepositoryProvider).delete(vehicleId!);
        }
      });

      // Searched for by number, so the test says nothing about whatever else
      // is in the database.
      container.read(vehicleQueryProvider.notifier).setSearch(number);
      await load(tester, container);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: ShadApp(
            theme: AppTheme.light(),
            home: const VehiclesScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle(const Duration(milliseconds: 20));

      final list = container.read(vehicleListProvider).value!;
      expect(list.total, 1, reason: 'the search did not find the new vehicle');
      expect(list.vehicles.single.vehicleNumber, number);
      expect(find.byType(VehicleRow), findsOneWidget);
      // Twice over: once in the row, once in the search box the query came
      // from.
      expect(find.text(number), findsNWidgets(2));
      expect(find.text('1 vehicle match this filter'), findsOneWidget);

      // A filter that cannot match it: the server, not the client, decides.
      container.read(vehicleQueryProvider.notifier).setStatus(
        VehicleStatus.inactive,
      );
      await load(tester, container);
      expect(container.read(vehicleListProvider).value!.total, 0);
    });

    // A plain test, not a widget test: there is no screen in it, and outside
    // the widget binding's fake clock the real client's own timers are nobody
    // else's business.
    test('the sortable fields the screen offers are the server\'s', () async {
      final container = ProviderContainer(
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

      container.listen(apiMetaProvider, (_, _) {});
      final meta = await container.read(apiMetaProvider.future);
      final fields = meta.lists.vehicles.sortableFields;

      // The screen builds its sort menu from exactly this list.
      expect(fields, contains('vehicleNumber'));
      expect(fields, contains('currentOdometer'));
      expect(meta.lists.vehicles.defaultSortBy, isNotEmpty);

      // Sorting by one of them is accepted.
      await container.read(vehicleRepositoryProvider).getVehicles(
        sortBy: 'vehicleNumber',
        sortDir: SortDir.asc.wire,
      );

      // A name that is not on it is a 400 that names the field, which is why
      // the menu is never built from a list kept in the client.
      await expectLater(
        container.read(vehicleRepositoryProvider).getVehicles(
          sortBy: 'notAField',
        ),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            contains('notAField'),
          ),
        ),
      );
    });

    testWidgets('the status rules are the backend\'s, not this client\'s', (
      tester,
    ) async {
      final container = await signedIn(tester);
      final stamp = DateTime.now().millisecondsSinceEpoch;
      int? vehicleId;
      int? driverId;

      await tester.runAsync(() async {
        final vehicle = await container
            .read(vehicleRepositoryProvider)
            .create(
              Vehicle(
                vehicleNumber: 'TEST-STATUS-$stamp',
                vehicleType: VehicleType.car,
                brand: 'Toyota',
                model: 'Corolla',
              ),
            );
        vehicleId = vehicle.id;

        final driver = await container
            .read(driverRepositoryProvider)
            .create(
              Driver(
                fullName: 'Test Driver $stamp',
                phone: '01999${stamp % 1000000}',
                licenceNumber: 'TEST-DL-$stamp',
                licenceExpiryDate: DateTime.now().add(
                  const Duration(days: 400),
                ),
              ),
            );
        driverId = driver.id;
      });

      addTearDown(() async {
        if (vehicleId != null) {
          await container.read(vehicleRepositoryProvider).delete(vehicleId!);
        }
        if (driverId != null) {
          await container.read(driverRepositoryProvider).delete(driverId!);
        }
      });

      await load(tester, container);
      final notifier = container.read(vehicleListProvider.notifier);

      await tester.runAsync(() async {
        // What the sheet reads to build its menu, and the flag it uses to
        // hold "In use" shut.
        final before = await container
            .read(vehicleRepositoryProvider)
            .getStatus(vehicleId!);
        expect(before.status, VehicleStatus.available);
        expect(before.allowedTransitions, contains(VehicleStatus.inUse));
        expect(before.driverAssigned, isFalse);

        // And the refusal the flag exists to avoid.
        await expectLater(
          notifier.changeStatus(vehicleId!, VehicleStatus.inUse),
          throwsA(
            isA<ApiException>().having(
              (error) => error.message,
              'message',
              contains('IN_USE'),
            ),
          ),
        );

        // With a driver, the same move is accepted.
        final assigned = await notifier.assignDriver(vehicleId!, driverId!);
        expect(assigned.driverId, driverId);
        expect(assigned.driverName, contains('Test Driver'));

        final driving = await notifier.changeStatus(
          vehicleId!,
          VehicleStatus.inUse,
        );
        expect(driving.status, VehicleStatus.inUse);

        // From the road, the table allows only two moves - and this is where
        // the menu's contents come from.
        final onRoad = await container
            .read(vehicleRepositoryProvider)
            .getStatus(vehicleId!);
        expect(onRoad.driverAssigned, isTrue);
        expect(onRoad.allowedTransitions, isNot(contains(VehicleStatus.inactive)));

        await expectLater(
          notifier.changeStatus(vehicleId!, VehicleStatus.inactive),
          throwsA(isA<ApiException>()),
        );

        await notifier.unassignDriver(vehicleId!);
      });
    });

    testWidgets('a driver already holding a vehicle is refused, in words', (
      tester,
    ) async {
      final container = await signedIn(tester);
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final ids = <int>[];
      int? driverId;

      await tester.runAsync(() async {
        for (final suffix in ['A', 'B']) {
          final vehicle = await container
              .read(vehicleRepositoryProvider)
              .create(
                Vehicle(
                  vehicleNumber: 'TEST-HOLD-$suffix-$stamp',
                  vehicleType: VehicleType.pickup,
                  brand: 'Mahindra',
                  model: 'Bolero',
                ),
              );
          ids.add(vehicle.id!);
        }

        final driver = await container
            .read(driverRepositoryProvider)
            .create(
              Driver(
                fullName: 'Held Driver $stamp',
                phone: '01888${stamp % 1000000}',
                licenceNumber: 'HOLD-DL-$stamp',
                licenceExpiryDate: DateTime.now().add(
                  const Duration(days: 400),
                ),
              ),
            );
        driverId = driver.id;
      });

      addTearDown(() async {
        for (final id in ids) {
          await container.read(vehicleRepositoryProvider).delete(id);
        }
        if (driverId != null) {
          await container.read(driverRepositoryProvider).delete(driverId!);
        }
      });

      await load(tester, container);
      final notifier = container.read(vehicleListProvider.notifier);

      await tester.runAsync(() async {
        await notifier.assignDriver(ids.first, driverId!);

        // A driver drives one vehicle at a time. The picker filters them out
        // for this reason; the refusal is what makes that filter honest.
        await expectLater(
          notifier.assignDriver(ids.last, driverId!),
          throwsA(
            isA<ApiException>().having(
              (error) => error.message,
              'message',
              contains('already assigned'),
            ),
          ),
        );

        // And the picker's query does not offer them.
        final free = await container
            .read(driverRepositoryProvider)
            .getDrivers(
              search: 'Held Driver $stamp',
              status: DriverStatus.active,
              assigned: false,
            );
        expect(free.content, isEmpty);

        await notifier.unassignDriver(ids.first);

        final freeNow = await container
            .read(driverRepositoryProvider)
            .getDrivers(
              search: 'Held Driver $stamp',
              status: DriverStatus.active,
              assigned: false,
            );
        expect(freeNow.content, hasLength(1));
      });
    });
  }, skip: skip);
}
