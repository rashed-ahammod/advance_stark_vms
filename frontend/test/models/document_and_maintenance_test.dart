import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/models/expiry_status.dart';
import 'package:stark_vms_app/models/maintenance_record.dart';
import 'package:stark_vms_app/models/vehicle_document.dart';

const _document = <String, dynamic>{
  'id': 5,
  'vehicleId': 1,
  'vehicleNumber': 'DHA-METRO-GA-12-3456',
  'documentType': 'INSURANCE',
  'documentNumber': 'INS-2026-7781',
  'issueDate': '2026-01-01',
  'expiryDate': '2026-11-01',
  'expiryStatus': 'EXPIRED',
  'daysUntilExpiry': -34,
  'fileName': 'insurance.pdf',
  'contentType': 'application/pdf',
  'fileSize': 184320,
  'notes': 'Comprehensive cover',
  'archived': false,
  'supersededById': null,
  'uploadedAt': '2026-11-12T09:00:00',
  'updatedAt': '2026-11-12T09:00:00',
};

const _record = <String, dynamic>{
  'id': 3,
  'vehicleId': 1,
  'vehicleNumber': 'DHA-METRO-GA-12-3456',
  'serviceDate': '2026-12-03',
  'maintenanceType': 'OIL_CHANGE',
  'cost': 4500.50,
  'workshopName': 'Rahman Motors',
  'workshopContact': '+8801711222333',
  'odometerReading': 84500,
  'nextServiceDate': '2027-03-03',
  'notes': 'Synthetic oil',
  'createdAt': '2026-12-03T11:30:00',
  'updatedAt': '2026-12-03T11:30:00',
};

void main() {
  group('VehicleDocument', () {
    test('every documented field arrives', () {
      final doc = VehicleDocument.fromJson(_document);

      expect(doc.documentType, DocumentType.insurance);
      expect(doc.expiryStatus, DocumentExpiryStatus.expired);
      expect(doc.daysUntilExpiry, -34);
      expect(doc.issueDate, DateTime(2026, 1, 1));
      expect(doc.expiryDate, DateTime(2026, 11, 1));
      expect(doc.fileSize, 184320);
      expect(doc.archived, isFalse);
      expect(doc.needsAttention, isTrue);
    });

    test('FITNESS_CERTIFICATE reads as fitnessCertificate', () {
      final doc = VehicleDocument.fromJson({
        ..._document,
        'documentType': 'FITNESS_CERTIFICATE',
      });

      expect(doc.documentType, DocumentType.fitnessCertificate);
    });

    test('a renewed paper names its replacement and stops being a problem', () {
      final doc = VehicleDocument.fromJson({
        ..._document,
        'archived': true,
        'supersededById': 11,
      });

      expect(doc.archived, isTrue);
      expect(doc.supersededById, 11);
      // It did expire, but a renewal has replaced it, so it is history rather
      // than something the fleet office must act on.
      expect(doc.needsAttention, isFalse);
    });

    test('a paper with no expiry date carries no countdown', () {
      final doc = VehicleDocument.fromJson({
        ..._document,
        'expiryDate': null,
        'expiryStatus': 'NO_EXPIRY',
        'daysUntilExpiry': null,
      });

      expect(doc.expiryDate, isNull);
      expect(doc.daysUntilExpiry, isNull);
      expect(doc.needsAttention, isFalse);
    });
  });

  group('MaintenanceRecord, read', () {
    test('every documented field arrives', () {
      final record = MaintenanceRecord.fromJson(_record);

      expect(record.id, 3);
      expect(record.vehicleNumber, 'DHA-METRO-GA-12-3456');
      expect(record.serviceDate, DateTime(2026, 12, 3));
      expect(record.maintenanceType, MaintenanceType.oilChange);
      expect(record.cost, 4500.50);
      expect(record.workshopName, 'Rahman Motors');
      expect(record.odometerReading, 84500);
      expect(record.nextServiceDate, DateTime(2027, 3, 3));
    });

    test('a whole-taka cost arrives as a number, not as an int-shaped null', () {
      final record = MaintenanceRecord.fromJson({..._record, 'cost': 14500});

      expect(record.cost, 14500.0);
    });

    test('a service with no cost recorded stays null, not zero', () {
      final record = MaintenanceRecord.fromJson({..._record, 'cost': null});

      expect(record.cost, isNull);
    });

    test('TYRE_CHANGE reads as tyreChange', () {
      final record = MaintenanceRecord.fromJson({
        ..._record,
        'maintenanceType': 'TYRE_CHANGE',
      });

      expect(record.maintenanceType, MaintenanceType.tyreChange);
    });
  });

  group('MaintenanceRecord, write', () {
    test('both dates go back as days', () {
      final body = MaintenanceRecord.fromJson(_record).toJson();

      expect(body['serviceDate'], '2026-12-03');
      expect(body['nextServiceDate'], '2027-03-03');
    });

    test('the vehicle is in the URL, so it is not in the body', () {
      final body = MaintenanceRecord.fromJson(_record).toJson();

      for (final readOnly in [
        'id',
        'vehicleId',
        'vehicleNumber',
        'createdAt',
        'updatedAt',
      ]) {
        expect(body.containsKey(readOnly), isFalse, reason: readOnly);
      }
    });

    test('a bare service sends only what was filled in', () {
      final body = MaintenanceRecord(
        serviceDate: DateTime(2026, 12, 3),
        maintenanceType: MaintenanceType.inspection,
      ).toJson();

      expect(body, {
        'serviceDate': '2026-12-03',
        'maintenanceType': 'INSPECTION',
      });
    });
  });
}
