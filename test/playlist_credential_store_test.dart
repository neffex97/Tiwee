import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/data/datasources/playlist_credential_store.dart';
import 'package:tiwee/domain/entities/playlist_credentials.dart';

class _FakeFlutterSecureStorage extends Fake implements FlutterSecureStorage {
  final Map<String, String> values = <String, String>{};
  bool throwOnRead = false;
  bool throwOnWrite = false;
  bool throwOnDelete = false;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (throwOnRead) {
      throw PlatformException(code: 'read_failed');
    }
    return values[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (throwOnWrite) {
      throw PlatformException(code: 'write_failed');
    }
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (throwOnDelete) {
      throw PlatformException(code: 'delete_failed');
    }
    values.remove(key);
  }
}

void main() {
  group('SecurePlaylistCredentialStore', () {
    test('round-trips credentials under playlist_login_<id>', () async {
      final fakeStorage = _FakeFlutterSecureStorage();
      final store = SecurePlaylistCredentialStore(storage: fakeStorage);
      const creds = PlaylistCredentials(
        username: 'alice',
        password: 'p@ss:w/rd#&+ %ü',
      );

      await store.write('pl_1', creds);
      expect(fakeStorage.values.containsKey('playlist_login_pl_1'), isTrue);
      expect(await store.read('pl_1'), creds);

      await store.delete('pl_1');
      expect(await store.read('pl_1'), isNull);
    });

    test('returns null for missing or corrupt values', () async {
      final fakeStorage = _FakeFlutterSecureStorage();
      final store = SecurePlaylistCredentialStore(storage: fakeStorage);

      expect(await store.read('missing'), isNull);

      fakeStorage.values['playlist_login_bad1'] = 'not-json';
      expect(await store.read('bad1'), isNull);

      fakeStorage.values['playlist_login_bad2'] = '{"username": 123}';
      expect(await store.read('bad2'), isNull);

      fakeStorage.values['playlist_login_bad3'] = '["list"]';
      expect(await store.read('bad3'), isNull);
    });

    test('read returns null when platform throws', () async {
      final fakeStorage = _FakeFlutterSecureStorage()..throwOnRead = true;
      final store = SecurePlaylistCredentialStore(storage: fakeStorage);

      expect(await store.read('pl_1'), isNull);
    });

    test('write throws StateError when platform throws', () async {
      final fakeStorage = _FakeFlutterSecureStorage()..throwOnWrite = true;
      final store = SecurePlaylistCredentialStore(storage: fakeStorage);

      await expectLater(
        () => store.write(
          'pl_1',
          const PlaylistCredentials(username: 'u', password: 'p'),
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'Could not save the login securely.',
          ),
        ),
      );
    });

    test(
        'delete succeeds for missing key and throws StateError when platform throws',
        () async {
      final fakeStorage = _FakeFlutterSecureStorage();
      final store = SecurePlaylistCredentialStore(storage: fakeStorage);

      await store.delete('never_existed');

      fakeStorage.throwOnDelete = true;
      await expectLater(
        () => store.delete('pl_1'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'Could not remove the saved login.',
          ),
        ),
      );
    });
  });

  group('InMemoryPlaylistCredentialStore', () {
    test('round-trips credentials and deletes missing keys cleanly', () async {
      final store = InMemoryPlaylistCredentialStore();
      const creds = PlaylistCredentials(username: 'bob', password: '');

      await store.write('p1', creds);
      expect(await store.read('p1'), creds);

      await store.delete('p1');
      expect(await store.read('p1'), isNull);

      await store.delete('missing');
    });

    test('supports failWrites, persistBeforeFailing, and failDeletes',
        () async {
      final store = InMemoryPlaylistCredentialStore();
      const creds = PlaylistCredentials(username: 'bob', password: 'pw');

      store.failWrites = true;
      await expectLater(
        () => store.write('p1', creds),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'Could not save the login securely.',
          ),
        ),
      );
      expect(await store.read('p1'), isNull);

      store.persistBeforeFailing = true;
      await expectLater(
        () => store.write('p1', creds),
        throwsA(isA<StateError>()),
      );
      expect(await store.read('p1'), creds);

      store.failDeletes = true;
      await expectLater(
        () => store.delete('p1'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'Could not remove the saved login.',
          ),
        ),
      );
    });
  });
}
