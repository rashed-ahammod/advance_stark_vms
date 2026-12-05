import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'file_access.dart';
// The browser saves differently from every other platform, and the difference
// changes what the app says afterwards. Kept in its own pair of files so the
// web-only knowledge is not compiled into a desktop build.
import 'save_behaviour.dart'
    if (dart.library.js_interop) 'save_behaviour_web.dart';

/// The platform's own file dialogs.
///
/// The only part of document uploading that cannot be exercised in a test, so
/// it holds nothing but the translation between the plugin's answer and this
/// app's own [PickedFile]: no limits, no validation, no wording. The limits
/// are the server's and are checked against `/api/meta` in the form; the
/// server checks them again.
class PlatformFileAccess implements FileAccess {
  const PlatformFileAccess();

  @override
  Future<PickedFile?> pick({List<String>? extensions}) async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Choose a file',
      // A filter is a convenience, not a check: a reader can still defeat it
      // on some platforms, which is why nothing downstream trusts it.
      type: (extensions == null || extensions.isEmpty)
          ? FileType.any
          : FileType.custom,
      allowedExtensions: (extensions == null || extensions.isEmpty)
          ? null
          : extensions,
    );

    // An empty list is a cancelled dialog, which is a choice rather than a
    // failure, so it answers null like the interface says.
    if (files.isEmpty) {
      return null;
    }

    final file = files.first;
    final bytes = await file.readAsBytes();
    return PickedFile(
      name: file.name,
      bytes: bytes,
      contentType: file.xFile.mimeType ?? contentTypeFor(file.name),
    );
  }

  @override
  Future<String?> save({
    required String suggestedName,
    required Uint8List bytes,
  }) async {
    final saved = await FilePicker.saveFile(
      fileName: suggestedName,
      bytes: bytes,
      mimeType: contentTypeFor(suggestedName) ?? 'application/octet-stream',
      dialogTitle: 'Save a copy',
      webOptions: saveFileOptions,
    );
    // Null is a cancelled dialog, and the caller says nothing in that case -
    // except in a browser that can only download, where the file was saved and
    // downloadedAs names the place it went.
    return saved?.toString() ?? downloadedAs(suggestedName);
  }

  /// What a file is, read off its name, for the platforms whose picker does
  /// not say. Sent as the part's content type, which is what the backend
  /// checks against its allowed list - so a name this does not recognise is
  /// refused by the server rather than guessed at here.
  static String? contentTypeFor(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) {
      return null;
    }
    return switch (name.substring(dot + 1).toLowerCase()) {
      'pdf' => 'application/pdf',
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'heic' => 'image/heic',
      _ => null,
    };
  }
}
