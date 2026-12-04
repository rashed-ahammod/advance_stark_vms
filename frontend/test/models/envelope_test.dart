import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/models/api_error.dart';
import 'package:stark_vms_app/models/auth.dart';
import 'package:stark_vms_app/models/page_response.dart';
import 'package:stark_vms_app/models/vehicle.dart';

void main() {
  group('PageResponse', () {
    test('a page of vehicles parses its rows and its own shape', () {
      final page = PageResponse<Vehicle>.fromJson(const {
        'content': [
          {
            'id': 1,
            'vehicleNumber': 'DHA-METRO-GA-12-3456',
            'vehicleType': 'CAR',
            'brand': 'Toyota',
            'model': 'Corolla',
            'hasPhoto': false,
            'status': 'AVAILABLE',
          },
        ],
        'hasNext': true,
        'totalElements': 42,
      }, (json) => Vehicle.fromJson(json as Map<String, dynamic>));

      expect(page.content.single.brand, 'Toyota');
      expect(page.hasNext, isTrue);
      expect(page.last, isFalse);
      expect(page.totalElements, 42);
      expect(page.isEmpty, isFalse);
    });

    test('the last page says so, and an empty one is not an error', () {
      final page = PageResponse<Vehicle>.fromJson(const {
        'content': <Map<String, dynamic>>[],
        'hasNext': false,
        'totalElements': 0,
      }, (json) => Vehicle.fromJson(json as Map<String, dynamic>));

      expect(page.content, isEmpty);
      expect(page.isEmpty, isTrue);
      expect(page.last, isTrue);
    });

    test('a filtered list still reports how many matched in all', () {
      // totalElements counts the matches, not the rows on this page - that is
      // what the "N vehicles" line above a filtered list reads.
      final page = PageResponse<Vehicle>.fromJson(const {
        'content': <Map<String, dynamic>>[],
        'hasNext': false,
        'totalElements': 7,
      }, (json) => Vehicle.fromJson(json as Map<String, dynamic>));

      expect(page.totalElements, 7);
    });
  });

  group('ApiError', () {
    test('a validation failure carries the field map', () {
      final error = ApiError.fromJson(const {
        'timestamp': '2026-11-12T09:00:00',
        'status': 400,
        'error': 'Bad Request',
        'message': 'Vehicle number is required; Brand is required',
        'errors': {
          'vehicleNumber': 'Vehicle number is required',
          'brand': 'Brand is required',
        },
      });

      expect(error.status, 400);
      expect(error.errors, hasLength(2));
      expect(error.errors!['brand'], 'Brand is required');
    });

    test('a conflict carries a message and no field map', () {
      final error = ApiError.fromJson(const {
        'timestamp': '2026-11-12T09:00:00',
        'status': 409,
        'error': 'Conflict',
        'message': "Vehicle with number 'DHA-METRO-GA-12-3456' already exists",
      });

      expect(error.status, 409);
      expect(error.errors, isNull);
      expect(error.message, contains('already exists'));
    });
  });

  group('login', () {
    test('the token, its life and the user all arrive', () {
      final response = LoginResponse.fromJson(const {
        'token': 'eyJhbGciOiJIUzI1NiJ9.payload.signature',
        'tokenType': 'Bearer',
        'expiresIn': 86400,
        'user': {'id': 1, 'username': 'admin', 'fullName': 'Fleet Admin'},
      });

      expect(response.tokenType, 'Bearer');
      expect(response.expiresIn, 86400);
      expect(response.user.displayName, 'Fleet Admin');
    });

    test('a user with no full name is greeted by username', () {
      final user = AppUser.fromJson(const {
        'id': 1,
        'username': 'admin',
        'fullName': null,
      });

      expect(user.displayName, 'admin');
    });

    test('the login body is just the two fields', () {
      const request = LoginRequest(username: 'admin', password: 'secret');

      expect(request.toJson(), {'username': 'admin', 'password': 'secret'});
    });
  });
}
