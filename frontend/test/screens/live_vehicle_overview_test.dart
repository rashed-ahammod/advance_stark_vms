@Tags(['live'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/models/expiry_status.dart';
import 'package:stark_vms_app/models/fleet_alert.dart';
import 'package:stark_vms_app/models/maintenance_record.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/models/vehicle_document.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/api_exception.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';

import '../hive_fixture.dart';

/// The overview against the running backend.
///
/// Off unless `VMS_LIVE=1`. Plain tests rather than widget tests: there is no
/// screen in them, and what they are for is the response - that one request
/// really does carry the vehicle, its driver, its papers, its services, its
/// spells and its alerts, that the figures in it agree with the endpoints they
/// summarise, and that the day they were all counted against is one day.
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

  /// A one-pixel PNG, which is a real image as far as the server is concerned.
  final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFAAH/'
    'q842iQAAAABJRU5ErkJggg==',
  );

  group('the overview against the running backend', () {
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

    test('one request carries the whole screen, counted against one day',
        () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final today = DateTime.now();

      final vehicle = await container
          .read(vehicleRepositoryProvider)
          .create(
            Vehicle(
              vehicleNumber: 'TEST-OVER-$stamp',
              vehicleType: VehicleType.bus,
              brand: 'Ashok Leyland',
              model: 'Viking',
              manufacturingYear: 2017,
              fuelType: FuelType.diesel,
              seatingCapacity: 52,
              currentOdometer: 210000,
            ),
          );
      final vehicleId = vehicle.id!;

      final driver = await container
          .read(driverRepositoryProvider)
          .create(
            Driver(
              fullName: 'Overview Driver $stamp',
              phone: '01777${stamp % 1000000}',
              licenceNumber: 'OV-DL-$stamp',
              licenceExpiryDate: today.add(const Duration(days: 500)),
            ),
          );
      final driverId = driver.id!;

      // Registered once both exist, and in this order: deleting the vehicle
      // releases the driver's spell, so the driver can then go too.
      addTearDown(() async {
        await container.read(vehicleRepositoryProvider).delete(vehicleId);
        await container.read(driverRepositoryProvider).delete(driverId);
      });

      // One lapsed paper and one still good, so both ends of the bucket
      // classification are exercised by the server's own rule.
      await container.read(documentRepositoryProvider).upload(
        vehicleId,
        details: DocumentUpload(
          documentType: DocumentType.insurance,
          documentNumber: 'INS-$stamp',
          expiryDate: today.subtract(const Duration(days: 6)),
        ),
        fileBytes: Uint8List.fromList(png),
        fileName: 'insurance.png',
        contentType: 'image/png',
      );
      await container.read(documentRepositoryProvider).upload(
        vehicleId,
        details: DocumentUpload(
          documentType: DocumentType.taxToken,
          expiryDate: today.add(const Duration(days: 300)),
        ),
        fileBytes: Uint8List.fromList(png),
        fileName: 'tax.png',
        contentType: 'image/png',
      );

      await container.read(maintenanceRepositoryProvider).create(
        vehicleId,
        MaintenanceRecord(
          serviceDate: today.subtract(const Duration(days: 40)),
          maintenanceType: MaintenanceType.brakeService,
          cost: 7800,
          workshopName: 'Live Test Workshop',
          odometerReading: 209000,
          nextServiceDate: today.add(const Duration(days: 50)),
        ),
      );

      await container
          .read(vehicleRepositoryProvider)
          .assignDriver(vehicleId, driverId);
      await container.read(photoRepositoryProvider).saveVehiclePhoto(
        vehicleId,
        bytes: Uint8List.fromList(png),
        fileName: 'bus.png',
        contentType: 'image/png',
      );

      final overview = await container
          .read(vehicleRepositoryProvider)
          .getOverview(vehicleId);

      // The vehicle, as the list sends it.
      expect(overview.vehicle.vehicleNumber, 'TEST-OVER-$stamp');
      expect(overview.vehicle.hasPhoto, isTrue);
      expect(overview.vehicle.photoUpdatedAt, isNotNull);

      // The driver, with the licence the backend judged.
      expect(overview.driver?.fullName, contains('Overview Driver'));
      expect(overview.driver?.licenceExpiryStatus, DocumentExpiryStatus.valid);
      expect(overview.assignments.current?.active, isTrue);
      expect(overview.assignments.total, 1);

      // The papers: the buckets add up to the current set, which is the
      // backend's documented invariant, and the one to renew first is the
      // lapsed one even though the other expires later.
      final papers = overview.documents;
      expect(papers.total, 2);
      expect(
        papers.expired + papers.expiringSoon + papers.valid + papers.noExpiry,
        papers.total,
      );
      expect(papers.expired, 1);
      expect(papers.nextToExpire?.documentType, DocumentType.insurance);
      expect(
        papers.nextToExpire?.expiryStatus,
        DocumentExpiryStatus.expired,
      );
      expect(papers.warningDays, greaterThan(0));

      // The services, with the plan the newest one left behind.
      expect(overview.maintenance.totalRecords, 1);
      expect(overview.maintenance.totalCost, 7800);
      expect(
        overview.maintenance.lastService?.maintenanceType,
        MaintenanceType.brakeService,
      );
      expect(overview.maintenance.daysUntilNextService, isNotNull);
      expect(overview.maintenance.daysUntilNextService, greaterThan(0));

      // Its own share of the fleet feed: the lapsed insurance, by the feed's
      // own definition of an alert.
      expect(
        overview.alerts.any(
          (alert) =>
              alert.type == AlertType.documentExpired &&
              alert.referenceType == DocumentType.insurance.wire,
        ),
        isTrue,
      );

      // And one day for all of it, which is what the screen prints.
      expect(overview.asOf.year, today.year);
      expect(overview.asOf.month, today.month);
      expect(overview.asOf.day, today.day);

      // The photo comes back through the client, because reading it needs the
      // token the screen's image widget does not have.
      final bytes = await container
          .read(photoRepositoryProvider)
          .getVehiclePhoto(vehicleId);
      expect(bytes, isNotNull);
      expect(bytes, isNotEmpty);

      await container
          .read(vehicleRepositoryProvider)
          .unassignDriver(vehicleId);
    });

    test('a fresh vehicle is all zeros and nulls, and renders as such',
        () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vehicle = await container
          .read(vehicleRepositoryProvider)
          .create(
            Vehicle(
              vehicleNumber: 'TEST-BARE-$stamp',
              vehicleType: VehicleType.motorcycle,
              brand: 'Bajaj',
              model: 'Discover',
            ),
          );
      final vehicleId = vehicle.id!;
      addTearDown(
        () => container.read(vehicleRepositoryProvider).delete(vehicleId),
      );

      final overview = await container
          .read(vehicleRepositoryProvider)
          .getOverview(vehicleId);

      // The state a newly added vehicle is in, which the screen has to show
      // without inventing a plan, a driver or a paper.
      expect(overview.driver, isNull);
      expect(overview.documents.total, 0);
      expect(overview.documents.nextToExpire, isNull);
      expect(overview.maintenance.totalRecords, 0);
      expect(overview.maintenance.lastService, isNull);
      expect(overview.maintenance.nextServiceDate, isNull);
      expect(overview.maintenance.daysUntilNextService, isNull);
      expect(overview.assignments.total, 0);
      expect(overview.assignments.current, isNull);
      expect(overview.alerts, isEmpty);
      expect(overview.vehicle.hasPhoto, isFalse);
    });

    test('a vehicle that is gone is a 404, not an empty overview', () async {
      final container = await signedIn();

      await expectLater(
        container.read(vehicleRepositoryProvider).getOverview(987654321),
        throwsA(
          isA<ApiException>().having(
            (error) => error.isNotFound,
            'isNotFound',
            isTrue,
          ),
        ),
      );
    });
  }, skip: skip);
}
