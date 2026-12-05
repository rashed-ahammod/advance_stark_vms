import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Bytes that came back with a name: a document scan, a photo, a CSV export.
///
/// The name matters because it is the backend's, not the client's - an export
/// is called `vehicles-2026-12-05.csv` because the server dated it, and a
/// scan keeps the name it was uploaded under.
class DownloadedFile {
  const DownloadedFile({
    required this.bytes,
    required this.fileName,
    required this.contentType,
  });

  final Uint8List bytes;
  final String fileName;
  final String contentType;

  int get sizeBytes => bytes.length;

  /// Reads one out of a response, taking the name from
  /// `Content-Disposition` and falling back to [fallbackName] when the header
  /// is absent or unparseable.
  factory DownloadedFile.fromResponse(
    Response<dynamic> response,
    List<int> bytes, {
    required String fallbackName,
  }) {
    final disposition = response.headers.value('content-disposition');
    return DownloadedFile(
      bytes: Uint8List.fromList(bytes),
      fileName: fileNameFrom(disposition) ?? fallbackName,
      contentType:
          response.headers.value('content-type') ?? 'application/octet-stream',
    );
  }
}

/// Pulls the file name out of a `Content-Disposition` header.
///
/// Handles both the quoted form the backend sends - `attachment;
/// filename="vehicles-2026-12-05.csv"` - and the bare form, and prefers
/// `filename*` when it is there, since that is the one carrying a name with
/// non-ASCII characters in it.
String? fileNameFrom(String? disposition) {
  if (disposition == null || disposition.isEmpty) {
    return null;
  }

  final extended = RegExp(
    r"filename\*\s*=\s*([^']*)'[^']*'([^;]+)",
    caseSensitive: false,
  ).firstMatch(disposition);
  if (extended != null) {
    final decoded = Uri.decodeComponent(extended.group(2)!.trim());
    if (decoded.isNotEmpty) {
      return decoded;
    }
  }

  final plain = RegExp(
    r'filename\s*=\s*("([^"]*)"|([^;]+))',
    caseSensitive: false,
  ).firstMatch(disposition);
  final name = (plain?.group(2) ?? plain?.group(3))?.trim();
  return (name == null || name.isEmpty) ? null : name;
}
