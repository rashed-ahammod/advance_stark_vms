import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/repositories/api_exception.dart';
import 'package:stark_vms_app/repositories/error_mapper.dart';

void main() {
  group('a failed provider is retried', () {
    test('when the request never got an answer', () {
      const unanswered = ApiException(
        message: 'Cannot reach the server',
        isNetworkError: true,
      );

      expect(retryOnlyWhenUnanswered(0, unanswered), isNotNull);
      expect(retryOnlyWhenUnanswered(1, unanswered), isNotNull);
      expect(retryOnlyWhenUnanswered(2, unanswered), isNotNull);
    });

    test('with a longer wait each time', () {
      const unanswered = ApiException(message: 'x', isNetworkError: true);

      final first = retryOnlyWhenUnanswered(0, unanswered)!;
      final second = retryOnlyWhenUnanswered(1, unanswered)!;

      expect(second, greaterThan(first));
    });

    test('but not for ever', () {
      const unanswered = ApiException(message: 'x', isNetworkError: true);

      expect(retryOnlyWhenUnanswered(3, unanswered), isNull);
      expect(retryOnlyWhenUnanswered(9, unanswered), isNull);
    });
  });

  group('a failed provider is not retried', () {
    test('when the server refused on purpose', () {
      // Riverpod's own default would retry each of these up to ten times,
      // which only delays the message the user needs to read. The answer will
      // not change.
      for (final statusCode in [400, 401, 404, 409, 413]) {
        final refusal = ApiException(
          message: 'refused',
          statusCode: statusCode,
        );
        expect(
          retryOnlyWhenUnanswered(0, refusal),
          isNull,
          reason: 'HTTP $statusCode',
        );
      }
    });

    test('when the failure is not one of ours at all', () {
      expect(retryOnlyWhenUnanswered(0, StateError('bug')), isNull);
      expect(retryOnlyWhenUnanswered(0, 'a bare string'), isNull);
    });
  });

  test('the policy agrees with what the mapper produces', () {
    // The two have to line up: the mapper decides what counts as unanswered,
    // and this reads that decision rather than re-deriving it from the type.
    final timeout = mapDioError(
      DioException(
        requestOptions: RequestOptions(path: '/vehicles'),
        type: DioExceptionType.receiveTimeout,
      ),
    );
    expect(retryOnlyWhenUnanswered(0, timeout), isNotNull);

    final conflict = mapDioError(
      DioException(
        requestOptions: RequestOptions(path: '/vehicles'),
        type: DioExceptionType.badResponse,
        response: Response<dynamic>(
          requestOptions: RequestOptions(path: '/vehicles'),
          statusCode: 409,
          data: const {'message': 'already exists'},
        ),
      ),
    );
    expect(retryOnlyWhenUnanswered(0, conflict), isNull);
  });
}
