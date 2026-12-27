import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trovara/core/services/auth/google_drive_service.dart';
import 'package:trovara/core/storage/secure_key_value_store.dart';

import '../../test_support.dart';

class _InMemorySecureStore implements SecureKeyValueStore {
  final Map<String, String> _data = {};
  @override
  Future<String?> read(String key) async => _data[key];
  @override
  Future<void> write(String key, String value) async => _data[key] = value;
  @override
  Future<void> delete(String key) async => _data.remove(key);
}

class _FakeGoogleSignInAccount extends Fake implements GoogleSignInAccount {
  _FakeGoogleSignInAccount({required this.id, required this.email, this.tokenProvider});

  @override
  final String id;

  @override
  final String email;

  @override
  String? get displayName => 'Test User';

  @override
  String? get photoUrl => null;

  final String Function()? tokenProvider;
  String get token => tokenProvider?.call() ?? 'token-1';

  @override
  Future<Map<String, String>> get authHeaders async => {'Authorization': 'Bearer $token'};
}

class _FakeGoogleSignIn extends Fake implements GoogleSignIn {
  _FakeGoogleSignIn(this._account);

  final _FakeGoogleSignInAccount _account;
  GoogleSignInAccount? _current;

  @override
  GoogleSignInAccount? get currentUser => _current;

  @override
  Future<GoogleSignInAccount?> signInSilently({bool suppressErrors = true, bool reAuthenticate = false}) async {
    _current = _account;
    return _current;
  }

  @override
  Future<GoogleSignInAccount?> signIn() async {
    _current = _account;
    return _current;
  }

  @override
  Future<GoogleSignInAccount?> disconnect() async {
    _current = null;
    return null;
  }
}

class _RecordingHttpClient extends http.BaseClient {
  final List<Map<String, String>> recordedHeaders = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    recordedHeaders.add(Map<String, String>.from(request.headers));
    return http.StreamedResponse(const Stream.empty(), 200);
  }
}

// Patrol runs these host tests outside the analyzer's conventional test/ directory.
// ignore: invalid_use_of_visible_for_testing_member
http.Client _clientFor(GoogleDriveService service) => service.authClientForTest!;

void main() {
  group('GoogleDriveService auth header refresh', () {
    patrolTest('fetches fresh authHeaders on each request instead of caching stale headers', ($) async {
      // ignore: invalid_use_of_visible_for_testing_member - intended test-only mock setup
      SharedPreferences.setMockInitialValues({});
      var token = 'token-1';
      final account = _FakeGoogleSignInAccount(id: 'u1', email: 'u1@example.com', tokenProvider: () => token);
      final fakeSignIn = _FakeGoogleSignIn(account);
      final recordingClient = _RecordingHttpClient();
      final driveService = GoogleDriveService(
        googleSignIn: fakeSignIn,
        httpClient: recordingClient,
        secureStore: _InMemorySecureStore(),
      );

      await driveService.signIn();
      await driveService.ensureAuthenticatedDriveApi();

      final client = _clientFor(driveService);
      await client.get(Uri.parse('https://www.googleapis.com/drive/v3/files'));

      token = 'token-2-refreshed';
      await driveService.ensureAuthenticatedDriveApi();
      await client.get(Uri.parse('https://www.googleapis.com/drive/v3/files'));

      expect(recordingClient.recordedHeaders, hasLength(2));
      expect(recordingClient.recordedHeaders[0]['Authorization'], 'Bearer token-1');
      expect(recordingClient.recordedHeaders[1]['Authorization'], 'Bearer token-2-refreshed');
    });

    patrolTest('a pending Drive client cannot send with a different account', ($) async {
      // ignore: invalid_use_of_visible_for_testing_member - Patrol runs host tests outside test/.
      SharedPreferences.setMockInitialValues({});
      final signIn = _FakeGoogleSignIn(_FakeGoogleSignInAccount(id: 'a', email: 'a@example.com'));
      final httpClient = _RecordingHttpClient();
      final service = GoogleDriveService(
        googleSignIn: signIn,
        httpClient: httpClient,
        secureStore: _InMemorySecureStore(),
      );
      await service.signIn();
      final original = _clientFor(service);
      signIn._current = _FakeGoogleSignInAccount(id: 'b', email: 'b@example.com');
      final uri = Uri.parse('https://www.googleapis.com/drive/v3/files');
      await expectLater(original.get(uri), throwsStateError);
      expect(httpClient.recordedHeaders, isEmpty);
      await service.ensureAuthenticatedDriveApi();
      await _clientFor(service).get(uri);
      expect(httpClient.recordedHeaders, hasLength(1));
    });
  });
}
