import 'dart:convert';

import 'package:dio/dio.dart';

import '../config/api_config.dart';
import '../models/api_error.dart';
import 'api_exception.dart';

/// Turns a [DioException] into an [ApiException].
///
/// [subject] names what was being worked on - 'vehicle', 'driver', 'document'
/// - and is used only in the last-resort messages, for a failure that carried
/// no body of its own. The backend's own message is always preferred: it knows
/// which field clashed and what the odometer currently reads, and the client
/// does not.
ApiException mapDioError(DioException error, {String subject = 'record'}) {
  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return const ApiException(
        message: 'The server took too long to answer. '
            'Check that it is running, then try again.',
        isNetworkError: true,
      );
    case DioExceptionType.connectionError:
      return const ApiException(
        message: 'Cannot reach the server at ${ApiConfig.baseUrl}.',
        isNetworkError: true,
      );
    case DioExceptionType.cancel:
      return const ApiException(message: 'The request was cancelled.');
    case DioExceptionType.badCertificate:
      return const ApiException(
        message: "The server's security certificate was rejected.",
        isNetworkError: true,
      );
    case DioExceptionType.unknown:
      return ApiException(
        message: error.error?.toString().isNotEmpty == true
            ? 'Something went wrong talking to the server: ${error.error}'
            : 'Something went wrong talking to the server.',
        isNetworkError: true,
      );
    case DioExceptionType.badResponse:
      return _mapResponse(error.response, subject);
  }
}

ApiException _mapResponse(Response<dynamic>? response, String subject) {
  final statusCode = response?.statusCode;
  final envelope = _readEnvelope(response?.data);

  if (envelope != null) {
    return ApiException(
      message: envelope.message,
      statusCode: envelope.status ?? statusCode,
      fieldErrors: envelope.errors,
    );
  }

  return switch (statusCode) {
    400 => const ApiException(
      message: 'Check the details and try again.',
      statusCode: 400,
    ),
    401 => const ApiException(
      message: 'Your session has ended. Please sign in again.',
      statusCode: 401,
    ),
    404 => ApiException(
      message: 'That $subject no longer exists.',
      statusCode: 404,
    ),
    409 => ApiException(
      message: 'That $subject conflicts with one already on file.',
      statusCode: 409,
    ),
    413 => const ApiException(
      message: 'That file is larger than the server accepts.',
      statusCode: 413,
    ),
    _ when (statusCode ?? 0) >= 500 => ApiException(
      message: 'The server ran into a problem. Please try again.',
      statusCode: statusCode,
    ),
    _ => ApiException(
      message: 'The server refused the request (HTTP ${statusCode ?? '?'}).',
      statusCode: statusCode,
    ),
  };
}

/// Reads the error envelope, wherever it is hiding.
///
/// Most failures arrive as a decoded JSON map. Two do not: a request that
/// asked for bytes - a photo, a document scan, a CSV export - gets its
/// *failure* as JSON too, but Dio has already handed it over as raw bytes
/// because that is what the request asked for. A refused export is exactly
/// that case, and its message ("this export would contain 12000 rows...") is
/// the only thing that tells the user what to do, so it must not be lost.
ApiError? _readEnvelope(Object? data) {
  final map = switch (data) {
    Map<String, dynamic> map => map,
    String text => _decode(text),
    List<int> bytes => _decode(_utf8OrNull(bytes)),
    _ => null,
  };
  if (map == null) {
    return null;
  }
  try {
    return ApiError.fromJson(map);
  } on Object {
    // A map with no usable message is no better than no body at all.
    final message = map['message'];
    if (message is String && message.trim().isNotEmpty) {
      return ApiError(
        message: message.trim(),
        status: map['status'] is int ? map['status'] as int : null,
      );
    }
    return null;
  }
}

Map<String, dynamic>? _decode(String? text) {
  if (text == null || text.trim().isEmpty) {
    return null;
  }
  try {
    final decoded = jsonDecode(text);
    return decoded is Map<String, dynamic> ? decoded : null;
  } on FormatException {
    return null;
  }
}

String? _utf8OrNull(List<int> bytes) {
  if (bytes.isEmpty) {
    return null;
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return null;
  }
}
