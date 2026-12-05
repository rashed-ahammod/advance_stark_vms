import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';
import 'package:stark_vms_app/screens/driver_actions_sheet.dart';
import 'package:stark_vms_app/screens/driver_form_sheet.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

const _driver = Driver(
  id: 7,
  fullName: 'Rahim Uddin',
  phone: '01710000000',
  licenceNumber: 'DL-77-1234',
  status: DriverStatus.active,
);

const _listJson = '{"content":[],"hasNext":false,"totalElements":0}';

String driverJson({
  int id = 7,
  String name = 'Rahim Uddin',
  String status = 'ACTIVE',
}) {
  return '''
{
  "id": $id, "fullName": "$name", "phone": "01710000000",
  "licenceNumber": "DL-77-1234", "licenceExpiryDate": "2027-08-01",
  "licenceExpiryStatus": "VALID", "daysUntilLicenceExpiry": 240,
  "nationalId": null, "dateOfBirth": null, "email": null, "address": null,
  "joiningDate": null, "hasPhoto": false, "photoUpdatedAt": null,
  "status": "$status", "createdAt": null, "updatedAt": null
}''';
}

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
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  Future<void> pumpOpener(
    WidgetTester tester, {
    required Future<void> Function(BuildContext context) open,
    required ResponseBody Function(RequestOptions) responder,
    Size size = const Size(1400, 1000),
  }) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = size;
    view.devicePixelRatio = 1;

    adapter = RecordingAdapter(responder);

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
          home: Builder(
            builder: (context) => Center(
              child: ShadButton(
                onPressed: () => open(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 120));
    });
    await tester.pump();
    await tester.pumpAndSettle();
  }

  group('the actions sheet', () {
    testWidgets('offers every state but the one they are in', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showDriverActions(context, driver: _driver),
        responder: (_) => jsonResponse(_listJson),
      );

      // A driver has no transition table on the backend: any state may be set
      // directly, so the sheet does not pretend some are closed.
      expect(find.text('Inactive'), findsOneWidget);
      expect(find.text('On leave'), findsOneWidget);
      expect(find.text('Suspended'), findsOneWidget);
      // Moving them to the state they are already in is not a move.
      expect(find.text('Active'), findsOneWidget); // the chip, not an action
      expect(find.text('Can be given a vehicle'), findsNothing);
    });

    testWidgets('each state says whether a vehicle can be given in it', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showDriverActions(
          context,
          driver: _driver.copyWith(status: DriverStatus.suspended),
        ),
        responder: (_) => jsonResponse(_listJson),
      );

      // The assignment endpoint refuses a driver who is not ACTIVE, so the
      // sheet says what each state costs before it is chosen.
      expect(find.text('Can be given a vehicle'), findsOneWidget);
      expect(
        find.text('Cannot be given a vehicle while in this state'),
        findsNWidgets(2),
      );
    });

    testWidgets('a state change sends one update and says what happened', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showDriverActions(context, driver: _driver),
        responder: (options) => options.method == 'PUT'
            ? jsonResponse(driverJson(status: 'ON_LEAVE'))
            : jsonResponse(_listJson),
      );

      await tester.tap(find.text('On leave'));
      await settle(tester);

      final puts = adapter.requests.where((r) => r.method == 'PUT');
      expect(puts, hasLength(1));
      expect(puts.first.path, contains('/drivers/7'));
      expect(find.text('Rahim Uddin is now On leave'), findsOneWidget);
    });

    testWidgets("a refused change keeps the sheet open and says the server's "
        'own sentence', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showDriverActions(context, driver: _driver),
        responder: (options) => options.method == 'PUT'
            ? jsonResponse(
                '{"status":409,"error":"Conflict","message":'
                '"Phone number 01710000000 is already in use"}',
                statusCode: 409,
              )
            : jsonResponse(_listJson),
      );

      await tester.tap(find.text('Suspended'));
      await settle(tester);

      expect(
        find.text('Phone number 01710000000 is already in use'),
        findsOneWidget,
      );
      // Still open, so the reader can try something else.
      expect(find.text('Set status to'), findsOneWidget);
    });

    testWidgets('deleting asks first, and says what is kept', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showDriverActions(context, driver: _driver),
        responder: (_) => jsonResponse(_listJson),
      );

      await tester.tap(find.text('Delete driver').last);
      await tester.pumpAndSettle();

      expect(find.text('Delete Rahim Uddin?'), findsOneWidget);
      expect(
        find.textContaining('The spells they drove are kept'),
        findsOneWidget,
      );
      expect(
        find.textContaining('holding a vehicle has to be released first'),
        findsOneWidget,
      );

      await tester.tap(find.text('Keep them'));
      await tester.pumpAndSettle();

      // Nothing was sent: the question was answered no.
      expect(adapter.requests.where((r) => r.method == 'DELETE'), isEmpty);
    });

    testWidgets('a delete the backend refuses names the vehicle they hold', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showDriverActions(context, driver: _driver),
        responder: (options) => options.method == 'DELETE'
            ? jsonResponse(
                '{"status":409,"error":"Conflict","message":'
                '"Driver is currently assigned to vehicle DHAKA-GA-11-2222"}',
                statusCode: 409,
              )
            : jsonResponse(_listJson),
      );

      await tester.tap(find.text('Delete driver').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete driver').last);
      await settle(tester);

      expect(
        find.textContaining('DHAKA-GA-11-2222'),
        findsOneWidget,
      );
    });

    testWidgets('it fits a phone', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showDriverActions(context, driver: _driver),
        responder: (_) => jsonResponse(_listJson),
        size: const Size(390, 844),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Rahim Uddin'), findsOneWidget);
    });
  });

  group('the form sheet', () {
    testWidgets('a new driver asks for the three the backend requires', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showDriverForm(context),
        responder: (_) => jsonResponse(_listJson),
      );

      expect(find.text('Add a driver'), findsOneWidget);
      expect(
        find.textContaining('Name, phone and licence number are required'),
        findsOneWidget,
      );
      expect(find.text('Full name'), findsOneWidget);
      expect(find.text('Phone'), findsOneWidget);
      expect(find.text('Licence number'), findsOneWidget);
    });

    testWidgets('an empty required field is caught here, without a request', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showDriverForm(context),
        responder: (_) => jsonResponse(_listJson),
      );

      await tester.tap(find.text('Add driver'));
      await tester.pumpAndSettle();

      expect(find.text('A name is required'), findsOneWidget);
      expect(find.text('A phone number is required'), findsOneWidget);
      expect(find.text('A licence number is required'), findsOneWidget);
      expect(adapter.requests.where((r) => r.method == 'POST'), isEmpty);
    });

    testWidgets('an email is left to the server, which names the field', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showDriverForm(context),
        responder: (options) => options.method == 'POST'
            ? jsonResponse(
                '{"status":400,"error":"Bad Request",'
                '"message":"Validation failed",'
                '"errors":{"email":"must be a well-formed email address"}}',
                statusCode: 400,
              )
            : jsonResponse(_listJson),
      );

      await tester.enterText(find.byType(ShadInput).at(0), 'Rahim Uddin');
      await tester.enterText(find.byType(ShadInput).at(1), '01710000000');
      await tester.enterText(find.byType(ShadInput).at(2), 'DL-1');
      // Fourth input: name, phone, licence number, national ID, then email.
      await tester.enterText(find.byType(ShadInput).at(4), 'not-an-email');

      await tester.tap(find.text('Add driver'));
      await settle(tester);

      // A second regex in the client would eventually disagree with the one
      // the backend enforces.
      expect(
        find.text('must be a well-formed email address'),
        findsOneWidget,
      );
      expect(find.text('Add a driver'), findsOneWidget);
    });

    testWidgets('a phone already on file is a conflict above the form', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showDriverForm(context),
        responder: (options) => options.method == 'POST'
            ? jsonResponse(
                '{"status":409,"error":"Conflict","message":'
                '"Phone number 01710000000 is already in use"}',
                statusCode: 409,
              )
            : jsonResponse(_listJson),
      );

      await tester.enterText(find.byType(ShadInput).at(0), 'Rahim Uddin');
      await tester.enterText(find.byType(ShadInput).at(1), '01710000000');
      await tester.enterText(find.byType(ShadInput).at(2), 'DL-1');

      await tester.tap(find.text('Add driver'));
      await settle(tester);

      // It names no field, so it cannot sit under one.
      expect(
        find.text('Phone number 01710000000 is already in use'),
        findsOneWidget,
      );
    });

    testWidgets('a saved driver is sent with exactly what was typed', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showDriverForm(context),
        responder: (options) => options.method == 'POST'
            ? jsonResponse(driverJson(name: 'Karim Mia'))
            : jsonResponse(_listJson),
      );

      await tester.enterText(find.byType(ShadInput).at(0), ' Karim Mia ');
      await tester.enterText(find.byType(ShadInput).at(1), '01810000000');
      await tester.enterText(find.byType(ShadInput).at(2), 'DL-99');

      await tester.tap(find.text('Add driver'));
      await settle(tester);

      final body =
          adapter.requests.firstWhere((r) => r.method == 'POST').data
              as Map<String, dynamic>;
      expect(body['fullName'], 'Karim Mia');
      expect(body['phone'], '01810000000');
      expect(body['licenceNumber'], 'DL-99');
      // Nothing was invented for the fields that were left alone.
      expect(body['email'], isNull);
      expect(body['nationalId'], isNull);
      expect(body['licenceExpiryDate'], isNull);
      expect(body['status'], 'ACTIVE');
    });

    testWidgets('editing names the driver, and says what it cannot change', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showDriverForm(context, driver: _driver),
        responder: (_) => jsonResponse(_listJson),
      );

      expect(find.text('Edit Rahim Uddin'), findsOneWidget);
      expect(
        find.textContaining('the vehicle they hold are changed elsewhere'),
        findsOneWidget,
      );
      expect(find.text('Save changes'), findsOneWidget);
    });

    testWidgets('it fits a phone', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showDriverForm(context),
        responder: (_) => jsonResponse(_listJson),
        size: const Size(390, 844),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Add a driver'), findsOneWidget);
    });
  });
}
