import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/meta_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/api_exception.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

const _metaBody = '''
{
  "enums": {
    "vehicleType": ["CAR"], "fuelType": ["PETROL"],
    "vehicleStatus": ["AVAILABLE"], "driverStatus": ["ACTIVE"],
    "documentType": ["INSURANCE"], "maintenanceType": ["OIL_CHANGE"],
    "expiryStatus": ["VALID"], "alertType": ["DOCUMENT_EXPIRED"],
    "alertSeverity": ["CRITICAL"]
  },
  "vehicleStatusTransitions": {"AVAILABLE": ["IN_USE"]},
  "lists": {
    "vehicles": {"sortableFields":["id"],"defaultSortBy":"id","defaultSortDir":"desc"},
    "drivers": {"sortableFields":["id"],"defaultSortBy":"id","defaultSortDir":"desc"},
    "documents": {"sortableFields":["expiryDate"],"defaultSortBy":"expiryDate","defaultSortDir":"asc"},
    "maintenance": {"sortableFields":["serviceDate"],"defaultSortBy":"serviceDate","defaultSortDir":"desc"},
    "assignments": {"sortableFields":["assignedAt"],"defaultSortBy":"assignedAt","defaultSortDir":"desc"}
  },
  "limits": {
    "maxPageSize": 100, "defaultPageSize": 10,
    "maxDocumentSizeBytes": 5242880, "maxDocumentSize": "5 MB",
    "allowedDocumentContentTypes": ["application/pdf"],
    "maxPhotoSizeBytes": 2097152, "maxPhotoSize": "2 MB",
    "allowedPhotoContentTypes": ["image/jpeg"],
    "maxExportRows": 10000, "documentExpiryWarningDays": 30
  }
}
''';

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

  ProviderContainer containerWith({
    ResponseBody Function(RequestOptions)? responder,
  }) {
    final adapter = RecordingAdapter(
      responder ?? (_) => jsonResponse(_metaBody),
    );
    final container = ProviderContainer(
      retry: retryOnlyWhenUnanswered,
      overrides: [
        sessionBoxProvider.overrideWithValue(sessionBox),
        prefsBoxProvider.overrideWithValue(prefsBox),
        dioProvider.overrideWith((ref) {
          final dio = Dio(BaseOptions(baseUrl: 'http://localhost:9001/api'));
          dio.httpClientAdapter = adapter;
          return dio;
        }),
      ],
    );
    addTearDown(container.dispose);
    container.listen(themeModeProvider, (_, _) {});
    return container;
  }

  group('the theme', () {
    test('starts where the preference box left it', () async {
      await PrefsStore(prefsBox).setThemeMode(ThemeMode.dark);

      expect(containerWith().read(themeModeProvider), ThemeMode.dark);
    });

    test('a change is visible at once and saved behind it', () async {
      final container = containerWith();

      await container.read(themeModeProvider.notifier).setMode(ThemeMode.light);

      expect(container.read(themeModeProvider), ThemeMode.light);
      expect(PrefsStore(prefsBox).themeMode, ThemeMode.light);
    });

    test('the toggle resolves "system" against what is on screen', () async {
      final container = containerWith();
      expect(container.read(themeModeProvider), ThemeMode.system);

      // Following the system while the system is dark: one tap must give
      // light, not "system" again.
      await container.read(themeModeProvider.notifier).toggle(Brightness.dark);

      expect(container.read(themeModeProvider), ThemeMode.light);
    });

    test('setting the mode it is already in writes nothing', () async {
      final container = containerWith();
      await container.read(themeModeProvider.notifier).setMode(ThemeMode.dark);
      await prefsBox.delete('theme_mode');

      await container.read(themeModeProvider.notifier).setMode(ThemeMode.dark);

      expect(prefsBox.containsKey('theme_mode'), isFalse);
    });
  });

  group('the server metadata', () {
    test('arrives parsed, limits and all', () async {
      final container = containerWith();

      final meta = await container.read(apiMetaProvider.future);

      expect(meta.limits.maxPageSize, 100);
      expect(meta.limits.maxExportRows, 10000);
      expect(meta.limits.documentExpiryWarningDays, 30);
      expect(meta.lists.documents.defaultSortBy, 'expiryDate');
    });

    test('is fetched once, however many screens ask', () async {
      var requests = 0;
      final container = containerWith(
        responder: (_) {
          requests++;
          return jsonResponse(_metaBody);
        },
      );

      await container.read(apiMetaProvider.future);
      await container.read(apiMetaProvider.future);
      container.read(apiLimitsProvider);

      expect(requests, 1);
    });

    test('the limits read as null until it has arrived', () async {
      final container = containerWith();

      // Before the request finishes there is nothing to show; a caller must
      // wait rather than invent a limit.
      expect(container.read(apiLimitsProvider), isNull);

      await container.read(apiMetaProvider.future);

      expect(container.read(apiLimitsProvider)!.maxPhotoSize, '2 MB');
    });

    test('a failure arrives as an ApiException, not a Dio one', () async {
      final container = containerWith(
        responder: (_) =>
            jsonResponse('{"message":"down"}', statusCode: 500),
      );

      // Held with an error handler of its own: in the app a widget watches
      // this, and without a listener the provider is disposed before the
      // failure arrives.
      container.listen(
        apiMetaProvider,
        (_, _) {},
        onError: (_, _) {},
      );

      await expectLater(
        container.read(apiMetaProvider.future),
        throwsA(isA<ApiException>()),
      );
    });
  });
}
