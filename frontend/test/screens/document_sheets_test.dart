import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/models/expiry_status.dart';
import 'package:stark_vms_app/models/vehicle_document.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/file_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/file_access.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';
import 'package:stark_vms_app/screens/document_actions_sheet.dart';
import 'package:stark_vms_app/screens/document_form_sheet.dart';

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
    "maxPageSize": 100, "defaultPageSize": 20,
    "maxDocumentSizeBytes": 1000, "maxDocumentSize": "1 KB",
    "allowedDocumentContentTypes": ["application/pdf"],
    "maxPhotoSizeBytes": 2097152, "maxPhotoSize": "2 MB",
    "allowedPhotoContentTypes": ["image/jpeg"],
    "maxExportRows": 10000, "documentExpiryWarningDays": 30
  }
}
''';

final _document = VehicleDocument(
  id: 7,
  vehicleId: 4,
  vehicleNumber: 'DHAKA-GA-11-1234',
  documentType: DocumentType.insurance,
  documentNumber: 'INS-2026',
  issueDate: DateTime(2026, 1, 1),
  expiryDate: DateTime(2026, 12, 31),
  expiryStatus: DocumentExpiryStatus.expiringSoon,
  daysUntilExpiry: 26,
  fileName: 'insurance-2026.pdf',
  contentType: 'application/pdf',
  fileSize: 184320,
);

String documentJson({int id = 7, String type = 'INSURANCE'}) {
  return '''
{
  "id": $id, "vehicleId": 4, "vehicleNumber": "DHAKA-GA-11-1234",
  "documentType": "$type", "documentNumber": "INS-2027",
  "issueDate": "2026-07-01", "expiryDate": "2027-06-30",
  "expiryStatus": "VALID", "daysUntilExpiry": 200,
  "fileName": "insurance-2027.pdf", "contentType": "application/pdf",
  "fileSize": 184320, "notes": null,
  "archived": false, "supersededById": null,
  "uploadedAt": "2026-12-01T09:00:00", "updatedAt": "2026-12-01T09:00:00"
}''';
}

const _listJson = '{"content":[],"hasNext":false,"totalElements":0}';

/// A chooser that answers from memory, which is what lets the whole upload
/// path be tested without a file dialog.
class FakeFileAccess implements FileAccess {
  FakeFileAccess({this.file, this.savedPath = 'C:/chosen/insurance.pdf'});

  final PickedFile? file;
  final String? savedPath;

  int pickCalls = 0;
  int saveCalls = 0;
  String? savedAs;
  Uint8List? savedBytes;

  @override
  Future<PickedFile?> pick({List<String>? extensions}) async {
    pickCalls++;
    offeredExtensions = extensions;
    return file;
  }

  List<String>? offeredExtensions;

  @override
  Future<String?> save({
    required String suggestedName,
    required Uint8List bytes,
  }) async {
    saveCalls++;
    savedAs = suggestedName;
    savedBytes = bytes;
    return savedPath;
  }
}

PickedFile pdf({String name = 'insurance-2027.pdf', int size = 400}) {
  return PickedFile(
    name: name,
    bytes: Uint8List.fromList(List.filled(size, 7)),
    contentType: 'application/pdf',
  );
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
    FileAccess? files,
    Size size = const Size(1400, 1000),
  }) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = size;
    view.devicePixelRatio = 1;

    adapter = RecordingAdapter((options) {
      if (options.path.contains('/meta')) {
        return jsonResponse(_metaBody);
      }
      return responder(options);
    });

    await tester.pumpWidget(
      ProviderScope(
        retry: retryOnlyWhenUnanswered,
        overrides: [
          sessionBoxProvider.overrideWithValue(sessionBox),
          prefsBoxProvider.overrideWithValue(prefsBox),
          if (files != null) fileAccessProvider.overrideWithValue(files),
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

  Map<String, String> partsOf(RequestOptions request) {
    final data = request.data;
    if (data is! FormData) {
      return const {};
    }
    return {for (final field in data.fields) field.key: field.value};
  }

  group('uploading a paper', () {
    testWidgets('asks for the kind, the scan and the dates', (tester) async {
      await pumpOpener(
        tester,
        files: FakeFileAccess(file: pdf()),
        open: (context) => showDocumentForm(
          context,
          vehicleId: 4,
          mode: DocumentFormMode.upload,
          vehicleNumber: 'DHAKA-GA-11-1234',
        ),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      expect(find.text('Add a paper'), findsOneWidget);
      expect(find.text('Kind of paper'), findsOneWidget);
      expect(find.text('Scan'), findsOneWidget);
      expect(find.text('Expires'), findsOneWidget);
      // The vehicle is named, because a paper belongs to one.
      expect(
        find.textContaining('For DHAKA-GA-11-1234'),
        findsOneWidget,
      );
    });

    testWidgets('says the server\'s own size limit before a file is chosen', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        files: FakeFileAccess(file: pdf()),
        open: (context) => showDocumentForm(
          context,
          vehicleId: 4,
          mode: DocumentFormMode.upload,
        ),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      // From `/api/meta`, so it moves when the server moves.
      expect(find.text('No file chosen · up to 1 KB'), findsOneWidget);
    });

    testWidgets('a chosen file is named with what it weighs', (tester) async {
      await pumpOpener(
        tester,
        files: FakeFileAccess(file: pdf(size: 400)),
        open: (context) => showDocumentForm(
          context,
          vehicleId: 4,
          mode: DocumentFormMode.upload,
        ),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.tap(find.text('Choose a file'));
      await settle(tester);

      expect(find.text('insurance-2027.pdf · 400 B'), findsOneWidget);
      expect(find.text('Choose another'), findsOneWidget);
    });

    testWidgets('a file the server would refuse for size is refused here, '
        'before the upload is spent', (tester) async {
      final files = FakeFileAccess(file: pdf(size: 4000));
      await pumpOpener(
        tester,
        files: files,
        open: (context) => showDocumentForm(
          context,
          vehicleId: 4,
          mode: DocumentFormMode.upload,
        ),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.tap(find.text('Choose a file'));
      await settle(tester);

      expect(
        find.textContaining('over the 1 KB the server accepts'),
        findsOneWidget,
      );
      // Nothing was sent: the limit is the server's, and it was read from it.
      expect(adapter.requests.where((r) => r.method == 'POST'), isEmpty);
    });

    testWidgets('a file of a kind the server does not accept is refused, with '
        'the list it does accept', (tester) async {
      await pumpOpener(
        tester,
        files: FakeFileAccess(
          file: PickedFile(
            name: 'notes.txt',
            bytes: Uint8List.fromList(const [1, 2, 3]),
            contentType: 'text/plain',
          ),
        ),
        open: (context) => showDocumentForm(
          context,
          vehicleId: 4,
          mode: DocumentFormMode.upload,
        ),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.tap(find.text('Choose a file'));
      await settle(tester);

      expect(
        find.textContaining('It accepts application/pdf'),
        findsOneWidget,
      );
    });

    testWidgets('the file filter it offers is read off the server\'s allowed '
        'types', (tester) async {
      final files = FakeFileAccess(file: pdf());
      await pumpOpener(
        tester,
        files: files,
        open: (context) => showDocumentForm(
          context,
          vehicleId: 4,
          mode: DocumentFormMode.upload,
        ),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.tap(find.text('Choose a file'));
      await settle(tester);

      expect(files.offeredExtensions, ['pdf']);
    });

    testWidgets('a missing file is caught here, without a request', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        files: FakeFileAccess(file: pdf()),
        open: (context) => showDocumentForm(
          context,
          vehicleId: 4,
          mode: DocumentFormMode.upload,
        ),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.tap(find.text('Upload'));
      await settle(tester);

      expect(find.text('A file is required'), findsOneWidget);
      expect(adapter.requests.where((r) => r.method == 'POST'), isEmpty);
    });

    testWidgets('a cancelled chooser changes nothing', (tester) async {
      final files = FakeFileAccess();
      await pumpOpener(
        tester,
        files: files,
        open: (context) => showDocumentForm(
          context,
          vehicleId: 4,
          mode: DocumentFormMode.upload,
        ),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.tap(find.text('Choose a file'));
      await settle(tester);

      // Choosing nothing is a choice, not a failure.
      expect(files.pickCalls, 1);
      expect(find.text('No file chosen · up to 1 KB'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a build with no file chooser says so plainly', (tester) async {
      await pumpOpener(
        tester,
        // No override: the default is the one that cannot choose a file.
        open: (context) => showDocumentForm(
          context,
          vehicleId: 4,
          mode: DocumentFormMode.upload,
        ),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.tap(find.text('Choose a file'));
      await settle(tester);

      expect(
        find.textContaining('cannot open a file browser'),
        findsOneWidget,
      );
    });

    testWidgets('the file and the typed details go up together', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        files: FakeFileAccess(file: pdf()),
        open: (context) => showDocumentForm(
          context,
          vehicleId: 4,
          mode: DocumentFormMode.upload,
        ),
        responder: (options) => options.method == 'POST'
            ? jsonResponse(documentJson(), statusCode: 201)
            : jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.tap(find.text('Choose a file'));
      await settle(tester);
      await tester.enterText(find.byType(ShadInput).first, 'INS-2027');
      await tester.tap(find.text('Upload'));
      await settle(tester);

      final post = adapter.requests.firstWhere((r) => r.method == 'POST');
      expect(post.path, '/vehicles/4/documents');
      final parts = partsOf(post);
      expect(parts['documentType'], 'REGISTRATION');
      expect(parts['documentNumber'], 'INS-2027');
      expect(find.text('Insurance uploaded'), findsOneWidget);
    });

    testWidgets('a refused upload keeps the sheet open with the server\'s '
        'sentence', (tester) async {
      await pumpOpener(
        tester,
        files: FakeFileAccess(file: pdf()),
        open: (context) => showDocumentForm(
          context,
          vehicleId: 4,
          mode: DocumentFormMode.upload,
        ),
        responder: (options) => options.method == 'POST'
            ? jsonResponse(
                '{"status":400,"error":"Bad Request","message":'
                '"Expiry date must not be before the issue date"}',
                statusCode: 400,
              )
            : jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.tap(find.text('Choose a file'));
      await settle(tester);
      await tester.tap(find.text('Upload'));
      await settle(tester);

      expect(
        find.text('Expiry date must not be before the issue date'),
        findsOneWidget,
      );
      expect(find.text('Add a paper'), findsOneWidget);
    });

    testWidgets('it fits a phone', (tester) async {
      await pumpOpener(
        tester,
        files: FakeFileAccess(file: pdf()),
        open: (context) => showDocumentForm(
          context,
          vehicleId: 4,
          mode: DocumentFormMode.upload,
        ),
        responder: (_) => jsonResponse(_listJson),
        size: const Size(390, 844),
      );
      await settle(tester);

      expect(tester.takeException(), isNull);
      expect(find.text('Add a paper'), findsOneWidget);
    });
  });

  group('renewing a paper', () {
    testWidgets('does not offer a kind, because a renewal inherits it', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        files: FakeFileAccess(file: pdf()),
        open: (context) => showDocumentForm(
          context,
          vehicleId: 4,
          mode: DocumentFormMode.renew,
          document: _document,
        ),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      expect(find.text('Renew the insurance'), findsOneWidget);
      expect(find.text('Kind of paper'), findsNothing);
      expect(
        find.textContaining('It keeps its kind'),
        findsOneWidget,
      );
    });

    testWidgets('starts with empty dates, not the lapsing paper\'s', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        files: FakeFileAccess(file: pdf()),
        open: (context) => showDocumentForm(
          context,
          vehicleId: 4,
          mode: DocumentFormMode.renew,
          document: _document,
        ),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      // Carrying over the old expiry date is how a renewal ends up filed with
      // the date it was supposed to replace.
      expect(find.text('No expiry'), findsOneWidget);
      expect(find.text('Not recorded'), findsOneWidget);
    });

    testWidgets('sends the file to the renew endpoint', (tester) async {
      await pumpOpener(
        tester,
        files: FakeFileAccess(file: pdf()),
        open: (context) => showDocumentForm(
          context,
          vehicleId: 4,
          mode: DocumentFormMode.renew,
          document: _document,
        ),
        responder: (options) => options.method == 'POST'
            ? jsonResponse(documentJson(id: 8), statusCode: 201)
            : jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.tap(find.text('Choose a file'));
      await settle(tester);
      await tester.tap(find.text('Renew'));
      await settle(tester);

      final post = adapter.requests.firstWhere((r) => r.method == 'POST');
      expect(post.path, '/vehicles/4/documents/7/renew');
      expect(find.text('Insurance renewed'), findsOneWidget);
    });
  });

  group('correcting a paper', () {
    testWidgets('asks for no file at all, and says why', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showDocumentForm(
          context,
          vehicleId: 4,
          mode: DocumentFormMode.correct,
          document: _document,
        ),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      expect(find.text('Correct the insurance'), findsOneWidget);
      expect(find.text('Scan'), findsNothing);
      expect(
        find.textContaining('cannot be replaced'),
        findsOneWidget,
      );
    });

    testWidgets('starts from what is on file', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showDocumentForm(
          context,
          vehicleId: 4,
          mode: DocumentFormMode.correct,
          document: _document,
        ),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      expect(find.text('INS-2026'), findsOneWidget);
      expect(find.text('31 Dec 2026'), findsOneWidget);
    });

    testWidgets('sends the details as JSON to the vehicle-scoped endpoint', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showDocumentForm(
          context,
          vehicleId: 4,
          mode: DocumentFormMode.correct,
          document: _document,
        ),
        responder: (options) => options.method == 'PUT'
            ? jsonResponse(documentJson())
            : jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.enterText(find.byType(ShadInput).first, 'INS-CORRECTED');
      await tester.tap(find.text('Save changes'));
      await settle(tester);

      final put = adapter.requests.firstWhere((r) => r.method == 'PUT');
      expect(put.path, '/vehicles/4/documents/7');
      final body = put.data as Map<String, dynamic>;
      expect(body['documentNumber'], 'INS-CORRECTED');
      expect(body['documentType'], 'INSURANCE');
      expect(find.text('Insurance saved'), findsOneWidget);
    });
  });

  group('the actions sheet', () {
    testWidgets('names the paper, the vehicle and what the scan weighs', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) =>
            showDocumentActions(context, document: _document),
        responder: (_) => jsonResponse(_listJson),
      );

      expect(find.text('Insurance'), findsOneWidget);
      expect(find.text('DHAKA-GA-11-1234'), findsOneWidget);
      expect(find.text('insurance-2026.pdf · 184.32 KB'), findsOneWidget);
      expect(find.text('In 26 days'), findsOneWidget);
    });

    testWidgets('saving a copy downloads it only then, and keeps the name the '
        'server gave', (tester) async {
      final files = FakeFileAccess(file: pdf());
      await pumpOpener(
        tester,
        files: files,
        open: (context) =>
            showDocumentActions(context, document: _document),
        responder: (options) {
          if (options.path.endsWith('/file')) {
            return ResponseBody.fromBytes(
              const [37, 80, 68, 70],
              200,
              headers: {
                'content-type': ['application/pdf'],
                'content-disposition': [
                  'attachment; filename="insurance-2026.pdf"',
                ],
              },
            );
          }
          return jsonResponse(_listJson);
        },
      );

      // Opening the sheet downloads nothing.
      expect(adapter.requests.where((r) => r.path.endsWith('/file')), isEmpty);

      await tester.tap(find.text('Save a copy'));
      await settle(tester);

      expect(files.saveCalls, 1);
      expect(files.savedAs, 'insurance-2026.pdf');
      expect(files.savedBytes, hasLength(4));
      expect(find.text('Saved as insurance-2026.pdf'), findsOneWidget);
    });

    testWidgets('a build that cannot write a file says so', (tester) async {
      await pumpOpener(
        tester,
        open: (context) =>
            showDocumentActions(context, document: _document),
        responder: (options) {
          if (options.path.endsWith('/file')) {
            return ResponseBody.fromBytes(
              const [37, 80, 68, 70],
              200,
              headers: {
                'content-type': ['application/pdf'],
              },
            );
          }
          return jsonResponse(_listJson);
        },
      );

      await tester.tap(find.text('Save a copy'));
      await settle(tester);

      expect(
        find.textContaining('cannot open a file browser'),
        findsOneWidget,
      );
    });

    testWidgets('a paper in force is offered a renewal', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showDocumentActions(context, document: _document),
        responder: (_) => jsonResponse(_listJson),
      );

      expect(find.text('Renew it'), findsOneWidget);
      expect(
        find.text('Whatever it renewed becomes current again'),
        findsOneWidget,
      );
    });

    testWidgets('an archived paper is not offered a renewal', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showDocumentActions(
          context,
          document: const VehicleDocument(
            id: 7,
            vehicleId: 4,
            vehicleNumber: 'DHAKA-GA-11-1234',
            documentType: DocumentType.insurance,
            expiryStatus: DocumentExpiryStatus.expired,
            daysUntilExpiry: -400,
            archived: true,
            supersededById: 9,
          ),
        ),
        responder: (_) => jsonResponse(_listJson),
      );

      // The backend refuses renewing a paper that was already renewed, naming
      // the replacement; offering it here would only produce that refusal.
      expect(find.text('Renew it'), findsNothing);
      expect(find.text('Correct the details'), findsOneWidget);
      expect(find.text('Removes this step of the trail'), findsOneWidget);
    });

    testWidgets('deleting asks first, and says what comes back', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) =>
            showDocumentActions(context, document: _document),
        responder: (_) => jsonResponse(_listJson),
      );

      await tester.tap(find.text('Delete paper').first);
      await tester.pumpAndSettle();

      expect(find.text('Delete this insurance?'), findsOneWidget);
      expect(
        find.textContaining('becomes the one in force again'),
        findsOneWidget,
      );

      await tester.tap(find.text('Keep it'));
      await tester.pumpAndSettle();

      expect(adapter.requests.where((r) => r.method == 'DELETE'), isEmpty);
    });

    testWidgets('a confirmed delete goes to the vehicle-scoped endpoint', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) =>
            showDocumentActions(context, document: _document),
        responder: (options) => options.method == 'DELETE'
            ? emptyResponse()
            : jsonResponse(_listJson),
      );

      await tester.tap(find.text('Delete paper').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete paper').last);
      await settle(tester);

      final deletes = adapter.requests.where((r) => r.method == 'DELETE');
      expect(deletes.single.path, '/vehicles/4/documents/7');
      expect(find.text('The insurance was deleted'), findsOneWidget);
    });

    testWidgets('it fits a phone', (tester) async {
      await pumpOpener(
        tester,
        open: (context) =>
            showDocumentActions(context, document: _document),
        responder: (_) => jsonResponse(_listJson),
        size: const Size(390, 844),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Insurance'), findsOneWidget);
    });
  });
}
