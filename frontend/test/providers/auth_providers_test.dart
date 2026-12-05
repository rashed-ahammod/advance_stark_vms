import 'dart:async';
import 'dart:typed_data';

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

const _user = AppUser(id: 1, username: 'admin', fullName: 'Fleet Admin');

const _loginBody = '''
{"token":"token-abc","tokenType":"Bearer","expiresIn":3600,
 "user":{"id":1,"username":"admin","fullName":"Fleet Admin"}}
''';

const _meBody = '{"id":1,"username":"admin","fullName":"Fleet Admin"}';

void main() {
  late HiveFixture hive;
  late Box<dynamic> sessionBox;
  late Box<dynamic> prefsBox;
  late RecordingAdapter adapter;

  /// A container wired exactly as the app wires it, except that the socket is
  /// replaced. The real Dio client, interceptors included, is under test here:
  /// the 401 path runs through it.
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
    // Riverpod disposes a provider nobody is listening to, and the session
    // check runs after build returns. Without this the notifier would be gone
    // before its own answer arrives - in the app the widget tree is the
    // listener.
    container.listen(authProvider, (_, _) {});
    container.listen(loginFormProvider, (_, _) {});
    return container;
  }

  setUp(() async {
    hive = await HiveFixture.create();
    sessionBox = await hive.open(SessionStore.boxName);
    prefsBox = await hive.open(PrefsStore.boxName);
  });

  tearDown(() async {
    await hive.dispose();
  });

  group('at start-up', () {
    test('with nothing stored, the app is signed out at once', () {
      final container = containerWith((_) => jsonResponse(_meBody));

      final state = container.read(authProvider);

      // No request, no "checking" flicker: there is nothing to check.
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.sessionExpired, isFalse);
      expect(adapter.requests, isEmpty);
    });

    test('with a stored token, it checks before admitting anybody', () async {
      await SessionStore(sessionBox).save(
        token: 'token-abc',
        user: _user,
        expiresInSeconds: 3600,
      );
      final container = containerWith((_) => jsonResponse(_meBody));

      expect(container.read(authProvider).status, AuthStatus.checking);
      // The cached user is already there, so the shell has a name to show
      // while the check runs.
      expect(container.read(authProvider).user!.username, 'admin');

      await _settle(container);

      expect(container.read(authProvider).status, AuthStatus.authenticated);
      expect(adapter.lastRequest.path, '/auth/me');
      expect(adapter.lastRequest.headers['Authorization'], 'Bearer token-abc');
    });

    test('an expired stored token is not even sent', () async {
      await SessionStore(sessionBox).save(
        token: 'token-abc',
        user: _user,
        expiresInSeconds: -1,
      );
      final container = containerWith((_) => jsonResponse(_meBody));

      expect(container.read(authProvider).status, AuthStatus.unauthenticated);
      expect(adapter.requests, isEmpty);
    });

    test('a token the server rejects ends the session, and says why', () async {
      await SessionStore(sessionBox).save(
        token: 'stale',
        user: _user,
        expiresInSeconds: 3600,
      );
      final container = containerWith(
        (_) => jsonResponse('{"message":"expired"}', statusCode: 401),
      );

      await _settle(container);

      final state = container.read(authProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.sessionExpired, isTrue);
      expect(container.read(sessionStoreProvider).token, isNull);
    });

    test('an unreachable server keeps the restored session', () async {
      await SessionStore(sessionBox).save(
        token: 'token-abc',
        user: _user,
        expiresInSeconds: 3600,
      );
      final container = containerWith(
        (options) => throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        ),
      );

      await _settle(container);

      // Signing somebody out because their connection dropped would be the
      // worse bug; the next real request can decide.
      final state = container.read(authProvider);
      expect(state.status, AuthStatus.authenticated);
      expect(state.user!.username, 'admin');
      expect(container.read(sessionStoreProvider).token, 'token-abc');
    });

    test('a refreshed name is picked up and stored', () async {
      await SessionStore(sessionBox).save(
        token: 'token-abc',
        user: _user,
        expiresInSeconds: 3600,
      );
      final container = containerWith(
        (_) => jsonResponse(
          '{"id":1,"username":"admin","fullName":"Fleet Manager"}',
        ),
      );

      await _settle(container);

      expect(container.read(authProvider).user!.displayName, 'Fleet Manager');
      expect(
        container.read(sessionStoreProvider).user!.displayName,
        'Fleet Manager',
      );
    });
  });

  group('signing in', () {
    test('stores the session and admits the user', () async {
      final container = containerWith((_) => jsonResponse(_loginBody));

      final ok = await container
          .read(loginFormProvider.notifier)
          .submit(username: 'admin', password: 'secret');

      expect(ok, isTrue);
      expect(container.read(authProvider).status, AuthStatus.authenticated);
      expect(container.read(sessionStoreProvider).token, 'token-abc');
      // expiresIn was turned into an instant on receipt.
      expect(container.read(sessionStoreProvider).expiresAt, isNotNull);
      expect(container.read(loginFormProvider).generalError, isNull);
    });

    test('the login request carries no token of its own', () async {
      await SessionStore(sessionBox).save(token: 'old', user: _user);
      final container = containerWith((_) => jsonResponse(_loginBody));

      await container
          .read(loginFormProvider.notifier)
          .submit(username: 'admin', password: 'secret');

      final login = adapter.requests.firstWhere(
        (request) => request.path.contains('/auth/login'),
      );
      expect(login.headers.containsKey('Authorization'), isFalse);
    });

    test('a wrong password is reported without ending any session', () async {
      final container = containerWith(
        (_) => jsonResponse('{"status":401,"message":"bad"}', statusCode: 401),
      );

      final ok = await container
          .read(loginFormProvider.notifier)
          .submit(username: 'admin', password: 'wrong');

      expect(ok, isFalse);
      expect(
        container.read(loginFormProvider).generalError,
        contains('do not match'),
      );
      // A 401 on login must not look like an expired session, or the screen
      // would explain itself with the wrong reason.
      expect(container.read(authProvider).sessionExpired, isFalse);
    });

    test('a validation failure arrives field by field', () async {
      final container = containerWith(
        (_) => jsonResponse(
          '{"status":400,"message":"Username is required",'
          '"errors":{"username":"Username is required"}}',
          statusCode: 400,
        ),
      );

      await container
          .read(loginFormProvider.notifier)
          .submit(username: '', password: 'secret');

      final form = container.read(loginFormProvider);
      expect(form.fieldErrors['username'], 'Username is required');
      expect(form.isSubmitting, isFalse);
    });

    test('editing a field clears the complaint about it', () async {
      final container = containerWith(
        (_) => jsonResponse(
          '{"status":400,"message":"Username is required",'
          '"errors":{"username":"Username is required","password":"x"}}',
          statusCode: 400,
        ),
      );
      await container
          .read(loginFormProvider.notifier)
          .submit(username: '', password: '');

      container.read(loginFormProvider.notifier).clearFieldError('username');

      final form = container.read(loginFormProvider);
      expect(form.fieldErrors.containsKey('username'), isFalse);
      expect(form.fieldErrors['password'], 'x');
    });

    test('the submitting flag is up while the request is in flight', () async {
      final gate = Completer<ResponseBody>();
      adapter = RecordingAdapter((_) => jsonResponse(_loginBody));
      final container = ProviderContainer(
        retry: retryOnlyWhenUnanswered,
        overrides: [
          sessionBoxProvider.overrideWithValue(sessionBox),
          prefsBoxProvider.overrideWithValue(prefsBox),
          dioProvider.overrideWith((ref) {
            final dio = createDioClient(
              readToken: () => ref.read(sessionStoreProvider).token,
              onUnauthorized: () {},
            );
            dio.httpClientAdapter = _GatedAdapter(gate);
            return dio;
          }),
        ],
      );
      addTearDown(container.dispose);
      container.listen(loginFormProvider, (_, _) {});

      final pending = container
          .read(loginFormProvider.notifier)
          .submit(username: 'admin', password: 'secret');

      expect(container.read(loginFormProvider).isSubmitting, isTrue);

      gate.complete(jsonResponse(_loginBody));
      await pending;

      expect(container.read(loginFormProvider).isSubmitting, isFalse);
    });
  });

  group('leaving', () {
    test('signing out clears the session and explains nothing', () async {
      final container = containerWith((_) => jsonResponse(_loginBody));
      await container
          .read(loginFormProvider.notifier)
          .submit(username: 'admin', password: 'secret');

      await container.read(authProvider.notifier).signOut();

      final state = container.read(authProvider);
      expect(state.status, AuthStatus.unauthenticated);
      // Pressing sign out is not an expired session, and the login screen
      // must not claim it was.
      expect(state.sessionExpired, isFalse);
      expect(container.read(sessionStoreProvider).token, isNull);
    });

    test('a 401 on any other call ends the session once', () async {
      await SessionStore(sessionBox).save(
        token: 'token-abc',
        user: _user,
        expiresInSeconds: 3600,
      );
      var meAnswered = false;
      final container = containerWith((options) {
        if (options.path.contains('/auth/me') && !meAnswered) {
          meAnswered = true;
          return jsonResponse(_meBody);
        }
        return jsonResponse('{"message":"expired"}', statusCode: 401);
      });
      await _settle(container);
      expect(container.read(authProvider).status, AuthStatus.authenticated);

      // Any protected call will do; the interceptor is what reacts.
      await expectLater(
        container.read(vehicleRepositoryProvider).getVehicles(),
        throwsA(anything),
      );
      await _settle(container);

      final state = container.read(authProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.sessionExpired, isTrue);
    });
  });
}

/// Waits for the session check the notifier started at build time.
///
/// It is a real round trip through Dio, so it takes more than a microtask;
/// polling for the answer is what the UI effectively does too.
Future<void> _settle(ProviderContainer container) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (container.read(authProvider).status == AuthStatus.checking &&
      DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

class _GatedAdapter implements HttpClientAdapter {
  _GatedAdapter(this._gate);

  final Completer<ResponseBody> _gate;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => _gate.future;

  @override
  void close({bool force = false}) {}
}
