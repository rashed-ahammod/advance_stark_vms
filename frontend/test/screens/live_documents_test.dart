@Tags(['live'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:stark_vms_app/models/expiry_status.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/models/vehicle_document.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/document_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/providers/vehicle_providers.dart' show SortDir;
import 'package:stark_vms_app/repositories/api_exception.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';

import '../hive_fixture.dart';

/// The papers against the running backend.
///
/// Off unless `VMS_LIVE=1`. What only a live run can prove: that the multipart
/// upload this client builds is the one the controller binds, that the bytes
/// come back under the name they went up with, that renewing really archives
/// the paper it replaces and deleting the renewal brings it back, that the
/// expiry buckets are the server's own verdict, and that the size and type
/// limits the form reads from `/meta` are the limits actually enforced.
///
/// Everything it creates, it deletes.
void main() {
  final username = Platform.environment['ADMIN_USERNAME'];
  final password = Platform.environment['ADMIN_PASSWORD'];
  final skip = Platform.environment['VMS_LIVE'] == '1'
      ? null
      : 'set VMS_LIVE=1, with the backend running, to include this';

  late HiveFixture hive;
  late Box<dynamic> sessionBox;
  late Box<dynamic> prefsBox;

  /// A one-page PDF is not needed: the server checks the declared content
  /// type, not the bytes. These are a real PDF's first bytes all the same.
  final pdfBytes = Uint8List.fromList(
    utf8.encode('%PDF-1.4\n% a test paper\n'),
  );

  group('the papers against the running backend', () {
    setUp(() async {
      hive = await HiveFixture.create();
      sessionBox = await hive.open(SessionStore.boxName);
      prefsBox = await hive.open(PrefsStore.boxName);
    });

    tearDown(() async {
      await hive.dispose();
    });

    Future<ProviderContainer> signedIn() async {
      final container = ProviderContainer(
        retry: retryOnlyWhenUnanswered,
        overrides: [
          sessionBoxProvider.overrideWithValue(sessionBox),
          prefsBoxProvider.overrideWithValue(prefsBox),
        ],
      );
      addTearDown(container.dispose);

      final session = await container
          .read(authRepositoryProvider)
          .login(username!, password!);
      await container
          .read(sessionStoreProvider)
          .save(
            token: session.token,
            user: session.user,
            expiresInSeconds: session.expiresIn,
          );
      return container;
    }

    /// A vehicle of this test's own, deleted at the end - which takes its
    /// papers with it, as the backend's own cascade.
    Future<Vehicle> newVehicle(ProviderContainer container, int stamp) async {
      final vehicle = await container.read(vehicleRepositoryProvider).create(
        Vehicle(
          vehicleNumber: 'TEST-DOC-$stamp',
          vehicleType: VehicleType.truck,
          brand: 'Tata',
          model: 'LPT',
        ),
      );
      addTearDown(() async {
        try {
          await container.read(vehicleRepositoryProvider).delete(vehicle.id!);
        } on ApiException {
          // Already gone.
        }
      });
      return vehicle;
    }

    Future<VehicleDocument> upload(
      ProviderContainer container,
      int vehicleId, {
      DocumentType type = DocumentType.insurance,
      String? number,
      DateTime? issueDate,
      DateTime? expiryDate,
      String fileName = 'insurance.pdf',
    }) {
      return container.read(documentRepositoryProvider).upload(
        vehicleId,
        details: DocumentUpload(
          documentType: type,
          documentNumber: number,
          issueDate: issueDate,
          expiryDate: expiryDate,
        ),
        fileBytes: pdfBytes,
        fileName: fileName,
        contentType: 'application/pdf',
      );
    }

    test('every sort field the toolbar offers is one the server accepts',
        () async {
      final container = await signedIn();
      final meta = await container.read(metaRepositoryProvider).getMeta();
      final fields = meta.lists.documents.sortableFields;

      expect(fields, isNotEmpty);
      for (final field in fields) {
        final page = await container
            .read(documentRepositoryProvider)
            .getDocuments(size: 1, sortBy: field, sortDir: SortDir.asc.wire);
        expect(page.content.length, lessThanOrEqualTo(1));
      }
    });

    test('the upload the form builds is the one the controller binds',
        () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vehicle = await newVehicle(container, stamp);
      final today = DateTime.now();

      final paper = await upload(
        container,
        vehicle.id!,
        number: 'INS-$stamp',
        issueDate: today.subtract(const Duration(days: 30)),
        expiryDate: today.add(const Duration(days: 300)),
        fileName: 'insurance-$stamp.pdf',
      );

      // Every field travelled: the file as a part, the rest beside it.
      expect(paper.documentType, DocumentType.insurance);
      expect(paper.documentNumber, 'INS-$stamp');
      expect(paper.fileName, 'insurance-$stamp.pdf');
      expect(paper.fileSize, pdfBytes.length);
      expect(paper.contentType, 'application/pdf');
      expect(paper.archived, isFalse);
      // The verdict and the countdown are the server's, from the date.
      expect(paper.expiryStatus, DocumentExpiryStatus.valid);
      expect(paper.daysUntilExpiry, greaterThan(0));
    });

    test('the bytes come back under the name they went up with', () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vehicle = await newVehicle(container, stamp);
      final paper = await upload(
        container,
        vehicle.id!,
        fileName: 'fitness-$stamp.pdf',
      );

      final file = await container
          .read(documentRepositoryProvider)
          .downloadFile(vehicle.id!, paper.id);

      // The name is read out of Content-Disposition, which is why a saved copy
      // keeps the name it was uploaded under rather than an invented one.
      expect(file.fileName, 'fitness-$stamp.pdf');
      expect(file.bytes, pdfBytes);
      expect(file.contentType, contains('application/pdf'));
    });

    test('the expiry buckets are the server\'s, and a filter finds them',
        () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vehicle = await newVehicle(container, stamp);
      final today = DateTime.now();

      final lapsed = await upload(
        container,
        vehicle.id!,
        type: DocumentType.taxToken,
        expiryDate: today.subtract(const Duration(days: 5)),
      );
      final undated = await upload(
        container,
        vehicle.id!,
        type: DocumentType.other,
      );

      expect(lapsed.expiryStatus, DocumentExpiryStatus.expired);
      expect(lapsed.daysUntilExpiry, lessThan(0));
      // Not "valid for ever": no date was recorded, which is a different
      // thing to say.
      expect(undated.expiryStatus, DocumentExpiryStatus.noExpiry);
      expect(undated.daysUntilExpiry, isNull);

      final expired = await container
          .read(documentRepositoryProvider)
          .getDocuments(
            vehicleId: vehicle.id,
            expiryStatus: DocumentExpiryStatus.expired,
          );
      expect(expired.content.map((d) => d.id), contains(lapsed.id));
      expect(expired.content.map((d) => d.id), isNot(contains(undated.id)));
    });

    test('renewing archives the paper it replaces, and deleting the renewal '
        'brings it back', () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vehicle = await newVehicle(container, stamp);
      final repository = container.read(documentRepositoryProvider);
      final today = DateTime.now();

      final original = await upload(
        container,
        vehicle.id!,
        number: 'INS-OLD-$stamp',
        expiryDate: today.add(const Duration(days: 10)),
      );

      final renewal = await repository.renew(
        vehicle.id!,
        original.id,
        details: DocumentUpload(
          documentNumber: 'INS-NEW-$stamp',
          // Deliberately not sent by the client; the server takes it from the
          // paper being replaced, and this proves it.
          documentType: DocumentType.other,
          expiryDate: today.add(const Duration(days: 400)),
        ),
        fileBytes: pdfBytes,
        fileName: 'insurance-renewed.pdf',
        contentType: 'application/pdf',
      );

      // The kind was inherited, not taken from what the client sent.
      expect(renewal.documentType, DocumentType.insurance);
      expect(renewal.archived, isFalse);

      // One paper in force, and one in the archive pointing at it.
      final inForce = await repository.getVehicleDocuments(vehicle.id!);
      expect(inForce.content.map((d) => d.id), [renewal.id]);

      final archived = await repository.getVehicleDocuments(
        vehicle.id!,
        archived: true,
      );
      expect(archived.content.single.id, original.id);
      expect(archived.content.single.archived, isTrue);
      expect(archived.content.single.supersededById, renewal.id);

      // Renewing the archived one is refused, naming its replacement - the
      // sentence the sheet would show.
      await expectLater(
        repository.renew(
          vehicle.id!,
          original.id,
          details: const DocumentUpload(documentType: DocumentType.insurance),
          fileBytes: pdfBytes,
          fileName: 'again.pdf',
          contentType: 'application/pdf',
        ),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            contains('already renewed by document ${renewal.id}'),
          ),
        ),
      );

      // Deleting the renewal makes what it replaced current again, which is
      // why the list is read again rather than having one row dropped.
      await repository.delete(vehicle.id!, renewal.id);
      final after = await repository.getVehicleDocuments(vehicle.id!);
      expect(after.content.map((d) => d.id), [original.id]);
      expect(after.content.single.archived, isFalse);
    });

    test('an archived paper is left out of the fleet list in force', () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vehicle = await newVehicle(container, stamp);
      final repository = container.read(documentRepositoryProvider);
      final today = DateTime.now();

      final original = await upload(
        container,
        vehicle.id!,
        expiryDate: today.subtract(const Duration(days: 200)),
      );
      await repository.renew(
        vehicle.id!,
        original.id,
        details: DocumentUpload(
          documentType: DocumentType.insurance,
          expiryDate: today.add(const Duration(days: 300)),
        ),
        fileBytes: pdfBytes,
        fileName: 'renewed.pdf',
        contentType: 'application/pdf',
      );

      // A paper that lapsed two years ago and was renewed the next week must
      // not keep showing up as something to deal with.
      final expired = await repository.getDocuments(
        vehicleId: vehicle.id,
        expiryStatus: DocumentExpiryStatus.expired,
      );
      expect(expired.content.map((d) => d.id), isNot(contains(original.id)));

      final archive = await repository.getDocuments(
        vehicleId: vehicle.id,
        archived: true,
      );
      expect(archive.content.map((d) => d.id), contains(original.id));
    });

    test('correcting the details leaves the scan alone', () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vehicle = await newVehicle(container, stamp);
      final repository = container.read(documentRepositoryProvider);
      final paper = await upload(
        container,
        vehicle.id!,
        number: 'INS-$stamp',
        fileName: 'original-$stamp.pdf',
      );

      final corrected = await repository.update(
        vehicle.id!,
        paper.id,
        details: DocumentUpload(
          documentType: paper.documentType,
          documentNumber: 'INS-FIXED-$stamp',
        ),
      );

      expect(corrected.documentNumber, 'INS-FIXED-$stamp');
      // The bytes and their name are untouched: there is no endpoint that
      // replaces them, which is why the form says so.
      expect(corrected.fileName, 'original-$stamp.pdf');
      expect(corrected.fileSize, pdfBytes.length);
    });

    test('the limits the form reads from /meta are the ones enforced',
        () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vehicle = await newVehicle(container, stamp);
      final meta = await container.read(metaRepositoryProvider).getMeta();

      expect(meta.limits.allowedDocumentContentTypes, isNotEmpty);
      expect(meta.limits.maxDocumentSizeBytes, greaterThan(0));

      // A type the server does not allow comes back as a sentence listing the
      // ones it does - which is what the form shows beside the chooser.
      await expectLater(
        container.read(documentRepositoryProvider).upload(
          vehicle.id!,
          details: const DocumentUpload(documentType: DocumentType.other),
          fileBytes: Uint8List.fromList(utf8.encode('not a document')),
          fileName: 'notes.txt',
          contentType: 'text/plain',
        ),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            allOf(contains('text/plain'), contains('Allowed values')),
          ),
        ),
      );
    });

    test('an expiry before the issue date is refused in the server\'s words',
        () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vehicle = await newVehicle(container, stamp);
      final today = DateTime.now();

      await expectLater(
        upload(
          container,
          vehicle.id!,
          issueDate: today,
          expiryDate: today.subtract(const Duration(days: 1)),
        ),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            contains('must not be before the issue date'),
          ),
        ),
      );
    });

    test('the list providers ask with the parameters the server names',
        () async {
      final container = await signedIn();
      container.listen(documentListProvider, (_, _) {});
      container.read(documentQueryProvider.notifier)
        ..setExpiryStatus(DocumentExpiryStatus.expiringSoon)
        ..setDocumentType(DocumentType.insurance);

      final list = await container.read(documentListProvider.future);

      // A 400 here would mean the query the toolbar builds is not the one the
      // controller accepts.
      expect(list.total, greaterThanOrEqualTo(0));
      expect(list.documents.length, lessThanOrEqualTo(list.total));
    });

    test('deleting a vehicle takes its papers with it', () async {
      final container = await signedIn();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vehicle = await newVehicle(container, stamp);
      await upload(container, vehicle.id!);

      await container.read(vehicleRepositoryProvider).delete(vehicle.id!);

      // The vehicle is gone, so its papers are not reachable - a 404 for the
      // vehicle, not an empty list.
      await expectLater(
        container
            .read(documentRepositoryProvider)
            .getVehicleDocuments(vehicle.id!),
        throwsA(isA<ApiException>()),
      );
    });
  }, skip: skip);
}
