import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

import '../models/auth.dart';

part 'auth_api.g.dart';

/// Signing in, opening an account, and asking who the current token belongs to.
///
/// There are no roles and no refresh token: a token is good until it expires,
/// and `/auth/me` is how a stored token is checked on startup without guessing
/// from its payload. Registration lives here too, because what it answers with
/// is a session.
@RestApi()
abstract class AuthApi {
  factory AuthApi(Dio dio, {String? baseUrl}) = _AuthApi;

  @POST('/auth/login')
  Future<LoginResponse> login(@Body() LoginRequest request);

  /// Opens an account and answers exactly as a login does, so the caller has
  /// a session without a second round trip.
  @POST('/auth/register')
  Future<LoginResponse> register(@Body() RegisterRequest request);

  @GET('/auth/me')
  Future<AppUser> me();
}
