import 'package:json_annotation/json_annotation.dart';

part 'auth.g.dart';

/// The signed-in user. There are no roles in this system: a user either holds a
/// valid token or does not.
@JsonSerializable()
class AppUser {
  const AppUser({required this.id, required this.username, this.fullName});

  final int id;
  final String username;
  final String? fullName;

  /// What to greet them by.
  String get displayName =>
      (fullName == null || fullName!.trim().isEmpty) ? username : fullName!;

  factory AppUser.fromJson(Map<String, dynamic> json) =>
      _$AppUserFromJson(json);

  Map<String, dynamic> toJson() => _$AppUserToJson(this);
}

/// What `POST /api/auth/login` answers with.
///
/// `expiresIn` is seconds, counted from the moment the backend issued the
/// token. The session store turns it into an instant once, on receipt, because
/// a duration stored on disk would still look fresh after a week.
@JsonSerializable()
class LoginResponse {
  const LoginResponse({
    required this.token,
    required this.tokenType,
    required this.expiresIn,
    required this.user,
  });

  final String token;
  final String tokenType;
  final int expiresIn;
  final AppUser user;

  factory LoginResponse.fromJson(Map<String, dynamic> json) =>
      _$LoginResponseFromJson(json);

  Map<String, dynamic> toJson() => _$LoginResponseToJson(this);
}

/// The login body. A record on the backend, so it is a model here too rather
/// than two loose query parameters.
@JsonSerializable()
class LoginRequest {
  const LoginRequest({required this.username, required this.password});

  final String username;
  final String password;

  factory LoginRequest.fromJson(Map<String, dynamic> json) =>
      _$LoginRequestFromJson(json);

  Map<String, dynamic> toJson() => _$LoginRequestToJson(this);
}
