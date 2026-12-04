import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/models/driver_assignment.dart';
import 'package:stark_vms_app/models/fleet_alert.dart';
import 'package:stark_vms_app/models/photo_info.dart';

void main() {
  group('DriverAssignment', () {
    test('an open spell has no release and counts to today', () {
      final spell = DriverAssignment.fromJson(const {
        'id': 12,
        'vehicleId': 1,
        'vehicleNumber': 'DHA-METRO-GA-12-3456',
        'driverId': 7,
        'driverName': 'Rahim Uddin',
        'assignedAt': '2026-11-20T08:00:00',
        'releasedAt': null,
        'active': true,
        'days': 15,
      });

      expect(spell.active, isTrue);
      expect(spell.releasedAt, isNull);
      expect(spell.days, 15);
      expect(spell.assignedAt, DateTime(2026, 11, 20, 8));
    });

    test('a spell outlives the driver it names', () {
      final spell = DriverAssignment.fromJson(const {
        'id': 9,
        'vehicleId': 1,
        'vehicleNumber': 'DHA-METRO-GA-12-3456',
        'driverId': null,
        'driverName': 'Karim Mia',
        'assignedAt': '2026-09-01T08:00:00',
        'releasedAt': '2026-10-01T17:00:00',
        'active': false,
        'days': 30,
      });

      // The name was copied onto the spell when it opened, so the history still
      // reads after the driver record is deleted.
      expect(spell.driverId, isNull);
      expect(spell.driverName, 'Karim Mia');
      expect(spell.active, isFalse);
      expect(spell.releasedAt, DateTime(2026, 10, 1, 17));
    });
  });

  group('PhotoInfo', () {
    test('the stamp is the cache key and survives to the microsecond', () {
      final photo = PhotoInfo.fromJson(const {
        'id': 1,
        'contentType': 'image/jpeg',
        'sizeBytes': 184320,
        'photoUpdatedAt': '2026-12-05T10:00:00.425959',
      });

      expect(photo.id, 1);
      expect(photo.contentType, 'image/jpeg');
      expect(photo.sizeBytes, 184320);
      expect(photo.photoUpdatedAt, DateTime(2026, 12, 5, 10, 0, 0, 425, 959));
    });
  });

  group('FleetAlert', () {
    test('a lapsed paper is critical and counts past zero', () {
      final alert = FleetAlert.fromJson(const {
        'type': 'DOCUMENT_EXPIRED',
        'severity': 'CRITICAL',
        'vehicleId': 1,
        'vehicleNumber': 'DHA-METRO-GA-12-3456',
        'driverId': 7,
        'driverName': 'Rahim Uddin',
        'referenceId': 5,
        'referenceType': 'INSURANCE',
        'dueDate': '2026-11-01',
        'daysRemaining': -34,
      });

      expect(alert.type, AlertType.documentExpired);
      expect(alert.severity, AlertSeverity.critical);
      expect(alert.isCritical, isTrue);
      expect(alert.type.isDocument, isTrue);
      expect(alert.referenceId, 5);
      expect(alert.referenceType, 'INSURANCE');
      expect(alert.dueDate, DateTime(2026, 11, 1));
      expect(alert.daysRemaining, -34);
    });

    test('an overdue service is a maintenance alert on a vehicle', () {
      final alert = FleetAlert.fromJson(const {
        'type': 'MAINTENANCE_OVERDUE',
        'severity': 'CRITICAL',
        'vehicleId': 2,
        'vehicleNumber': 'DHA-METRO-KHA-11-2233',
        'driverId': null,
        'driverName': null,
        'referenceId': 4,
        'referenceType': 'ROUTINE_SERVICE',
        'dueDate': '2026-11-15',
        'daysRemaining': -20,
      });

      expect(alert.type.isMaintenance, isTrue);
      expect(alert.type.isDocument, isFalse);
      expect(alert.driverId, isNull);
      expect(alert.driverName, isNull);
    });

    test('a licence alert can belong to a driver holding no vehicle', () {
      final alert = FleetAlert.fromJson(const {
        'type': 'LICENCE_EXPIRING',
        'severity': 'WARNING',
        'vehicleId': null,
        'vehicleNumber': null,
        'driverId': 8,
        'driverName': 'Karim Mia',
        'referenceId': 8,
        'referenceType': 'LICENCE',
        'dueDate': '2026-12-20',
        'daysRemaining': 15,
      });

      expect(alert.type.isLicence, isTrue);
      expect(alert.severity, AlertSeverity.warning);
      expect(alert.isCritical, isFalse);
      expect(alert.vehicleId, isNull);
      expect(alert.daysRemaining, 15);
    });
  });
}
