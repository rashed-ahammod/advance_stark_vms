import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';

import '../models/auth.dart';

/// Keeps the signed-in session on disk, so closing the app does not sign
/// anybody out.
///
/// Three things are stored: the token, the user it belongs to, and the instant
/// it expires. The password is never written here, and the token is never
/// logged. `expiresIn` arrives from the server as a number of seconds, and is
/// turned into an instant **once, on receipt** - a duration written to disk
/// would still look fresh a week later.
///
/// The session lives in memory and is hydrated from the box once, on
/// construction; the box is a write-behind cache. So a reader never sees a
/// half-applied change while Hive flushes, which matters because the Dio error
/// interceptor clears the session from inside an error handler and
/// `AuthNotifier` has to see it gone immediately.
class SessionStore extends ChangeNotifier {
  SessionStore(this._box) {
    _token = _readString(_tokenKey);
    _user = _readUser();
    final expiresAt = _box.get(_expiresAtKey);
    _expiresAt = expiresAt is int ? expiresAt : null;
  }

  final Box<dynamic> _box;

  static const String boxName = 'stark_vms_session';
  static const String _tokenKey = 'auth_token';
  static const String _userKey = 'auth_user';
  static const String _expiresAtKey = 'auth_expires_at';

  String? _token;
  AppUser? _user;
  int? _expiresAt;

  String? _readString(String key) {
    final raw = _box.get(key);
    return (raw is String && raw.isNotEmpty) ? raw : null;
  }

  AppUser? _readUser() {
    final raw = _readString(_userKey);
    if (raw == null) {
      return null;
    }
    try {
      return AppUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      // A box written by an older version of the app is not worth crashing
      // over; the user simply signs in again.
      return null;
    }
  }

  /// The bearer token, or null when signed out **or** past its expiry.
  ///
  /// Expiry is checked here rather than by letting the server answer `401`,
  /// so an obviously dead token never costs a round trip and never shows the
  /// user a flash of a signed-in shell.
  String? get token => isExpired ? null : _token;

  bool get isExpired {
    final expiresAt = _expiresAt;
    if (expiresAt == null) {
      return false;
    }
    return DateTime.now().millisecondsSinceEpoch >= expiresAt;
  }

  /// The cached user, so the shell can be drawn before `/auth/me` confirms it.
  AppUser? get user => _user;

  /// When the token dies, for a UI that wants to warn in advance.
  DateTime? get expiresAt => _expiresAt == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(_expiresAt!);

  Future<void> save({
    required String token,
    required AppUser user,
    int? expiresInSeconds,
  }) async {
    _token = token;
    _user = user;
    _expiresAt = expiresInSeconds == null
        ? null
        : DateTime.now()
              .add(Duration(seconds: expiresInSeconds))
              .millisecondsSinceEpoch;
    notifyListeners();

    await _box.putAll(<String, dynamic>{
      _tokenKey: token,
      _userKey: jsonEncode(user.toJson()),
    });
    if (_expiresAt == null) {
      await _box.delete(_expiresAtKey);
    } else {
      await _box.put(_expiresAtKey, _expiresAt);
    }
  }

  /// Caches a refreshed user without touching the token.
  ///
  /// Does nothing when the stored copy is already identical, which is the
  /// usual case on start-up: `/auth/me` answers with what is already on disk,
  /// and there is no reason to write it again or wake any listener.
  Future<void> updateUser(AppUser user) async {
    final encoded = jsonEncode(user.toJson());
    if (_box.get(_userKey) == encoded) {
      _user = user;
      return;
    }
    _user = user;
    notifyListeners();
    await _box.put(_userKey, encoded);
  }

  Future<void> clear() async {
    _token = null;
    _user = null;
    _expiresAt = null;
    // Listeners must see the session gone before the flush finishes.
    notifyListeners();
    await _box.deleteAll(<String>[_tokenKey, _userKey, _expiresAtKey]);
  }
}
