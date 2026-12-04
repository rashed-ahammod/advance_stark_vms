@Tags(['live'])
library;

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/models/api_meta.dart';
import 'package:stark_vms_app/models/auth.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/models/expiry_status.dart';
import 'package:stark_vms_app/models/fleet_alert.dart';
import 'package:stark_vms_app/models/maintenance_record.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/models/vehicle_document.dart';
import 'package:stark_vms_app/network/auth_api.dart';
import 'package:stark_vms_app/network/dashboard_api.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/network/driver_api.dart';
import 'package:stark_vms_app/network/export_api.dart';
import 'package:stark_vms_app/network/maintenance_api.dart';
import 'package:stark_vms_app/network/meta_api.dart';
import 'package:stark_vms_app/network/vehicle_api.dart';

/// Checks against a backend that is actually running.
///
/// Off unless `VMS_LIVE=1` is in the environment, so a plain `flutter test`
/// needs no server. What it proves is the part a mocked adapter cannot: that
/// these paths exist, that these parameter names are the ones the backend
/// binds, and that the enum values this client can spell are the ones it
/// accepts.
void main() {
  final username = Platform.environment['ADMIN_USERNAME'];
  final password = Platform.environment['ADMIN_PASSWORD'];
  final skip = Platform.environment['VMS_LIVE'] == '1'
      ? null
      : 'set VMS_LIVE=1, with the backend running, to include this';

  late Dio dio;
  late ApiMeta meta;

  setUpAll(() async {
    if (skip != null) {
      return;
    }
    if (username == null || password == null) {
      fail('ADMIN_USERNAME and ADMIN_PASSWORD must be set for a live run');
    }
    String? token;
    dio = createDioClient(readToken: () => token, onUnauthorized: () {});
    final login = await AuthApi(dio).login(
      LoginRequest(username: username, password: password),
    );
    token = login.token;
    meta = await MetaApi(dio).getMeta();
  });

  test('the token opens the API, and names the user back', () async {
    final me = await AuthApi(dio).me();

    expect(me.username, username);
  }, skip: skip);

  test('every enum this client knows is one the live backend accepts', () {
    expect(_wireNames(VehicleType.values, _vehicleType).toSet(),
        meta.enums.vehicleType.toSet());
    expect(_wireNames(FuelType.values, _fuelType).toSet(),
        meta.enums.fuelType.toSet());
    expect(_wireNames(VehicleStatus.values, _vehicleStatus).toSet(),
        meta.enums.vehicleStatus.toSet());
    expect(_wireNames(DriverStatus.values, _driverStatus).toSet(),
        meta.enums.driverStatus.toSet());
    expect(_wireNames(DocumentType.values, _documentType).toSet(),
        meta.enums.documentType.toSet());
    expect(_wireNames(MaintenanceType.values, _maintenanceType).toSet(),
        meta.enums.maintenanceType.toSet());
    expect(_wireNames(DocumentExpiryStatus.values, _expiryStatus).toSet(),
        meta.enums.expiryStatus.toSet());
    expect(_wireNames(AlertType.values, _alertType).toSet(),
        meta.enums.alertType.toSet());
    expect(_wireNames(AlertSeverity.values, _alertSeverity).toSet(),
        meta.enums.alertSeverity.toSet());
  }, skip: skip);

  test('the transition table parses with status keys', () {
    expect(meta.vehicleStatusTransitions.keys.toSet(),
        VehicleStatus.values.toSet());
  }, skip: skip);

  test('the page size this client asks for is one the backend allows', () {
    expect(meta.limits.maxPageSize, greaterThanOrEqualTo(20));
  }, skip: skip);

  test('every list endpoint answers, filters and sorting included', () async {
    final vehicles = await VehicleApi(dio).getVehicles(
      size: 5,
      status: 'AVAILABLE',
      sortBy: meta.lists.vehicles.defaultSortBy,
      sortDir: meta.lists.vehicles.defaultSortDir,
    );
    expect(vehicles.totalElements, greaterThanOrEqualTo(0));

    final drivers = await DriverApi(dio).getDrivers(
      size: 5,
      licenceExpiryStatus: 'EXPIRED',
      sortBy: meta.lists.drivers.defaultSortBy,
      sortDir: meta.lists.drivers.defaultSortDir,
    );
    expect(drivers.totalElements, greaterThanOrEqualTo(0));

    final records = await MaintenanceApi(dio).getRecords(
      size: 5,
      from: '2020-01-01',
      to: '2030-12-31',
      sortBy: meta.lists.maintenance.defaultSortBy,
      sortDir: meta.lists.maintenance.defaultSortDir,
    );
    expect(records.totalElements, greaterThanOrEqualTo(0));

    final alerts = await DashboardApi(dio).getAlerts(size: 5);
    expect(alerts.totalElements, greaterThanOrEqualTo(0));
  }, skip: skip);

  test('the dashboard answers with one day for every figure', () async {
    final summary = await DashboardApi(dio).getSummary();

    expect(summary.documents.warningDays,
        meta.limits.documentExpiryWarningDays);
  }, skip: skip);

  test('an export answers with a CSV and a file name', () async {
    final response = await ExportApi(dio).exportVehicles();

    expect(response.response.headers.value('content-type'),
        contains('text/csv'));
    expect(response.response.headers.value('content-disposition'),
        contains('.csv'));
  }, skip: skip);

  test('an unknown sortBy is refused rather than ignored', () async {
    await expectLater(
      VehicleApi(dio).getVehicles(sortBy: 'nonsense'),
      throwsA(
        isA<DioException>().having(
          (error) => error.response?.statusCode,
          'status',
          400,
        ),
      ),
    );
  }, skip: skip);

  test('a size above the cap is refused', () async {
    await expectLater(
      VehicleApi(dio).getVehicles(size: meta.limits.maxPageSize + 1),
      throwsA(isA<DioException>()),
    );
  }, skip: skip);
}

List<String> _wireNames<T>(List<T> values, String Function(T) wire) =>
    values.map(wire).toList();

String _vehicleType(VehicleType value) => Vehicle(
  vehicleNumber: 'X',
  vehicleType: value,
  brand: 'B',
  model: 'M',
).toJson()['vehicleType'] as String;

String _fuelType(FuelType value) => Vehicle(
  vehicleNumber: 'X',
  vehicleType: VehicleType.car,
  brand: 'B',
  model: 'M',
  fuelType: value,
).toJson()['fuelType'] as String;

String _vehicleStatus(VehicleStatus value) => Vehicle(
  vehicleNumber: 'X',
  vehicleType: VehicleType.car,
  brand: 'B',
  model: 'M',
  status: value,
).toJson()['status'] as String;

String _driverStatus(DriverStatus value) => Driver(
  fullName: 'N',
  phone: 'P',
  licenceNumber: 'L',
  status: value,
).toJson()['status'] as String;

String _maintenanceType(MaintenanceType value) => MaintenanceRecord(
  serviceDate: DateTime(2026),
  maintenanceType: value,
).toJson()['maintenanceType'] as String;

String _documentType(DocumentType value) => VehicleDocument(
  id: 1,
  vehicleId: 1,
  vehicleNumber: 'X',
  documentType: value,
  expiryStatus: DocumentExpiryStatus.noExpiry,
).toJson()['documentType'] as String;

String _expiryStatus(DocumentExpiryStatus value) => VehicleDocument(
  id: 1,
  vehicleId: 1,
  vehicleNumber: 'X',
  documentType: DocumentType.other,
  expiryStatus: value,
).toJson()['expiryStatus'] as String;

String _alertType(AlertType value) => FleetAlert(
  type: value,
  severity: AlertSeverity.warning,
  daysRemaining: 0,
).toJson()['type'] as String;

String _alertSeverity(AlertSeverity value) => FleetAlert(
  type: AlertType.documentExpired,
  severity: value,
  daysRemaining: 0,
).toJson()['severity'] as String;
