import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

import '../models/auth.dart';

part 'auth_api.g.dart';

/// Signing in, and asking who the current token belongs to.
///
/// There are no roles and no refresh token: a token is good until it expires,
/// and `/auth/me` is how a stored token is checked on startup without guessing
/// from its payload.
@RestApi()
abstract class AuthApi {
  factory AuthApi(Dio dio, {String? baseUrl}) = _AuthApi;

  @POST('/auth/login')
  Future<LoginResponse> login(@Body() LoginRequest request);

  @GET('/auth/me')
  Future<AppUser> me();
}
