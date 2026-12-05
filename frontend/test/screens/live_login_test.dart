@Tags(['live'])
library;

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';
import 'package:stark_vms_app/screens/login_screen.dart';

import '../hive_fixture.dart';

/// Signing in for real: the screen, the provider, the repository, the client
/// and the running backend, with nothing stood in for.
///
/// Off unless `VMS_LIVE=1`. The mocked tests prove the screen reacts correctly
/// to each answer; only this one proves the answers are the ones the backend
/// actually gives - that `/api/auth/login` takes this body, that the envelope
/// parses into [AuthState], and that the token it returns is accepted by
/// `/auth/me` on the very next request.
void main() {
  final username = Platform.environment['ADMIN_USERNAME'];
  final password = Platform.environment['ADMIN_PASSWORD'];
  final skip = Platform.environment['VMS_LIVE'] == '1'
      ? null
      : 'set VMS_LIVE=1, with the backend running, to include this';

  // Grouped, with the reason on the group: `testWidgets` takes only a bool for
  // `skip`, and a skipped run should say why it was skipped.
  late HiveFixture hive;
  late Box<dynamic> sessionBox;
  late Box<dynamic> prefsBox;

  group('signing in against the running backend', () {
    setUpAll(() {
      // The widget-test binding installs an `HttpOverrides` that answers every
      // real request with an empty 400, so a test cannot reach the network by
      // accident. This suite reaches it on purpose, so the override goes.
      // Without this line the screen reports "Check the details and try again"
      // for perfectly good credentials - which is what it did at first.
      HttpOverrides.global = null;
    });

    setUp(() async {
      hive = await HiveFixture.create();
      sessionBox = await hive.open(SessionStore.boxName);
      prefsBox = await hive.open(PrefsStore.boxName);
    });

    tearDown(() async {
      await hive.dispose();
    });

    Future<ProviderContainer> pumpLogin(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          retry: retryOnlyWhenUnanswered,
          overrides: [
            sessionBoxProvider.overrideWithValue(sessionBox),
            prefsBoxProvider.overrideWithValue(prefsBox),
          ],
          child: ShadApp(theme: AppTheme.light(), home: const LoginScreen()),
        ),
      );
      await tester.pump();
      return ProviderScope.containerOf(
        tester.element(find.byType(LoginScreen)),
      );
    }

    Future<void> submit(WidgetTester tester, String user, String secret) async {
      await tester.enterText(find.byType(ShadInput).first, user);
      await tester.enterText(find.byType(ShadInput).last, secret);
      await tester.runAsync(() async {
        await tester.tap(find.text('Sign in').last);
        // A real server on a cold JVM: generous, and the test still finishes in
        // well under a second once it is warm.
        await Future<void>.delayed(const Duration(seconds: 3));
      });
      await tester.pump();
    }

    testWidgets('the real credentials sign in, and the token is accepted', (
      tester,
    ) async {
      final container = await pumpLogin(tester);

      await submit(tester, username!, password!);

      expect(container.read(loginFormProvider).generalError, isNull);
      expect(container.read(authProvider).status, AuthStatus.authenticated);
      expect(container.read(authProvider).user?.username, username);
      // The token the server issued is on disk, and `/auth/me` accepted it -
      // `AuthNotifier` checks it on the way through, and would have signed the
      // session out again if it had not.
      expect(container.read(sessionStoreProvider).token, isNotNull);
      expect(sessionBox.get('auth_token'), isNotNull);
      // The password never reaches the box.
      expect(sessionBox.values.join(), isNot(contains(password)));
    });

    testWidgets('a wrong password is refused by the server, in our words', (
      tester,
    ) async {
      final container = await pumpLogin(tester);

      await submit(tester, username!, 'definitely-not-the-password');

      expect(
        container.read(loginFormProvider).generalError,
        'That username and password do not match.',
      );
      expect(container.read(authProvider).status, AuthStatus.unauthenticated);
      expect(container.read(sessionStoreProvider).token, isNull);
    });
  }, skip: skip);
}
