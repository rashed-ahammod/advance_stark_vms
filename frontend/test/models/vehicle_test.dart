import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/models/vehicle.dart';

/// Taken verbatim from API.md section 2.2, so a change to the response shape
/// shows up here rather than as an empty field on screen.
const _documented = <String, dynamic>{
  'id': 1,
  'vehicleNumber': 'DHA-METRO-GA-12-3456',
  'vehicleType': 'CAR',
  'brand': 'Toyota',
  'model': 'Corolla',
  'manufacturingYear': 2023,
  'color': 'Silver',
  'fuelType': 'HYBRID',
  'seatingCapacity': 5,
  'currentOdometer': 84500,
  'hasPhoto': true,
  'photoUpdatedAt': '2026-12-05T10:00:00',
  'driverId': null,
  'driverName': 'Rahim Uddin',
  'driverPhone': '+8801711000000',
  'status': 'AVAILABLE',
  'createdAt': '2026-11-12T09:00:00',
  'updatedAt': '2026-11-12T09:00:00',
};

void main() {
  group('Vehicle, read', () {
    test('every documented field arrives', () {
      final vehicle = Vehicle.fromJson(_documented);

      expect(vehicle.id, 1);
      expect(vehicle.vehicleNumber, 'DHA-METRO-GA-12-3456');
      expect(vehicle.vehicleType, VehicleType.car);
      expect(vehicle.fuelType, FuelType.hybrid);
      expect(vehicle.status, VehicleStatus.available);
      expect(vehicle.manufacturingYear, 2023);
      expect(vehicle.seatingCapacity, 5);
      expect(vehicle.currentOdometer, 84500);
      expect(vehicle.hasPhoto, isTrue);
      expect(vehicle.photoUpdatedAt, DateTime(2026, 12, 5, 10));
      expect(vehicle.createdAt, DateTime(2026, 11, 12, 9));
      expect(vehicle.displayName, 'Toyota Corolla');
    });

    test('a free-text driver is not an assigned one', () {
      final vehicle = Vehicle.fromJson(_documented);

      expect(vehicle.driverName, 'Rahim Uddin');
      expect(vehicle.driverId, isNull);
      expect(vehicle.hasAssignedDriver, isFalse);
    });

    test('IN_USE reads as inUse, not as an unknown value', () {
      final vehicle = Vehicle.fromJson({
        ..._documented,
        'status': 'IN_USE',
      });

      expect(vehicle.status, VehicleStatus.inUse);
    });

    test('a microsecond stamp survives, because it is the photo cache key', () {
      final vehicle = Vehicle.fromJson({
        ..._documented,
        'photoUpdatedAt': '2026-12-05T10:00:00.425959',
      });

      expect(vehicle.photoUpdatedAt!.microsecond, 959);
      expect(vehicle.photoUpdatedAt!.millisecond, 425);
    });
  });

  group('Vehicle, write', () {
    test('nothing the backend computes is sent back', () {
      final body = Vehicle.fromJson(_documented).toJson();

      for (final readOnly in [
        'id',
        'hasPhoto',
        'photoUpdatedAt',
        'driverId',
        'createdAt',
        'updatedAt',
      ]) {
        expect(
          body.containsKey(readOnly),
          isFalse,
          reason: '$readOnly is derived or set elsewhere; sending it is noise '
              'at best and a claim the backend has to defend against at worst',
        );
      }
    });

    test('the writable fields are all there', () {
      final body = Vehicle.fromJson(_documented).toJson();

      expect(body['vehicleNumber'], 'DHA-METRO-GA-12-3456');
      expect(body['vehicleType'], 'CAR');
      expect(body['brand'], 'Toyota');
      expect(body['model'], 'Corolla');
      expect(body['fuelType'], 'HYBRID');
      expect(body['currentOdometer'], 84500);
      expect(body['status'], 'AVAILABLE');
      // Writable free text for a vehicle nobody is formally assigned to.
      expect(body['driverName'], 'Rahim Uddin');
      expect(body['driverPhone'], '+8801711000000');
    });

    test('an untouched optional field is left out, not sent as null', () {
      const minimal = Vehicle(
        vehicleNumber: 'DHA-METRO-GA-12-3456',
        vehicleType: VehicleType.car,
        brand: 'Toyota',
        model: 'Corolla',
      );

      final body = minimal.toJson();

      expect(body.containsKey('color'), isFalse);
      expect(body.containsKey('fuelType'), isFalse);
      expect(body.containsKey('manufacturingYear'), isFalse);
      expect(body['status'], 'AVAILABLE');
    });
  });

  group('VehicleStatusInfo', () {
    test('the open moves come from the backend, not from a local table', () {
      final info = VehicleStatusInfo.fromJson(const {
        'vehicleId': 1,
        'vehicleNumber': 'DHA-METRO-GA-12-3456',
        'status': 'IN_USE',
        'allowedTransitions': ['AVAILABLE', 'MAINTENANCE'],
        'driverAssigned': true,
      });

      expect(info.status, VehicleStatus.inUse);
      expect(info.allowedTransitions, [
        VehicleStatus.available,
        VehicleStatus.maintenance,
      ]);
      expect(info.driverAssigned, isTrue);
    });
  });
}
