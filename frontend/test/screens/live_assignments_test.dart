@Tags(['live'])
library;

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/assignment_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/providers/vehicle_providers.dart' show SortDir;
import 'package:stark_vms_app/repositories/api_exception.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';

import '../hive_fixture.dart';

/// The assignment history against the running backend.
///
/// Off unless `VMS_LIVE=1`. What only a live run can prove: that a spell is
/// opened by handing a vehicle over and closed by taking it back, that handing
/// it to the same driver again writes nothing rather than cutting one stretch
/// of driving in two, that handing it to somebody else closes the first spell
/// and opens a second, that the day count and the `active` flag are the
/// server's, that a deleted driver's spells survive under the recorded name,
/// and that a range reading backwards is answered empty rather than refused -
/// which is why this screen sets its two ends independently.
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

  group('the assignment history against the running backend', () {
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

    /// A vehicle of this test's own. Deleting it takes its spells with it,
    /// which is the backend's own cascade.
    Future<Vehicle> newVehicle(ProviderContainer container, String tag) async {
      final vehicle = await container.read(vehicleRepositoryProvider).create(
        Vehicle(
          vehicleNumber: 'TEST-ASG-$tag',
          vehicleType: VehicleType.truck,
          brand: 'Tata',
          model: 'LPT',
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

    Future<Driver> newDriver(ProviderContainer container, String tag) async {
      final driver = await container.read(driverRepositoryProvider).create(
        Driver(
          fullName: 'Test Driver $tag',
          phone: '017${tag.substring(tag.length - 8)}',
          licenceNumber: 'LIC-$tag',
          licenceExpiryDate: DateTime.now().add(const Duration(days: 400)),
        ),
      );
      addTearDown(() async {
        try {
          await container.read(driverRepositoryProvider).delete(driver.id!);
        } on ApiException {
          // Already gone, or still holding a vehicle the test released.
        }
      });
      return driver;
    }

    test('every sort field the toolbar offers is one the server accepts',
        () async {
      final container = await signedIn();
      final meta = await container.read(metaRepositoryProvider).getMeta();
      final fields = meta.lists.assignments.sortableFields;

      expect(fields, isNotEmpty);
      for (final field in fields) {
        final page = await container
            .read(assignmentRepositoryProvider)
            .getAssignments(size: 1, sortBy: field, sortDir: SortDir.asc.wire);
        expect(page.content.length, lessThanOrEqualTo(1));
      }
    });

    test('handing a vehicle over opens a spell the server stamps', () async {
      final container = await signedIn();
      final tag = '${DateTime.now().millisecondsSinceEpoch}';
      final vehicle = await newVehicle(container, tag);
      final driver = await newDriver(container, tag);

      await container
          .read(vehicleRepositoryProvider)
          .assignDriver(vehicle.id!, driver.id!);

      final page = await container
          .read(assignmentRepositoryProvider)
          .getAssignments(vehicleId: vehicle.id);
      final spell = page.content.single;

      expect(spell.vehicleId, vehicle.id);
      expect(spell.driverId, driver.id);
      expect(spell.driverName, driver.fullName);
      // The moments and the count are the server's; the client reads them.
      expect(spell.assignedAt, isNotNull);
      expect(spell.releasedAt, isNull);
      expect(spell.active, isTrue);
      expect(spell.days, 0);

      await container
          .read(vehicleRepositoryProvider)
          .unassignDriver(vehicle.id!);
    });

    test('taking it back closes that spell and leaves it in the history',
        () async {
      final container = await signedIn();
      final tag = '${DateTime.now().millisecondsSinceEpoch}';
      final vehicle = await newVehicle(container, tag);
      final driver = await newDriver(container, tag);
      final vehicles = container.read(vehicleRepositoryProvider);

      await vehicles.assignDriver(vehicle.id!, driver.id!);
      await vehicles.unassignDriver(vehicle.id!);

      final page = await container
          .read(assignmentRepositoryProvider)
          .getAssignments(vehicleId: vehicle.id);
      final spell = page.content.single;

      // One row, now closed: taking a vehicle back is not a deletion.
      expect(spell.releasedAt, isNotNull);
      expect(spell.active, isFalse);
    });

    test('handing it to the same driver again writes nothing', () async {
      final container = await signedIn();
      final tag = '${DateTime.now().millisecondsSinceEpoch}';
      final vehicle = await newVehicle(container, tag);
      final driver = await newDriver(container, tag);
      final vehicles = container.read(vehicleRepositoryProvider);

      await vehicles.assignDriver(vehicle.id!, driver.id!);
      await vehicles.assignDriver(vehicle.id!, driver.id!);

      final page = await container
          .read(assignmentRepositoryProvider)
          .getAssignments(vehicleId: vehicle.id);

      // One continuous stretch of driving, not two: cutting it in two would
      // make a repeated assignment look like a change of hands.
      expect(page.content, hasLength(1));
      expect(page.content.single.active, isTrue);

      await vehicles.unassignDriver(vehicle.id!);
    });

    test('handing it to somebody else closes the first spell and opens a '
        'second', () async {
      final container = await signedIn();
      final tag = '${DateTime.now().millisecondsSinceEpoch}';
      final vehicle = await newVehicle(container, tag);
      final first = await newDriver(container, tag);
      final second = await newDriver(container, '${tag}2');
      final vehicles = container.read(vehicleRepositoryProvider);

      await vehicles.assignDriver(vehicle.id!, first.id!);
      await vehicles.assignDriver(vehicle.id!, second.id!);

      final page = await container
          .read(assignmentRepositoryProvider)
          .getAssignments(vehicleId: vehicle.id);

      expect(page.content, hasLength(2));
      // Newest first, which is the server's default order.
      expect(page.content.first.driverId, second.id);
      expect(page.content.first.active, isTrue);
      expect(page.content.last.driverId, first.id);
      expect(page.content.last.active, isFalse);
      expect(page.content.last.releasedAt, isNotNull);

      await vehicles.unassignDriver(vehicle.id!);
    });

    test('active true and false are two halves of the same history', () async {
      final container = await signedIn();
      final tag = '${DateTime.now().millisecondsSinceEpoch}';
      final vehicle = await newVehicle(container, tag);
      final first = await newDriver(container, tag);
      final second = await newDriver(container, '${tag}2');
      final vehicles = container.read(vehicleRepositoryProvider);
      final assignments = container.read(assignmentRepositoryProvider);

      await vehicles.assignDriver(vehicle.id!, first.id!);
      await vehicles.assignDriver(vehicle.id!, second.id!);

      final open = await assignments.getAssignments(
        vehicleId: vehicle.id,
        active: true,
      );
      final finished = await assignments.getAssignments(
        vehicleId: vehicle.id,
        active: false,
      );

      expect(open.content.map((s) => s.driverId), [second.id]);
      expect(finished.content.map((s) => s.driverId), [first.id]);

      await vehicles.unassignDriver(vehicle.id!);
    });

    test('the search matches the name recorded on the spell', () async {
      final container = await signedIn();
      final tag = '${DateTime.now().millisecondsSinceEpoch}';
      final vehicle = await newVehicle(container, tag);
      final driver = await newDriver(container, tag);
      final vehicles = container.read(vehicleRepositoryProvider);

      await vehicles.assignDriver(vehicle.id!, driver.id!);
      await vehicles.unassignDriver(vehicle.id!);

      // Renamed after the spell closed: the history still finds it under the
      // name it was handed over with, which is what the placeholder says.
      await container.read(driverRepositoryProvider).update(
        driver.id!,
        driver.copyWith(fullName: 'Renamed Person $tag'),
      );

      final byRecordedName = await container
          .read(assignmentRepositoryProvider)
          .getAssignments(search: 'Test Driver $tag');
      expect(byRecordedName.content, hasLength(1));

      final byNewName = await container
          .read(assignmentRepositoryProvider)
          .getAssignments(search: 'Renamed Person $tag');
      expect(byNewName.content, isEmpty);
    });

    test('a deleted driver keeps their spells, without an id to filter on',
        () async {
      final container = await signedIn();
      final tag = '${DateTime.now().millisecondsSinceEpoch}';
      final vehicle = await newVehicle(container, tag);
      final driver = await newDriver(container, tag);
      final vehicles = container.read(vehicleRepositoryProvider);
      final assignments = container.read(assignmentRepositoryProvider);

      await vehicles.assignDriver(vehicle.id!, driver.id!);
      await vehicles.unassignDriver(vehicle.id!);
      await container.read(driverRepositoryProvider).delete(driver.id!);

      final history = await assignments.getAssignments(vehicleId: vehicle.id);
      final spell = history.content.single;

      // The name was copied onto the spell when it opened, so which vehicles
      // they had held is not erased with the record.
      expect(spell.driverName, 'Test Driver $tag');
      expect(spell.driverId, isNull);

      // With no driver to join to, a driverId filter cannot reach it - which
      // is why a spell's sheet offers no way through to a deleted driver.
      final byDriver = await assignments.getAssignments(driverId: driver.id);
      expect(byDriver.content, isEmpty);
    });

    test('a range reading backwards is answered empty, not refused', () async {
      final container = await signedIn();

      // The difference from the maintenance list, and the reason this screen
      // sets its two ends independently: there is nothing here to refuse.
      final page = await container
          .read(assignmentRepositoryProvider)
          .getAssignments(
            from: DateTime(2026, 6, 1),
            to: DateTime(2026, 1, 1),
          );

      expect(page.content, isEmpty);
      expect(page.totalElements, 0);
    });

    test('the range is inclusive and counts the day a spell began', () async {
      final container = await signedIn();
      final tag = '${DateTime.now().millisecondsSinceEpoch}';
      final vehicle = await newVehicle(container, tag);
      final driver = await newDriver(container, tag);
      final vehicles = container.read(vehicleRepositoryProvider);
      final assignments = container.read(assignmentRepositoryProvider);
      final today = DateTime.now();

      await vehicles.assignDriver(vehicle.id!, driver.id!);

      final includingToday = await assignments.getAssignments(
        vehicleId: vehicle.id,
        from: today,
        to: today,
      );
      expect(includingToday.content, hasLength(1));

      final upToYesterday = await assignments.getAssignments(
        vehicleId: vehicle.id,
        to: today.subtract(const Duration(days: 1)),
      );
      expect(upToYesterday.content, isEmpty);

      await vehicles.unassignDriver(vehicle.id!);
    });

    test('the list providers ask with the parameters the server names',
        () async {
      final container = await signedIn();
      container.listen(assignmentListProvider, (_, _) {});
      container.read(assignmentQueryProvider.notifier)
        ..setActive(false)
        ..setFrom(DateTime.now().subtract(const Duration(days: 365)))
        ..setTo(DateTime.now());

      final list = await container.read(assignmentListProvider.future);

      // A 400 here would mean the query the toolbar builds is not the one the
      // controller accepts.
      expect(list.total, greaterThanOrEqualTo(0));
      expect(list.spells.length, lessThanOrEqualTo(list.total));
    });

    test('the notifier\'s two acts write the history the list then reads',
        () async {
      final container = await signedIn();
      final tag = '${DateTime.now().millisecondsSinceEpoch}';
      final vehicle = await newVehicle(container, tag);
      final driver = await newDriver(container, tag);

      container.listen(assignmentListProvider, (_, _) {});
      container.read(assignmentQueryProvider.notifier).setVehicle(vehicle.id);
      await container.read(assignmentListProvider.future);

      final notifier = container.read(assignmentListProvider.notifier);
      await notifier.assign(vehicle.id!, driver.id!);
      var list = await container.read(assignmentListProvider.future);
      expect(list.spells.single.active, isTrue);

      await notifier.release(vehicle.id!);
      list = await container.read(assignmentListProvider.future);
      expect(list.spells.single.active, isFalse);
      expect(list.spells.single.releasedAt, isNotNull);
    });

    test('deleting a vehicle takes its spells with it', () async {
      final container = await signedIn();
      final tag = '${DateTime.now().millisecondsSinceEpoch}';
      final vehicle = await newVehicle(container, tag);
      final driver = await newDriver(container, tag);
      final vehicles = container.read(vehicleRepositoryProvider);

      await vehicles.assignDriver(vehicle.id!, driver.id!);
      await vehicles.unassignDriver(vehicle.id!);
      await vehicles.delete(vehicle.id!);

      // No 404 here, unlike a vehicle's services: the history is a fleet-wide
      // list filtered by id, so a vehicle that is gone has no spells rather
      // than being missing.
      final page = await container
          .read(assignmentRepositoryProvider)
          .getAssignments(vehicleId: vehicle.id);
      expect(page.content, isEmpty);
    });
  }, skip: skip);
}
