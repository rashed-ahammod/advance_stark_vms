import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/models/maintenance_record.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/network/dashboard_api.dart';
import 'package:stark_vms_app/network/document_api.dart';
import 'package:stark_vms_app/network/driver_api.dart';
import 'package:stark_vms_app/network/export_api.dart';
import 'package:stark_vms_app/network/maintenance_api.dart';
import 'package:stark_vms_app/network/photo_api.dart';
import 'package:stark_vms_app/network/vehicle_api.dart';

import 'recording_adapter.dart';

const _emptyPage = '{"content":[],"hasNext":false,"totalElements":0}';

const _vehicleJson = '''
{"id":1,"vehicleNumber":"DHA-METRO-GA-12-3456","vehicleType":"CAR",
 "brand":"Toyota","model":"Corolla","hasPhoto":false,"status":"AVAILABLE"}
''';

void main() {
  late RecordingAdapter adapter;
  late Dio dio;

  void answerWith(String body) {
    adapter = RecordingAdapter((_) => jsonResponse(body));
    dio = Dio(BaseOptions(baseUrl: 'http://localhost:9001/api'))
      ..httpClientAdapter = adapter;
  }

  void answerWithAdapter(RecordingAdapter custom) {
    adapter = custom;
    dio = Dio(BaseOptions(baseUrl: 'http://localhost:9001/api'))
      ..httpClientAdapter = adapter;
  }

  group('a list request', () {
    test('sends only the filters that were set', () async {
      answerWith(_emptyPage);

      await VehicleApi(dio).getVehicles(page: 2, size: 20, search: 'toyota');

      expect(queryOf(adapter.lastRequest), {
        'page': 2,
        'size': 20,
        'search': 'toyota',
      });
    });

    test('sends enum filters as the backend spells them', () async {
      answerWith(_emptyPage);

      await VehicleApi(dio).getVehicles(
        status: 'IN_USE',
        vehicleType: 'MICROBUS',
        assigned: true,
      );

      final query = queryOf(adapter.lastRequest);
      expect(query['status'], 'IN_USE');
      expect(query['vehicleType'], 'MICROBUS');
      expect(query['assigned'], true);
      // A Dart enum stringified by Dio would read 'VehicleStatus.inUse' and
      // earn a 400 nobody could explain from the UI.
      expect(query['status'], isNot(contains('.')));
    });

    test('a date filter goes as a day, not as a timestamp', () async {
      answerWith(_emptyPage);

      await MaintenanceApi(dio).getRecords(from: '2026-01-01', to: '2026-12-31');

      expect(queryOf(adapter.lastRequest)['from'], '2026-01-01');
      expect(queryOf(adapter.lastRequest)['to'], '2026-12-31');
    });

    test('the alerts feed takes severity and type and nothing else', () async {
      answerWith(_emptyPage);

      await DashboardApi(dio).getAlerts(severity: 'CRITICAL');

      expect(queryOf(adapter.lastRequest), {
        'page': 0,
        'size': 20,
        'severity': 'CRITICAL',
      });
      expect(adapter.lastRequest.path, '/dashboard/alerts');
    });
  });

  group('writing a vehicle', () {
    test('the body is the writable fields, with no derived ones', () async {
      answerWith(_vehicleJson);

      await VehicleApi(dio).createVehicle(
        const Vehicle(
          vehicleNumber: 'DHA-METRO-GA-12-3456',
          vehicleType: VehicleType.car,
          brand: 'Toyota',
          model: 'Corolla',
        ),
      );

      final body = bodyOf(adapter.lastRequest);
      expect(body['vehicleNumber'], 'DHA-METRO-GA-12-3456');
      expect(body['vehicleType'], 'CAR');
      expect(body.containsKey('hasPhoto'), isFalse);
      expect(body.containsKey('createdAt'), isFalse);
      expect(adapter.lastRequest.method, 'POST');
    });

    test('a status change carries nothing but the path', () async {
      answerWith(_vehicleJson);

      await VehicleApi(dio).changeStatus(1, 'MAINTENANCE');

      expect(adapter.lastRequest.method, 'PUT');
      expect(adapter.lastRequest.path, '/vehicles/1/status/MAINTENANCE');
      expect(adapter.lastRequest.data, isNull);
    });

    test('assigning a driver is a path, not a body', () async {
      answerWith(_vehicleJson);

      await VehicleApi(dio).assignDriver(1, 7);

      expect(adapter.lastRequest.path, '/vehicles/1/driver/7');
    });

    test('a service record posts its dates as days', () async {
      answerWith('''
      {"id":3,"vehicleId":1,"vehicleNumber":"DHA-METRO-GA-12-3456",
       "serviceDate":"2026-12-03","maintenanceType":"OIL_CHANGE"}
      ''');

      await MaintenanceApi(dio).createRecord(
        1,
        MaintenanceRecord(
          serviceDate: DateTime(2026, 12, 3),
          maintenanceType: MaintenanceType.oilChange,
          nextServiceDate: DateTime(2027, 3, 3),
          cost: 4500.5,
        ),
      );

      final body = bodyOf(adapter.lastRequest);
      expect(body['serviceDate'], '2026-12-03');
      expect(body['nextServiceDate'], '2027-03-03');
      expect(body['cost'], 4500.5);
      expect(body.containsKey('vehicleId'), isFalse);
      expect(adapter.lastRequest.path, '/vehicles/1/maintenance');
    });
  });

  group('an upload', () {
    test('sends the scan as the file part and the rest as fields', () async {
      answerWith('''
      {"id":5,"vehicleId":1,"vehicleNumber":"DHA-METRO-GA-12-3456",
       "documentType":"INSURANCE","expiryStatus":"VALID","archived":false}
      ''');

      await DocumentApi(dio).upload(
        1,
        MultipartFile.fromBytes(const [1, 2, 3], filename: 'insurance.pdf'),
        'INSURANCE',
        documentNumber: 'INS-2026-7781',
        expiryDate: '2027-11-01',
      );

      expect(filePartsOf(adapter.lastRequest), ['file']);
      expect(fieldsOf(adapter.lastRequest), {
        'documentType': 'INSURANCE',
        'documentNumber': 'INS-2026-7781',
        'expiryDate': '2027-11-01',
      });
      expect(
        adapter.lastRequest.contentType,
        contains('multipart/form-data'),
      );
    });

    test('a renewal names no document type, so it cannot change one', () async {
      answerWith('''
      {"id":11,"vehicleId":1,"vehicleNumber":"DHA-METRO-GA-12-3456",
       "documentType":"INSURANCE","expiryStatus":"VALID","archived":false}
      ''');

      await DocumentApi(dio).renew(
        1,
        5,
        MultipartFile.fromBytes(const [1, 2, 3], filename: 'renewed.pdf'),
        expiryDate: '2027-11-01',
      );

      expect(adapter.lastRequest.path, '/vehicles/1/documents/5/renew');
      expect(fieldsOf(adapter.lastRequest).containsKey('documentType'), isFalse);
    });

    test('a photo is one part and replaces whatever was there', () async {
      answerWith(
        '{"id":1,"contentType":"image/jpeg","sizeBytes":3,'
        '"photoUpdatedAt":"2026-12-05T10:00:00.425959"}',
      );

      final photo = await PhotoApi(dio).saveVehiclePhoto(
        1,
        MultipartFile.fromBytes(const [1, 2, 3], filename: 'bus.jpg'),
      );

      expect(adapter.lastRequest.method, 'PUT');
      expect(adapter.lastRequest.path, '/vehicles/1/photo');
      expect(filePartsOf(adapter.lastRequest), ['file']);
      expect(photo.photoUpdatedAt!.microsecond, 959);
    });
  });

  group('a binary response', () {
    test('a photo comes back as bytes, not as parsed JSON', () async {
      answerWithAdapter(
        RecordingAdapter(
          (_) => bytesResponse(
            const [137, 80, 78, 71],
            contentType: 'image/png',
          ),
        ),
      );

      final response = await PhotoApi(dio).getVehiclePhoto(1);

      expect(response.data, const [137, 80, 78, 71]);
      expect(response.response.headers.value('content-type'), 'image/png');
    });

    test('an export carries the file name the backend chose', () async {
      answerWithAdapter(
        RecordingAdapter(
          (_) => bytesResponse(
            utf8.encode('id,vehicleNumber\r\n'),
            contentType: 'text/csv;charset=UTF-8',
            contentDisposition:
                'attachment; filename="vehicles-2026-12-05.csv"',
          ),
        ),
      );

      final response = await ExportApi(dio).exportVehicles(status: 'AVAILABLE');

      expect(adapter.lastRequest.path, '/export/vehicles');
      expect(queryOf(adapter.lastRequest), {'status': 'AVAILABLE'});
      expect(
        response.response.headers.value('content-disposition'),
        contains('vehicles-2026-12-05.csv'),
      );
      expect(utf8.decode(response.data), startsWith('id,vehicleNumber'));
    });
  });

  group('an empty body', () {
    test('a driver holding no vehicle is null, not a parse failure', () async {
      answerWithAdapter(RecordingAdapter((_) => emptyResponse()));

      final response = await DriverApi(dio).getAssignedVehicle(7);

      expect(response.data, isNull);
      expect(response.response.statusCode, 204);
    });

    test('a delete that answers 204 completes rather than throwing', () async {
      answerWithAdapter(RecordingAdapter((_) => emptyResponse()));

      await VehicleApi(dio).deleteVehicle(1);

      expect(adapter.lastRequest.method, 'DELETE');
    });
  });
}
