import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/config/api_config.dart';
import 'package:stark_vms_app/network/dio_client.dart';

import 'recording_adapter.dart';

void main() {
  late RecordingAdapter adapter;
  late int unauthorizedCalls;

  Dio clientWith({String? token, ResponseBody Function(RequestOptions)? answer}) {
    adapter = answer == null
        ? RecordingAdapter.emptyJson()
        : RecordingAdapter(answer);
    unauthorizedCalls = 0;
    final dio = createDioClient(
      readToken: () => token,
      onUnauthorized: () => unauthorizedCalls++,
    );
    dio.httpClientAdapter = adapter;
    return dio;
  }

  group('the token', () {
    test('rides on every ordinary request without a call site asking', () async {
      final dio = clientWith(token: 'token-abc');

      await dio.get('/vehicles');

      expect(adapter.lastRequest.headers['Authorization'], 'Bearer token-abc');
    });

    test('is never sent to the login endpoint', () async {
      final dio = clientWith(token: 'token-abc');

      await dio.post('/auth/login', data: const {'username': 'a'});

      expect(adapter.lastRequest.headers.containsKey('Authorization'), isFalse);
    });

    test('is simply absent before anybody has signed in', () async {
      final dio = clientWith(token: null);

      await dio.get('/vehicles');

      expect(adapter.lastRequest.headers.containsKey('Authorization'), isFalse);
    });

    test('is read fresh each time, so a new token is picked up at once', () async {
      String? token = 'first';
      final recorder = RecordingAdapter.emptyJson();
      final dio = createDioClient(
        readToken: () => token,
        onUnauthorized: () {},
      );
      dio.httpClientAdapter = recorder;

      await dio.get('/vehicles');
      token = 'second';
      await dio.get('/drivers');

      expect(recorder.requests.first.headers['Authorization'], 'Bearer first');
      expect(recorder.requests.last.headers['Authorization'], 'Bearer second');
    });
  });

  group('a 401', () {
    test('on an ordinary request means the session is over', () async {
      final dio = clientWith(
        token: 'stale',
        answer: (_) => jsonResponse('{"message":"expired"}', statusCode: 401),
      );

      await expectLater(dio.get('/vehicles'), throwsA(isA<DioException>()));

      expect(unauthorizedCalls, 1);
    });

    test('on the login call is a wrong password, and clears nothing', () async {
      final dio = clientWith(
        answer: (_) => jsonResponse('{"message":"bad"}', statusCode: 401),
      );

      await expectLater(
        dio.post('/auth/login', data: const {'username': 'a'}),
        throwsA(isA<DioException>()),
      );

      // Bouncing the user to a login screen they are already on, and wiping a
      // session they never had, is the bug this guards against.
      expect(unauthorizedCalls, 0);
    });

    test('a 404 is left alone for the repository to interpret', () async {
      final dio = clientWith(
        token: 'good',
        answer: (_) => jsonResponse('{"message":"gone"}', statusCode: 404),
      );

      await expectLater(dio.get('/vehicles/99'), throwsA(isA<DioException>()));

      expect(unauthorizedCalls, 0);
    });
  });

  group('the client itself', () {
    test('every request goes to the configured API root', () async {
      final dio = clientWith();

      await dio.get('/vehicles');

      expect(adapter.lastRequest.uri.toString(),
          '${ApiConfig.baseUrl}/vehicles');
    });

    test('a 4xx is an exception, so the error envelope reaches the caller',
        () async {
      final dio = clientWith(
        answer: (_) => jsonResponse(
          '{"status":409,"message":"already exists"}',
          statusCode: 409,
        ),
      );

      try {
        await dio.post('/vehicles', data: const {});
        fail('a conflict must not look like a success');
      } on DioException catch (error) {
        expect(error.response?.statusCode, 409);
        expect(error.response?.data['message'], 'already exists');
      }
    });

    test('the timeouts are the configured ones', () {
      final dio = clientWith();

      expect(dio.options.connectTimeout, ApiConfig.connectTimeout);
      expect(dio.options.receiveTimeout, ApiConfig.receiveTimeout);
      expect(dio.options.sendTimeout, ApiConfig.sendTimeout);
    });
  });
}
