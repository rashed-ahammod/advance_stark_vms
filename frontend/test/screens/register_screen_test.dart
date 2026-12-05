import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart' show Size;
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
import 'package:stark_vms_app/screens/register_screen.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

const _createdBody = '''
{"token":"token-new","tokenType":"Bearer","expiresIn":3600,
 "user":{"id":7,"username":"rahim","fullName":"Rahim Uddin"}}
''';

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

  setUp(() async {
    hive = await HiveFixture.create();
    sessionBox = await hive.open(SessionStore.boxName);
    prefsBox = await hive.open(PrefsStore.boxName);
  });

  tearDown(() async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
    await hive.dispose();
  });

  Future<ProviderContainer> pumpRegister(
    WidgetTester tester, {
    ResponseBody Function(RequestOptions)? responder,
    Size size = const Size(1200, 900),
    bool fromLogin = false,
  }) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = size;
    view.devicePixelRatio = 1;

    adapter = RecordingAdapter(
      responder ?? (_) => jsonResponse(_createdBody, statusCode: 201),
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
        ],
        child: ShadApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          home: fromLogin ? const LoginScreen() : const RegisterScreen(),
        ),
      ),
    );
    await tester.pump();
    return ProviderScope.containerOf(
      tester.element(find.byType(fromLogin ? LoginScreen : RegisterScreen)),
    );
  }

  Future<void> fill(
    WidgetTester tester, {
    String fullName = 'Rahim Uddin',
    String username = 'rahim',
    String password = 'a-good-password',
  }) async {
    final fields = find.byType(ShadInput);
    if (fullName.isNotEmpty) await tester.enterText(fields.at(0), fullName);
    if (username.isNotEmpty) await tester.enterText(fields.at(1), username);
    if (password.isNotEmpty) await tester.enterText(fields.at(2), password);
    await tester.pump();
  }

  Future<void> submit(WidgetTester tester, ProviderContainer container) async {
    await tester.runAsync(() async {
      await tester.tap(find.text('Create account').last);
    });
    // Waited for rather than budgeted for: a fixed delay that is long enough
    // on an idle machine is not long enough with the whole suite running.
    for (var attempt = 0; attempt < 60; attempt++) {
      await tester.pump();
      if (!container.read(registerFormProvider).isSubmitting) break;
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      });
    }
    await tester.pump();
  }

  group('before anything is sent', () {
    testWidgets('the rules are stated, not sprung afterwards', (tester) async {
      await pumpRegister(tester);

      expect(find.text('At least 8 characters'), findsOneWidget);
      expect(
        find.text('Letters, digits, dots, underscores and hyphens'),
        findsOneWidget,
      );
    });

    testWidgets('an empty form names every missing field at once, and sends '
        'nothing', (tester) async {
      final container = await pumpRegister(tester);

      await submit(tester, container);

      expect(find.text('Enter the name to show in the app'), findsOneWidget);
      expect(find.text('Choose a username'), findsOneWidget);
      expect(find.text('Enter a password'), findsOneWidget);
      // The server would say the same a second later; the round trip adds
      // only the wait.
      expect(adapter.requests, isEmpty);
    });

    testWidgets('a short password is caught here, not at the server', (
      tester,
    ) async {
      final container = await pumpRegister(tester);
      await fill(tester, password: 'short');

      await submit(tester, container);

      expect(find.text('Use at least 8 characters'), findsOneWidget);
      expect(adapter.requests, isEmpty);
    });

    testWidgets('a password longer than BCrypt reads is refused, because the '
        'server would not shorten it either', (tester) async {
      final container = await pumpRegister(tester);
      await fill(tester, password: 'p' * 73);

      await submit(tester, container);

      expect(find.text('Use 72 characters or fewer'), findsOneWidget);
      expect(adapter.requests, isEmpty);
    });

    testWidgets('a username with a space is caught here', (tester) async {
      final container = await pumpRegister(tester);
      await fill(tester, username: 'rahim uddin');

      await submit(tester, container);

      expect(
        find.text('Letters, digits, dots, underscores and hyphens only'),
        findsOneWidget,
      );
      expect(adapter.requests, isEmpty);
    });

    testWidgets('editing a field clears the complaint about it', (
      tester,
    ) async {
      final container = await pumpRegister(tester);
      await submit(tester, container);
      expect(find.text('Choose a username'), findsOneWidget);

      await tester.enterText(find.byType(ShadInput).at(1), 'r');
      await tester.pump();

      expect(find.text('Choose a username'), findsNothing);
    });
  });

  group('when the server answers', () {
    testWidgets('a created account is signed in', (tester) async {
      final container = await pumpRegister(tester);
      await fill(tester);

      await submit(tester, container);

      expect(container.read(authProvider).isAuthenticated, isTrue);
      expect(container.read(authProvider).user!.username, 'rahim');
    });

    testWidgets('a taken username is marked at the username field', (
      tester,
    ) async {
      final container = await pumpRegister(
        tester,
        responder: (_) => jsonResponse(_takenBody(), statusCode: 409),
      );
      await fill(tester);

      await submit(tester, container);

      expect(
        find.text("Username 'rahim' is already taken"),
        findsOneWidget,
      );
      expect(container.read(authProvider).isAuthenticated, isFalse);
    });

    testWidgets('a server that cannot be reached says so above the form', (
      tester,
    ) async {
      final container = await pumpRegister(
        tester,
        responder: (options) => throw DioException.connectionError(
          requestOptions: options,
          reason: 'no route to host',
        ),
      );
      await fill(tester);

      await submit(tester, container);

      expect(find.textContaining('reach'), findsWidgets);
      expect(container.read(authProvider).isAuthenticated, isFalse);
    });
  });

  group('getting here and back', () {
    testWidgets('the sign-in screen offers the way in', (tester) async {
      await pumpRegister(tester, fromLogin: true);

      expect(find.text('No account yet?'), findsOneWidget);
      expect(find.text('Create one'), findsOneWidget);
    });

    testWidgets('and the sign-up screen offers the way back', (tester) async {
      await pumpRegister(tester, fromLogin: true);

      await tester.tap(find.text('Create one'));
      await tester.pumpAndSettle();
      expect(find.text('Create an account'), findsWidgets);

      await tester.tap(find.text('Sign in').last);
      await tester.pumpAndSettle();
      expect(find.text('Create an account'), findsNothing);
    });
  });

  testWidgets('it fits a phone without overflowing', (tester) async {
    await pumpRegister(tester, size: const Size(390, 844));

    expect(tester.takeException(), isNull);
    expect(find.text('Create account'), findsWidgets);
  });
}
