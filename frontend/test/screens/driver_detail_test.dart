import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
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
import 'package:stark_vms_app/screens/driver_detail_screen.dart';
import 'package:stark_vms_app/widgets/error_view.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

/// A one-pixel PNG, so the photo path is exercised with real bytes.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFAAH/'
  'q842iQAAAABJRU5ErkJggg==',
);

String driverJson({
  String name = 'Rahim Uddin',
  String status = 'ACTIVE',
  String licence = 'VALID',
  int? days = 240,
  String? expiry = '2027-08-01',
  bool hasPhoto = false,
}) {
  return '''
{
  "id": 7, "fullName": "$name", "phone": "01710000000",
  "licenceNumber": "DL-77-1234",
  "licenceExpiryDate": ${expiry == null ? 'null' : '"$expiry"'},
  "licenceExpiryStatus": ${licence == 'null' ? 'null' : '"$licence"'},
  "daysUntilLicenceExpiry": ${days ?? 'null'},
  "nationalId": "1990123456789", "dateOfBirth": "1990-02-11",
  "email": "rahim@example.com", "address": "Mirpur, Dhaka",
  "joiningDate": "2021-03-01",
  "hasPhoto": $hasPhoto,
  "photoUpdatedAt": ${hasPhoto ? '"2026-11-20T10:00:00"' : 'null'},
  "status": "$status",
  "createdAt": "2026-11-01T09:00:00", "updatedAt": "2026-12-01T09:00:00"
}''';
}

const _vehicleJson = '''
{
  "id": 4, "vehicleNumber": "DHAKA-GA-11-1234", "vehicleType": "MICROBUS",
  "brand": "Toyota", "model": "Hiace", "manufacturingYear": 2019,
  "color": "White", "fuelType": "DIESEL", "seatingCapacity": 12,
  "currentOdometer": 84000, "hasPhoto": false, "photoUpdatedAt": null,
  "driverId": 7, "driverName": "Rahim Uddin", "driverPhone": "01710000000",
  "status": "IN_USE", "createdAt": null, "updatedAt": null
}''';

String spellJson({
  int id = 1,
  String vehicle = 'DHAKA-GA-11-1234',
  bool active = false,
  int days = 45,
}) {
  return '''
{
  "id": $id, "vehicleId": 4, "vehicleNumber": "$vehicle",
  "driverId": 7, "driverName": "Rahim Uddin",
  "assignedAt": "2026-09-01T09:00:00",
  "releasedAt": ${active ? 'null' : '"2026-10-16T09:00:00"'},
  "active": $active, "days": $days
}''';
}

String spellsJson(Iterable<String> rows, {bool hasNext = false}) {
  return '{"content":[${rows.join(',')}],"hasNext":$hasNext,'
      '"totalElements":${rows.length}}';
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

  Future<ProviderContainer> pumpPage(
    WidgetTester tester, {
    String? driver,
    ResponseBody Function(RequestOptions)? responder,
    Size size = const Size(1400, 1200),
  }) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = size;
    view.devicePixelRatio = 1;

    adapter = RecordingAdapter((options) {
      if (responder != null) {
        return responder(options);
      }
      if (options.path.endsWith('/vehicle')) {
        return emptyResponse(statusCode: 204);
      }
      if (options.path.contains('/assignments')) {
        return jsonResponse(spellsJson(const []));
      }
      return jsonResponse(driver ?? driverJson());
    });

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
          home: const DriverDetailScreen(driverId: 7),
        ),
      ),
    );
    await tester.pump();
    return ProviderScope.containerOf(
      tester.element(find.byType(DriverDetailScreen)),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pump();
    await tester.pumpAndSettle(const Duration(milliseconds: 20));
  }

  group('the header', () {
    testWidgets('names the driver, with their state and licence under it', (
      tester,
    ) async {
      await pumpPage(tester);
      await settle(tester);

      // The page's title, and again at the head of the identity card.
      expect(find.text('Rahim Uddin'), findsNWidgets(2));
      expect(find.textContaining('Active'), findsWidgets);
      expect(find.textContaining('DL-77-1234'), findsWidgets);
    });

    testWidgets('a driver who cannot be loaded says so, and offers a retry', (
      tester,
    ) async {
      var attempts = 0;
      await pumpPage(
        tester,
        responder: (options) {
          if (options.path.endsWith('/vehicle')) {
            return emptyResponse(statusCode: 204);
          }
          if (options.path.contains('/assignments')) {
            return jsonResponse(spellsJson(const []));
          }
          attempts++;
          if (attempts == 1) {
            return jsonResponse(
              '{"status":500,"error":"Internal Server Error",'
              '"message":"The driver could not be read"}',
              statusCode: 500,
            );
          }
          return jsonResponse(driverJson());
        },
      );
      await settle(tester);

      expect(find.byType(ErrorView), findsOneWidget);
      expect(find.text('The driver could not be read'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await settle(tester);
      // The cards beside the driver only mount once the driver is there, so
      // their requests go out a round after the retry.
      await settle(tester);

      expect(find.text('Rahim Uddin'), findsNWidgets(2));
    });

    testWidgets('a driver who is gone says so, and offers no retry', (
      tester,
    ) async {
      await pumpPage(
        tester,
        responder: (options) {
          if (options.path.endsWith('/vehicle')) {
            return emptyResponse(statusCode: 204);
          }
          if (options.path.contains('/assignments')) {
            return jsonResponse(spellsJson(const []));
          }
          return jsonResponse(
            '{"status":404,"error":"Not Found",'
            '"message":"Driver not found with id: 7"}',
            statusCode: 404,
          );
        },
      );
      await settle(tester);

      expect(find.text('Driver not found with id: 7'), findsOneWidget);
      // Retrying a 404 would only fail again.
      expect(find.text('Try again'), findsNothing);
    });
  });

  group('the licence card', () {
    testWidgets("says the server's countdown and that a vehicle may be given",
        (tester) async {
      await pumpPage(tester);
      await settle(tester);

      expect(find.text('In 240 days'), findsOneWidget);
      expect(find.text('This driver can be given a vehicle.'), findsOneWidget);
    });

    testWidgets('a lapsed licence says the refusal is the server\'s', (
      tester,
    ) async {
      await pumpPage(
        tester,
        driver: driverJson(licence: 'EXPIRED', days: -30),
      );
      await settle(tester);

      expect(find.text('30 days overdue'), findsOneWidget);
      expect(
        find.textContaining('The server refuses the assignment'),
        findsOneWidget,
      );
    });

    testWidgets('a driver who is not active is told why, even with a good '
        'licence', (tester) async {
      await pumpPage(tester, driver: driverJson(status: 'ON_LEAVE'));
      await settle(tester);

      expect(
        find.text('Only an active driver can be given a vehicle.'),
        findsOneWidget,
      );
    });

    testWidgets('no expiry date on file carries no countdown', (tester) async {
      await pumpPage(
        tester,
        driver: driverJson(licence: 'null', days: null, expiry: null),
      );
      await settle(tester);

      expect(find.text('No expiry'), findsNothing);
      // The fact grid still says the date is not recorded.
      expect(find.text('Expires'), findsOneWidget);
    });
  });

  group('the vehicle card', () {
    testWidgets('a 204 is read as "not holding one", not as a failure', (
      tester,
    ) async {
      await pumpPage(tester);
      await settle(tester);

      expect(
        find.text('This driver is not holding a vehicle.'),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('the vehicle they hold is named, with its own state', (
      tester,
    ) async {
      await pumpPage(
        tester,
        responder: (options) {
          if (options.path.endsWith('/vehicle')) {
            return jsonResponse(_vehicleJson);
          }
          if (options.path.contains('/assignments')) {
            return jsonResponse(spellsJson(const []));
          }
          return jsonResponse(driverJson());
        },
      );
      await settle(tester);

      expect(find.text('DHAKA-GA-11-1234'), findsOneWidget);
      expect(find.text('Toyota Hiace · Microbus'), findsOneWidget);
      expect(find.text('In use'), findsOneWidget);
    });

    testWidgets('each request fails on its own, and the rest still render', (
      tester,
    ) async {
      await pumpPage(
        tester,
        responder: (options) {
          if (options.path.endsWith('/vehicle')) {
            return jsonResponse(
              '{"status":500,"error":"Internal Server Error",'
              '"message":"The vehicle could not be read"}',
              statusCode: 500,
            );
          }
          if (options.path.contains('/assignments')) {
            return jsonResponse(spellsJson(const []));
          }
          return jsonResponse(driverJson());
        },
      );
      await settle(tester);

      // The driver loaded, so the page is still useful.
      expect(find.text('Rahim Uddin'), findsNWidgets(2));
      expect(find.text('The vehicle could not be read'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });
  });

  group('the spells card', () {
    testWidgets('an empty history says so rather than showing nothing', (
      tester,
    ) async {
      await pumpPage(tester);
      await settle(tester);

      expect(
        find.text('No spell has been recorded for this driver.'),
        findsOneWidget,
      );
    });

    testWidgets('a closed spell shows both dates and the days the server '
        'counted', (tester) async {
      await pumpPage(
        tester,
        responder: (options) {
          if (options.path.endsWith('/vehicle')) {
            return emptyResponse(statusCode: 204);
          }
          if (options.path.contains('/assignments')) {
            return jsonResponse(spellsJson([spellJson()]));
          }
          return jsonResponse(driverJson());
        },
      );
      await settle(tester);

      expect(
        find.textContaining('1 Sep 2026 - 16 Oct 2026 · 45 days'),
        findsOneWidget,
      );
    });

    testWidgets('an open spell is marked, and counted to today', (
      tester,
    ) async {
      await pumpPage(
        tester,
        responder: (options) {
          if (options.path.endsWith('/vehicle')) {
            return jsonResponse(_vehicleJson);
          }
          if (options.path.contains('/assignments')) {
            return jsonResponse(spellsJson([spellJson(active: true, days: 95)]));
          }
          return jsonResponse(driverJson());
        },
      );
      await settle(tester);

      expect(find.textContaining('Since 1 Sep 2026 · 95 days'), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
    });

    testWidgets('a longer history points at the screen that holds it all', (
      tester,
    ) async {
      await pumpPage(
        tester,
        responder: (options) {
          if (options.path.endsWith('/vehicle')) {
            return emptyResponse(statusCode: 204);
          }
          if (options.path.contains('/assignments')) {
            return jsonResponse(
              spellsJson([spellJson(), spellJson(id: 2)], hasNext: true),
            );
          }
          return jsonResponse(driverJson());
        },
      );
      await settle(tester);

      // A sentence would be a dead end: the history itself is one tap away,
      // narrowed to this driver.
      expect(find.text('See every spell'), findsOneWidget);
    });

    testWidgets('a history that fits still offers the way to the whole '
        'thing', (tester) async {
      await pumpPage(
        tester,
        responder: (options) {
          if (options.path.endsWith('/vehicle')) {
            return emptyResponse(statusCode: 204);
          }
          if (options.path.contains('/assignments')) {
            return jsonResponse(spellsJson([spellJson()], hasNext: false));
          }
          return jsonResponse(driverJson());
        },
      );
      await settle(tester);

      expect(find.text('See these in the history'), findsOneWidget);
      expect(find.text('See every spell'), findsNothing);
    });
  });

  group('the photo', () {
    testWidgets('is asked for only when the server says there is one', (
      tester,
    ) async {
      await pumpPage(tester);
      await settle(tester);

      expect(
        adapter.requests.where((r) => r.path.contains('/photo')),
        isEmpty,
      );
    });

    testWidgets('is read when there is one', (tester) async {
      await pumpPage(
        tester,
        responder: (options) {
          if (options.path.contains('/photo')) {
            return ResponseBody.fromBytes(
              _png,
              200,
              headers: {
                Headers.contentTypeHeader: ['image/png'],
              },
            );
          }
          if (options.path.endsWith('/vehicle')) {
            return emptyResponse(statusCode: 204);
          }
          if (options.path.contains('/assignments')) {
            return jsonResponse(spellsJson(const []));
          }
          return jsonResponse(driverJson(hasPhoto: true));
        },
      );
      await settle(tester);

      expect(
        adapter.requests.where((r) => r.path.contains('/photo')),
        isNotEmpty,
      );
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('refreshing asks all three again', (tester) async {
    await pumpPage(tester);
    await settle(tester);
    final before = adapter.requests.length;

    await tester.tap(find.text('Refresh'));
    await settle(tester);

    // The driver, the vehicle they hold, and their spells.
    expect(adapter.requests.length, before + 3);
  });

  testWidgets('it fits a phone, with the licence and vehicle first', (
    tester,
  ) async {
    await pumpPage(tester, size: const Size(390, 844));
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('Rahim Uddin'), findsNWidgets(2));
  });
}
