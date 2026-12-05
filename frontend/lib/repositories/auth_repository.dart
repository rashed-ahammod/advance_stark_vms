import 'package:dio/dio.dart';

import '../models/auth.dart';
import '../network/auth_api.dart';
import 'api_exception.dart';
import 'error_mapper.dart';

/// Signing in, opening an account, and checking a stored token is still good.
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

  /// Opens an account, and comes back with the session it was given.
  ///
  /// A taken username arrives as a `409` carrying one sentence and no field
  /// map, because on the server it is a conflict like any other. Here it is
  /// pinned to the `username` field, since that is the field the reader has to
  /// change and the form has somewhere to put it - a conflict shown above the
  /// form would make them hunt for which of three boxes was wrong.
  Future<LoginResponse> register({
    required String username,
    required String password,
    required String fullName,
  }) async {
    try {
      return await _api.register(
        RegisterRequest(
          username: username,
          password: password,
          fullName: fullName,
        ),
      );
    } on DioException catch (error) {
      final mapped = mapDioError(error, subject: 'sign-up');
      if (mapped.isConflict && !mapped.hasFieldErrors) {
        throw ApiException(
          message: mapped.message,
          statusCode: mapped.statusCode,
          fieldErrors: {'username': mapped.message},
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
