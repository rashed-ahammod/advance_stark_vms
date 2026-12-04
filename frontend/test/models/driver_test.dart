import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/models/expiry_status.dart';

const _documented = <String, dynamic>{
  'id': 7,
  'fullName': 'Rahim Uddin',
  'phone': '+8801711000000',
  'licenceNumber': 'DK-2019-0098765',
  'licenceExpiryDate': '2027-03-15',
  'licenceExpiryStatus': 'VALID',
  'daysUntilLicenceExpiry': 100,
  'nationalId': '1990123456789',
  'dateOfBirth': '1990-05-20',
  'email': 'rahim@example.com',
  'address': 'Mirpur, Dhaka',
  'joiningDate': '2021-01-10',
  'hasPhoto': true,
  'photoUpdatedAt': '2026-12-05T10:00:00',
  'status': 'ACTIVE',
  'createdAt': '2026-11-12T09:00:00',
  'updatedAt': '2026-11-12T09:00:00',
};

void main() {
  group('Driver, read', () {
    test('a calendar day arrives as that day, with no time', () {
      final driver = Driver.fromJson(_documented);

      expect(driver.licenceExpiryDate, DateTime(2027, 3, 15));
      expect(driver.dateOfBirth, DateTime(1990, 5, 20));
      expect(driver.joiningDate, DateTime(2021, 1, 10));
    });

    test('the licence verdict is read, never recomputed', () {
      final driver = Driver.fromJson(_documented);

      expect(driver.licenceExpiryStatus, DocumentExpiryStatus.valid);
      expect(driver.daysUntilLicenceExpiry, 100);
      expect(driver.licenceNeedsAttention, isFalse);
    });

    test('a lapsed licence counts down past zero and needs attention', () {
      final driver = Driver.fromJson({
        ..._documented,
        'licenceExpiryStatus': 'EXPIRED',
        'daysUntilLicenceExpiry': -12,
      });

      expect(driver.daysUntilLicenceExpiry, -12);
      expect(driver.licenceNeedsAttention, isTrue);
    });

    test('no recorded date is NO_EXPIRY, not a zero countdown', () {
      final driver = Driver.fromJson({
        ..._documented,
        'licenceExpiryDate': null,
        'licenceExpiryStatus': 'NO_EXPIRY',
        'daysUntilLicenceExpiry': null,
      });

      expect(driver.licenceExpiryDate, isNull);
      expect(driver.daysUntilLicenceExpiry, isNull);
      expect(driver.licenceExpiryStatus, DocumentExpiryStatus.noExpiry);
      expect(driver.licenceNeedsAttention, isFalse);
    });

    test('ON_LEAVE reads as onLeave', () {
      expect(
        Driver.fromJson({..._documented, 'status': 'ON_LEAVE'}).status,
        DriverStatus.onLeave,
      );
    });
  });

  group('Driver, write', () {
    test('a day goes back as ten characters, not as a timestamp', () {
      final body = Driver.fromJson(_documented).toJson();

      expect(body['licenceExpiryDate'], '2027-03-15');
      expect(body['dateOfBirth'], '1990-05-20');
      expect(body['joiningDate'], '2021-01-10');
    });

    test('a DateTime carrying a time of day is still written as a day', () {
      final body = Driver.fromJson(_documented)
          .copyWith(licenceExpiryDate: DateTime(2027, 3, 15, 23, 45))
          .toJson();

      // Anything with a 'T' in it is what the backend refuses when it is
      // parsing a LocalDate - the whole reason the converter exists.
      expect(body['licenceExpiryDate'], '2027-03-15');
    });

    test('the derived licence verdict is not sent back', () {
      final body = Driver.fromJson(_documented).toJson();

      for (final readOnly in [
        'id',
        'licenceExpiryStatus',
        'daysUntilLicenceExpiry',
        'hasPhoto',
        'photoUpdatedAt',
        'createdAt',
        'updatedAt',
      ]) {
        expect(body.containsKey(readOnly), isFalse, reason: readOnly);
      }
    });

    test('the writable fields are all there', () {
      final body = Driver.fromJson(_documented).toJson();

      expect(body['fullName'], 'Rahim Uddin');
      expect(body['phone'], '+8801711000000');
      expect(body['licenceNumber'], 'DK-2019-0098765');
      expect(body['nationalId'], '1990123456789');
      expect(body['email'], 'rahim@example.com');
      expect(body['address'], 'Mirpur, Dhaka');
      expect(body['status'], 'ACTIVE');
    });

    test('a driver with no dates sends no date keys at all', () {
      const minimal = Driver(
        fullName: 'Karim Mia',
        phone: '+8801711000001',
        licenceNumber: 'DK-2020-0011223',
      );

      final body = minimal.toJson();

      expect(body.containsKey('licenceExpiryDate'), isFalse);
      expect(body.containsKey('dateOfBirth'), isFalse);
      expect(body.containsKey('joiningDate'), isFalse);
      expect(body['status'], 'ACTIVE');
    });
  });
}
