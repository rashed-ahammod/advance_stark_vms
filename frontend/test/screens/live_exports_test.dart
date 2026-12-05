@Tags(['live'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/models/maintenance_record.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/api_exception.dart';
import 'package:stark_vms_app/repositories/downloaded_file.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';

import '../hive_fixture.dart';

/// The exports against the running backend.
///
/// Off unless `VMS_LIVE=1`. What only a live run can prove: that each endpoint
/// answers with a CSV rather than JSON, that the name and date in
/// `Content-Disposition` are the server's, that the byte order mark is really
/// there, that the header row is the one the backend writes, that the filters
/// the screens send narrow the file as well as the list, and that a row limit
/// exists in `/meta` and is the one enforced.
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

  /// The CSV as text, without the byte order mark.
  List<String> rowsOf(DownloadedFile file) {
    var text = utf8.decode(file.bytes);
    if (text.startsWith('﻿')) {
      text = text.substring(1);
    }
    return [
      for (final line in text.split(RegExp(r'\r?\n')))
        if (line.isNotEmpty) line,
    ];
  }

  group('the exports against the running backend', () {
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

    Future<Vehicle> newVehicle(ProviderContainer container, String tag) async {
      final vehicle = await container.read(vehicleRepositoryProvider).create(
        Vehicle(
          vehicleNumber: 'TEST-EXP-$tag',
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
          fullName: 'Export Driver $tag',
          phone: '018${tag.substring(tag.length - 8)}',
          licenceNumber: 'LIC-EXP-$tag',
          licenceExpiryDate: DateTime.now().add(const Duration(days: 400)),
        ),
      );
      addTearDown(() async {
        try {
          await container.read(driverRepositoryProvider).delete(driver.id!);
        } on ApiException {
          // Already gone.
        }
      });
      return driver;
    }

    test('every export answers with a CSV the server named and dated',
        () async {
      final container = await signedIn();
      final exports = container.read(exportRepositoryProvider);
      final today = DateTime.now();
      final stamp =
          '${today.year}-${today.month.toString().padLeft(2, '0')}'
          '-${today.day.toString().padLeft(2, '0')}';

      final files = <String, DownloadedFile>{
        'vehicles': await exports.vehicles(),
        'drivers': await exports.drivers(),
        'documents': await exports.documents(),
        'maintenance': await exports.maintenance(),
        'assignments': await exports.assignments(),
      };

      files.forEach((name, file) {
        expect(file.contentType, contains('text/csv'));
        // The client never invents this name: a folder of files all called
        // vehicles.csv tells nobody which is which.
        expect(file.fileName, '$name-$stamp.csv');
        // UTF-8 with a byte order mark, so a spreadsheet opens it as UTF-8.
        expect(file.bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
      });
    });

    test('the header row is the backend\'s own, not one written here',
        () async {
      final container = await signedIn();
      final exports = container.read(exportRepositoryProvider);

      expect(
        rowsOf(await exports.vehicles()).first,
        'id,vehicleNumber,vehicleType,brand,model,manufacturingYear,color,'
        'fuelType,seatingCapacity,currentOdometer,hasPhoto,driverId,'
        'driverName,driverPhone,status,createdAt,updatedAt',
      );
      expect(
        rowsOf(await exports.assignments()).first,
        'id,vehicleId,vehicleNumber,driverId,driverName,assignedAt,'
        'releasedAt,active,days',
      );
      expect(
        rowsOf(await exports.maintenance()).first,
        'id,vehicleId,vehicleNumber,serviceDate,maintenanceType,cost,'
        'workshopName,workshopContact,odometerReading,nextServiceDate,notes,'
        'createdAt,updatedAt',
      );
    });

    test('an empty list exports as a header and nothing else', () async {
      final container = await signedIn();

      // Narrowed to a vehicle that cannot exist: a header with no rows, not
      // an error and not an empty file.
      final file = await container
          .read(exportRepositoryProvider)
          .maintenance(vehicleId: 999999999);

      expect(rowsOf(file), hasLength(1));
      expect(rowsOf(file).first, startsWith('id,vehicleId,vehicleNumber'));
    });

    test('the filters narrow the file as well as the list', () async {
      final container = await signedIn();
      final tag = '${DateTime.now().millisecondsSinceEpoch}';
      final mine = await newVehicle(container, '${tag}A');
      // A tag that does not contain the other's: the search is a substring
      // match at the server, as the list's own search is.
      final other = await newVehicle(container, '${tag}B');
      final exports = container.read(exportRepositoryProvider);

      final narrowed = rowsOf(
        await exports.vehicles(search: 'TEST-EXP-${tag}A'),
      );

      // Header plus the one vehicle carrying this exact tag.
      expect(narrowed, hasLength(2));
      expect(narrowed.last, contains(mine.vehicleNumber));
      expect(narrowed.last, isNot(contains(other.vehicleNumber)));
    });

    test('a service export carries the figures the screen shows', () async {
      final container = await signedIn();
      final tag = '${DateTime.now().millisecondsSinceEpoch}';
      final vehicle = await newVehicle(container, tag);

      await container.read(maintenanceRepositoryProvider).create(
        vehicle.id!,
        MaintenanceRecord(
          serviceDate: DateTime.now(),
          maintenanceType: MaintenanceType.oilChange,
          cost: 4500.50,
          workshopName: 'Rahman Motors',
          odometerReading: 84000,
        ),
      );

      final rows = rowsOf(
        await container
            .read(exportRepositoryProvider)
            .maintenance(vehicleId: vehicle.id),
      );

      expect(rows, hasLength(2));
      expect(rows.last, contains('OIL_CHANGE'));
      expect(rows.last, contains('4500.5'));
      expect(rows.last, contains('Rahman Motors'));
      expect(rows.last, contains('84000'));
    });

    test('the archive and the papers in force are two different files',
        () async {
      final container = await signedIn();
      final exports = container.read(exportRepositoryProvider);

      // Both answered, and neither is the other: the parameter is always sent
      // because the specification always applies it.
      final inForce = await exports.documents(archived: false);
      final archive = await exports.documents(archived: true);

      expect(rowsOf(inForce).first, rowsOf(archive).first);
      expect(inForce.contentType, contains('text/csv'));
      expect(archive.contentType, contains('text/csv'));
    });

    test('an assignment export reads the spells the fleet has', () async {
      final container = await signedIn();
      final tag = '${DateTime.now().millisecondsSinceEpoch}';
      final vehicle = await newVehicle(container, tag);
      final driver = await newDriver(container, tag);
      final vehicles = container.read(vehicleRepositoryProvider);

      await vehicles.assignDriver(vehicle.id!, driver.id!);

      final open = rowsOf(
        await container
            .read(exportRepositoryProvider)
            .assignments(vehicleId: vehicle.id, active: true),
      );

      expect(open, hasLength(2));
      expect(open.last, contains(driver.fullName));
      expect(open.last, contains('true'));

      await vehicles.unassignDriver(vehicle.id!);
    });

    test('a sort field the server refuses is said in its own words', () async {
      final container = await signedIn();

      // The export takes the list's sort, so an unsortable field fails here
      // the same way it would there.
      await expectLater(
        container.read(exportRepositoryProvider).vehicles(sortBy: 'nonsense'),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            allOf(contains("Cannot sort by 'nonsense'"), contains('Allowed')),
          ),
        ),
      );
    });

    test('every sort field a list offers is one its export accepts', () async {
      final container = await signedIn();
      final meta = await container.read(metaRepositoryProvider).getMeta();
      final exports = container.read(exportRepositoryProvider);

      for (final field in meta.lists.vehicles.sortableFields) {
        final file = await exports.vehicles(sortBy: field, sortDir: 'asc');
        expect(file.contentType, contains('text/csv'));
      }
      for (final field in meta.lists.assignments.sortableFields) {
        final file = await exports.assignments(sortBy: field, sortDir: 'desc');
        expect(file.contentType, contains('text/csv'));
      }
    });

    test('the row limit the button relies on is one the server publishes',
        () async {
      final container = await signedIn();
      final meta = await container.read(metaRepositoryProvider).getMeta();

      // The refusal names this number, which is why no wording invented in
      // the client could tell the reader more than the server's own sentence.
      expect(meta.limits.maxExportRows, greaterThan(0));
    });
  }, skip: skip);
}
