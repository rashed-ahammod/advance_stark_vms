import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/screens/driver_picker_sheet.dart';
import 'package:stark_vms_app/screens/vehicle_actions_sheet.dart';
import 'package:stark_vms_app/screens/vehicle_form_sheet.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

const _vehicle = Vehicle(
  id: 4,
  vehicleNumber: 'DHAKA-GA-11-1234',
  vehicleType: VehicleType.microbus,
  brand: 'Toyota',
  model: 'Hiace',
  status: VehicleStatus.available,
);

const _assigned = Vehicle(
  id: 4,
  vehicleNumber: 'DHAKA-GA-11-1234',
  vehicleType: VehicleType.microbus,
  brand: 'Toyota',
  model: 'Hiace',
  driverId: 7,
  driverName: 'Rahim Uddin',
  driverPhone: '01710000000',
  status: VehicleStatus.inUse,
);

String statusJson({
  List<String> allowed = const ['IN_USE', 'MAINTENANCE', 'INACTIVE'],
  bool driverAssigned = false,
  String status = 'AVAILABLE',
}) {
  return '''
{
  "vehicleId": 4, "vehicleNumber": "DHAKA-GA-11-1234", "status": "$status",
  "allowedTransitions": [${allowed.map((s) => '"$s"').join(',')}],
  "driverAssigned": $driverAssigned
}''';
}

const _listJson = '{"content":[],"hasNext":false,"totalElements":0}';

String driverJson(
  int id, {
  String name = 'Rahim Uddin',
  String expiry = 'VALID',
  int days = 240,
}) {
  return '''
{
  "id": $id, "fullName": "$name", "phone": "0171000000$id",
  "licenceNumber": "DL-$id", "licenceExpiryDate": "2027-08-01",
  "licenceExpiryStatus": "$expiry", "daysUntilLicenceExpiry": $days,
  "nationalId": null, "dateOfBirth": null, "email": null, "address": null,
  "joiningDate": null, "hasPhoto": false, "photoUpdatedAt": null,
  "status": "ACTIVE", "createdAt": null, "updatedAt": null
}''';
}

String driversJson(Iterable<String> rows) =>
    '{"content":[${rows.join(',')}],"hasNext":false,'
    '"totalElements":${rows.length}}';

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

  /// A page with one button on it, which opens the sheet under test. Sheets
  /// are routes, so they need a navigator and a context that is in one.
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
    testWidgets('offers exactly the moves the backend allows', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showVehicleActions(context, vehicle: _vehicle),
        responder: (options) => options.path.endsWith('/status')
            ? jsonResponse(statusJson(allowed: ['MAINTENANCE', 'INACTIVE']))
            : jsonResponse(_listJson),
      );
      await settle(tester);

      expect(find.text('In maintenance'), findsOneWidget);
      expect(find.text('Inactive'), findsOneWidget);
      // Not offered, because the server did not offer it. A table copied into
      // the client is how a menu keeps showing a move that is refused.
      expect(find.text('In use'), findsNothing);
    });

    testWidgets('holds "In use" shut, with the reason, when nobody is driving', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showVehicleActions(context, vehicle: _vehicle),
        responder: (options) => options.path.endsWith('/status')
            ? jsonResponse(statusJson(driverAssigned: false))
            : jsonResponse(_listJson),
      );
      await settle(tester);

      // The transition table allows it; the driver requirement is separate,
      // and `driverAssigned` is in the response so the client can say so
      // before sending a move the backend will refuse.
      expect(find.text('In use'), findsOneWidget);
      expect(find.text('Needs an assigned driver first'), findsOneWidget);

      final before = adapter.requests.length;
      await tester.tap(find.text('In use'));
      await settle(tester);

      expect(adapter.requests, hasLength(before));
    });

    testWidgets('a refused move keeps the sheet open and says why', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showVehicleActions(context, vehicle: _vehicle),
        responder: (options) {
          if (options.path.endsWith('/status') && options.method == 'GET') {
            return jsonResponse(statusJson());
          }
          if (options.method == 'PUT') {
            return jsonResponse(
              '{"status":400,"error":"Bad Request","message":'
              '"Vehicle status cannot change from AVAILABLE to INACTIVE"}',
              statusCode: 400,
            );
          }
          return jsonResponse(_listJson);
        },
      );
      await settle(tester);

      await tester.tap(find.text('Inactive'));
      await settle(tester);

      // The backend's own sentence, and the sheet still there - the message is
      // about what was just tried.
      expect(
        find.textContaining('cannot change from AVAILABLE to INACTIVE'),
        findsOneWidget,
      );
      expect(find.text('Move it to'), findsOneWidget);
    });

    testWidgets('the release option appears only when somebody holds it', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showVehicleActions(context, vehicle: _vehicle),
        responder: (options) => options.path.endsWith('/status')
            ? jsonResponse(statusJson())
            : jsonResponse(_listJson),
      );
      await settle(tester);

      expect(find.text('Assign a driver'), findsOneWidget);
      expect(find.text('Release the driver'), findsNothing);
    });

    testWidgets('an assigned vehicle offers a change and a release', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showVehicleActions(context, vehicle: _assigned),
        responder: (options) => options.path.endsWith('/status')
            ? jsonResponse(
                statusJson(
                  status: 'IN_USE',
                  allowed: ['AVAILABLE', 'MAINTENANCE'],
                  driverAssigned: true,
                ),
              )
            : jsonResponse(_listJson),
      );
      await settle(tester);

      expect(find.text('Change driver'), findsOneWidget);
      expect(find.text('Now held by Rahim Uddin'), findsOneWidget);
      expect(find.text('Release the driver'), findsOneWidget);
    });

    testWidgets('deleting asks first, and says what goes with it', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showVehicleActions(context, vehicle: _vehicle),
        responder: (options) => options.path.endsWith('/status')
            ? jsonResponse(statusJson())
            : jsonResponse(_listJson),
      );
      await settle(tester);

      final before = adapter.requests.length;
      await tester.tap(find.text('Delete vehicle'));
      await tester.pumpAndSettle();

      expect(find.text('Delete DHAKA-GA-11-1234?'), findsOneWidget);
      expect(find.textContaining('service history'), findsWidgets);

      await tester.tap(find.text('Keep it'));
      await settle(tester);

      // Nothing was sent: the confirmation is the decision, not a formality
      // after the fact.
      expect(adapter.requests, hasLength(before));
    });

    testWidgets('when the allowed moves cannot be loaded, the rest still works',
        (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showVehicleActions(context, vehicle: _vehicle),
        responder: (options) => options.path.endsWith('/status')
            ? jsonResponse(
                '{"status":500,"error":"Internal Server Error",'
                '"message":"The status could not be read"}',
                statusCode: 500,
              )
            : jsonResponse(_listJson),
      );
      await settle(tester);

      expect(find.textContaining('could not be read'), findsOneWidget);
      // Only that section failed; assigning and editing do not depend on it.
      expect(find.text('Assign a driver'), findsOneWidget);
      expect(find.text('Edit details'), findsOneWidget);
    });
  });

  group('the vehicle form', () {
    testWidgets('an incomplete form is refused here, not by the server', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showVehicleForm(context),
        responder: (_) => jsonResponse(_listJson),
      );

      final before = adapter.requests.length;
      await tester.tap(find.text('Add vehicle').last);
      await tester.pumpAndSettle();

      expect(find.text('A vehicle number is required'), findsOneWidget);
      expect(find.text('Choose what kind of vehicle this is'), findsOneWidget);
      expect(find.text('A brand is required'), findsOneWidget);
      expect(find.text('A model is required'), findsOneWidget);
      expect(adapter.requests, hasLength(before));
    });

    testWidgets('a number box will not accept words', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showVehicleForm(context),
        responder: (_) => jsonResponse(_listJson),
      );

      await tester.enterText(find.byType(ShadInput).first, 'DHAKA-GA-9');
      await tester.enterText(find.byType(ShadInput).at(5), 'eighty');
      await tester.tap(find.text('Add vehicle').last);
      await tester.pumpAndSettle();

      expect(find.text('Enter a whole number'), findsOneWidget);
    });

    testWidgets('what the server objects to lands on the field it names', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showVehicleForm(context),
        responder: (options) {
          if (options.method == 'POST') {
            return jsonResponse(
              '{"status":400,"error":"Bad Request","message":"Validation failed",'
              '"errors":{"vehicleNumber":"must not be blank"}}',
              statusCode: 400,
            );
          }
          return jsonResponse(_listJson);
        },
      );

      await tester.enterText(find.byType(ShadInput).first, 'DHAKA-GA-9');
      await tester.tap(find.text('Choose a type'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Truck').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(ShadInput).at(1), 'Toyota');
      await tester.enterText(find.byType(ShadInput).at(2), 'Hiace');
      await tester.tap(find.text('Add vehicle').last);
      await settle(tester);

      expect(find.text('must not be blank'), findsOneWidget);
    });

    testWidgets('a duplicate number is shown above the form, not on a field', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showVehicleForm(context),
        responder: (options) {
          if (options.method == 'POST') {
            return jsonResponse(
              """{"status":409,"error":"Conflict","message":"Vehicle with number 'DHAKA-GA-9' already exists"}""",
              statusCode: 409,
            );
          }
          return jsonResponse(_listJson);
        },
      );

      await tester.enterText(find.byType(ShadInput).first, 'DHAKA-GA-9');
      await tester.tap(find.text('Choose a type'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Truck').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(ShadInput).at(1), 'Toyota');
      await tester.enterText(find.byType(ShadInput).at(2), 'Hiace');
      await tester.tap(find.text('Add vehicle').last);
      await settle(tester);

      // A conflict names no field, so putting it on one would be a guess.
      expect(find.textContaining('already exists'), findsOneWidget);
    });

    testWidgets('an edit sends what was typed, and keeps the status it had', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showVehicleForm(context, vehicle: _vehicle),
        responder: (options) {
          if (options.method == 'PUT') {
            return jsonResponse('''
{
  "id": 4, "vehicleNumber": "DHAKA-GA-11-1234", "vehicleType": "MICROBUS",
  "brand": "Toyota", "model": "Hiace Grand", "manufacturingYear": null,
  "color": null, "fuelType": null, "seatingCapacity": null,
  "currentOdometer": null, "hasPhoto": false, "photoUpdatedAt": null,
  "driverId": null, "driverName": null, "driverPhone": null,
  "status": "AVAILABLE", "createdAt": null, "updatedAt": null
}''');
          }
          return jsonResponse(_listJson);
        },
      );

      await tester.enterText(find.byType(ShadInput).at(2), 'Hiace Grand');
      await tester.tap(find.text('Save changes'));
      await settle(tester);

      final put = adapter.requests.firstWhere((r) => r.method == 'PUT');
      final body = bodyOf(put);
      expect(body['model'], 'Hiace Grand');
      // The status goes back as it was: moving it is the status endpoint's
      // job, with its own transition rules.
      expect(body['status'], 'AVAILABLE');
      // Nothing the backend computes is sent back.
      expect(body.containsKey('hasPhoto'), isFalse);
      expect(body.containsKey('driverId'), isFalse);
    });

    testWidgets('the contact fields are read-only while a driver is assigned', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showVehicleForm(context, vehicle: _assigned),
        responder: (_) => jsonResponse(_listJson),
      );

      expect(
        find.text('Driver contact (from the assigned driver)'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Release the driver to record a different contact'),
        findsOneWidget,
      );
      // A box that silently discards what is typed into it is worse than one
      // that cannot be typed in: the backend overwrites these with the
      // assigned driver's details.
      final inputs = tester
          .widgetList<ShadInput>(find.byType(ShadInput))
          .toList();
      expect(inputs.where((input) => input.enabled == false), hasLength(2));
    });
  });

  group('the driver picker', () {
    testWidgets('asks only for drivers the backend would accept', (
      tester,
    ) async {
      Driver? chosen;
      await pumpOpener(
        tester,
        open: (context) async {
          chosen = await pickDriver(context, vehicleNumber: 'DHAKA-GA-11-1234');
        },
        responder: (options) => options.path.contains('/drivers')
            ? jsonResponse(driversJson([driverJson(7)]))
            : jsonResponse(_listJson),
      );
      await settle(tester);

      final request = adapter.requests.firstWhere(
        (r) => r.path.contains('/drivers'),
      );
      // The two rules that can be put in the query: the backend refuses a
      // driver who is not active, and refuses one who already holds a
      // vehicle. Offering them and showing the refusal says the same thing
      // worse.
      expect(request.queryParameters['status'], 'ACTIVE');
      expect(request.queryParameters['assigned'], false);
      expect(request.queryParameters['sortBy'], 'fullName');

      await tester.tap(find.text('Rahim Uddin'));
      await settle(tester);

      expect(chosen?.id, 7);
    });

    testWidgets('a lapsed licence is shown, and cannot be chosen', (
      tester,
    ) async {
      Driver? chosen;
      await pumpOpener(
        tester,
        open: (context) async {
          chosen = await pickDriver(context, vehicleNumber: 'DHAKA-GA-11-1234');
        },
        responder: (options) => options.path.contains('/drivers')
            ? jsonResponse(
                driversJson([
                  driverJson(9, name: 'Karim Ali', expiry: 'EXPIRED', days: -12),
                ]),
              )
            : jsonResponse(_listJson),
      );
      await settle(tester);

      // There is a filter for "expired" but none for "not expired", so this
      // rule cannot go in the query - it goes on the row, in words.
      expect(find.text('Licence expired - cannot be assigned'), findsOneWidget);

      await tester.tap(find.text('Karim Ali'));
      await settle(tester);

      expect(chosen, isNull);
    });

    testWidgets('nobody free says why, and what to do about it', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => pickDriver(context, vehicleNumber: 'DHAKA-GA-11-1234'),
        responder: (options) => options.path.contains('/drivers')
            ? jsonResponse(driversJson(const []))
            : jsonResponse(_listJson),
      );
      await settle(tester);

      expect(find.text('Nobody is free'), findsOneWidget);
      expect(find.textContaining('Releasing a driver'), findsOneWidget);
    });
  });

  group('on a phone', () {
    testWidgets('the actions sheet fits, with its two-line rows', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showVehicleActions(context, vehicle: _assigned),
        responder: (options) => options.path.endsWith('/status')
            ? jsonResponse(
                statusJson(
                  status: 'IN_USE',
                  allowed: ['AVAILABLE', 'MAINTENANCE'],
                  driverAssigned: true,
                ),
              )
            : jsonResponse(_listJson),
        size: const Size(390, 844),
      );
      await settle(tester);

      expect(tester.takeException(), isNull);
      expect(find.text('Now held by Rahim Uddin'), findsOneWidget);
    });

    testWidgets('the form stacks its pairs instead of overflowing', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showVehicleForm(context),
        responder: (_) => jsonResponse(_listJson),
        size: const Size(390, 844),
      );

      // Two fields side by side in 390 points is how a form overflows.
      expect(tester.takeException(), isNull);
      expect(find.text('Vehicle number'), findsOneWidget);
    });
  });
}
