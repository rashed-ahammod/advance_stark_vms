import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/repositories/api_exception.dart';
import 'package:stark_vms_app/repositories/error_mapper.dart';

DioException _badResponse(
  Object? data, {
  int statusCode = 400,
  String? contentType,
}) {
  final options = RequestOptions(path: '/vehicles');
  return DioException(
    requestOptions: options,
    type: DioExceptionType.badResponse,
    response: Response<dynamic>(
      requestOptions: options,
      statusCode: statusCode,
      data: data,
      headers: Headers.fromMap({
        if (contentType != null) 'content-type': [contentType],
      }),
    ),
  );
}

DioException _ofType(DioExceptionType type) => DioException(
  requestOptions: RequestOptions(path: '/vehicles'),
  type: type,
);

void main() {
  group("the backend's own words are kept", () {
    test('a validation failure brings its field map along', () {
      final mapped = mapDioError(
        _badResponse(const {
          'timestamp': '2026-12-05T09:00:00',
          'status': 400,
          'error': 'Bad Request',
          'message': 'Vehicle number is required; Brand is required',
          'errors': {
            'vehicleNumber': 'Vehicle number is required',
            'brand': 'Brand is required',
          },
        }),
        subject: 'vehicle',
      );

      expect(mapped.isValidationError, isTrue);
      expect(mapped.hasFieldErrors, isTrue);
      expect(mapped.fieldError('brand'), 'Brand is required');
      expect(mapped.fieldError('model'), isNull);
      expect(mapped.message, contains('Vehicle number is required'));
    });

    test('a conflict keeps the specific message, not a generic one', () {
      final mapped = mapDioError(
        _badResponse(
          const {
            'status': 409,
            'message': "Vehicle with number 'DHA-METRO-GA-12-3456' "
                'already exists',
          },
          statusCode: 409,
        ),
        subject: 'vehicle',
      );

      expect(mapped.isConflict, isTrue);
      // The backend knows which number clashed; the client does not.
      expect(mapped.message, contains('DHA-METRO-GA-12-3456'));
    });

    test('the status in the envelope wins over the HTTP one', () {
      final mapped = mapDioError(
        _badResponse(const {'status': 409, 'message': 'clash'}, statusCode: 400),
      );

      expect(mapped.statusCode, 409);
    });
  });

  group('a failure that arrived as bytes', () {
    test('a refused export still says how many rows it would have been', () {
      // The export endpoint was asked for bytes, so Dio hands even the JSON
      // refusal over as raw bytes. Losing it would leave the user with
      // "something went wrong" and no idea to narrow the filter.
      final body = jsonEncode({
        'timestamp': '2026-12-05T09:00:00',
        'status': 400,
        'error': 'Bad Request',
        'message': 'This export would contain 12000 rows, which is more than '
            'the limit of 10000. Narrow it with the filters and try again',
      });

      final mapped = mapDioError(
        _badResponse(utf8.encode(body), contentType: 'application/json'),
        subject: 'export',
      );

      expect(mapped.statusCode, 400);
      expect(mapped.message, contains('12000 rows'));
      expect(mapped.message, contains('limit of 10000'));
    });

    test('bytes that are not JSON fall back to the status message', () {
      final mapped = mapDioError(
        _badResponse(const [0xFF, 0xD8, 0xFF], statusCode: 404),
        subject: 'photo',
      );

      expect(mapped.isNotFound, isTrue);
      expect(mapped.message, 'That photo no longer exists.');
    });

    test('an empty body falls back too', () {
      final mapped = mapDioError(
        _badResponse(const <int>[], statusCode: 409),
        subject: 'driver',
      );

      expect(mapped.isConflict, isTrue);
      expect(mapped.message, contains('driver'));
    });
  });

  group('a failure with no body at all', () {
    test('names what was being worked on', () {
      expect(
        mapDioError(_badResponse(null, statusCode: 404), subject: 'document')
            .message,
        'That document no longer exists.',
      );
      expect(
        mapDioError(_badResponse(null, statusCode: 409), subject: 'driver')
            .message,
        contains('driver'),
      );
    });

    test('a 401 says the session ended', () {
      final mapped = mapDioError(_badResponse(null, statusCode: 401));

      expect(mapped.isUnauthorized, isTrue);
      expect(mapped.message, contains('sign in again'));
    });

    test('a 413 blames the file size, which is what it means', () {
      expect(
        mapDioError(_badResponse(null, statusCode: 413)).message,
        contains('larger than the server accepts'),
      );
    });

    test('a 500 is a server problem, and is marked as one', () {
      final mapped = mapDioError(_badResponse(null, statusCode: 500));

      expect(mapped.isServerError, isTrue);
      expect(mapped.message, contains('server ran into a problem'));
    });

    test('an unexpected status still produces something readable', () {
      expect(
        mapDioError(_badResponse(null, statusCode: 418)).message,
        contains('HTTP 418'),
      );
    });
  });

  group('a request that never got an answer', () {
    test('a timeout is a network error, so a retry makes sense', () {
      for (final type in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
      ]) {
        final mapped = mapDioError(_ofType(type));
        expect(mapped.isNetworkError, isTrue, reason: '$type');
        expect(mapped.statusCode, isNull, reason: '$type');
      }
    });

    test('an unreachable server names the address it tried', () {
      final mapped = mapDioError(_ofType(DioExceptionType.connectionError));

      expect(mapped.isNetworkError, isTrue);
      expect(mapped.message, contains('localhost:9001'));
    });

    test('a cancelled request is not a network error', () {
      final mapped = mapDioError(_ofType(DioExceptionType.cancel));

      expect(mapped.isNetworkError, isFalse);
      expect(mapped.message, contains('cancelled'));
    });

    test('a rejected certificate says so rather than blaming the fields', () {
      expect(
        mapDioError(_ofType(DioExceptionType.badCertificate)).message,
        contains('certificate'),
      );
    });
  });

  group('ApiException', () {
    test('reads as its message, so it can be shown directly', () {
      const failure = ApiException(message: 'Odometer cannot go backwards');

      expect('$failure', 'Odometer cannot go backwards');
    });

    test('an empty field map does not count as having field errors', () {
      const failure = ApiException(message: 'x', fieldErrors: {});

      expect(failure.hasFieldErrors, isFalse);
    });
  });
}
