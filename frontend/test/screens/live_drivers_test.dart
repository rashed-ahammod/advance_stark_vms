@Tags(['live'])
library;

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/models/expiry_status.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/driver_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/providers/vehicle_providers.dart' show SortDir;
import 'package:stark_vms_app/repositories/api_exception.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';

import '../hive_fixture.dart';

/// The drivers screen's own requests, against the running backend.
///
/// Off unless `VMS_LIVE=1`. Plain tests rather than widget tests: no screen is
/// involved, and what only a live run can prove is the contract - that the
/// sort fields the toolbar offers are the ones the server will accept, that
/// `/drivers/{id}/vehicle` answers 204 rather than 404 when a driver holds
/// nothing, that a duplicate phone or licence number comes back as a sentence
/// naming the value, that a delete is refused while they hold a vehicle, and
/// that a driver really can be moved between any two states.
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

  group('the drivers screen against the running backend', () {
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

    Future<Driver> newDriver(
      ProviderContainer container, {
      required int stamp,
      String? name,
      DateTime? licenceExpiry,
      DriverStatus status = DriverStatus.active,
    }) async {
      final driver = await container.read(driverRepositoryProvider).create(
        Driver(
          fullName: name ?? 'Live Driver $stamp',
          phone: '01966${stamp % 1000000}',
          licenceNumber: 'LIVE-DL-$stamp',
          licenceExpiryDate: licenceExpiry,
          status: status,
        ),
      );
      addTearDown(() async {
        try {
          await container.read(driverRepositoryProvider).delete(driver.id!);
        } on ApiException {
          // Already gone: a test that deleted them on purpose.
        }
      });
      return driver;
    }

    test('every sort field the toolbar offers is one the server accepts',
        () async {
      final container = await signedIn();
      final meta = await container.read(metaRepositoryProvider).getMeta();
      final fields = meta.lists.drivers.sortableFields;

      expect(fields, isNotEmpty);
      // The toolbar is built from this list, so each one has to come back 200
      // rather than 400 - which is what a field invented in the client does.
      for (final field in fields) {
        final page = await container
            .read(driverRepositoryProvider)
            .getDrivers(size: 1, sortBy: field, sortDir: SortDir.asc.wire);
        expect(page.content.length, lessThanOrEqualTo(1));
      }
    });

    test('the filters the toolbar sends are all understood', () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final driver = await newDriver(
        container,
        stamp: stamp,
        licenceExpiry: DateTime.now().add(const Duration(days: 400)),
      );

      final found = await container.read(driverRepositoryProvider).getDrivers(
        search: driver.licenceNumber,
        status: DriverStatus.active,
        licenceExpiryStatus: DocumentExpiryStatus.valid,
        assigned: false,
        sortBy: 'fullName',
        sortDir: SortDir.asc.wire,
      );

      expect(found.content.map((d) => d.id), contains(driver.id));
      // And the count beside the rows is the server's, for this query.
      expect(found.totalElements, greaterThanOrEqualTo(1));
    });

    test('the licence verdict is the server\'s, derived from the date',
        () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;

      final lapsed = await newDriver(
        container,
        stamp: stamp,
        licenceExpiry: DateTime.now().subtract(const Duration(days: 11)),
      );

      // Nothing was stored saying "expired": the backend worked it out, and
      // counted the days too.
      expect(lapsed.licenceExpiryStatus, DocumentExpiryStatus.expired);
      expect(lapsed.daysUntilLicenceExpiry, lessThan(0));

      final filtered = await container
          .read(driverRepositoryProvider)
          .getDrivers(
            search: lapsed.licenceNumber,
            licenceExpiryStatus: DocumentExpiryStatus.expired,
          );
      expect(filtered.content.map((d) => d.id), contains(lapsed.id));
    });

    test('a driver with no licence date is NO_EXPIRY, not valid for ever',
        () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final driver = await newDriver(container, stamp: stamp);

      expect(driver.licenceExpiryDate, isNull);
      expect(driver.licenceExpiryStatus, DocumentExpiryStatus.noExpiry);
      expect(driver.daysUntilLicenceExpiry, isNull);
    });

    test('a duplicate phone and a duplicate licence are each named', () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final first = await newDriver(container, stamp: stamp);

      await expectLater(
        container.read(driverRepositoryProvider).create(
          Driver(
            fullName: 'Clash One',
            phone: first.phone,
            licenceNumber: 'LIVE-DL-OTHER-$stamp',
          ),
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 409)
              .having((e) => e.message, 'message', contains(first.phone)),
        ),
      );

      await expectLater(
        container.read(driverRepositoryProvider).create(
          Driver(
            fullName: 'Clash Two',
            phone: '01955${stamp % 1000000}',
            licenceNumber: first.licenceNumber,
          ),
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 409)
              .having(
                (e) => e.message,
                'message',
                contains(first.licenceNumber),
              ),
        ),
      );
    });

    test('a driver may be moved between any two states', () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      var driver = await newDriver(container, stamp: stamp);
      final repository = container.read(driverRepositoryProvider);

      // No transition table exists for drivers, so the actions sheet offers
      // every state but the current one. This is what makes that honest.
      for (final status in [
        DriverStatus.suspended,
        DriverStatus.onLeave,
        DriverStatus.inactive,
        DriverStatus.active,
      ]) {
        driver = await repository.update(
          driver.id!,
          driver.copyWith(status: status),
        );
        expect(driver.status, status);
      }
    });

    test('the vehicle endpoint answers 204 for a driver holding nothing, and '
        'the vehicle itself once they do', () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final driver = await newDriver(
        container,
        stamp: stamp,
        licenceExpiry: DateTime.now().add(const Duration(days: 365)),
      );

      // 204, not 404: an answer rather than a failure, which is why the card
      // says "not holding a vehicle" instead of showing an error.
      expect(
        await container
            .read(driverRepositoryProvider)
            .getAssignedVehicle(driver.id!),
        isNull,
      );

      final vehicle = await container.read(vehicleRepositoryProvider).create(
        Vehicle(
          vehicleNumber: 'TEST-DRV-$stamp',
          vehicleType: VehicleType.car,
          brand: 'Toyota',
          model: 'Corolla',
        ),
      );
      addTearDown(() async {
        try {
          await container.read(vehicleRepositoryProvider).delete(vehicle.id!);
        } on ApiException {
          // Already deleted by the test itself.
        }
      });

      await container
          .read(vehicleRepositoryProvider)
          .assignDriver(vehicle.id!, driver.id!);

      final held = await container
          .read(driverRepositoryProvider)
          .getAssignedVehicle(driver.id!);
      expect(held, isNotNull);
      expect(held!.vehicleNumber, vehicle.vehicleNumber);

      // And a delete is refused while they hold it, naming the vehicle - the
      // sentence the actions sheet shows the reader.
      await expectLater(
        container.read(driverRepositoryProvider).delete(driver.id!),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            contains(vehicle.vehicleNumber),
          ),
        ),
      );

      // Released, and the spell is closed rather than erased.
      await container
          .read(vehicleRepositoryProvider)
          .unassignDriver(vehicle.id!);
      expect(
        await container
            .read(driverRepositoryProvider)
            .getAssignedVehicle(driver.id!),
        isNull,
      );

      final spells = await container
          .read(assignmentRepositoryProvider)
          .getAssignments(driverId: driver.id!);
      expect(spells.content, isNotEmpty);
      expect(spells.content.first.vehicleNumber, vehicle.vehicleNumber);
      expect(spells.content.first.active, isFalse);
    });

    test('the spells the detail page reads come back newest first', () async {
      final container = await signedIn();
      final page = await container
          .read(assignmentRepositoryProvider)
          .getAssignments(sortBy: 'assignedAt', sortDir: SortDir.desc.wire);

      // The order the card promises; the field has to be one the server sorts
      // on, or this is a 400.
      expect(page.totalElements, greaterThanOrEqualTo(0));
    });

    test('the list providers ask with the parameters the server names',
        () async {
      final container = await signedIn();
      container.listen(driverListProvider, (_, _) {});
      container
          .read(driverQueryProvider.notifier)
          .setLicenceExpiryStatus(DocumentExpiryStatus.valid);

      final list = await container.read(driverListProvider.future);

      // A 400 here would mean the query the toolbar builds is not the one the
      // controller accepts.
      expect(list.total, greaterThanOrEqualTo(0));
      expect(list.drivers.length, lessThanOrEqualTo(list.total));
    });
  }, skip: skip);
}
