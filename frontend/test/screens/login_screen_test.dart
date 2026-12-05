import 'package:dio/dio.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';
import 'package:stark_vms_app/screens/login_screen.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

void main() {
  late HiveFixture hive;
  late Box<dynamic> sessionBox;
  late Box<dynamic> prefsBox;
  late RecordingAdapter adapter;

  setUp(() async {
    hive = await HiveFixture.create();
    sessionBox = await hive.open(SessionStore.boxName);
    prefsBox = await hive.open(PrefsStore.boxName);
  });

  tearDown(() async {
    await hive.dispose();
  });

  /// The sign-in screen with the socket replaced, so a wrong password and an
  /// unreachable server can both be arranged exactly.
  Future<ProviderContainer> pumpLogin(
    WidgetTester tester, {
    ResponseBody Function(RequestOptions)? responder,
    // `Override` is not exported by flutter_riverpod, so the list is typed by
    // what ProviderScope asks for rather than named.
    // `Override` is not a public type in Riverpod 3, so a caller cannot be
    // handed a list of them; the one override a test needs is named instead.
    bool sessionExpired = false,
  }) async {
    adapter = RecordingAdapter(
      responder ?? (_) => jsonResponse('{}', statusCode: 401),
    );

    await tester.pumpWidget(
      ProviderScope(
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
          if (sessionExpired) authProvider.overrideWith(_ExpiredAuth.new),
        ],
        child: ShadApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          home: const LoginScreen(),
        ),
      ),
    );
    await tester.pump();
    return ProviderScope.containerOf(tester.element(find.byType(LoginScreen)));
  }

  Future<void> signIn(
    WidgetTester tester, {
    String username = 'admin',
    String password = 'secret',
  }) async {
    if (username.isNotEmpty) {
      await tester.enterText(find.byType(ShadInput).first, username);
    }
    if (password.isNotEmpty) {
      await tester.enterText(find.byType(ShadInput).last, password);
    }
    // A real request goes out, so real time has to pass; the widget binding's
    // fake clock does not advance a round trip.
    await tester.runAsync(() async {
      await tester.tap(find.text('Sign in').last);
    });

    // Waited for rather than budgeted for: a fixed delay long enough on an
    // idle machine is not long enough when the whole suite is running, and
    // that is a test that fails for no reason at all.
    final container = ProviderScope.containerOf(
      tester.element(find.byType(LoginScreen)),
    );
    for (var attempt = 0; attempt < 60; attempt++) {
      await tester.pump();
      if (!container.read(loginFormProvider).isSubmitting) {
        break;
      }
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      });
    }
    await tester.pump();
  }

  group('before anything is sent', () {
    testWidgets('an empty form is refused here, not by the server', (
      tester,
    ) async {
      await pumpLogin(tester);

      await tester.tap(find.text('Sign in').last);
      await tester.pump();

      expect(find.text('Enter your username'), findsOneWidget);
      expect(find.text('Enter your password'), findsOneWidget);
      // The point of checking locally: a blank password would come back as a
      // 401, and the screen would then wrongly say the details do not match.
      expect(adapter.requests, isEmpty);
    });

    testWidgets('a username with no password is refused the same way', (
      tester,
    ) async {
      await pumpLogin(tester);

      await tester.enterText(find.byType(ShadInput).first, 'admin');
      await tester.tap(find.text('Sign in').last);
      await tester.pump();

      expect(find.text('Enter your username'), findsNothing);
      expect(find.text('Enter your password'), findsOneWidget);
      expect(adapter.requests, isEmpty);
    });

    testWidgets('the complaint goes away as soon as the field is typed in', (
      tester,
    ) async {
      await pumpLogin(tester);

      await tester.tap(find.text('Sign in').last);
      await tester.pump();
      expect(find.text('Enter your username'), findsOneWidget);

      await tester.enterText(find.byType(ShadInput).first, 'a');
      await tester.pump();

      // Leaving it there while they type reads as the app arguing with them.
      expect(find.text('Enter your username'), findsNothing);
    });
  });

  group('when the server answers', () {
    testWidgets('a wrong password is said plainly, and said once', (
      tester,
    ) async {
      await pumpLogin(
        tester,
        responder: (_) => jsonResponse(
          '{"status":401,"error":"Unauthorized","message":"Bad credentials"}',
          statusCode: 401,
        ),
      );

      await signIn(tester, password: 'wrong');

      // The repository's wording, not the backend's "Bad credentials": a 401
      // here cannot tell an unknown user from a wrong password, and saying
      // which would be a guess.
      expect(
        find.text('That username and password do not match.'),
        findsOneWidget,
      );
      expect(adapter.requests, hasLength(1));
      expect(adapter.lastRequest.path, contains('/auth/login'));
      // What was typed is what went out: the fields, the trimming of the
      // username, and nothing else added along the way.
      expect(adapter.lastRequest.data, {
        'username': 'admin',
        'password': 'wrong',
      });
    });

    testWidgets('a signed-in session is stored and the gate is told', (
      tester,
    ) async {
      const user = '{"id":1,"username":"admin","fullName":"Fleet Admin"}';
      final container = await pumpLogin(
        tester,
        // Answered per path: once a session exists, `AuthNotifier` checks it
        // against `/auth/me`, and a stand-in that replied with the login
        // envelope there would fail to parse and sign the user straight back
        // out - which is exactly what it did the first time this was written.
        responder: (options) => options.path.endsWith('/auth/login')
            ? jsonResponse(
                '{"token":"token-abc","tokenType":"Bearer",'
                '"expiresIn":3600,"user":$user}',
              )
            : jsonResponse(user),
      );

      await signIn(tester);

      expect(container.read(authProvider).status, AuthStatus.authenticated);
      expect(container.read(authProvider).user?.fullName, 'Fleet Admin');
      expect(container.read(sessionStoreProvider).token, 'token-abc');
      // The password is never written anywhere.
      expect(sessionBox.values.join(), isNot(contains('secret')));
    });

    testWidgets(
      'a server that cannot be reached says so, not "wrong password"',
      (tester) async {
        await pumpLogin(
          tester,
          responder: (_) => throw DioException.connectionError(
            requestOptions: RequestOptions(path: '/auth/login'),
            reason: 'Connection refused',
          ),
        );

        await signIn(tester);

        expect(
          find.text('That username and password do not match.'),
          findsNothing,
        );
        expect(find.textContaining('reach'), findsWidgets);
      },
    );

    testWidgets('a field the backend objects to is marked at that field', (
      tester,
    ) async {
      await pumpLogin(
        tester,
        responder: (_) => jsonResponse(
          '{"status":400,"error":"Bad Request","message":"Validation failed",'
          '"errors":{"username":"must not be blank"}}',
          statusCode: 400,
        ),
      );

      await signIn(tester);

      expect(find.text('must not be blank'), findsOneWidget);
    });
  });

  group('what the screen says about the session', () {
    testWidgets('an expired session is explained, not silently presented', (
      tester,
    ) async {
      await pumpLogin(tester, sessionExpired: true);

      expect(find.textContaining('Your session ended'), findsOneWidget);
    });

    testWidgets('a first visit is not told its session ended', (tester) async {
      await pumpLogin(tester);

      expect(find.textContaining('Your session ended'), findsNothing);
    });
  });

  group('the password field', () {
    testWidgets('can be revealed, because mistyping it is the real risk', (
      tester,
    ) async {
      await pumpLogin(tester);

      ShadInput password() =>
          tester.widget<ShadInput>(find.byType(ShadInput).last);
      expect(password().obscureText, isTrue);

      await tester.tap(
        find.descendant(
          of: find.byType(ShadInput).last,
          matching: find.byType(ShadButton),
        ),
      );
      await tester.pump();

      expect(password().obscureText, isFalse);
    });
  });

  group('the theme can be changed before signing in', () {
    testWidgets('because a dark room is not a reason to squint at a login', (
      tester,
    ) async {
      final container = await pumpLogin(tester);

      await tester.runAsync(() async {
        await tester.tap(find.text('Dark theme'));
        await tester.pump();
      });

      expect(container.read(themeModeProvider), ThemeMode.dark);
    });
  });
}

/// An [AuthNotifier] that starts where the app lands after the server has
/// rejected a stored token.
class _ExpiredAuth extends AuthNotifier {
  @override
  AuthState build() =>
      const AuthState(status: AuthStatus.unauthenticated, sessionExpired: true);
}
