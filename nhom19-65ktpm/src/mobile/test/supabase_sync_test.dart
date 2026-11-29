import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/database/database_helper.dart';
import 'package:mobile/providers/auth_provider.dart';
import 'package:mobile/services/api_service.dart';
import 'package:mobile/services/flashcard_repository.dart';
import 'package:mobile/services/supabase_sync_service.dart';

class _FakeCloudGateway implements SupabaseCloudGateway {
  _FakeCloudGateway({
    this.available = true,
    this.userId = '11111111-2222-3333-4444-555555555555',
  });

  final bool available;
  final String? userId;
  final List<String> uploadedPaths = [];
  final Map<String, Uint8List> storedFiles = {};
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
    storedFiles[objectPath] = bytes;
    return objectPath;
  }

  @override
  Future<Uint8List?> downloadFile({
    required String bucket,
    required String objectPath,
  }) async =>
      storedFiles[objectPath];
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

class _RecordingSyncService extends SupabaseSyncService {
  _RecordingSyncService({
    required this.events,
    required _FakeSupabaseAuthGateway authGateway,
  })  : _authGateway = authGateway,
        super(gateway: _FakeCloudGateway(available: false, userId: null));

  final List<String> events;
  final _FakeSupabaseAuthGateway _authGateway;
  int syncCalls = 0;

  @override
  Future<SyncSummary> syncAll() async {
    syncCalls++;
    events.add(
      _authGateway.signedOut ? 'sync_after_signout' : 'sync_before_signout',
    );
    return const SyncSummary(
      synced: true,
      pushed: 1,
      pulled: 0,
      message: 'ok',
    );
  }
}

void main() {
  group('Supabase Integration Tests', () {
    test('DatabaseHelper generates separate SQLite filenames per user scope',
        () async {
      expect(DatabaseHelper.databaseNameForUser(null), 'studymate.db');
      expect(DatabaseHelper.databaseNameForUser(''), 'studymate.db');
      expect(
        DatabaseHelper.databaseNameForUser('user-uuid-1'),
        'studymate_user_user-uuid-1.db',
      );
      expect(
        DatabaseHelper.databaseNameForUser('user:with/chars'),
        'studymate_user_user_with_chars.db',
      );

      await DatabaseHelper.instance.switchUserScope('user-uuid-1');
      expect(
        DatabaseHelper.instance.activeDatabaseName,
        'studymate_user_user-uuid-1.db',
      );
      await DatabaseHelper.instance.switchUserScope(null);
      expect(DatabaseHelper.instance.activeDatabaseName, 'studymate.db');
    });

    test('AuthProvider syncs before signOut and switches scope without deleting data',
        () async {
      final api = ApiService(dio: Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000')));
      final fakeSupaAuth = _FakeSupabaseAuthGateway();
      final events = <String>[];
      final recordingSync = _RecordingSyncService(
        events: events,
        authGateway: fakeSupaAuth,
      );
      final preparedScopes = <String?>[];
      var reloadedCount = 0;
      var logoutResetCount = 0;
      final auth = AuthProvider(
        apiService: api,
        supabaseAuth: fakeSupaAuth,
        syncService: recordingSync,
        onPrepareUserScope: (userId) async => preparedScopes.add(userId),
        onReloadLocalUserData: () async => reloadedCount++,
        onLogoutSessionReset: () async => logoutResetCount++,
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
      expect(preparedScopes, ['supa_uid_1']);
      expect(reloadedCount, 1);

      events.clear();
      await auth.logout();
      expect(events, ['sync_before_signout']);
      expect(fakeSupaAuth.signedOut, isTrue);
      expect(api.accessToken, isNull);
      expect(logoutResetCount, 1);
    });

    test('AuthProvider Google OAuth activates session and isolates user scope',
        () async {
      final api = ApiService(dio: Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000')));
      final fakeSupaAuth = _FakeSupabaseAuthGateway();
      final offlineSync = SupabaseSyncService(
        gateway: _FakeCloudGateway(available: false, userId: null),
      );
      final preparedScopes = <String?>[];
      var reloadedCount = 0;
      final auth = AuthProvider(
        apiService: api,
        supabaseAuth: fakeSupaAuth,
        syncService: offlineSync,
        onPrepareUserScope: (userId) async => preparedScopes.add(userId),
        onReloadLocalUserData: () async => reloadedCount++,
      );

      final launched = await auth.loginWithGoogle();
      expect(launched, isTrue);
      expect(fakeSupaAuth.googleSignInCalled, isTrue);

      await Future<void>.delayed(Duration.zero);
      expect(auth.isAuthenticated, isTrue);
      expect(auth.currentUser?.email, 'learner.google@gmail.com');
      expect(api.accessToken, 'google_oauth_jwt_token');
      expect(preparedScopes, ['supa_google_uid']);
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

      final downloaded = await gateway.downloadFile(
        bucket: 'study-materials',
        objectPath: uploadedPath!,
      );
      expect(downloaded, Uint8List.fromList([1, 2, 3, 4]));

      final doc = SubjectDocument.fromMap({
        'id': 1,
        'subject_id': 2,
        'file_name': 'Lecture Notes (1).pdf',
        'file_ext': 'pdf',
        'file_size': 4,
        'content_bytes': downloaded,
        'notes_text': '',
        'summary_text': 'Summary',
        'remote_path': uploadedPath,
        'created_at': '2026-11-30T04:00:00Z',
      });
      expect(doc.fileName, 'Lecture Notes (1).pdf');
      expect(doc.remotePath, uploadedPath);
      expect(doc.contentBytes, Uint8List.fromList([1, 2, 3, 4]));
    });
  });
}
