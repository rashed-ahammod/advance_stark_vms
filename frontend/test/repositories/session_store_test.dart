import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:stark_vms_app/models/auth.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';

import '../hive_fixture.dart';

const _user = AppUser(id: 1, username: 'admin', fullName: 'Fleet Admin');

void main() {
  late HiveFixture hive;
  late Box<dynamic> box;

  setUp(() async {
    hive = await HiveFixture.create();
    box = await hive.open(SessionStore.boxName);
  });

  tearDown(() async {
    await hive.dispose();
  });

  group('SessionStore', () {
    test('starts empty when nothing was ever stored', () {
      final store = SessionStore(box);

      expect(store.token, isNull);
      expect(store.user, isNull);
      expect(store.isExpired, isFalse);
    });

    test('a saved session survives a restart', () async {
      await SessionStore(box).save(
        token: 'token-abc',
        user: _user,
        expiresInSeconds: 3600,
      );

      // The box is closed and reopened, so this reads from disk rather than
      // from an object that never lost the value.
      final reopened = SessionStore(await hive.reopen(SessionStore.boxName));

      expect(reopened.token, 'token-abc');
      expect(reopened.user!.username, 'admin');
      expect(reopened.user!.displayName, 'Fleet Admin');
    });

    test('an expired token reads as no token at all', () async {
      final store = SessionStore(box);

      await store.save(token: 'token-abc', user: _user, expiresInSeconds: -1);

      expect(store.isExpired, isTrue);
      // The point: nothing has to ask the server to find this out, and the
      // shell is never drawn for a session that is already over.
      expect(store.token, isNull);
      expect(store.user, isNotNull);
    });

    test('a token with no expiry is not treated as expired', () async {
      final store = SessionStore(box);

      await store.save(token: 'token-abc', user: _user);

      expect(store.isExpired, isFalse);
      expect(store.token, 'token-abc');
      expect(store.expiresAt, isNull);
    });

    test('saving without an expiry clears the one stored before', () async {
      final store = SessionStore(box);
      await store.save(token: 'a', user: _user, expiresInSeconds: -1);
      expect(store.token, isNull);

      await store.save(token: 'b', user: _user);

      expect(store.token, 'b');
      expect(store.expiresAt, isNull);
    });

    test('listeners hear about a save and a clear', () async {
      final store = SessionStore(box);
      var notifications = 0;
      store.addListener(() => notifications++);

      await store.save(token: 'token-abc', user: _user);
      expect(notifications, 1);

      await store.clear();
      expect(notifications, 2);
    });

    test('a listener sees the session already gone when clear notifies',
        () async {
      // This is why the store keeps the session in memory: the Dio
      // interceptor clears it from inside an error handler, and the listener
      // must not read a token that is only still there because Hive has not
      // flushed yet.
      final store = SessionStore(box);
      await store.save(token: 'token-abc', user: _user);

      String? tokenSeenByListener = 'not called';
      store.addListener(() => tokenSeenByListener = store.token);

      await store.clear();

      expect(tokenSeenByListener, isNull);
    });

    test('clearing takes the session off disk too', () async {
      await SessionStore(box).save(token: 'token-abc', user: _user);
      await SessionStore(box).clear();

      final reopened = SessionStore(await hive.reopen(SessionStore.boxName));

      expect(reopened.token, isNull);
      expect(reopened.user, isNull);
    });

    test('a refreshed user is stored without touching the token', () async {
      final store = SessionStore(box);
      await store.save(token: 'token-abc', user: _user, expiresInSeconds: 3600);

      await store.updateUser(
        const AppUser(id: 1, username: 'admin', fullName: 'Fleet Manager'),
      );

      expect(store.token, 'token-abc');
      expect(store.user!.displayName, 'Fleet Manager');
    });

    test('an unchanged user wakes nobody and writes nothing', () async {
      final store = SessionStore(box);
      await store.save(token: 'token-abc', user: _user);
      var notifications = 0;
      store.addListener(() => notifications++);

      await store.updateUser(_user);

      // The usual case at start-up: /auth/me answers with what is already on
      // disk, and rebuilding the app over it would be pure waste.
      expect(notifications, 0);
    });

    test('a user the app can no longer read is ignored, not fatal', () async {
      await box.put('auth_token', 'token-abc');
      await box.put('auth_user', 'this is not json');

      final store = SessionStore(box);

      expect(store.token, 'token-abc');
      expect(store.user, isNull);
    });

    test('a password is never written anywhere in the box', () async {
      await SessionStore(box).save(
        token: 'token-abc',
        user: _user,
        expiresInSeconds: 3600,
      );

      final stored = box.toMap().values.join(' ');

      expect(stored, contains('token-abc'));
      expect(stored.toLowerCase(), isNot(contains('password')));
    });
  });

  group('PrefsStore', () {
    test('follows the system until somebody chooses', () async {
      final prefs = PrefsStore(await hive.open(PrefsStore.boxName));

      expect(prefs.themeMode, ThemeMode.system);
    });

    test('a chosen theme survives a restart', () async {
      final box = await hive.open(PrefsStore.boxName);
      await PrefsStore(box).setThemeMode(ThemeMode.dark);

      final reopened = PrefsStore(await hive.reopen(PrefsStore.boxName));

      expect(reopened.themeMode, ThemeMode.dark);
    });

    test('a value it does not understand falls back to the system', () async {
      final box = await hive.open(PrefsStore.boxName);
      await box.put('theme_mode', 'solarized');

      expect(PrefsStore(box).themeMode, ThemeMode.system);
    });
  });
}
