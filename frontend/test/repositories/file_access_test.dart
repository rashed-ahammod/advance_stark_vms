import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/providers/file_providers.dart';
import 'package:stark_vms_app/repositories/file_access.dart';
import 'package:stark_vms_app/repositories/platform_file_access.dart';

void main() {
  group('the chooser the app is given', () {
    test('defaults to the one that cannot choose, so a build with none wired '
        'in says so', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Doing nothing quietly would look like a broken upload; failing with a
      // sentence does not.
      expect(container.read(fileAccessProvider), isA<NoFileAccess>());
    });

    test('the one that cannot choose fails with a sentence, for both jobs',
        () async {
      const access = NoFileAccess();

      await expectLater(
        access.pick(),
        throwsA(
          isA<FileAccessUnavailable>().having(
            (failure) => failure.message,
            'message',
            contains('cannot open a file browser'),
          ),
        ),
      );
      await expectLater(
        access.save(suggestedName: 'a.pdf', bytes: Uint8List(0)),
        throwsA(
          isA<FileAccessUnavailable>().having(
            (failure) => failure.message,
            'message',
            contains('cannot be saved'),
          ),
        ),
      );
    });
  });

  group('what the platform chooser calls a file', () {
    test('reads the type off the name for the pickers that do not say', () {
      // Sent as the multipart part's content type, which is what the backend
      // checks against its allowed list.
      expect(
        PlatformFileAccess.contentTypeFor('insurance-2027.pdf'),
        'application/pdf',
      );
      expect(PlatformFileAccess.contentTypeFor('scan.JPG'), 'image/jpeg');
      expect(PlatformFileAccess.contentTypeFor('scan.jpeg'), 'image/jpeg');
      expect(PlatformFileAccess.contentTypeFor('scan.png'), 'image/png');
    });

    test('says nothing rather than guessing at a name it does not know', () {
      // A guess here would be the client claiming a type the server then
      // stores; letting it be null means the server decides.
      expect(PlatformFileAccess.contentTypeFor('notes.txt'), isNull);
      expect(PlatformFileAccess.contentTypeFor('archive.zip'), isNull);
      expect(PlatformFileAccess.contentTypeFor('no-extension'), isNull);
      expect(PlatformFileAccess.contentTypeFor('trailing.'), isNull);
      expect(PlatformFileAccess.contentTypeFor('.gitignore'), isNull);
    });
  });
}
