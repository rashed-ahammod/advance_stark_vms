@Tags(['live'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/models/auth.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/models/maintenance_record.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/network/assignment_api.dart';
import 'package:stark_vms_app/network/auth_api.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/network/document_api.dart';
import 'package:stark_vms_app/network/driver_api.dart';
import 'package:stark_vms_app/network/export_api.dart';
import 'package:stark_vms_app/network/maintenance_api.dart';
import 'package:stark_vms_app/network/photo_api.dart';
import 'package:stark_vms_app/network/vehicle_api.dart';

/// Writes against a running backend, then deletes everything it made.
///
/// Reading proves the paths exist; only writing proves the parts a mock cannot
/// check - that a calendar day in a JSON body is accepted rather than refused,
/// that a multipart upload binds its form fields, and that a photo comes back
/// as the bytes that went in. Off unless `VMS_LIVE=1`.
///
/// Every row it creates carries a `LIVE-TEST` marker in its natural key and is
/// deleted in `tearDownAll`, so a failed run leaves something findable rather
/// than something silent.
void main() {
  final username = Platform.environment['ADMIN_USERNAME'];
  final password = Platform.environment['ADMIN_PASSWORD'];
  final skip = Platform.environment['VMS_LIVE'] == '1'
      ? null
      : 'set VMS_LIVE=1, with the backend running, to include this';

  late Dio dio;
  int? vehicleId;
  int? driverId;

  // A one-pixel PNG, so the photo upload is a real image of a real type.
  final onePixelPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX'
    '8jDQwAAAABJRU5ErkJggg==',
  );

  setUpAll(() async {
    if (skip != null) {
      return;
    }
    String? token;
    dio = createDioClient(readToken: () => token, onUnauthorized: () {});
    final login = await AuthApi(dio).login(
      LoginRequest(username: username!, password: password!),
    );
    token = login.token;
  });

  tearDownAll(() async {
    if (skip != null) {
      return;
    }
    if (vehicleId != null) {
      await VehicleApi(dio).deleteVehicle(vehicleId!);
    }
    if (driverId != null) {
      await DriverApi(dio).deleteDriver(driverId!);
    }
  });

  test('a vehicle and a driver are created and read back', () async {
    final vehicle = await VehicleApi(dio).createVehicle(
      const Vehicle(
        vehicleNumber: 'LIVE-TEST-VEHICLE-0001',
        vehicleType: VehicleType.microbus,
        brand: 'Toyota',
        model: 'Hiace',
        fuelType: FuelType.diesel,
        seatingCapacity: 12,
        currentOdometer: 10000,
      ),
    );
    vehicleId = vehicle.id;

    expect(vehicle.id, isNotNull);
    expect(vehicle.vehicleType, VehicleType.microbus);
    expect(vehicle.status, VehicleStatus.available);
    expect(vehicle.hasPhoto, isFalse);

    // A calendar day in a JSON body: the one thing the backend refuses if it
    // arrives as a timestamp.
    final driver = await DriverApi(dio).createDriver(
      Driver(
        fullName: 'Live Test Driver',
        phone: '+8809000000001',
        licenceNumber: 'LIVE-TEST-LICENCE-0001',
        licenceExpiryDate: DateTime(2027, 3, 15),
        dateOfBirth: DateTime(1990, 5, 20),
        joiningDate: DateTime(2021, 1, 10),
      ),
    );
    driverId = driver.id;

    expect(driver.licenceExpiryDate, DateTime(2027, 3, 15));
    expect(driver.dateOfBirth, DateTime(1990, 5, 20));
    // Derived on the backend from the date it just accepted.
    expect(driver.licenceExpiryStatus, isNotNull);
  }, skip: skip);

  test('a driver holding no vehicle answers empty, not an error', () async {
    final response = await DriverApi(dio).getAssignedVehicle(driverId!);

    expect(response.data, isNull);
  }, skip: skip);

  test('assigning opens a spell and the history shows it', () async {
    final assigned = await VehicleApi(dio).assignDriver(vehicleId!, driverId!);

    expect(assigned.driverId, driverId);
    expect(assigned.hasAssignedDriver, isTrue);

    final held = await DriverApi(dio).getAssignedVehicle(driverId!);
    expect(held.data!.id, vehicleId);

    final spells = await AssignmentApi(dio).getAssignments(
      vehicleId: vehicleId,
      active: true,
    );
    expect(spells.content.single.driverId, driverId);
    expect(spells.content.single.active, isTrue);

    final released = await VehicleApi(dio).unassignDriver(vehicleId!);
    expect(released.driverId, isNull);
  }, skip: skip);

  test('a status change is accepted, and a forbidden one is refused', () async {
    final info = await VehicleApi(dio).getStatus(vehicleId!);
    expect(info.allowedTransitions, contains(VehicleStatus.maintenance));

    final moved = await VehicleApi(dio).changeStatus(vehicleId!, 'MAINTENANCE');
    expect(moved.status, VehicleStatus.maintenance);

    // The transition table forbids maintenance straight to in use.
    await expectLater(
      VehicleApi(dio).changeStatus(vehicleId!, 'IN_USE'),
      throwsA(isA<DioException>()),
    );

    await VehicleApi(dio).changeStatus(vehicleId!, 'AVAILABLE');
  }, skip: skip);

  test('a service record keeps both of its days', () async {
    final record = await MaintenanceApi(dio).createRecord(
      vehicleId!,
      MaintenanceRecord(
        serviceDate: DateTime(2026, 12, 3),
        maintenanceType: MaintenanceType.oilChange,
        cost: 4500.50,
        workshopName: 'Live Test Workshop',
        odometerReading: 10500,
        nextServiceDate: DateTime(2027, 3, 3),
      ),
    );

    expect(record.serviceDate, DateTime(2026, 12, 3));
    expect(record.nextServiceDate, DateTime(2027, 3, 3));
    expect(record.cost, 4500.50);
    expect(record.vehicleId, vehicleId);

    final history = await MaintenanceApi(dio).getVehicleHistory(vehicleId!);
    expect(history.totalElements, 1);

    await MaintenanceApi(dio).deleteRecord(vehicleId!, record.id!);
  }, skip: skip);

  test('a photo goes up, comes back as the same bytes, and is removed',
      () async {
    final saved = await PhotoApi(dio).saveVehiclePhoto(
      vehicleId!,
      MultipartFile.fromBytes(onePixelPng, filename: 'pixel.png'),
    );

    expect(saved.contentType, 'image/png');
    expect(saved.sizeBytes, onePixelPng.length);
    expect(saved.photoUpdatedAt, isNotNull);

    // The stamp on the vehicle is the cache key, and must equal the one the
    // upload answered with - the bug a nanosecond stamp would cause.
    final vehicle = await VehicleApi(dio).getVehicle(vehicleId!);
    expect(vehicle.hasPhoto, isTrue);
    expect(vehicle.photoUpdatedAt, saved.photoUpdatedAt);

    final fetched = await PhotoApi(dio).getVehiclePhoto(vehicleId!);
    expect(fetched.data, onePixelPng);
    expect(
      fetched.response.headers.value('content-type'),
      contains('image/png'),
    );

    await PhotoApi(dio).deleteVehiclePhoto(vehicleId!);
    expect((await VehicleApi(dio).getVehicle(vehicleId!)).hasPhoto, isFalse);
  }, skip: skip);

  test('a document uploads, downloads, renews and archives', () async {
    final uploaded = await DocumentApi(dio).upload(
      vehicleId!,
      MultipartFile.fromBytes(onePixelPng, filename: 'insurance.png'),
      'INSURANCE',
      documentNumber: 'LIVE-TEST-INS-0001',
      issueDate: '2026-01-01',
      expiryDate: '2027-01-01',
      notes: 'Created by a live test',
    );

    // The form fields bound, including the two calendar days.
    expect(uploaded.documentNumber, 'LIVE-TEST-INS-0001');
    expect(uploaded.issueDate, DateTime(2026, 1, 1));
    expect(uploaded.expiryDate, DateTime(2027, 1, 1));
    expect(uploaded.archived, isFalse);

    final file = await DocumentApi(dio).downloadFile(vehicleId!, uploaded.id);
    expect(file.data, onePixelPng);

    final renewed = await DocumentApi(dio).renew(
      vehicleId!,
      uploaded.id,
      MultipartFile.fromBytes(onePixelPng, filename: 'insurance-2027.png'),
      expiryDate: '2028-01-01',
    );

    // A renewal inherits the type and leaves the old paper pointing at it.
    expect(renewed.documentType, uploaded.documentType);
    expect(renewed.expiryDate, DateTime(2028, 1, 1));

    final old = await DocumentApi(dio).getDocument(vehicleId!, uploaded.id);
    expect(old.archived, isTrue);
    expect(old.supersededById, renewed.id);

    await DocumentApi(dio).deleteDocument(vehicleId!, renewed.id);
  }, skip: skip);

  test('an export of one vehicle is a CSV with a byte order mark', () async {
    final response = await ExportApi(dio).exportVehicles(
      search: 'LIVE-TEST-VEHICLE-0001',
    );

    expect(response.data.take(3), const [0xEF, 0xBB, 0xBF]);
    final text = utf8.decode(response.data);
    expect(text, contains('LIVE-TEST-VEHICLE-0001'));
    expect(text, contains('\r\n'));
  }, skip: skip);
}
