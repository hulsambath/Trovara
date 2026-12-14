import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trovara/core/storage/google_drive_auth_storage.dart';
import 'package:trovara/core/storage/secure_key_value_store.dart';

import '../test_support.dart';

class _InMemorySecureStore implements SecureKeyValueStore {
  final Map<String, String> data = {};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);
}

void main() {
  group('GoogleDriveAuthStorage', () {
    patrolTest('persists Drive account fields in secure store, not SharedPreferences', ($) async {
      // ignore: invalid_use_of_visible_for_testing_member - intended test-only mock setup
      SharedPreferences.setMockInitialValues({});
      final secureStore = _InMemorySecureStore();

      await GoogleDriveSignedInStorage(secureStore: secureStore).write(true);
      await GoogleDriveAccountEmailStorage(secureStore: secureStore).write('alice@example.com');
      await GoogleDriveAccountIdStorage(secureStore: secureStore).write('sub-123');
      await GoogleDriveAccountNameStorage(secureStore: secureStore).write('Alice');
      await GoogleDriveAccountPhotoUrlStorage(secureStore: secureStore).write('https://example.com/a.png');

      expect(await GoogleDriveSignedInStorage(secureStore: secureStore).read(), isTrue);
      expect(await GoogleDriveAccountEmailStorage(secureStore: secureStore).read(), 'alice@example.com');
      expect(await GoogleDriveAccountIdStorage(secureStore: secureStore).read(), 'sub-123');
      expect(await GoogleDriveAccountNameStorage(secureStore: secureStore).read(), 'Alice');
      expect(await GoogleDriveAccountPhotoUrlStorage(secureStore: secureStore).read(), 'https://example.com/a.png');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), isEmpty);
    });

    patrolTest('migrates legacy SharedPreferences entries to secure store and removes plaintext', ($) async {
      // ignore: invalid_use_of_visible_for_testing_member - intended test-only mock setup
      SharedPreferences.setMockInitialValues({
        'GoogleDriveSignedInStorage': jsonEncode({'data': true}),
        'GoogleDriveAccountEmailStorage': jsonEncode({'data': 'legacy@example.com'}),
        'GoogleDriveAccountIdStorage': jsonEncode({'data': 'legacy-id'}),
      });
      final secureStore = _InMemorySecureStore();

      expect(await GoogleDriveSignedInStorage(secureStore: secureStore).read(), isTrue);
      expect(await GoogleDriveAccountEmailStorage(secureStore: secureStore).read(), 'legacy@example.com');
      expect(await GoogleDriveAccountIdStorage(secureStore: secureStore).read(), 'legacy-id');

      expect(secureStore.data.containsKey('GoogleDriveSignedInStorage'), isTrue);
      expect(secureStore.data.containsKey('GoogleDriveAccountEmailStorage'), isTrue);
      expect(secureStore.data.containsKey('GoogleDriveAccountIdStorage'), isTrue);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('GoogleDriveSignedInStorage'), isNull);
      expect(prefs.getString('GoogleDriveAccountEmailStorage'), isNull);
      expect(prefs.getString('GoogleDriveAccountIdStorage'), isNull);
    });
  });
}
