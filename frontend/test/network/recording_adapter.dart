import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// A stand-in for the network: it records what the client asked for and
/// answers with whatever the test hands it.
///
/// This is how the request itself gets tested - the headers the interceptor
/// attached, the query parameters that survived, the form parts of an upload -
/// rather than only the model that comes back out.
class RecordingAdapter implements HttpClientAdapter {
  RecordingAdapter(this._responder);

  /// Answers with `200 {}` and nothing else, for a test that only cares what
  /// was sent.
  RecordingAdapter.emptyJson() : _responder = ((_) => jsonResponse('{}'));

  final ResponseBody Function(RequestOptions options) _responder;

  final List<RequestOptions> requests = <RequestOptions>[];

  RequestOptions get lastRequest => requests.last;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return _responder(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonResponse(String body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    body,
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

ResponseBody emptyResponse({int statusCode = 204}) {
  return ResponseBody.fromBytes(Uint8List(0), statusCode, headers: {});
}

ResponseBody bytesResponse(
  List<int> bytes, {
  int statusCode = 200,
  String contentType = 'application/octet-stream',
  String? contentDisposition,
}) {
  return ResponseBody.fromBytes(
    Uint8List.fromList(bytes),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [contentType],
      if (contentDisposition != null)
        'content-disposition': [contentDisposition],
    },
  );
}

/// The query string as it would go out, with nulls already dropped.
Map<String, dynamic> queryOf(RequestOptions options) => options.queryParameters;

/// The form parts of a multipart request.
Map<String, String> fieldsOf(RequestOptions options) {
  final data = options.data as FormData;
  return {for (final entry in data.fields) entry.key: entry.value};
}

List<String> filePartsOf(RequestOptions options) {
  final data = options.data as FormData;
  return data.files.map((entry) => entry.key).toList();
}

/// The JSON body as a map.
Map<String, dynamic> bodyOf(RequestOptions options) {
  final data = options.data;
  if (data is Map<String, dynamic>) {
    return data;
  }
  return jsonDecode(jsonEncode(data)) as Map<String, dynamic>;
}
