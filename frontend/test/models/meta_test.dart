import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/models/api_meta.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/models/expiry_status.dart';
import 'package:stark_vms_app/models/fleet_alert.dart';
import 'package:stark_vms_app/models/maintenance_record.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/models/vehicle_document.dart';

/// API.md section 2.36, verbatim apart from the sortable-field lists, which the
/// document abbreviates with an ellipsis.
const _meta = <String, dynamic>{
  'enums': {
    'vehicleType': [
      'CAR',
      'SUV',
      'VAN',
      'MICROBUS',
      'BUS',
      'TRUCK',
      'PICKUP',
      'MOTORCYCLE',
    ],
    'fuelType': [
      'PETROL',
      'DIESEL',
      'OCTANE',
      'CNG',
      'LPG',
      'HYBRID',
      'ELECTRIC',
    ],
    'vehicleStatus': ['AVAILABLE', 'IN_USE', 'MAINTENANCE', 'INACTIVE'],
    'driverStatus': ['ACTIVE', 'INACTIVE', 'ON_LEAVE', 'SUSPENDED'],
    'documentType': [
      'REGISTRATION',
      'TAX_TOKEN',
      'INSURANCE',
      'FITNESS_CERTIFICATE',
      'ROUTE_PERMIT',
      'OTHER',
    ],
    'maintenanceType': [
      'ROUTINE_SERVICE',
      'OIL_CHANGE',
      'TYRE_CHANGE',
      'BRAKE_SERVICE',
      'ENGINE_REPAIR',
      'BODY_REPAIR',
      'ELECTRICAL',
      'AC_SERVICE',
      'INSPECTION',
      'ACCIDENT_REPAIR',
      'OTHER',
    ],
    'expiryStatus': ['NO_EXPIRY', 'VALID', 'EXPIRING_SOON', 'EXPIRED'],
    'alertType': [
      'DOCUMENT_EXPIRED',
      'DOCUMENT_EXPIRING',
      'LICENCE_EXPIRED',
      'LICENCE_EXPIRING',
      'MAINTENANCE_OVERDUE',
      'MAINTENANCE_DUE',
    ],
    'alertSeverity': ['CRITICAL', 'WARNING'],
  },
  'vehicleStatusTransitions': {
    'AVAILABLE': ['IN_USE', 'MAINTENANCE', 'INACTIVE'],
    'IN_USE': ['AVAILABLE', 'MAINTENANCE'],
    'MAINTENANCE': ['AVAILABLE', 'INACTIVE'],
    'INACTIVE': ['AVAILABLE', 'MAINTENANCE'],
  },
  'lists': {
    'vehicles': {
      'sortableFields': ['brand', 'createdAt', 'id'],
      'defaultSortBy': 'id',
      'defaultSortDir': 'desc',
    },
    'drivers': {
      'sortableFields': ['createdAt', 'dateOfBirth', 'id'],
      'defaultSortBy': 'id',
      'defaultSortDir': 'desc',
    },
    'documents': {
      'sortableFields': ['documentNumber', 'documentType', 'expiryDate'],
      'defaultSortBy': 'expiryDate',
      'defaultSortDir': 'asc',
    },
    'maintenance': {
      'sortableFields': ['cost', 'createdAt', 'serviceDate'],
      'defaultSortBy': 'serviceDate',
      'defaultSortDir': 'desc',
    },
    'assignments': {
      'sortableFields': ['assignedAt', 'driverName'],
      'defaultSortBy': 'assignedAt',
      'defaultSortDir': 'desc',
    },
  },
  'limits': {
    'maxPageSize': 100,
    'defaultPageSize': 10,
    'maxDocumentSizeBytes': 5242880,
    'maxDocumentSize': '5 MB',
    'allowedDocumentContentTypes': [
      'application/pdf',
      'image/jpeg',
      'image/png',
    ],
    'maxPhotoSizeBytes': 2097152,
    'maxPhotoSize': '2 MB',
    'allowedPhotoContentTypes': ['image/jpeg', 'image/png', 'image/webp'],
    'maxExportRows': 10000,
    'documentExpiryWarningDays': 30,
  },
};

// The wire spelling of an enum value, taken from the generated encoder rather
// than from a rule written out again here. If the two disagreed, this file
// would be testing its own guess instead of what the app actually sends.
String _vehicleTypeWire(VehicleType value) => Vehicle(
  vehicleNumber: 'X',
  vehicleType: value,
  brand: 'B',
  model: 'M',
).toJson()['vehicleType'] as String;

String _fuelTypeWire(FuelType value) => Vehicle(
  vehicleNumber: 'X',
  vehicleType: VehicleType.car,
  brand: 'B',
  model: 'M',
  fuelType: value,
).toJson()['fuelType'] as String;

String _vehicleStatusWire(VehicleStatus value) => Vehicle(
  vehicleNumber: 'X',
  vehicleType: VehicleType.car,
  brand: 'B',
  model: 'M',
  status: value,
).toJson()['status'] as String;

String _driverStatusWire(DriverStatus value) => Driver(
  fullName: 'N',
  phone: 'P',
  licenceNumber: 'L',
  status: value,
).toJson()['status'] as String;

String _maintenanceTypeWire(MaintenanceType value) => MaintenanceRecord(
  serviceDate: DateTime(2026),
  maintenanceType: value,
).toJson()['maintenanceType'] as String;

String _documentTypeWire(DocumentType value) => VehicleDocument(
  id: 1,
  vehicleId: 1,
  vehicleNumber: 'X',
  documentType: value,
  expiryStatus: DocumentExpiryStatus.noExpiry,
).toJson()['documentType'] as String;

String _expiryStatusWire(DocumentExpiryStatus value) => VehicleDocument(
  id: 1,
  vehicleId: 1,
  vehicleNumber: 'X',
  documentType: DocumentType.other,
  expiryStatus: value,
).toJson()['expiryStatus'] as String;

String _alertTypeWire(AlertType value) => FleetAlert(
  type: value,
  severity: AlertSeverity.warning,
  daysRemaining: 0,
).toJson()['type'] as String;

String _alertSeverityWire(AlertSeverity value) => FleetAlert(
  type: AlertType.documentExpired,
  severity: value,
  daysRemaining: 0,
).toJson()['severity'] as String;

void main() {
  group('ApiMeta', () {
    test('the whole document parses', () {
      final meta = ApiMeta.fromJson(_meta);

      expect(meta.enums.vehicleType.length, 8);
      expect(meta.enums.alertSeverity, ['CRITICAL', 'WARNING']);
      expect(meta.lists.documents.defaultSortBy, 'expiryDate');
      expect(meta.lists.documents.defaultSortDir, 'asc');
      expect(meta.limits.maxPageSize, 100);
      expect(meta.limits.maxPhotoSize, '2 MB');
      expect(meta.limits.allowedPhotoContentTypes, [
        'image/jpeg',
        'image/png',
        'image/webp',
      ]);
      expect(meta.limits.maxExportRows, 10000);
      expect(meta.limits.documentExpiryWarningDays, 30);
    });

    test('the transition table keys read as statuses, not as strings', () {
      final meta = ApiMeta.fromJson(_meta);

      expect(meta.vehicleStatusTransitions[VehicleStatus.inUse], [
        VehicleStatus.available,
        VehicleStatus.maintenance,
      ]);
      // A vehicle in use cannot be retired without being released first.
      expect(
        meta.vehicleStatusTransitions[VehicleStatus.inUse],
        isNot(contains(VehicleStatus.inactive)),
      );
      expect(
        meta.vehicleStatusTransitions.keys.toSet(),
        VehicleStatus.values.toSet(),
      );
    });

    test('the backend cap is the one the client already assumes', () {
      // ApiConfig.maxPageSize mirrors this; the two must not drift.
      expect(ApiMeta.fromJson(_meta).limits.maxPageSize, 100);
    });
  });

  // Each of these compares what this client can spell against what the backend
  // says it accepts. A value added on the backend and forgotten here would
  // otherwise surface as a parse failure on a real row, and a value this client
  // invented would surface as a 400 nobody can explain.
  group('every enum this client knows matches the backend list', () {
    void check(
      String name,
      Iterable<String> clientValues,
    ) {
      final documented = (_meta['enums'] as Map)[name] as List;
      expect(
        clientValues.toSet(),
        documented.cast<String>().toSet(),
        reason: '$name differs from the backend',
      );
    }

    test('vehicleType', () => check(
      'vehicleType',
      VehicleType.values.map(_vehicleTypeWire),
    ));

    test('fuelType', () => check(
      'fuelType',
      FuelType.values.map(_fuelTypeWire),
    ));

    test('vehicleStatus', () => check(
      'vehicleStatus',
      VehicleStatus.values.map(_vehicleStatusWire),
    ));

    test('driverStatus', () => check(
      'driverStatus',
      DriverStatus.values.map(_driverStatusWire),
    ));

    test('documentType', () => check(
      'documentType',
      DocumentType.values.map(_documentTypeWire),
    ));

    test('maintenanceType', () => check(
      'maintenanceType',
      MaintenanceType.values.map(_maintenanceTypeWire),
    ));

    test('expiryStatus', () => check(
      'expiryStatus',
      DocumentExpiryStatus.values.map(_expiryStatusWire),
    ));

    test('alertType', () => check(
      'alertType',
      AlertType.values.map(_alertTypeWire),
    ));

    test('alertSeverity', () => check(
      'alertSeverity',
      AlertSeverity.values.map(_alertSeverityWire),
    ));
  });

  // `wire` is written out by hand on each enum value, because a repository
  // needs the backend's spelling for a query parameter and the generated
  // encoder is private to its own file. These make sure the two never differ:
  // if they did, a filter would be sent in one spelling and a body in another.
  group('the hand-written wire name equals the generated one', () {
    void check<T>(
      List<T> values,
      String Function(T) wire,
      String Function(T) encoded,
    ) {
      for (final value in values) {
        expect(wire(value), encoded(value), reason: '$value');
      }
    }

    test('vehicleType', () => check(
      VehicleType.values,
      (v) => v.wire,
      _vehicleTypeWire,
    ));

    test('fuelType', () => check(
      FuelType.values,
      (v) => v.wire,
      _fuelTypeWire,
    ));

    test('vehicleStatus', () => check(
      VehicleStatus.values,
      (v) => v.wire,
      _vehicleStatusWire,
    ));

    test('driverStatus', () => check(
      DriverStatus.values,
      (v) => v.wire,
      _driverStatusWire,
    ));

    test('documentType', () => check(
      DocumentType.values,
      (v) => v.wire,
      _documentTypeWire,
    ));

    test('maintenanceType', () => check(
      MaintenanceType.values,
      (v) => v.wire,
      _maintenanceTypeWire,
    ));

    test('expiryStatus', () => check(
      DocumentExpiryStatus.values,
      (v) => v.wire,
      _expiryStatusWire,
    ));

    test('alertType', () => check(
      AlertType.values,
      (v) => v.wire,
      _alertTypeWire,
    ));

    test('alertSeverity', () => check(
      AlertSeverity.values,
      (v) => v.wire,
      _alertSeverityWire,
    ));
  });

  group('labels', () {
    test('every value has a label fit to show', () {
      final labels = <String>[
        ...VehicleType.values.map((v) => v.label),
        ...FuelType.values.map((v) => v.label),
        ...VehicleStatus.values.map((v) => v.label),
        ...DriverStatus.values.map((v) => v.label),
        ...DocumentType.values.map((v) => v.label),
        ...MaintenanceType.values.map((v) => v.label),
        ...DocumentExpiryStatus.values.map((v) => v.label),
        ...AlertType.values.map((v) => v.label),
        ...AlertSeverity.values.map((v) => v.label),
      ];

      for (final label in labels) {
        expect(label.trim(), isNotEmpty);
        // A screaming-snake name leaking into the UI is the failure this
        // guards against.
        expect(label, isNot(contains('_')));
      }
    });
  });
}
