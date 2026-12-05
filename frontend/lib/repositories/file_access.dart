import 'dart:typed_data';

/// A file the reader chose, read into memory.
///
/// Bytes rather than a path: the upload endpoint takes multipart bytes, and a
/// path would have to be read anyway.
class PickedFile {
  const PickedFile({
    required this.name,
    required this.bytes,
    this.contentType,
  });

  final String name;
  final Uint8List bytes;

  /// What the platform said the file is, when it said anything. The server
  /// checks this against its own allowed list and refuses what it does not
  /// know, so a null here is not something the client has to guess at.
  final String? contentType;

  int get sizeBytes => bytes.length;
}

/// Raised when choosing or saving a file cannot be done at all, as opposed to
/// being cancelled - which is not a failure and comes back as null.
class FileAccessUnavailable implements Exception {
  const FileAccessUnavailable(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Choosing a file to upload, and saving one that was downloaded.
///
/// An interface rather than a direct call into a plugin, for two reasons. A
/// test can hand the screens a chooser that answers immediately, so the whole
/// upload path - the multipart request, the server's refusals, the wording
/// afterwards - is exercised without a file dialog. And the platform binding
/// stays in one implementation, which is the only part of this that cannot be
/// run in a test.
abstract class FileAccess {
  /// The file the reader chose, or null if they chose nothing.
  ///
  /// [extensions] are offered as a filter where the platform supports one; it
  /// is a convenience, never a check. The server's allowed content types are
  /// the check, and they are enforced there.
  Future<PickedFile?> pick({List<String>? extensions});

  /// Writes [bytes] somewhere the reader chose and answers where it went, or
  /// null if they chose nowhere.
  Future<String?> save({
    required String suggestedName,
    required Uint8List bytes,
  });
}

/// The implementation used until a platform file chooser is wired in.
///
/// It fails with a sentence a reader can act on rather than silently doing
/// nothing, so a build without the binding cannot be mistaken for a build
/// where the upload itself is broken.
class NoFileAccess implements FileAccess {
  const NoFileAccess();

  @override
  Future<PickedFile?> pick({List<String>? extensions}) async {
    throw const FileAccessUnavailable(
      'This build cannot open a file browser, so a file cannot be chosen '
      'here yet.',
    );
  }

  @override
  Future<String?> save({
    required String suggestedName,
    required Uint8List bytes,
  }) async {
    throw const FileAccessUnavailable(
      'This build cannot open a file browser, so the scan cannot be saved '
      'here yet.',
    );
  }
}
