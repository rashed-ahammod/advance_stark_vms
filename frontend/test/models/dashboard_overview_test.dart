import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/models/dashboard_summary.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/models/fleet_alert.dart';
import 'package:stark_vms_app/models/maintenance_record.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/models/vehicle_document.dart';
import 'package:stark_vms_app/models/vehicle_overview.dart';

/// API.md section 2.34, verbatim.
const _summary = <String, dynamic>{
  'asOf': '2026-12-04',
  'vehicles': {
    'total': 4,
    'active': 2,
    'available': 1,
    'inUse': 1,
    'underMaintenance': 1,
    'inactive': 1,
    'withDriver': 2,
    'withoutDriver': 2,
  },
  'drivers': {
    'total': 4,
    'active': 2,
    'onLeave': 1,
    'suspended': 1,
    'inactive': 0,
    'assigned': 2,
    'unassigned': 2,
    'licences': {
      'expired': 1,
      'expiringSoon': 1,
      'valid': 1,
      'noExpiry': 1,
      'warningDays': 30,
    },
  },
  'documents': {
    'total': 4,
    'expired': 1,
    'expiringSoon': 1,
    'valid': 1,
    'noExpiry': 1,
    'archived': 2,
    'warningDays': 30,
  },
  'maintenance': {
    'totalRecords': 3,
    'totalCost': 14500.00,
    'recordsLast30Days': 2,
    'costLast30Days': 4500.00,
    'lastServiceDate': '2026-12-03',
    'dueInNext30Days': 1,
  },
};

const _vehicle = <String, dynamic>{
  'id': 1,
  'vehicleNumber': 'DHA-METRO-GA-12-3456',
  'vehicleType': 'CAR',
  'brand': 'Toyota',
  'model': 'Corolla',
  'hasPhoto': false,
  'status': 'IN_USE',
};

void main() {
  group('DashboardSummary', () {
    test('the nested counts all arrive', () {
      final summary = DashboardSummary.fromJson(_summary);

      expect(summary.asOf, DateTime(2026, 12, 4));
      expect(summary.vehicles.total, 4);
      expect(summary.vehicles.withoutDriver, 2);
      expect(summary.drivers.onLeave, 1);
      expect(summary.drivers.licences.expired, 1);
      expect(summary.documents.archived, 2);
      expect(summary.maintenance.totalRecords, 3);
      expect(summary.maintenance.dueInNext30Days, 1);
    });

    test('money arrives as a number the UI can format', () {
      final summary = DashboardSummary.fromJson(_summary);

      expect(summary.maintenance.totalCost, 14500.0);
      expect(summary.maintenance.costLast30Days, 4500.0);
      expect(summary.maintenance.lastServiceDate, DateTime(2026, 12, 3));
    });

    test('the warning window comes from the backend, so the UI can quote it', () {
      final summary = DashboardSummary.fromJson(_summary);

      expect(summary.documents.warningDays, 30);
      expect(summary.drivers.licences.warningDays, 30);
    });

    test('an empty fleet reads as zeroes, not as missing sections', () {
      final summary = DashboardSummary.fromJson({
        ..._summary,
        'maintenance': const {
          'totalRecords': 0,
          'totalCost': 0,
          'recordsLast30Days': 0,
          'costLast30Days': 0,
          'lastServiceDate': null,
          'dueInNext30Days': 0,
        },
      });

      expect(summary.maintenance.totalCost, 0.0);
      expect(summary.maintenance.lastServiceDate, isNull);
    });
  });

  group('VehicleOverview', () {
    test('a vehicle with everything on it parses whole', () {
      final overview = VehicleOverview.fromJson({
        'asOf': '2026-12-05',
        'vehicle': _vehicle,
        'driver': const {
          'id': 7,
          'fullName': 'Rahim Uddin',
          'phone': '+8801711000000',
          'licenceNumber': 'DK-2019-0098765',
          'licenceExpiryStatus': 'VALID',
          'hasPhoto': false,
          'status': 'ACTIVE',
        },
        'documents': const {
          'total': 3,
          'expired': 1,
          'expiringSoon': 0,
          'valid': 2,
          'noExpiry': 0,
          'archived': 1,
          'warningDays': 30,
          'nextToExpire': {
            'id': 5,
            'vehicleId': 1,
            'vehicleNumber': 'DHA-METRO-GA-12-3456',
            'documentType': 'INSURANCE',
            'expiryDate': '2026-11-01',
            'expiryStatus': 'EXPIRED',
            'daysUntilExpiry': -34,
            'archived': false,
          },
        },
        'maintenance': const {
          'totalRecords': 2,
          'totalCost': 9000.00,
          'lastService': {
            'id': 3,
            'vehicleId': 1,
            'vehicleNumber': 'DHA-METRO-GA-12-3456',
            'serviceDate': '2026-12-03',
            'maintenanceType': 'OIL_CHANGE',
            'cost': 4500.50,
          },
          'nextServiceDate': '2027-03-03',
          'daysUntilNextService': 88,
        },
        'assignments': const {
          'total': 2,
          'current': {
            'id': 12,
            'vehicleId': 1,
            'vehicleNumber': 'DHA-METRO-GA-12-3456',
            'driverId': 7,
            'driverName': 'Rahim Uddin',
            'assignedAt': '2026-11-20T08:00:00',
            'active': true,
            'days': 15,
          },
        },
        'alerts': const [
          {
            'type': 'DOCUMENT_EXPIRED',
            'severity': 'CRITICAL',
            'vehicleId': 1,
            'vehicleNumber': 'DHA-METRO-GA-12-3456',
            'referenceId': 5,
            'referenceType': 'INSURANCE',
            'dueDate': '2026-11-01',
            'daysRemaining': -34,
          },
        ],
      });

      expect(overview.asOf, DateTime(2026, 12, 5));
      expect(overview.vehicle.status, VehicleStatus.inUse);
      expect(overview.driver, isA<Driver>());
      expect(overview.driver!.fullName, 'Rahim Uddin');
      expect(overview.documents.nextToExpire, isA<VehicleDocument>());
      expect(
        overview.documents.nextToExpire!.documentType,
        DocumentType.insurance,
      );
      expect(overview.maintenance.lastService, isA<MaintenanceRecord>());
      expect(
        overview.maintenance.lastService!.maintenanceType,
        MaintenanceType.oilChange,
      );
      expect(overview.maintenance.daysUntilNextService, 88);
      expect(overview.assignments.current!.active, isTrue);
      expect(overview.alerts.single.type, AlertType.documentExpired);
      expect(overview.needsAttention, isTrue);
    });

    test('a bare vehicle parses with every optional part absent', () {
      final overview = VehicleOverview.fromJson({
        'asOf': '2026-12-05',
        'vehicle': _vehicle,
        'driver': null,
        'documents': const {
          'total': 0,
          'expired': 0,
          'expiringSoon': 0,
          'valid': 0,
          'noExpiry': 0,
          'archived': 0,
          'warningDays': 30,
          'nextToExpire': null,
        },
        'maintenance': const {
          'totalRecords': 0,
          'totalCost': 0,
          'lastService': null,
          'nextServiceDate': null,
          'daysUntilNextService': null,
        },
        'assignments': const {'total': 0, 'current': null},
        'alerts': const <Map<String, dynamic>>[],
      });

      expect(overview.driver, isNull);
      expect(overview.documents.nextToExpire, isNull);
      expect(overview.maintenance.lastService, isNull);
      expect(overview.assignments.current, isNull);
      expect(overview.alerts, isEmpty);
      expect(overview.needsAttention, isFalse);
    });
  });
}
