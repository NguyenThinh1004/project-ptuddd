import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/providers/auth_provider.dart';
import 'package:mobile/services/api_service.dart';
import 'package:mobile/services/supabase_sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeCloudGateway implements SupabaseCloudGateway {
  _FakeCloudGateway({
    this.available = true,
    this.userId = '11111111-2222-3333-4444-555555555555',
  });

  final bool available;
  final String? userId;
  final List<String> uploadedPaths = [];
  String? uploadedBucket;

  @override
  bool get isAvailable => available;

  @override
  String? get currentUserId => userId;

  @override
  Future<List<Map<String, dynamic>>> fetchRows(
    String table,
    String userId,
  ) async =>
      const [];

  @override
  Future<Map<String, dynamic>> upsertRow(
    String table,
    Map<String, dynamic> payload, {
    String? onConflict,
  }) async =>
      payload;

  @override
  Future<String> uploadFile({
    required String bucket,
    required String objectPath,
    required Uint8List bytes,
  }) async {
    uploadedBucket = bucket;
    uploadedPaths.add(objectPath);
    return objectPath;
  }
}

class _FakeSupabaseAuthGateway implements SupabaseAuthGateway {
  final StreamController<AuthSession?> _controller =
      StreamController<AuthSession?>.broadcast();
  bool signedOut = false;
  bool googleSignInCalled = false;

  @override
  bool get isAvailable => true;

  @override
  AuthSession? get currentSession => null;

  @override
  Stream<AuthSession?> get onAuthStateChanged => _controller.stream;

  void emitSession(AuthSession? session) {
    _controller.add(session);
  }

  @override
  Future<void> signInWithGoogle() async {
    googleSignInCalled = true;
    emitSession(
      const AuthSession(
        accessToken: 'google_oauth_jwt_token',
        expiresIn: 3600,
        user: ApiUser(
          id: 'supa_google_uid',
          fullName: 'Google Learner',
          email: 'learner.google@gmail.com',
        ),
      ),
    );
  }

  @override
  Future<AuthSession> signIn({
    required String email,
    required String password,
  }) async {
    return AuthSession(
      accessToken: 'supabase_jwt_token_xyz',
      expiresIn: 3600,
      user: ApiUser(
        id: 'supa_uid_1',
        fullName: 'Supabase Learner',
        email: email,
      ),
    );
  }

  @override
  Future<AuthSession?> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    return AuthSession(
      accessToken: 'supabase_jwt_token_new',
      expiresIn: 3600,
      user: ApiUser(
        id: 'supa_uid_2',
        fullName: fullName,
        email: email,
      ),
    );
  }

  @override
  Future<void> signOut() async {
    signedOut = true;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Supabase Integration Tests', () {
    test('AuthProvider uses SupabaseAuthGateway and propagates JWT to ApiService',
        () async {
      final api = ApiService(dio: Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000')));
      final fakeSupaAuth = _FakeSupabaseAuthGateway();
      final offlineSync = SupabaseSyncService(
        gateway: _FakeCloudGateway(available: false, userId: null),
      );
      var clearedCount = 0;
      var reloadedCount = 0;
      final auth = AuthProvider(
        apiService: api,
        supabaseAuth: fakeSupaAuth,
        syncService: offlineSync,
        onClearLocalUserData: () async => clearedCount++,
        onReloadLocalUserData: () async => reloadedCount++,
      );

      final ok = await auth.login(
        email: 'learner@studymate.ai',
        password: 'Password123',
      );
      expect(ok, isTrue);
      expect(auth.isSupabaseActive, isTrue);
      expect(auth.isOfflineSession, isFalse);
      expect(auth.currentUser?.fullName, 'Supabase Learner');
      expect(api.accessToken, 'supabase_jwt_token_xyz');
      expect(reloadedCount, 1);

      await auth.logout();
      expect(fakeSupaAuth.signedOut, isTrue);
      expect(api.accessToken, isNull);
      expect(clearedCount, 1);
    });

    test('AuthProvider Google OAuth activates session and isolates different users',
        () async {
      SharedPreferences.setMockInitialValues({
        'studymate_active_user_id': 'previous_user_id',
      });
      final api = ApiService(dio: Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000')));
      final fakeSupaAuth = _FakeSupabaseAuthGateway();
      final offlineSync = SupabaseSyncService(
        gateway: _FakeCloudGateway(available: false, userId: null),
      );
      var clearedCount = 0;
      var reloadedCount = 0;
      final auth = AuthProvider(
        apiService: api,
        supabaseAuth: fakeSupaAuth,
        syncService: offlineSync,
        onClearLocalUserData: () async => clearedCount++,
        onReloadLocalUserData: () async => reloadedCount++,
      );

      final launched = await auth.loginWithGoogle();
      expect(launched, isTrue);
      expect(fakeSupaAuth.googleSignInCalled, isTrue);

      await Future<void>.delayed(Duration.zero);
      expect(auth.isAuthenticated, isTrue);
      expect(auth.currentUser?.email, 'learner.google@gmail.com');
      expect(api.accessToken, 'google_oauth_jwt_token');
      expect(clearedCount, 1);
      expect(reloadedCount, 1);
    });

    test('SupabaseSyncService handles offline state and uploads documents to study-materials bucket',
        () async {
      final offlineSync = SupabaseSyncService(
        gateway: _FakeCloudGateway(available: false, userId: null),
      );
      final offlineResult = await offlineSync.syncAll();
      expect(offlineResult.synced, isFalse);
      expect(offlineResult.message, contains('Offline'));

      final gateway = _FakeCloudGateway();
      final onlineSync = SupabaseSyncService(gateway: gateway);
      final uploadedPath = await onlineSync.backupDocumentIfReady(
        bytes: Uint8List.fromList([1, 2, 3, 4]),
        fileName: 'Lecture Notes (1).pdf',
      );
      expect(gateway.uploadedBucket, 'study-materials');
      expect(uploadedPath, isNotNull);
      expect(
        uploadedPath,
        startsWith('11111111-2222-3333-4444-555555555555/'),
      );
      expect(uploadedPath, endsWith('_Lecture_Notes__1_.pdf'));
    });
  });
}
