import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:stark_vms_app/config/api_config.dart';
import 'package:stark_vms_app/main.dart';
import 'package:stark_vms_app/screens/login_screen.dart';
import 'package:stark_vms_app/widgets/app_shell.dart';
import 'package:stark_vms_app/models/auth.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';

import 'hive_fixture.dart';
import 'network/recording_adapter.dart';

void main() {
  late HiveFixture hive;
  late Box<dynamic> sessionBox;
  late Box<dynamic> prefsBox;

  setUp(() async {
    hive = await HiveFixture.create();
    sessionBox = await hive.open(SessionStore.boxName);
    prefsBox = await hive.open(PrefsStore.boxName);
  });

  tearDown(() async {
    await hive.dispose();
  });

  /// The app, with the socket replaced. Without this the session check would
  /// reach for a real server, and the widget test would end with a request
  /// still in flight.
  Future<void> pumpApp(
    WidgetTester tester, {
    ResponseBody Function(RequestOptions)? responder,
  }) async {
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
            dio.httpClientAdapter = RecordingAdapter(
              responder ??
                  (_) => jsonResponse(
                    '{"id":1,"username":"admin","fullName":"Fleet Admin"}',
                  ),
            );
            return dio;
          }),
        ],
        child: const StarkVmsApp(),
      ),
    );
    await tester.pump();
  }

  testWidgets('with no stored session the app opens on the sign-in screen', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(
      find.text('With the username and password you were given.'),
      findsOneWidget,
    );
    // Nothing says a session ended: nobody was signed in.
    expect(find.textContaining('Your session ended'), findsNothing);
  });

  testWidgets('a stored session is restored before anything is drawn', (
    tester,
  ) async {
    await _seed(
      tester,
      () => SessionStore(sessionBox).save(
        token: 'token-abc',
        user: const AppUser(id: 1, username: 'admin', fullName: 'Fleet Admin'),
        expiresInSeconds: 3600,
      ),
    );

    await pumpApp(tester);

    // No request has been answered yet, so the app is checking rather than
    // claiming either way.
    expect(find.text('Restoring your session'), findsOneWidget);

    // A real round trip, so real time has to pass: pumpAndSettle only
    // advances the widget binding's own fake clock and would spin until it
    // gave up.
    await _letTheRequestFinish(tester);

    // The shell, with a section on screen - not a holding message.
    expect(find.byType(AppShell), findsOneWidget);
    expect(find.text('Dashboard'), findsWidgets);
    expect(find.byType(LoginScreen), findsNothing);
  });

  testWidgets('an expired stored session needs no server to be rejected', (
    tester,
  ) async {
    await _seed(
      tester,
      () => SessionStore(sessionBox).save(
        token: 'token-abc',
        user: const AppUser(id: 1, username: 'admin'),
        expiresInSeconds: -1,
      ),
    );

    await pumpApp(tester);

    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('the theme choice is read from the preferences box', (
    tester,
  ) async {
    await _seed(
      tester,
      () => PrefsStore(prefsBox).setThemeMode(ThemeMode.dark),
    );

    await pumpApp(tester);

    expect(find.text('Light theme'), findsOneWidget);
  });

  // A token the server rejects is covered in
  // test/providers/auth_providers_test.dart instead of here. Clearing the
  // session writes to Hive, and a widget test body cannot await a Hive write:
  // its zone never gives the write queue a turn. The provider test runs in an
  // ordinary zone and checks the same thing end to end.

  group('ApiConfig', () {
    test('the health probe sits beside the API root, not inside it', () {
      expect(ApiConfig.healthUrl, 'http://localhost:9001/actuator/health');
    });

    test('the default page size is one the backend will accept', () {
      expect(
        ApiConfig.defaultPageSize,
        lessThanOrEqualTo(ApiConfig.maxPageSize),
      );
    });
  });
}

/// Writes to Hive from inside a widget test.
///
/// A widget test body runs in a fake-async zone, where Hive's write queue
/// never gets its turn: a `put` there simply never completes. `runAsync` steps
/// outside that zone, which is the only way to seed a box once the tester is
/// running.
Future<void> _seed(WidgetTester tester, Future<void> Function() write) async {
  await tester.runAsync(write);
}

/// Lets the session check finish, then repaints.
///
/// The request was started inside the test's own zone and answered by a fake
/// adapter, so it needs turns of that zone rather than real time: each `pump`
/// flushes the microtasks Dio is waiting on. `pumpAndSettle` is no use here -
/// it would spin on the clock while the queue stands still.
Future<void> _letTheRequestFinish(WidgetTester tester) async {
  for (var turn = 0; turn < 20; turn++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}
