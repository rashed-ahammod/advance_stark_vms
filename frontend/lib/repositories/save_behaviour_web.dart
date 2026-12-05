import 'package:file_picker/file_picker.dart';
import 'package:file_picker_web/file_picker_web.dart';

/// What saving a file does in a browser.
///
/// A browser has two different ways to save, and the difference matters to
/// what the app says afterwards.
///
/// By default the plugin drops the bytes down the page as a download: the file
/// lands wherever that browser puts downloads, the reader is never asked, and
/// the call answers null. Null is also what a cancelled dialog answers - so
/// taking the default would have the app stay silent on a file it had just
/// successfully saved, which reads as nothing having happened at all.
///
/// So: ask for the browser's own save dialog, which Chromium-based browsers
/// have. There a null really is a cancellation. Where the dialog does not
/// exist - Firefox and Safari, today - the plugin falls back to the download,
/// and [downloadedAs] says where the file went instead of letting the app go
/// quiet.

/// Prefer the dialog, so the reader picks the folder and the name as they do
/// everywhere else in this app.
const WebOptions saveFileOptions = FilePickerWebOptions(
  saveMode: WebSaveFileMode.dialog,
);

/// Where the file went, when this browser could only download it.
///
/// Returns null where the save dialog exists, because there a null from the
/// picker is a cancellation and must stay silent.
String? downloadedAs(String fileName) {
  if (supportsShowSaveFileDialog) {
    return null;
  }
  return "this browser's downloads, as $fileName";
}
