import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/repositories/save_behaviour.dart';

void main() {
  // These run against the non-web half of the pair, which is the one every
  // platform but the browser compiles. Its whole job is to stay out of the
  // way, and that is worth pinning: if it ever reported a location, every
  // desktop and mobile build would announce a save the reader had cancelled.
  group('saving on a platform with real file dialogs', () {
    test('a cancelled dialog is reported as nothing, not as a download', () {
      expect(downloadedAs('vehicles-2026-12-05.csv'), isNull);
    });

    test('nothing web-specific is asked of the picker', () {
      expect(saveFileOptions.runtimeType, WebOptions);
    });
  });
}
