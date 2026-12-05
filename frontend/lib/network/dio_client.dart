import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config/api_config.dart';

/// The two endpoints that carry credentials instead of a token.
///
/// Neither sends an `Authorization` header - there may be a stale one stored,
/// and offering it to an endpoint that does not read it is noise at best. And
/// a `401` from either means "wrong password", not "your session is over", so
/// it must not clear a session that may be perfectly good.
const List<String> _credentialPaths = ['/auth/login', '/auth/register'];

bool _isCredentialRequest(RequestOptions options) =>
    _credentialPaths.any(options.path.contains);

bool _isAuthRequest(RequestOptions options) => options.path.contains('/auth/');

/// Endpoints that answer with bytes rather than JSON: photos, document scans
/// and CSV exports. Their bodies are never logged - a megabyte of binary in
/// the console drowns everything else and tells you nothing.
bool _isBinaryRequest(RequestOptions options) {
  final path = options.path;
  return path.endsWith('/photo') ||
      path.endsWith('/file') ||
      path.startsWith('/export/');
}

/// Builds the shared [Dio].
///
/// [readToken] is called on every request rather than once at construction, so
/// a token refreshed mid-session is picked up without rebuilding the client.
/// [onUnauthorized] fires when the server rejects a token, which is the single
/// place the session is cleared - no call site handles a dead session itself.
Dio createDioClient({
  required String? Function() readToken,
  required void Function() onUnauthorized,
}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: ApiConfig.baseUrl,
      connectTimeout: ApiConfig.connectTimeout,
      receiveTimeout: ApiConfig.receiveTimeout,
      sendTimeout: ApiConfig.sendTimeout,
      headers: const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      // A 4xx must reach the repositories as a DioException carrying the
      // error envelope, which is how the field-level messages get to a form.
      validateStatus: (status) => status != null && status >= 200 && status < 300,
    ),
  );

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        if (!_isCredentialRequest(options)) {
          final token = readToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
        }
        handler.next(options);
      },
      onError: (error, handler) {
        if (error.response?.statusCode == 401 &&
            !_isCredentialRequest(error.requestOptions)) {
          onUnauthorized();
        }
        handler.next(error);
      },
    ),
  );

  if (kDebugMode) {
    dio.interceptors.add(_RedactingLogInterceptor());
  }

  return dio;
}

/// Debug logging that cannot leak a credential.
///
/// Dio's own `LogInterceptor` prints request headers, which would dump
/// `Authorization: Bearer ...` on every call, the password on the way in and
/// the token on the way back. This prints method, path and status for
/// everything, and bodies only where there is nothing secret or enormous in
/// them.
class _RedactingLogInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    debugPrint('[DIO] --> ${options.method} ${options.path}');
    if (!_isAuthRequest(options) &&
        !_isBinaryRequest(options) &&
        options.data != null) {
      debugPrint('[DIO]     body: ${options.data}');
    }
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    final options = response.requestOptions;
    debugPrint(
      '[DIO] <-- ${response.statusCode} ${options.method} ${options.path}',
    );
    if (!_isAuthRequest(options) &&
        !_isBinaryRequest(options) &&
        response.data != null) {
      debugPrint('[DIO]     body: ${response.data}');
    }
    handler.next(response);
  }

  @override
  void onError(DioException error, ErrorInterceptorHandler handler) {
    final options = error.requestOptions;
    debugPrint(
      '[DIO] <-- ERROR ${error.response?.statusCode ?? error.type} '
      '${options.method} ${options.path}',
    );
    // An error envelope carries no credentials and is the most useful thing on
    // screen while debugging - including on a binary endpoint, where a refused
    // export answers with JSON rather than a file.
    if (error.response?.data != null) {
      debugPrint('[DIO]     error: ${error.response?.data}');
    }
    handler.next(error);
  }
}
