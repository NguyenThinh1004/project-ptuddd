import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../database/database_helper.dart';

/// Bản ghi một phiên Pomodoro đã hoàn thành để lưu trữ cơ sở dữ liệu
class PomodoroRecord {
  final int? id;
  final String mode; // 'focus', 'shortBreak', 'longBreak'
  final int durationMinutes;
  final DateTime completedAt;
  final String quote;
  final bool isCompleted;

  PomodoroRecord({
    this.id,
    required this.mode,
    required this.durationMinutes,
    required this.completedAt,
    this.quote = '',
    this.isCompleted = true,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'mode': mode,
      'duration': durationMinutes,
      'start_time': completedAt.toIso8601String(),
      'quote': quote,
      'is_completed': isCompleted ? 1 : 0,
    };
  }

  factory PomodoroRecord.fromMap(Map<String, dynamic> map) {
    final duration = (map['duration'] ?? map['duration_minutes'] ?? 25) as int;
    final timestampRaw =
        (map['start_time'] ?? map['completed_at'] ?? DateTime.now().toIso8601String())
            as String;
    return PomodoroRecord(
      id: map['id'] as int?,
      mode: (map['mode'] as String?) ?? 'focus',
      durationMinutes: duration,
      completedAt: DateTime.parse(timestampRaw),
      quote: (map['quote'] as String?) ?? '',
      isCompleted: (map['is_completed'] as int?) == 1,
    );
  }
}

/// Helper quản lý dữ liệu phiên học Pomodoro lưu trữ Offline-First
/// Kết nối trực tiếp bảng `pomodoro_sessions` trong `DatabaseHelper` (studymate.db),
/// tự động dự phòng bộ nhớ đệm khi chạy unit test không khởi tạo SQLite plugin.
class PomodoroDatabaseHelper {
  static final PomodoroDatabaseHelper instance = PomodoroDatabaseHelper._init();
  PomodoroDatabaseHelper._init({DatabaseHelper? database})
      : _database = database ?? DatabaseHelper.instance;

  final DatabaseHelper _database;
  final List<PomodoroRecord> _memoryRecords = [];

  bool _isSqliteUnavailable(Object error) {
    return error is MissingPluginException || error is StateError;
  }

  /// Khởi tạo và nạp dữ liệu Pomodoro từ SQLite (không gieo dữ liệu giả lập cho tài khoản mới)
  Future<void> initDatabase() async {
    try {
      final rows = await _database.getPomodoroSessions();
      _memoryRecords
        ..clear()
        ..addAll(rows.map((r) => PomodoroRecord.fromMap(r)));
      return;
    } catch (error) {
      if (!_isSqliteUnavailable(error)) {
        debugPrint('Không thể khởi tạo bảng pomodoro_sessions: $error');
      }
    }
  }

  /// Xóa bộ nhớ đệm các phiên Pomodoro khi đăng xuất hoặc đổi tài khoản
  void clearMemoryCache() {
    _memoryRecords.clear();
  }

  /// Tự động lưu phiên Pomodoro vừa hoàn thành vào SQLite
  Future<int> insertSession(PomodoroRecord record) async {
    try {
      final insertedId = await _database.insertPomodoroSession(
        mode: record.mode,
        durationMinutes: record.durationMinutes,
        startTime: record.completedAt,
        quote: record.quote,
        isCompleted: record.isCompleted,
      );
      _memoryRecords.insert(
        0,
        PomodoroRecord(
          id: insertedId,
          mode: record.mode,
          durationMinutes: record.durationMinutes,
          completedAt: record.completedAt,
          quote: record.quote,
          isCompleted: record.isCompleted,
        ),
      );
      debugPrint(
        'Đã tự động lưu phiên Pomodoro ID $insertedId (${record.durationMinutes} phút) vào SQLite',
      );
      return insertedId;
    } catch (error) {
      if (!_isSqliteUnavailable(error)) {
        debugPrint('Lỗi ghi SQLite pomodoro_sessions: $error');
      }
    }

    final newId = _memoryRecords.length + 1;
    final savedRecord = PomodoroRecord(
      id: newId,
      mode: record.mode,
      durationMinutes: record.durationMinutes,
      completedAt: record.completedAt,
      quote: record.quote,
      isCompleted: record.isCompleted,
    );
    _memoryRecords.insert(0, savedRecord);
    debugPrint(
      'Đã tự động lưu phiên Pomodoro ID $newId (${record.durationMinutes} phút) vào bộ nhớ tạm',
    );
    return newId;
  }

  /// Lấy danh sách toàn bộ các phiên Pomodoro đã hoàn thành
  Future<List<PomodoroRecord>> getAllSessions() async {
    try {
      final rows = await _database.getPomodoroSessions();
      final records = rows.map((r) => PomodoroRecord.fromMap(r)).toList();
      _memoryRecords
        ..clear()
        ..addAll(records);
      return List.unmodifiable(records);
    } catch (error) {
      if (!_isSqliteUnavailable(error)) {
        debugPrint('Lỗi đọc SQLite pomodoro_sessions: $error');
      }
    }
    return List.unmodifiable(_memoryRecords);
  }

  /// Lấy tổng số phút tập trung đã hoàn thành
  Future<int> getTotalFocusMinutes() async {
    final sessions = await getAllSessions();
    return sessions
        .where((r) => r.mode == 'focus' && r.isCompleted)
        .fold<int>(0, (sum, r) => sum + r.durationMinutes);
  }

  /// Lấy số phiên tập trung trong ngày hôm nay
  Future<int> getTodayFocusSessionsCount() async {
    final sessions = await getAllSessions();
    final now = DateTime.now();
    return sessions.where((r) {
      return r.mode == 'focus' &&
          r.isCompleted &&
          r.completedAt.year == now.year &&
          r.completedAt.month == now.month &&
          r.completedAt.day == now.day;
    }).length;
  }
}
