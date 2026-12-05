import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/models/expiry_status.dart';
import 'package:stark_vms_app/models/fleet_alert.dart';
import 'package:stark_vms_app/models/maintenance_record.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/models/vehicle_document.dart';
import 'package:stark_vms_app/network/dashboard_api.dart';
import 'package:stark_vms_app/network/document_api.dart';
import 'package:stark_vms_app/network/driver_api.dart';
import 'package:stark_vms_app/network/export_api.dart';
import 'package:stark_vms_app/network/maintenance_api.dart';
import 'package:stark_vms_app/network/photo_api.dart';
import 'package:stark_vms_app/network/vehicle_api.dart';
import 'package:stark_vms_app/repositories/api_exception.dart';
import 'package:stark_vms_app/repositories/dashboard_repository.dart';
import 'package:stark_vms_app/repositories/document_repository.dart';
import 'package:stark_vms_app/repositories/downloaded_file.dart';
import 'package:stark_vms_app/repositories/driver_repository.dart';
import 'package:stark_vms_app/repositories/export_repository.dart';
import 'package:stark_vms_app/repositories/maintenance_repository.dart';
import 'package:stark_vms_app/repositories/photo_repository.dart';
import 'package:stark_vms_app/repositories/vehicle_repository.dart';

import '../network/recording_adapter.dart';

const _emptyPage = '{"content":[],"hasNext":false,"totalElements":0}';

void main() {
  late RecordingAdapter adapter;
  late Dio dio;

  void answer(ResponseBody Function(RequestOptions) responder) {
    adapter = RecordingAdapter(responder);
    dio = Dio(BaseOptions(baseUrl: 'http://localhost:9001/api'))
      ..httpClientAdapter = adapter;
  }

  void answerJson(String body) => answer((_) => jsonResponse(body));

  group('filters leave as the backend spells them', () {
    test('a vehicle filter sends wire names, never Dart enum names', () async {
      answerJson(_emptyPage);

      await VehicleRepository(VehicleApi(dio)).getVehicles(
        status: VehicleStatus.inUse,
        vehicleType: VehicleType.microbus,
        fuelType: FuelType.cng,
        assigned: true,
      );

      final query = queryOf(adapter.lastRequest);
      expect(query['status'], 'IN_USE');
      expect(query['vehicleType'], 'MICROBUS');
      expect(query['fuelType'], 'CNG');
      expect(query['assigned'], true);
    });

    test('a driver filter sends the derived licence verdict', () async {
      answerJson(_emptyPage);

      await DriverRepository(DriverApi(dio)).getDrivers(
        status: DriverStatus.onLeave,
        licenceExpiryStatus: DocumentExpiryStatus.expiringSoon,
      );

      final query = queryOf(adapter.lastRequest);
      expect(query['status'], 'ON_LEAVE');
      expect(query['licenceExpiryStatus'], 'EXPIRING_SOON');
    });

    test('an alert filter sends severity and type', () async {
      answerJson(_emptyPage);

      await DashboardRepository(DashboardApi(dio)).getAlerts(
        severity: AlertSeverity.critical,
        type: AlertType.maintenanceOverdue,
      );

      final query = queryOf(adapter.lastRequest);
      expect(query['severity'], 'CRITICAL');
      expect(query['type'], 'MAINTENANCE_OVERDUE');
    });

    test('a date range leaves as two calendar days', () async {
      answerJson(_emptyPage);

      await MaintenanceRepository(MaintenanceApi(dio)).getRecords(
        maintenanceType: MaintenanceType.acService,
        from: DateTime(2026, 1, 1, 14, 30),
        to: DateTime(2026, 12, 31),
      );

      final query = queryOf(adapter.lastRequest);
      expect(query['maintenanceType'], 'AC_SERVICE');
      // The time of day is dropped; a timestamp here is a 400.
      expect(query['from'], '2026-01-01');
      expect(query['to'], '2026-12-31');
    });

    test('an untouched search box is not sent as a filter', () async {
      answerJson(_emptyPage);

      await VehicleRepository(VehicleApi(dio)).getVehicles(search: '   ');

      expect(queryOf(adapter.lastRequest).containsKey('search'), isFalse);
    });

    test('a typed search is trimmed, not sent with its spaces', () async {
      answerJson(_emptyPage);

      await VehicleRepository(VehicleApi(dio)).getVehicles(search: '  hiace ');

      expect(queryOf(adapter.lastRequest)['search'], 'hiace');
    });

    test('an unset filter is left out entirely', () async {
      answerJson(_emptyPage);

      await VehicleRepository(VehicleApi(dio)).getVehicles(page: 1);

      expect(queryOf(adapter.lastRequest), {'page': 1, 'size': 20});
    });
  });

  group('an answer that is not a failure', () {
    test('a driver holding no vehicle reads as null', () async {
      answer((_) => emptyResponse());

      final held = await DriverRepository(DriverApi(dio)).getAssignedVehicle(7);

      expect(held, isNull);
    });

    test('a vehicle with no photo reads as null, not an error', () async {
      answer(
        (_) => jsonResponse('{"message":"no photo"}', statusCode: 404),
      );

      final bytes = await PhotoRepository(PhotoApi(dio)).getVehiclePhoto(1);

      // The UI draws initials here; a thrown error would make an empty
      // avatar look like a broken app.
      expect(bytes, isNull);
    });

    test('a photo that is there comes back as its bytes', () async {
      answer(
        (_) => bytesResponse(const [137, 80, 78, 71], contentType: 'image/png'),
      );

      final bytes = await PhotoRepository(PhotoApi(dio)).getVehiclePhoto(1);

      expect(bytes, isA<Uint8List>());
      expect(bytes, const [137, 80, 78, 71]);
    });

    test('a photo failure that is not a 404 is still a failure', () async {
      answer(
        (_) => jsonResponse('{"message":"boom"}', statusCode: 500),
      );

      await expectLater(
        PhotoRepository(PhotoApi(dio)).getVehiclePhoto(1),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('a DioException never escapes a repository', () {
    test('a conflict on create arrives as an ApiException', () async {
      answer(
        (_) => jsonResponse(
          '{"status":409,"message":"already exists"}',
          statusCode: 409,
        ),
      );

      try {
        await VehicleRepository(VehicleApi(dio)).create(
          const Vehicle(
            vehicleNumber: 'X',
            vehicleType: VehicleType.car,
            brand: 'B',
            model: 'M',
          ),
        );
        fail('a conflict must be reported');
      } on ApiException catch (failure) {
        expect(failure.isConflict, isTrue);
        expect(failure.message, 'already exists');
      }
    });

    test('a forbidden status change arrives with the server message',
        () async {
      answer(
        (_) => jsonResponse(
          '{"status":409,"message":"A vehicle in maintenance cannot go '
          'straight to in use"}',
          statusCode: 409,
        ),
      );

      await expectLater(
        VehicleRepository(VehicleApi(dio)).changeStatus(
          1,
          VehicleStatus.inUse,
        ),
        throwsA(
          isA<ApiException>().having(
            (failure) => failure.message,
            'message',
            contains('cannot go straight to in use'),
          ),
        ),
      );
    });

    test('an unreachable server is a network error, not a field problem',
        () async {
      answer(
        (options) => throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        ),
      );

      try {
        await VehicleRepository(VehicleApi(dio)).getVehicles();
        fail('an unreachable server must be reported');
      } on ApiException catch (failure) {
        expect(failure.isNetworkError, isTrue);
        expect(failure.hasFieldErrors, isFalse);
      }
    });
  });

  group('uploading a document', () {
    test('the type and the days become form fields', () async {
      answerJson('''
      {"id":5,"vehicleId":1,"vehicleNumber":"X","documentType":"INSURANCE",
       "expiryStatus":"VALID","archived":false}
      ''');

      await DocumentRepository(DocumentApi(dio)).upload(
        1,
        details: DocumentUpload(
          documentType: DocumentType.insurance,
          documentNumber: '  INS-7781  ',
          issueDate: DateTime(2026, 1, 1),
          expiryDate: DateTime(2027, 1, 1),
          notes: '   ',
        ),
        fileBytes: Uint8List.fromList(const [1, 2, 3]),
        fileName: 'insurance.pdf',
        contentType: 'application/pdf',
      );

      expect(fieldsOf(adapter.lastRequest), {
        'documentType': 'INSURANCE',
        'documentNumber': 'INS-7781',
        'issueDate': '2026-01-01',
        'expiryDate': '2027-01-01',
      });
      expect(filePartsOf(adapter.lastRequest), ['file']);
    });

    test('a renewal sends no type, so it cannot change one', () async {
      answerJson('''
      {"id":11,"vehicleId":1,"vehicleNumber":"X","documentType":"INSURANCE",
       "expiryStatus":"VALID","archived":false}
      ''');

      await DocumentRepository(DocumentApi(dio)).renew(
        1,
        5,
        details: const DocumentUpload(
          documentType: DocumentType.taxToken,
          expiryDate: null,
        ),
        fileBytes: Uint8List.fromList(const [1, 2, 3]),
        fileName: 'renewed.pdf',
      );

      // Even though a type was handed in, the renewal endpoint does not take
      // one - the paper keeps the type it already had.
      expect(fieldsOf(adapter.lastRequest), isEmpty);
      expect(adapter.lastRequest.path, '/vehicles/1/documents/5/renew');
    });
  });

  group('exporting', () {
    test('a CSV comes back with the name the backend chose', () async {
      answer(
        (_) => bytesResponse(
          utf8.encode('﻿id,vehicleNumber\r\n'),
          contentType: 'text/csv;charset=UTF-8',
          contentDisposition: 'attachment; filename="vehicles-2026-12-05.csv"',
        ),
      );

      final file = await ExportRepository(ExportApi(dio)).vehicles(
        status: VehicleStatus.available,
      );

      expect(file.fileName, 'vehicles-2026-12-05.csv');
      expect(file.contentType, contains('text/csv'));
      expect(file.sizeBytes, greaterThan(0));
      expect(queryOf(adapter.lastRequest)['status'], 'AVAILABLE');
    });

    test('a refusal keeps the row count, which is the actionable part',
        () async {
      answer(
        (_) => bytesResponse(
          utf8.encode(
            jsonEncode({
              'status': 400,
              'message': 'This export would contain 12000 rows, which is more '
                  'than the limit of 10000. Narrow it with the filters and '
                  'try again',
            }),
          ),
          statusCode: 400,
          contentType: 'application/json',
        ),
      );

      try {
        await ExportRepository(ExportApi(dio)).drivers();
        fail('a refused export must be reported');
      } on ApiException catch (failure) {
        expect(failure.isValidationError, isTrue);
        expect(failure.message, contains('12000 rows'));
      }
    });

    test('a success that is not a CSV is refused rather than saved', () async {
      answer(
        (_) => bytesResponse(
          utf8.encode('<html>login</html>'),
          contentType: 'text/html',
        ),
      );

      // Writing this to disk would hand the user a .csv that opens as a web
      // page, which looks like a corrupt export rather than a wrong answer.
      await expectLater(
        ExportRepository(ExportApi(dio)).vehicles(),
        throwsA(
          isA<ApiException>().having(
            (failure) => failure.message,
            'message',
            contains('instead of a CSV'),
          ),
        ),
      );
    });

    test('with no header, the fallback name still ends in .csv', () async {
      answer(
        (_) => bytesResponse(
          utf8.encode('id\r\n'),
          contentType: 'text/csv',
        ),
      );

      final file = await ExportRepository(ExportApi(dio)).assignments();

      expect(file.fileName, 'assignments.csv');
    });
  });

  group('a file name in a header', () {
    test('is read out of the quoted form the backend sends', () {
      expect(
        fileNameFrom('attachment; filename="vehicles-2026-12-05.csv"'),
        'vehicles-2026-12-05.csv',
      );
    });

    test('is read out of the bare form too', () {
      expect(fileNameFrom('attachment; filename=scan.pdf'), 'scan.pdf');
    });

    test('prefers the extended form, which can carry any characters', () {
      // Encoded here rather than written out by hand: a Bengali name is
      // several bytes a character, and a hand-typed escape is a test that
      // checks its own typo.
      const name = 'গাড়ি.csv';
      final encoded = Uri.encodeComponent(name);

      expect(
        fileNameFrom(
          'attachment; filename="fallback.csv"; '
          "filename*=UTF-8''$encoded",
        ),
        name,
      );
    });

    test('is null when there is no header, so a fallback is used', () {
      expect(fileNameFrom(null), isNull);
      expect(fileNameFrom('attachment'), isNull);
    });
  });
}
