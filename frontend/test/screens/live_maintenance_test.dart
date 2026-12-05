@Tags(['live'])
library;

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:stark_vms_app/models/maintenance_record.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/maintenance_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/providers/vehicle_providers.dart' show SortDir;
import 'package:stark_vms_app/repositories/api_exception.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';

import '../hive_fixture.dart';

/// The services against the running backend.
///
/// Off unless `VMS_LIVE=1`. What only a live run can prove: that the date
/// range the toolbar sends is the one the controller accepts, that a reading
/// moves the vehicle's odometer forward but never back, that deleting a
/// service leaves the odometer where it is, that the plan for the next service
/// is the newest record's and the countdown is the server's, and that no
/// response the fleet list reads carries a due-or-overdue verdict - which is
/// why the rows pass none.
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

  group('the services against the running backend', () {
    setUp(() async {
      hive = await HiveFixture.create();
      sessionBox = await hive.open(SessionStore.boxName);
      prefsBox = await hive.open(PrefsStore.boxName);
    });

    tearDown(() async {
      await hive.dispose();
    });

    Future<ProviderContainer> signedIn() async {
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
      return container;
    }

    /// A vehicle of this test's own, deleted at the end - which takes its
    /// services with it, as the backend's own cascade.
    Future<Vehicle> newVehicle(
      ProviderContainer container,
      int stamp, {
      int? odometer,
    }) async {
      final vehicle = await container.read(vehicleRepositoryProvider).create(
        Vehicle(
          vehicleNumber: 'TEST-SRV-$stamp',
          vehicleType: VehicleType.truck,
          brand: 'Tata',
          model: 'LPT',
          currentOdometer: odometer,
        ),
      );
      addTearDown(() async {
        try {
          await container.read(vehicleRepositoryProvider).delete(vehicle.id!);
        } on ApiException {
          // Already gone.
        }
      });
      return vehicle;
    }

    test('every sort field the toolbar offers is one the server accepts',
        () async {
      final container = await signedIn();
      final meta = await container.read(metaRepositoryProvider).getMeta();
      final fields = meta.lists.maintenance.sortableFields;

      expect(fields, isNotEmpty);
      for (final field in fields) {
        final page = await container
            .read(maintenanceRepositoryProvider)
            .getRecords(size: 1, sortBy: field, sortDir: SortDir.asc.wire);
        expect(page.content.length, lessThanOrEqualTo(1));
      }
    });

    test('a service is recorded against the vehicle, with every field that '
        'was typed', () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vehicle = await newVehicle(container, stamp);
      final today = DateTime.now();

      final saved = await container
          .read(maintenanceRepositoryProvider)
          .create(
            vehicle.id!,
            MaintenanceRecord(
              serviceDate: today.subtract(const Duration(days: 2)),
              maintenanceType: MaintenanceType.oilChange,
              cost: 4500.50,
              workshopName: 'Rahman Motors',
              workshopContact: '01710000000',
              odometerReading: 84000,
              nextServiceDate: today.add(const Duration(days: 90)),
              notes: 'Filter replaced as well.',
            ),
          );

      expect(saved.id, isNotNull);
      expect(saved.vehicleId, vehicle.id);
      expect(saved.vehicleNumber, vehicle.vehicleNumber);
      expect(saved.maintenanceType, MaintenanceType.oilChange);
      expect(saved.cost, 4500.50);
      expect(saved.workshopName, 'Rahman Motors');
      expect(saved.odometerReading, 84000);
      expect(saved.notes, 'Filter replaced as well.');
    });

    test('the fleet list carries no due-or-overdue verdict, which is why the '
        'rows pass none', () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vehicle = await newVehicle(container, stamp);
      final today = DateTime.now();

      await container.read(maintenanceRepositoryProvider).create(
        vehicle.id!,
        MaintenanceRecord(
          serviceDate: today.subtract(const Duration(days: 200)),
          maintenanceType: MaintenanceType.brakeService,
          // A plan long past: if the list carried a verdict, this is the row
          // that would show it.
          nextServiceDate: today.subtract(const Duration(days: 100)),
        ),
      );

      final page = await container
          .read(maintenanceRepositoryProvider)
          .getRecords(vehicleId: vehicle.id);
      final row = page.content.single;

      expect(row.nextServiceDate, isNotNull);
      // The response's own shape: a date, and no count of days either way.
      expect(row.toJson().containsKey('daysUntilNextService'), isFalse);

      // The vehicle's own page is where the verdict comes from, and it is the
      // server's count, not one worked out here.
      final overview = await container
          .read(vehicleRepositoryProvider)
          .getOverview(vehicle.id!);
      expect(overview.maintenance.daysUntilNextService, isNotNull);
      expect(overview.maintenance.daysUntilNextService, lessThan(0));
    });

    test('a higher reading moves the vehicle forward', () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vehicle = await newVehicle(container, stamp, odometer: 50000);

      await container.read(maintenanceRepositoryProvider).create(
        vehicle.id!,
        MaintenanceRecord(
          serviceDate: DateTime.now(),
          maintenanceType: MaintenanceType.routineService,
          odometerReading: 61000,
        ),
      );

      final after = await container
          .read(vehicleRepositoryProvider)
          .getVehicle(vehicle.id!);
      expect(after.currentOdometer, 61000);
    });

    test('a lower reading is kept on the service and leaves the vehicle '
        'alone', () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vehicle = await newVehicle(container, stamp, odometer: 90000);

      // A slip typed in weeks late: the form says this, and this is why.
      final saved = await container
          .read(maintenanceRepositoryProvider)
          .create(
            vehicle.id!,
            MaintenanceRecord(
              serviceDate: DateTime.now().subtract(const Duration(days: 40)),
              maintenanceType: MaintenanceType.tyreChange,
              odometerReading: 70000,
            ),
          );

      expect(saved.odometerReading, 70000);
      final after = await container
          .read(vehicleRepositoryProvider)
          .getVehicle(vehicle.id!);
      expect(after.currentOdometer, 90000);
    });

    test('deleting a service leaves the odometer where it is', () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vehicle = await newVehicle(container, stamp, odometer: 50000);
      final repository = container.read(maintenanceRepositoryProvider);

      final saved = await repository.create(
        vehicle.id!,
        MaintenanceRecord(
          serviceDate: DateTime.now(),
          maintenanceType: MaintenanceType.routineService,
          odometerReading: 66000,
        ),
      );
      await repository.delete(vehicle.id!, saved.id!);

      // The sheet says the odometer stays, and it does: the backend never
      // winds one back. Dropping the row from the list is therefore honest.
      final after = await container
          .read(vehicleRepositoryProvider)
          .getVehicle(vehicle.id!);
      expect(after.currentOdometer, 66000);

      final page = await repository.getRecords(vehicleId: vehicle.id);
      expect(page.content, isEmpty);
    });

    test('a next service before the service itself is refused in the '
        "server's words", () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vehicle = await newVehicle(container, stamp);
      final today = DateTime.now();

      await expectLater(
        container.read(maintenanceRepositoryProvider).create(
          vehicle.id!,
          MaintenanceRecord(
            serviceDate: today,
            maintenanceType: MaintenanceType.inspection,
            nextServiceDate: today.subtract(const Duration(days: 1)),
          ),
        ),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            contains('must not be before'),
          ),
        ),
      );
    });

    test('a range reaching backwards is refused, which is why both ends are '
        'sent together', () async {
      final container = await signedIn();

      await expectLater(
        container.read(maintenanceRepositoryProvider).getRecords(
          from: DateTime(2026, 6, 1),
          to: DateTime(2026, 1, 1),
        ),
        throwsA(isA<ApiException>()),
      );
    });

    test('a half-open range is accepted at either end', () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vehicle = await newVehicle(container, stamp);
      final repository = container.read(maintenanceRepositoryProvider);
      final today = DateTime.now();

      final old = await repository.create(
        vehicle.id!,
        MaintenanceRecord(
          serviceDate: today.subtract(const Duration(days: 300)),
          maintenanceType: MaintenanceType.inspection,
        ),
      );
      final recent = await repository.create(
        vehicle.id!,
        MaintenanceRecord(
          serviceDate: today.subtract(const Duration(days: 3)),
          maintenanceType: MaintenanceType.inspection,
        ),
      );

      final since = await repository.getRecords(
        vehicleId: vehicle.id,
        from: today.subtract(const Duration(days: 30)),
      );
      expect(since.content.map((r) => r.id), [recent.id]);

      final until = await repository.getRecords(
        vehicleId: vehicle.id,
        to: today.subtract(const Duration(days: 30)),
      );
      expect(until.content.map((r) => r.id), [old.id]);
    });

    test('the newest service holds the plan, and correcting one keeps the '
        'rest of it', () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vehicle = await newVehicle(container, stamp);
      final repository = container.read(maintenanceRepositoryProvider);
      final today = DateTime.now();

      await repository.create(
        vehicle.id!,
        MaintenanceRecord(
          serviceDate: today.subtract(const Duration(days: 60)),
          maintenanceType: MaintenanceType.oilChange,
          nextServiceDate: today.subtract(const Duration(days: 10)),
        ),
      );
      final newer = await repository.create(
        vehicle.id!,
        MaintenanceRecord(
          serviceDate: today.subtract(const Duration(days: 1)),
          maintenanceType: MaintenanceType.oilChange,
          cost: 3000,
          workshopName: 'Karim Motors',
          nextServiceDate: today.add(const Duration(days: 80)),
        ),
      );

      // The older plan is replaced by the newer service's, which is the
      // sentence the actions sheet prints.
      final overview = await container
          .read(vehicleRepositoryProvider)
          .getOverview(vehicle.id!);
      expect(overview.maintenance.nextServiceDate, newer.nextServiceDate);
      expect(overview.maintenance.daysUntilNextService, greaterThan(0));
      expect(overview.maintenance.totalRecords, 2);

      // The form sends the whole record, so a correction to one field must not
      // empty the others.
      final corrected = await repository.update(
        vehicle.id!,
        newer.id!,
        MaintenanceRecord(
          serviceDate: newer.serviceDate,
          maintenanceType: newer.maintenanceType,
          cost: newer.cost,
          workshopName: 'Karim Motors & Sons',
          workshopContact: newer.workshopContact,
          odometerReading: newer.odometerReading,
          nextServiceDate: newer.nextServiceDate,
          notes: newer.notes,
        ),
      );
      expect(corrected.workshopName, 'Karim Motors & Sons');
      expect(corrected.cost, 3000);
      expect(corrected.nextServiceDate, newer.nextServiceDate);
    });

    test('the list providers ask with the parameters the server names',
        () async {
      final container = await signedIn();
      container.listen(maintenanceListProvider, (_, _) {});
      container.read(maintenanceQueryProvider.notifier)
        ..setMaintenanceType(MaintenanceType.oilChange)
        ..setRange(
          from: DateTime.now().subtract(const Duration(days: 365)),
          to: DateTime.now(),
        );

      final list = await container.read(maintenanceListProvider.future);

      // A 400 here would mean the query the toolbar builds is not the one the
      // controller accepts.
      expect(list.total, greaterThanOrEqualTo(0));
      expect(list.records.length, lessThanOrEqualTo(list.total));
    });

    test('deleting a vehicle takes its services with it', () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vehicle = await newVehicle(container, stamp);
      await container.read(maintenanceRepositoryProvider).create(
        vehicle.id!,
        MaintenanceRecord(
          serviceDate: DateTime.now(),
          maintenanceType: MaintenanceType.inspection,
        ),
      );

      await container.read(vehicleRepositoryProvider).delete(vehicle.id!);

      await expectLater(
        container
            .read(maintenanceRepositoryProvider)
            .getVehicleHistory(vehicle.id!),
        throwsA(isA<ApiException>()),
      );
    });
  }, skip: skip);
}
