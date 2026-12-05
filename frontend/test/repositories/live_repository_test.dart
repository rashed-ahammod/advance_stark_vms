@Tags(['live'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/network/auth_api.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/network/driver_api.dart';
import 'package:stark_vms_app/network/export_api.dart';
import 'package:stark_vms_app/network/photo_api.dart';
import 'package:stark_vms_app/network/vehicle_api.dart';
import 'package:stark_vms_app/repositories/api_exception.dart';
import 'package:stark_vms_app/repositories/auth_repository.dart';
import 'package:stark_vms_app/repositories/driver_repository.dart';
import 'package:stark_vms_app/repositories/export_repository.dart';
import 'package:stark_vms_app/repositories/photo_repository.dart';
import 'package:stark_vms_app/repositories/vehicle_repository.dart';

/// The repository layer against a running backend. Off unless `VMS_LIVE=1`.
///
/// What only a real server can show: that its refusals carry the message the
/// UI will display, and that this layer passes that message through rather
/// than replacing it with something generic.
void main() {
  final username = Platform.environment['ADMIN_USERNAME'];
  final password = Platform.environment['ADMIN_PASSWORD'];
  final skip = Platform.environment['VMS_LIVE'] == '1'
      ? null
      : 'set VMS_LIVE=1, with the backend running, to include this';

  late VehicleRepository vehicles;
  late DriverRepository drivers;
  late PhotoRepository photos;
  late ExportRepository exports;
  int? vehicleId;
  int? driverId;

  setUpAll(() async {
    if (skip != null) {
      return;
    }
    String? token;
    final dio = createDioClient(readToken: () => token, onUnauthorized: () {});
    final login = await AuthRepository(AuthApi(dio)).login(
      username!,
      password!,
    );
    token = login.token;

    vehicles = VehicleRepository(VehicleApi(dio));
    drivers = DriverRepository(DriverApi(dio));
    photos = PhotoRepository(PhotoApi(dio));
    exports = ExportRepository(ExportApi(dio));
  });

  tearDownAll(() async {
    if (skip != null) {
      return;
    }
    if (vehicleId != null) {
      await vehicles.delete(vehicleId!);
    }
    if (driverId != null) {
      await drivers.delete(driverId!);
    }
  });

  test('a wrong password is reported as exactly that', () async {
    String? token;
    final dio = createDioClient(readToken: () => token, onUnauthorized: () {});

    try {
      await AuthRepository(AuthApi(dio)).login(username!, 'not-the-password');
      fail('a wrong password must be refused');
    } on ApiException catch (failure) {
      expect(failure.isUnauthorized, isTrue);
      expect(failure.message, contains('do not match'));
    }
  }, skip: skip);

  test('a missing vehicle is a not-found, not a crash', () async {
    try {
      await vehicles.getVehicle(999999);
      fail('a missing vehicle must be reported');
    } on ApiException catch (failure) {
      expect(failure.isNotFound, isTrue);
    }
  }, skip: skip);

  test('a vehicle with no number is refused field by field', () async {
    try {
      await vehicles.create(
        const Vehicle(
          vehicleNumber: '',
          vehicleType: VehicleType.car,
          brand: '',
          model: 'Corolla',
        ),
      );
      fail('an empty vehicle number must be refused');
    } on ApiException catch (failure) {
      expect(failure.isValidationError, isTrue);
      // This is what lets a form mark the two offending boxes instead of
      // showing one banner above everything.
      expect(failure.fieldError('vehicleNumber'), isNotNull);
      expect(failure.fieldError('brand'), isNotNull);
    }
  }, skip: skip);

  test('a duplicate vehicle number is refused, naming the number', () async {
    final created = await vehicles.create(
      const Vehicle(
        vehicleNumber: 'LIVE-TEST-REPO-0001',
        vehicleType: VehicleType.truck,
        brand: 'Tata',
        model: 'LPT',
      ),
    );
    vehicleId = created.id;

    try {
      await vehicles.create(
        const Vehicle(
          vehicleNumber: 'LIVE-TEST-REPO-0001',
          vehicleType: VehicleType.truck,
          brand: 'Tata',
          model: 'LPT',
        ),
      );
      fail('a duplicate number must be refused');
    } on ApiException catch (failure) {
      expect(failure.isConflict, isTrue);
      expect(failure.message, contains('LIVE-TEST-REPO-0001'));
    }
  }, skip: skip);

  test('the odometer takes the two routes the backend documents', () async {
    // A direct update sets it to exactly what was sent, lower included: that
    // is the correction route, for a reading typed in wrong.
    final corrected = await vehicles.update(
      vehicleId!,
      const Vehicle(
        vehicleNumber: 'LIVE-TEST-REPO-0001',
        vehicleType: VehicleType.truck,
        brand: 'Tata',
        model: 'LPT',
        currentOdometer: 50000,
      ),
    );
    expect(corrected.currentOdometer, 50000);

    final lowered = await vehicles.update(
      vehicleId!,
      const Vehicle(
        vehicleNumber: 'LIVE-TEST-REPO-0001',
        vehicleType: VehicleType.truck,
        brand: 'Tata',
        model: 'LPT',
        currentOdometer: 40000,
      ),
    );
    expect(lowered.currentOdometer, 40000);

    // Omitting it keeps the stored reading, so an ordinary edit cannot erase
    // an odometer by leaving the field untouched.
    final untouched = await vehicles.update(
      vehicleId!,
      const Vehicle(
        vehicleNumber: 'LIVE-TEST-REPO-0001',
        vehicleType: VehicleType.truck,
        brand: 'Tata',
        model: 'LPT',
      ),
    );
    expect(untouched.currentOdometer, 40000);
  }, skip: skip);

  test('a filter and a search reach the right rows', () async {
    final page = await vehicles.getVehicles(
      search: '  LIVE-TEST-REPO-0001  ',
      status: VehicleStatus.available,
      vehicleType: VehicleType.truck,
    );

    expect(page.totalElements, 1);
    expect(page.content.single.id, vehicleId);
  }, skip: skip);

  test('a driver holding nothing reads as null', () async {
    final created = await drivers.create(
      Driver(
        fullName: 'Live Repo Driver',
        phone: '+8809000000002',
        licenceNumber: 'LIVE-TEST-REPO-LICENCE',
        licenceExpiryDate: DateTime(2027, 6, 30),
      ),
    );
    driverId = created.id;

    expect(await drivers.getAssignedVehicle(driverId!), isNull);
  }, skip: skip);

  test('a vehicle with no photo reads as null rather than failing', () async {
    expect(await photos.getVehiclePhoto(vehicleId!), isNull);
  }, skip: skip);

  test('a photo that is not an image is refused, naming the allowed types',
      () async {
    try {
      await photos.saveVehiclePhoto(
        vehicleId!,
        bytes: Uint8List.fromList(const [37, 80, 68, 70]),
        fileName: 'not-an-image.pdf',
        contentType: 'application/pdf',
      );
      fail('a PDF must not be accepted as a photo');
    } on ApiException catch (failure) {
      expect(failure.message.toLowerCase(), contains('image/'));
    }
  }, skip: skip);

  test('an export is a CSV with a dated name', () async {
    final file = await exports.vehicles(search: 'LIVE-TEST-REPO-0001');

    expect(file.contentType, contains('text/csv'));
    expect(file.fileName, startsWith('vehicles-'));
    expect(file.fileName, endsWith('.csv'));
    expect(file.bytes.take(3), const [0xEF, 0xBB, 0xBF]);
  }, skip: skip);

  test('an unknown sort field is refused, not ignored', () async {
    try {
      await vehicles.getVehicles(sortBy: 'nonsense');
      fail('an unknown sort field must be refused');
    } on ApiException catch (failure) {
      expect(failure.isValidationError, isTrue);
      expect(failure.message.toLowerCase(), contains('nonsense'));
    }
  }, skip: skip);
}
