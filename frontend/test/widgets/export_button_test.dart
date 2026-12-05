import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/export_providers.dart';
import 'package:stark_vms_app/providers/file_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/repositories/file_access.dart';
import 'package:stark_vms_app/repositories/session_store.dart';
import 'package:stark_vms_app/widgets/export_button.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

ResponseBody csvResponse({String name = 'vehicles-2026-12-05.csv'}) {
  return ResponseBody.fromBytes(
    Uint8List.fromList([
      0xEF,
      0xBB,
      0xBF,
      ...utf8.encode('id,vehicleNumber\n4,DHAKA-GA-4\n'),
    ]),
    200,
    headers: {
      Headers.contentTypeHeader: ['text/csv;charset=UTF-8'],
      'content-disposition': ['attachment; filename="$name"'],
    },
  );
}

class FakeFileAccess implements FileAccess {
  FakeFileAccess({this.savedPath = 'C:/downloads/vehicles-2026-12-05.csv'});

  final String? savedPath;
  int saveCalls = 0;

  @override
  Future<PickedFile?> pick({List<String>? extensions}) async => null;

  @override
  Future<String?> save({
    required String suggestedName,
    required Uint8List bytes,
  }) async {
    saveCalls++;
    return savedPath;
  }
}

class NoWriter implements FileAccess {
  @override
  Future<PickedFile?> pick({List<String>? extensions}) async =>
      throw const FileAccessUnavailable('No chooser.');

  @override
  Future<String?> save({
    required String suggestedName,
    required Uint8List bytes,
  }) async => throw const FileAccessUnavailable(
    'This build has no way to save a file.',
  );
}

void main() {
  late HiveFixture hive;
  late Box<dynamic> sessionBox;
  late RecordingAdapter adapter;

  setUp(() async {
    hive = await HiveFixture.create();
    // Opened here rather than inside the pump helper: a box opens by reading
    // a real file, and awaiting that inside a widget test's fake-async zone
    // never finishes.
    sessionBox = await hive.open(SessionStore.boxName);
  });

  tearDown(() async {
    await hive.dispose();
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  Future<void> pumpButton(
    WidgetTester tester, {
    required ResponseBody Function(RequestOptions) responder,
    FileAccess? files,
    ExportKind kind = ExportKind.vehicles,
    String label = 'Export',
  }) async {
    adapter = RecordingAdapter(responder);

    await tester.pumpWidget(
      ProviderScope(
        retry: retryOnlyWhenUnanswered,
        overrides: [
          sessionBoxProvider.overrideWithValue(sessionBox),
          if (files != null) fileAccessProvider.overrideWithValue(files),
          dioProvider.overrideWith((ref) {
            final dio = createDioClient(
              readToken: () => null,
              onUnauthorized: () {},
            );
            dio.httpClientAdapter = adapter;
            return dio;
          }),
        ],
        child: ShadApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: ThemeMode.light,
          home: ShadAppBuilder(
            child: Align(child: ExportButton(kind: kind, label: label)),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 120));
    });
    await tester.pump();
    await tester.pumpAndSettle();
  }

  testWidgets('it offers the export, and says so in the label', (tester) async {
    await pumpButton(
      tester,
      responder: (_) => csvResponse(),
      files: FakeFileAccess(),
      label: 'Export vehicles',
    );

    expect(find.text('Export vehicles'), findsOneWidget);
    expect(find.byIcon(LucideIcons.download), findsOneWidget);
  });

  testWidgets('a saved file is reported with where it went', (tester) async {
    final files = FakeFileAccess();
    await pumpButton(
      tester,
      responder: (_) => csvResponse(),
      files: files,
    );

    await tester.tap(find.byType(ExportButton));
    await settle(tester);

    expect(files.saveCalls, 1);
    expect(
      find.text('Saved to C:/downloads/vehicles-2026-12-05.csv'),
      findsOneWidget,
    );
  });

  testWidgets('dismissing the save dialog says nothing at all', (
    tester,
  ) async {
    await pumpButton(
      tester,
      responder: (_) => csvResponse(),
      files: FakeFileAccess(savedPath: null),
    );

    await tester.tap(find.byType(ExportButton));
    await settle(tester);

    // The reader knows what they just did; a toast reading "cancelled" would
    // only tell them that.
    expect(find.textContaining('Saved to'), findsNothing);
    expect(find.textContaining('could not'), findsNothing);
    expect(find.text('Export'), findsOneWidget);
  });

  testWidgets('it says while it is working, and stops when it is done', (
    tester,
  ) async {
    await pumpButton(
      tester,
      responder: (_) => csvResponse(),
      files: FakeFileAccess(),
    );

    await tester.tap(find.byType(ExportButton));
    await tester.pump();

    expect(find.text('Exporting'), findsOneWidget);
    expect(find.byIcon(LucideIcons.loader), findsOneWidget);

    await settle(tester);
    expect(find.text('Export'), findsOneWidget);
  });

  testWidgets('pressing it twice takes one export, not two', (tester) async {
    await pumpButton(
      tester,
      responder: (_) => csvResponse(),
      files: FakeFileAccess(),
    );

    await tester.tap(find.byType(ExportButton));
    await tester.pump();
    await tester.tap(find.byType(ExportButton), warnIfMissed: false);
    await settle(tester);

    expect(
      adapter.requests.where((r) => r.path == '/export/vehicles').length,
      1,
    );
  });

  testWidgets('the server\'s refusal is shown as the server wrote it', (
    tester,
  ) async {
    final files = FakeFileAccess();
    await pumpButton(
      tester,
      responder: (_) => jsonResponse(
        '{"status":400,"error":"Bad Request",'
        '"message":"This export would contain 12000 rows, which is more than '
        'the limit of 10000. Narrow it with the filters and try again"}',
        statusCode: 400,
      ),
      files: files,
      label: 'Export',
    );

    await tester.tap(find.byType(ExportButton));
    await settle(tester);

    expect(
      find.textContaining('Narrow it with the filters'),
      findsOneWidget,
    );
    expect(files.saveCalls, 0);
    // Pressable again: the reader is being told to change the filters and
    // try, which needs a live button.
    expect(find.text('Export'), findsOneWidget);
  });

  testWidgets('no way to save a file is said without blaming the server', (
    tester,
  ) async {
    await pumpButton(
      tester,
      responder: (_) => csvResponse(),
      files: NoWriter(),
    );

    await tester.tap(find.byType(ExportButton));
    await settle(tester);

    expect(find.text('This app could not do that'), findsOneWidget);
    expect(
      find.text('This build has no way to save a file.'),
      findsOneWidget,
    );
    expect(find.textContaining('Could not export'), findsNothing);
  });

  testWidgets('it fits a phone', (tester) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(390, 844);
    view.devicePixelRatio = 1;

    await pumpButton(
      tester,
      responder: (_) => csvResponse(),
      files: FakeFileAccess(),
      label: 'Export assignments',
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Export assignments'), findsOneWidget);
  });
}
