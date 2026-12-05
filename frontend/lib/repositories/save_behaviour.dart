import 'package:file_picker/file_picker.dart';

/// What saving a file does on a platform with real file dialogs.
///
/// The desktop and mobile pickers ask the reader where the file should go and
/// answer with that location, so there is nothing to arrange here and nothing
/// to explain afterwards. The browser is the odd one out - see the
/// `save_behaviour_web.dart` beside this file, which replaces it in a web
/// build.

/// Nothing to ask for: [WebOptions] is only read by the web implementation.
const WebOptions saveFileOptions = WebOptions();

/// A null from the picker means the reader closed the dialog, which is a
/// choice and not something to report.
String? downloadedAs(String fileName) => null;
