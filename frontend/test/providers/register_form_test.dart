import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:stark_vms_app/models/auth.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

/// Somebody already signed in, for the cases that need one.
const _existingUser = AppUser(id: 1, username: 'admin', fullName: 'Fleet Admin');

const _createdBody = '''
{"token":"token-new","tokenType":"Bearer","expiresIn":3600,
 "user":{"id":7,"username":"rahim","fullName":"Rahim Uddin"}}
''';

/// The backend's own wording for a taken name, built rather than spelled out:
/// it contains both quote characters, and escaping it into a Dart literal
/// makes the test harder to read than the thing it is testing.
String _takenBody() => jsonEncode({
  'status': 409,
  'error': 'Conflict',
  'message': "Username 'rahim' is already taken",
});

void main() {
  late HiveFixture hive;
  late Box<dynamic> sessionBox;
  late Box<dynamic> prefsBox;
  late RecordingAdapter adapter;

  /// Wired as the app wires it, with the socket replaced: the real Dio client
  /// and its interceptors are part of what is under test here, because
  /// registration has to reach the server without a token and must not clear
  /// a session when it is refused.
  ProviderContainer containerWith(
    ResponseBody Function(RequestOptions) responder,
  ) {
    adapter = RecordingAdapter(responder);
    final container = ProviderContainer(
      retry: retryOnlyWhenUnanswered,
      overrides: [
        sessionBoxProvider.overrideWithValue(sessionBox),
        prefsBoxProvider.overrideWithValue(prefsBox),
        dioProvider.overrideWith((ref) {
          final dio = createDioClient(
            readToken: () => ref.read(sessionStoreProvider).token,
            onUnauthorized: () => ref.read(sessionStoreProvider).clear(),
          );
          dio.httpClientAdapter = adapter;
          return dio;
        }),
      ],
    );
    addTearDown(container.dispose);
    container.listen(authProvider, (_, _) {});
    container.listen(registerFormProvider, (_, _) {});
    return container;
  }

  /// The registration request itself, found by path rather than taken as the
  /// last one sent: a stored session makes the app check `/auth/me` at the
  /// same moment, and which of the two lands last is a race.
  RequestOptions registerRequest() =>
      adapter.requests.firstWhere((r) => r.path == '/auth/register');

  Future<bool> register(ProviderContainer container) {
    return container
        .read(registerFormProvider.notifier)
        .submit(
          username: 'rahim',
          password: 'a-good-password',
          fullName: 'Rahim Uddin',
        );
  }

  setUp(() async {
    hive = await HiveFixture.create();
    sessionBox = await hive.open(SessionStore.boxName);
    prefsBox = await hive.open(PrefsStore.boxName);
  });

  tearDown(() async {
    await hive.dispose();
  });

  group('creating an account', () {
    test('sends what the backend asks for, and nothing else', () async {
      final container = containerWith(
        (_) => jsonResponse(_createdBody, statusCode: 201),
      );

      await register(container);

      expect(registerRequest().method, 'POST');
      // Dio is handed the map and serialises it on the way out, so this is
      // the body as the client built it.
      expect(
        registerRequest().data,
        {
          'username': 'rahim',
          'password': 'a-good-password',
          'fullName': 'Rahim Uddin',
        },
      );
    });

    test('carries no token, even when one is stored', () async {
      await SessionStore(sessionBox).save(
        token: 'someone-elses-token',
        user: _existingUser,
        expiresInSeconds: 3600,
      );
      final container = containerWith(
        (_) => jsonResponse(_createdBody, statusCode: 201),
      );

      await register(container);

      // Offering a token to an endpoint that does not read it is noise at
      // best, and at worst looks like the new account inheriting the old one.
      expect(registerRequest().headers.containsKey('Authorization'), isFalse);
    });

    test('a created account is signed in and stored', () async {
      final container = containerWith(
        (_) => jsonResponse(_createdBody, statusCode: 201),
      );

      expect(await register(container), isTrue);

      final auth = container.read(authProvider);
      expect(auth.status, AuthStatus.authenticated);
      expect(auth.user!.username, 'rahim');
      expect(auth.user!.id, 7);

      // On disk too, so closing the app does not undo the sign-up.
      final store = SessionStore(sessionBox);
      expect(store.token, 'token-new');
      expect(store.user!.fullName, 'Rahim Uddin');

      final form = container.read(registerFormProvider);
      expect(form.isSubmitting, isFalse);
      expect(form.generalError, isNull);
      expect(form.fieldErrors, isEmpty);
    });

    test('a taken username is shown at the username field, not above the '
        'form', () async {
      final container = containerWith(
        (_) => jsonResponse(_takenBody(), statusCode: 409),
      );

      expect(await register(container), isFalse);

      final form = container.read(registerFormProvider);
      expect(form.fieldErrors['username'], "Username 'rahim' is already taken");
      // A conflict above the form would leave the reader hunting for which of
      // three boxes to change.
      expect(form.generalError, isNull);
      expect(container.read(authProvider).status, AuthStatus.unauthenticated);
    });

    test('the backend\'s field complaints are shown at their fields', () async {
      final container = containerWith(
        (_) => jsonResponse(
          '{"status":400,"error":"Bad Request","message":"Validation failed",'
          '"errors":{"password":"Password must be between 8 and 72 characters"}}',
          statusCode: 400,
        ),
      );

      expect(await register(container), isFalse);

      final form = container.read(registerFormProvider);
      expect(
        form.fieldErrors['password'],
        'Password must be between 8 and 72 characters',
      );
      expect(form.generalError, isNull);
    });

    test('a server that cannot be reached says so above the form', () async {
      final container = containerWith((options) {
        throw DioException.connectionError(
          requestOptions: options,
          reason: 'no route to host',
        );
      });

      expect(await register(container), isFalse);

      final form = container.read(registerFormProvider);
      // Nothing is known about any field, so nothing is marked.
      expect(form.fieldErrors, isEmpty);
      expect(form.generalError, isNotNull);
      expect(form.isSubmitting, isFalse);
    });

    test('a refusal does not end a session that was already open', () async {
      await SessionStore(sessionBox).save(
        token: 'still-good',
        user: _existingUser,
        expiresInSeconds: 3600,
      );
      final container = containerWith(
        (_) => jsonResponse(_takenBody(), statusCode: 409),
      );

      await register(container);

      expect(SessionStore(sessionBox).token, 'still-good');
    });

    test('an edited field drops the complaint about it', () async {
      final container = containerWith(
        (_) => jsonResponse(_takenBody(), statusCode: 409),
      );
      await register(container);
      expect(container.read(registerFormProvider).fieldErrors, isNotEmpty);

      container.read(registerFormProvider.notifier).clearFieldError('username');

      // Leaving it there while they type reads as the app arguing with them.
      expect(container.read(registerFormProvider).fieldErrors, isEmpty);
    });
  });
}
