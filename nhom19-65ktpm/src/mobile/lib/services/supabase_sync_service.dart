import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../config/supabase_config.dart';
import '../database/database_helper.dart';

class SyncSummary {
  const SyncSummary({
    required this.synced,
    required this.pushed,
    required this.pulled,
    required this.message,
  });

  final bool synced;
  final int pushed;
  final int pulled;
  final String message;
}

abstract interface class SupabaseCloudGateway {
  bool get isAvailable;
  String? get currentUserId;
  Future<List<Map<String, dynamic>>> fetchRows(String table, String userId);
  Future<Map<String, dynamic>> upsertRow(
    String table,
    Map<String, dynamic> payload, {
    String? onConflict,
  });
  Future<String> uploadFile({
    required String bucket,
    required String objectPath,
    required Uint8List bytes,
  });
  Future<Uint8List?> downloadFile({
    required String bucket,
    required String objectPath,
  });
}

class SupabaseSdkCloudGateway implements SupabaseCloudGateway {
  @override
  bool get isAvailable => SupabaseConfig.isInitialized;

  SupabaseClient get _client => Supabase.instance.client;

  @override
  String? get currentUserId =>
      isAvailable ? _client.auth.currentUser?.id : null;

  @override
  Future<List<Map<String, dynamic>>> fetchRows(
    String table,
    String userId,
  ) async {
    final rows = await _client
        .from(table)
        .select()
        .eq('user_id', userId)
        .order('updated_at', ascending: true);
    return (rows as List<dynamic>)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList(growable: false);
  }

  @override
  Future<Map<String, dynamic>> upsertRow(
    String table,
    Map<String, dynamic> payload, {
    String? onConflict,
  }) async {
    final rows = await _client
        .from(table)
        .upsert(payload, onConflict: onConflict)
        .select();
    final list = rows as List<dynamic>;
    if (list.isEmpty) return payload;
    return Map<String, dynamic>.from(list.first as Map);
  }

  @override
  Future<String> uploadFile({
    required String bucket,
    required String objectPath,
    required Uint8List bytes,
  }) async {
    await _client.storage.from(bucket).uploadBinary(
          objectPath,
          bytes,
          fileOptions: const FileOptions(upsert: true),
        );
    return objectPath;
  }

  @override
  Future<Uint8List?> downloadFile({
    required String bucket,
    required String objectPath,
  }) async {
    if (objectPath.trim().isEmpty) return null;
    try {
      return await _client.storage.from(bucket).download(objectPath);
    } catch (error) {
      debugPrint('Không thể tải tài liệu từ Supabase Storage: $error');
      return null;
    }
  }
}

/// Dịch vụ đồng bộ hai chiều Offline-First giữa SQLite (`studymate.db`) và Supabase PostgreSQL + Storage.
class SupabaseSyncService {
  SupabaseSyncService({
    DatabaseHelper? database,
    SupabaseCloudGateway? gateway,
  })  : _database = database ?? DatabaseHelper.instance,
        _gateway = gateway ?? SupabaseSdkCloudGateway();

  static final SupabaseSyncService instance = SupabaseSyncService();

  static const Uuid _uuid = Uuid();

  final DatabaseHelper _database;
  final SupabaseCloudGateway _gateway;

  bool _isSyncing = false;
  DateTime? _lastSyncedAt;

  bool get isSyncing => _isSyncing;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  bool get isCloudReady =>
      _gateway.isAvailable && _gateway.currentUserId != null;

  Future<SyncSummary> syncAll() async {
    if (_isSyncing) {
      return const SyncSummary(
        synced: false,
        pushed: 0,
        pulled: 0,
        message: 'Đang đồng bộ dữ liệu...',
      );
    }

    final userId = _gateway.currentUserId;
    if (!_gateway.isAvailable || userId == null || userId.isEmpty) {
      return const SyncSummary(
        synced: false,
        pushed: 0,
        pulled: 0,
        message: 'Đang ở chế độ Offline (chưa kết nối tài khoản Supabase).',
      );
    }

    _isSyncing = true;
    var pushed = 0;
    var pulled = 0;

    try {
      pushed += await _pushSubjects(userId);
      pushed += await _pushFlashcards(userId);
      pushed += await _pushSubjectDocuments(userId);
      pushed += await _pushPomodoroSessions(userId);
      pushed += await _pushDailyHabits(userId);

      pulled += await _pullSubjects(userId);
      pulled += await _pullFlashcards(userId);
      pulled += await _pullSubjectDocuments(userId);
      pulled += await _pullPomodoroSessions(userId);
      pulled += await _pullDailyHabits(userId);

      _lastSyncedAt = DateTime.now();
      return SyncSummary(
        synced: true,
        pushed: pushed,
        pulled: pulled,
        message: 'Đồng bộ Supabase thành công (đẩy $pushed, nhận $pulled mục).',
      );
    } catch (error) {
      debugPrint('Supabase sync error: $error');
      return SyncSummary(
        synced: false,
        pushed: pushed,
        pulled: pulled,
        message: 'Không thể đồng bộ Supabase lúc này: $error',
      );
    } finally {
      _isSyncing = false;
    }
  }

  Future<int> _pushSubjects(String userId) async {
    final rows = await _database.getUnsyncedRows('subjects');
    var count = 0;
    for (final row in rows) {
      final localId = row['id'] as int;
      final isDeleted = (row['is_deleted'] as int? ?? 0) == 1;
      final remoteId = (row['remote_id'] as String?) ?? _uuid.v4();
      final updatedAt = (row['updated_at'] as String?) ??
          DateTime.now().toUtc().toIso8601String();

      await _gateway.upsertRow('subjects', {
        'id': remoteId,
        'user_id': userId,
        'name': row['name'],
        'color': row['color'],
        'icon': row['icon'],
        'updated_at': updatedAt,
        'deleted_at': isDeleted ? updatedAt : null,
      });

      if (isDeleted) {
        await _database.purgeLocalRow('subjects', localId);
      } else {
        await _database.markRowSynced(
          table: 'subjects',
          localId: localId,
          remoteId: remoteId,
          updatedAt: updatedAt,
        );
      }
      count++;
    }
    return count;
  }

  Future<int> _pushFlashcards(String userId) async {
    final rows = await _database.getUnsyncedRows('flashcards');
    var count = 0;
    for (final row in rows) {
      final localId = row['id'] as int;
      final localSubjectId = row['subject_id'] as int;
      final subjectRemoteId =
          await _database.getSubjectRemoteId(localSubjectId);
      if (subjectRemoteId == null) continue;

      final isDeleted = (row['is_deleted'] as int? ?? 0) == 1;
      final remoteId = (row['remote_id'] as String?) ?? _uuid.v4();
      final updatedAt = (row['updated_at'] as String?) ??
          DateTime.now().toUtc().toIso8601String();

      await _gateway.upsertRow('flashcards', {
        'id': remoteId,
        'user_id': userId,
        'subject_id': subjectRemoteId,
        'front_text': row['front_text'],
        'back_text': row['back_text'],
        'ipa': row['ipa'],
        'example': row['example'],
        'repetition_level': row['repetition_level'],
        'repetitions': row['repetitions'],
        'ease_factor': row['ease_factor'],
        'interval': row['interval'],
        'next_review_date': row['next_review_date'],
        'updated_at': updatedAt,
        'deleted_at': isDeleted ? updatedAt : null,
      });

      if (isDeleted) {
        await _database.purgeLocalRow('flashcards', localId);
      } else {
        await _database.markRowSynced(
          table: 'flashcards',
          localId: localId,
          remoteId: remoteId,
          updatedAt: updatedAt,
        );
      }
      count++;
    }
    return count;
  }

  Future<int> _pushPomodoroSessions(String userId) async {
    final rows = await _database.getUnsyncedRows('pomodoro_sessions');
    var count = 0;
    for (final row in rows) {
      final localId = row['id'] as int;
      final remoteId = (row['remote_id'] as String?) ?? _uuid.v4();
      final updatedAt = (row['updated_at'] as String?) ??
          DateTime.now().toUtc().toIso8601String();

      await _gateway.upsertRow('pomodoro_sessions', {
        'id': remoteId,
        'user_id': userId,
        'mode': row['mode'],
        'start_time': row['start_time'],
        'duration': row['duration'],
        'quote': row['quote'],
        'is_completed': (row['is_completed'] as int? ?? 0) == 1,
        'updated_at': updatedAt,
      });

      await _database.markRowSynced(
        table: 'pomodoro_sessions',
        localId: localId,
        remoteId: remoteId,
        updatedAt: updatedAt,
      );
      count++;
    }
    return count;
  }

  Future<int> _pushDailyHabits(String userId) async {
    final rows = await _database.getUnsyncedRows('daily_habits');
    var count = 0;
    for (final row in rows) {
      final localId = row['id'] as int;
      final remoteId = (row['remote_id'] as String?) ?? _uuid.v4();
      final updatedAt = (row['updated_at'] as String?) ??
          DateTime.now().toUtc().toIso8601String();

      final saved = await _gateway.upsertRow(
        'daily_habits',
        {
          'id': remoteId,
          'user_id': userId,
          'study_date': row['study_date'],
          'study_minutes': row['study_minutes'],
          'is_goal_completed': (row['is_goal_completed'] as int? ?? 0) == 1,
          'streak_count': row['streak_count'],
          'updated_at': updatedAt,
        },
        onConflict: 'user_id,study_date',
      );

      await _database.markRowSynced(
        table: 'daily_habits',
        localId: localId,
        remoteId: (saved['id'] as String?) ?? remoteId,
        updatedAt: updatedAt,
      );
      count++;
    }
    return count;
  }

  Future<int> _pullSubjects(String userId) async {
    final rows = await _gateway.fetchRows('subjects', userId);
    for (final remote in rows) {
      await _database.upsertSubjectFromRemote(remote);
    }
    return rows.length;
  }

  Future<int> _pullFlashcards(String userId) async {
    final rows = await _gateway.fetchRows('flashcards', userId);
    for (final remote in rows) {
      await _database.upsertFlashcardFromRemote(remote);
    }
    return rows.length;
  }

  Future<int> _pullPomodoroSessions(String userId) async {
    final rows = await _gateway.fetchRows('pomodoro_sessions', userId);
    for (final remote in rows) {
      await _database.upsertPomodoroFromRemote(remote);
    }
    return rows.length;
  }

  Future<int> _pullDailyHabits(String userId) async {
    final rows = await _gateway.fetchRows('daily_habits', userId);
    for (final remote in rows) {
      await _database.upsertDailyHabitFromRemote(remote);
    }
    return rows.length;
  }

  Future<int> _pushSubjectDocuments(String userId) async {
    final rows = await _database.getUnsyncedRows('subject_documents');
    var count = 0;
    for (final row in rows) {
      final localId = row['id'] as int;
      final localSubjectId = row['subject_id'] as int;
      final subjectRemoteId =
          await _database.getSubjectRemoteId(localSubjectId);
      if (subjectRemoteId == null) continue;

      final isDeleted = (row['is_deleted'] as int? ?? 0) == 1;
      final remoteId = (row['remote_id'] as String?) ?? _uuid.v4();
      final updatedAt = (row['updated_at'] as String?) ??
          DateTime.now().toUtc().toIso8601String();
      var remotePath = row['remote_path'] as String?;

      if (!isDeleted && (remotePath == null || remotePath.isEmpty)) {
        final rawBytes = row['content_bytes'];
        final bytes = rawBytes is Uint8List
            ? rawBytes
            : (rawBytes is List<int> ? Uint8List.fromList(rawBytes) : null);
        if (bytes != null && bytes.isNotEmpty) {
          remotePath = await backupDocumentIfReady(
            bytes: bytes,
            fileName: (row['file_name'] as String?) ?? 'document',
          );
        }
      }

      await _gateway.upsertRow('subject_documents', {
        'id': remoteId,
        'user_id': userId,
        'subject_id': subjectRemoteId,
        'file_name': row['file_name'],
        'file_ext': row['file_ext'],
        'file_size': row['file_size'],
        'notes_text': row['notes_text'],
        'summary_text': row['summary_text'],
        'remote_path': remotePath,
        'created_at': (row['created_at'] as String?) ?? updatedAt,
        'updated_at': updatedAt,
        'deleted_at': isDeleted ? updatedAt : null,
      });

      if (isDeleted) {
        await _database.purgeLocalRow('subject_documents', localId);
      } else {
        await _database.markSubjectDocumentSynced(
          localId: localId,
          remoteId: remoteId,
          updatedAt: updatedAt,
          remotePath: remotePath,
        );
      }
      count++;
    }
    return count;
  }

  Future<int> _pullSubjectDocuments(String userId) async {
    final rows = await _gateway.fetchRows('subject_documents', userId);
    for (final remote in rows) {
      final remoteId = remote['id'] as String?;
      final remotePath = remote['remote_path'] as String?;
      final deletedAt = remote['deleted_at'] as String?;

      Uint8List? downloadedBytes;
      if (deletedAt == null &&
          remoteId != null &&
          remotePath != null &&
          remotePath.isNotEmpty) {
        final existing =
            await _database.getSubjectDocumentByRemoteId(remoteId);
        final hasLocalBytes = existing?['content_bytes'] != null;
        if (!hasLocalBytes) {
          downloadedBytes = await _gateway.downloadFile(
            bucket: SupabaseConfig.studyMaterialsBucket,
            objectPath: remotePath,
          );
        }
      }

      await _database.upsertSubjectDocumentFromRemote(
        remote,
        downloadedBytes: downloadedBytes,
      );
    }
    return rows.length;
  }

  /// Sao lưu tùy chọn tệp tài liệu bài học lên Supabase Private Storage bucket (`study-materials`).
  Future<String?> backupDocumentIfReady({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final userId = _gateway.currentUserId;
    if (!_gateway.isAvailable || userId == null || bytes.isEmpty) {
      return null;
    }
    final sanitized = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final objectPath =
        '$userId/${DateTime.now().millisecondsSinceEpoch}_$sanitized';
    try {
      return await _gateway.uploadFile(
        bucket: SupabaseConfig.studyMaterialsBucket,
        objectPath: objectPath,
        bytes: bytes,
      );
    } catch (error) {
      debugPrint('Không thể sao lưu tài liệu lên Supabase Storage: $error');
      return null;
    }
  }
}
