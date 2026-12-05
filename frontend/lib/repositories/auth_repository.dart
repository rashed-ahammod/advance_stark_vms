import 'package:dio/dio.dart';

import '../models/auth.dart';
import '../network/auth_api.dart';
import 'api_exception.dart';
import 'error_mapper.dart';

/// Signing in, and checking a stored token is still good.
class AuthRepository {
  const AuthRepository(this._api);

  final AuthApi _api;

  /// A `401` here means the username or password was wrong, not that a session
  /// ended - the client sends no token on this call, and the backend answers
  /// the same way for an unknown user as for a wrong password, so neither the
  /// message nor this code can tell which it was.
  Future<LoginResponse> login(String username, String password) async {
    try {
      return await _api.login(
        LoginRequest(username: username, password: password),
      );
    } on DioException catch (error) {
      final mapped = mapDioError(error, subject: 'sign-in');
      if (mapped.isUnauthorized) {
        throw const ApiException(
          message: 'That username and password do not match.',
          statusCode: 401,
        );
      }
      throw mapped;
    }
  }

  /// Who the current token belongs to. Used on startup to tell a token that is
  /// merely old from one the server no longer accepts.
  Future<AppUser> me() async {
    try {
      return await _api.me();
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'session');
    }
  }
}
