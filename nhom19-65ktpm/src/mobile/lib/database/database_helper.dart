
import 'dart:typed_data';

import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../services/sm2_service.dart';

class DatabaseHelper {
  // ==========================================
  // 1. SINGLETON & DATABASE CONFIGURATION
  // ==========================================

  DatabaseHelper._();

  static final DatabaseHelper instance = DatabaseHelper._();

  static const int _databaseVersion = 7;
  static const String _defaultDatabaseName = 'studymate.db';

  String _activeDatabaseName = _defaultDatabaseName;
  Database? _database;

  String get activeDatabaseName => _activeDatabaseName;

  /// Tạo tên file SQLite riêng cho từng tài khoản để không xóa/lẫn dữ liệu khi đăng xuất
  static String databaseNameForUser(String? userId) {
    final trimmed = userId?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return _defaultDatabaseName;
    }
    final sanitized = trimmed.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return 'studymate_user_$sanitized.db';
  }

  /// Chuyển kết nối SQLite sang DB riêng của tài khoản [userId] (null = chế độ khách)
  Future<void> switchUserScope(String? userId) async {
    final nextName = databaseNameForUser(userId);
    if (nextName == _activeDatabaseName) return;
    await close();
    _activeDatabaseName = nextName;
  }

  // ==========================================
  // 2. MO VA KHOI TAO DATABASE
  // ==========================================

  Future<Database> get database async {
    if (_database != null && _database!.isOpen) {
      return _database!;
    }

    final databasePath = await getDatabasesPath();
    final path = join(databasePath, _activeDatabaseName);

    _database = await openDatabase(
      path,
      version: _databaseVersion,
      onConfigure: (db) async {
        // Bat rang buoc khoa ngoai
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );

    return _database!;
  }

  // ==========================================
  // 3. TAO CAC BANG SQLITE
  // ==========================================

  Future<void> _onCreate(Database db, int version) async {
    // BANG 1: SUBJECTS
    // Quan ly danh sach mon hoc

    await db.execute('''
      CREATE TABLE subjects (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        color TEXT NOT NULL,
        icon TEXT NOT NULL,
        remote_id TEXT,
        updated_at TEXT,
        is_synced INTEGER NOT NULL DEFAULT 0,
        is_deleted INTEGER NOT NULL DEFAULT 0
      )
    ''');

    // BANG 2: FLASHCARDS
    // Quan ly the ghi nho va lich on tap SM-2

    await db.execute('''
      CREATE TABLE flashcards (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        subject_id INTEGER NOT NULL,
        front_text TEXT NOT NULL,
        back_text TEXT NOT NULL,
        ipa TEXT,
        example TEXT,
        repetition_level INTEGER NOT NULL DEFAULT 0,
        repetitions INTEGER NOT NULL DEFAULT 0,
        ease_factor REAL NOT NULL DEFAULT 2.5,
        interval INTEGER NOT NULL DEFAULT 0,
        next_review_date TEXT NOT NULL,
        remote_id TEXT,
        updated_at TEXT,
        is_synced INTEGER NOT NULL DEFAULT 0,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (subject_id)
          REFERENCES subjects(id)
          ON DELETE CASCADE
      )
    ''');

    // BANG 3: POMODORO SESSIONS
    // Luu lich su cac phien hoc tap

    await db.execute('''
      CREATE TABLE pomodoro_sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mode TEXT NOT NULL DEFAULT 'focus',
        start_time TEXT NOT NULL,
        duration INTEGER NOT NULL,
        quote TEXT NOT NULL DEFAULT '',
        is_completed INTEGER NOT NULL DEFAULT 0,
        remote_id TEXT,
        updated_at TEXT,
        is_synced INTEGER NOT NULL DEFAULT 0
      )
    ''');

    // BANG 4: DAILY HABITS
    // Theo doi thoi quen hoc tap hang ngay

    await db.execute('''
      CREATE TABLE daily_habits (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        study_date TEXT NOT NULL UNIQUE,
        study_minutes INTEGER NOT NULL DEFAULT 0,
        is_goal_completed INTEGER NOT NULL DEFAULT 0,
        streak_count INTEGER NOT NULL DEFAULT 0,
        remote_id TEXT,
        updated_at TEXT,
        is_synced INTEGER NOT NULL DEFAULT 0
      )
    ''');

    // INDEX: Tim flashcards theo ngay on tap

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_flashcards_review
      ON flashcards(next_review_date)
    ''');

    // INDEX: Tim flashcards theo mon hoc

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_flashcards_subject
      ON flashcards(subject_id)
    ''');

    // BANG 5: SUBJECT DOCUMENTS
    // Luu tru tai lieu mon hoc (.txt, .md, .pdf, .docx) va ghi chu bai giang

    await db.execute('''
      CREATE TABLE subject_documents (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        subject_id INTEGER NOT NULL,
        file_name TEXT NOT NULL,
        file_ext TEXT NOT NULL DEFAULT '',
        file_size INTEGER NOT NULL DEFAULT 0,
        content_bytes BLOB,
        notes_text TEXT NOT NULL DEFAULT '',
        summary_text TEXT,
        remote_path TEXT,
        remote_id TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT,
        is_synced INTEGER NOT NULL DEFAULT 0,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (subject_id)
          REFERENCES subjects(id)
          ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_subject_documents_subject
      ON subject_documents(subject_id)
    ''');

    // Chi gieo du lieu flashcard mau cho DB mac dinh (guest), tai khoan moi bat dau sach
    if (_activeDatabaseName == _defaultDatabaseName) {
      await _seedData(db);
    }
  }

  // ==========================================
  // 4. DATABASE MIGRATION
  // ==========================================

  Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    // Migration Version 1 -> Version 2

    if (oldVersion < 2 && newVersion >= 2) {
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_flashcards_subject
        ON flashcards(subject_id)
      ''');
    }

    if (oldVersion < 3 && newVersion >= 3) {
      await db.execute('ALTER TABLE flashcards ADD COLUMN ipa TEXT');
      await db.execute('ALTER TABLE flashcards ADD COLUMN example TEXT');
    }

    if (oldVersion < 4 && newVersion >= 4) {
      await db.execute(
        "ALTER TABLE pomodoro_sessions ADD COLUMN mode TEXT NOT NULL DEFAULT 'focus'",
      );
      await db.execute(
        "ALTER TABLE pomodoro_sessions ADD COLUMN quote TEXT NOT NULL DEFAULT ''",
      );
    }

    if (oldVersion < 5 && newVersion >= 5) {
      for (final table in ['subjects', 'flashcards']) {
        await db.execute('ALTER TABLE $table ADD COLUMN remote_id TEXT');
        await db.execute('ALTER TABLE $table ADD COLUMN updated_at TEXT');
        await db.execute(
          'ALTER TABLE $table ADD COLUMN is_synced INTEGER NOT NULL DEFAULT 0',
        );
        await db.execute(
          'ALTER TABLE $table ADD COLUMN is_deleted INTEGER NOT NULL DEFAULT 0',
        );
      }
      for (final table in ['pomodoro_sessions', 'daily_habits']) {
        await db.execute('ALTER TABLE $table ADD COLUMN remote_id TEXT');
        await db.execute('ALTER TABLE $table ADD COLUMN updated_at TEXT');
        await db.execute(
          'ALTER TABLE $table ADD COLUMN is_synced INTEGER NOT NULL DEFAULT 0',
        );
      }
    }

    if (oldVersion < 6 && newVersion >= 6) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS subject_documents (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          subject_id INTEGER NOT NULL,
          file_name TEXT NOT NULL,
          file_ext TEXT NOT NULL DEFAULT '',
          file_size INTEGER NOT NULL DEFAULT 0,
          content_bytes BLOB,
          notes_text TEXT NOT NULL DEFAULT '',
          summary_text TEXT,
          remote_path TEXT,
          created_at TEXT NOT NULL,
          updated_at TEXT,
          is_synced INTEGER NOT NULL DEFAULT 0,
          is_deleted INTEGER NOT NULL DEFAULT 0,
          FOREIGN KEY (subject_id)
            REFERENCES subjects(id)
            ON DELETE CASCADE
        )
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_subject_documents_subject
        ON subject_documents(subject_id)
      ''');
    }

    if (oldVersion < 7 && newVersion >= 7) {
      await db.execute('ALTER TABLE subject_documents ADD COLUMN remote_id TEXT');
    }
  }

  // ==========================================
  // 5. THEM DU LIEU MAU (SEED DATA)
  // ==========================================

  Future<void> _seedData(Database db) async {
    // Tao mon hoc English

    final englishId = await db.insert('subjects', {
      'name': 'English',
      'color': '#7C4DFF',
      'icon': 'language',
    });

    // Tao mon hoc Mathematics

    await db.insert('subjects', {
      'name': 'Mathematics',
      'color': '#2196F3',
      'icon': 'calculate',
    });

    // 10 flashcards tieng Anh

    final words = <List<String>>[
      ['Apple', 'Quả táo', '/ˈæp.əl/', 'I ate an apple.'],
      ['Book', 'Quyển sách', '/bʊk/', 'She opened a book.'],
      ['School', 'Trường học', '/skuːl/', 'The children walk to school.'],
      ['Teacher', 'Giáo viên', '/ˈtiː.tʃɚ/', 'Our teacher is very kind.'],
      ['Student', 'Học sinh', '/ˈstuː.dənt/', 'The student asks a question.'],
      [
        'Computer',
        'Máy tính',
        '/kəmˈpjuː.t̬ɚ/',
        'I use my computer to study.',
      ],
      [
        'Knowledge',
        'Kiến thức',
        '/ˈnɑː.lɪdʒ/',
        'Reading helps build knowledge.',
      ],
      [
        'Discipline',
        'Kỷ luật',
        '/ˈdɪs.ə.plɪn/',
        'Discipline helps me reach my goals.',
      ],
      ['Success', 'Thành công', '/səkˈses/', 'Practice is a key to success.'],
      ['Practice', 'Luyện tập', '/ˈpræk.tɪs/', 'Practice makes perfect.'],
    ];

    // Ngay on tap dau tien

    final today = DateTime.now()
        .toIso8601String()
        .substring(0, 10);

    for (final word in words) {
      await db.insert('flashcards', {
        'subject_id': englishId,
        'front_text': word[0],
        'back_text': word[1],
        'ipa': word[2],
        'example': word[3],
        'next_review_date': today,
      });
    }
  }

  // ==========================================
  // 6. LAY DANH SACH MON HOC
  // ==========================================

  Future<List<Map<String, Object?>>> getSubjects() async {
    final db = await database;

    return db.query(
      'subjects',
      where: 'is_deleted = 0',
      orderBy: 'id ASC',
    );
  }

  Future<List<Map<String, Object?>>> getSubjectsWithCardCounts() async {
    final db = await database;
    return db.rawQuery('''
      SELECT
        subjects.*,
        (
          SELECT COUNT(*)
          FROM flashcards
          WHERE flashcards.subject_id = subjects.id
            AND flashcards.is_deleted = 0
        ) AS card_count,
        (
          SELECT COUNT(*)
          FROM subject_documents
          WHERE subject_documents.subject_id = subjects.id
            AND subject_documents.is_deleted = 0
        ) AS document_count
      FROM subjects
      WHERE subjects.is_deleted = 0
      ORDER BY subjects.id ASC
    ''');
  }

  Future<int> insertSubjectDocument({
    required int subjectId,
    required String fileName,
    String fileExt = '',
    int fileSize = 0,
    Uint8List? contentBytes,
    String notesText = '',
    String? summaryText,
    String? remotePath,
  }) async {
    final cleanedName = fileName.trim();
    if (cleanedName.isEmpty) {
      throw ArgumentError.value(
        fileName,
        'fileName',
        'Tên tài liệu không được để trống.',
      );
    }
    final db = await database;
    final now = DateTime.now().toUtc().toIso8601String();
    return db.insert('subject_documents', {
      'subject_id': subjectId,
      'file_name': cleanedName,
      'file_ext': fileExt.toLowerCase(),
      'file_size': fileSize,
      'content_bytes': contentBytes,
      'notes_text': notesText,
      'summary_text': summaryText,
      'remote_path': remotePath,
      'created_at': now,
      'updated_at': now,
      'is_synced': 0,
      'is_deleted': 0,
    });
  }

  Future<List<Map<String, Object?>>> getSubjectDocuments(
    int subjectId,
  ) async {
    final db = await database;
    return db.query(
      'subject_documents',
      where: 'subject_id = ? AND is_deleted = 0',
      whereArgs: [subjectId],
      orderBy: 'id DESC',
    );
  }

  Future<void> updateSubjectDocumentSummary({
    required int documentId,
    required String summaryText,
  }) async {
    final db = await database;
    await db.update(
      'subject_documents',
      {
        'summary_text': summaryText,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        'is_synced': 0,
      },
      where: 'id = ?',
      whereArgs: [documentId],
    );
  }

  Future<void> deleteSubjectDocument(int documentId) async {
    final db = await database;
    final rows = await db.query(
      'subject_documents',
      columns: ['remote_id'],
      where: 'id = ?',
      whereArgs: [documentId],
      limit: 1,
    );
    if (rows.isEmpty) return;

    if (rows.first['remote_id'] != null) {
      await db.update(
        'subject_documents',
        {
          'is_deleted': 1,
          'is_synced': 0,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [documentId],
      );
    } else {
      await db.delete(
        'subject_documents',
        where: 'id = ?',
        whereArgs: [documentId],
      );
    }
  }

  // ==========================================
  // 7. LAY DANH SACH FLASHCARDS
  // ==========================================

  Future<List<Map<String, Object?>>> getFlashcards() async {
    final db = await database;

    return db.query(
      'flashcards',
      where: 'is_deleted = 0',
      orderBy: 'id ASC',
    );
  }

  Future<List<Map<String, Object?>>> getFlashcardsForSubject(
    int subjectId,
  ) async {
    final db = await database;
    return db.query(
      'flashcards',
      where: 'subject_id = ? AND is_deleted = 0',
      whereArgs: [subjectId],
      orderBy: 'id ASC',
    );
  }

  Future<int> insertSubject(String name) async {
    final cleanedName = name.trim();
    if (cleanedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Tên môn học không được để trống.');
    }

    final db = await database;
    return db.insert('subjects', {
      'name': cleanedName,
      'color': '#4F46E5',
      'icon': 'auto_stories',
      'updated_at': DateTime.now().toUtc().toIso8601String(),
      'is_synced': 0,
      'is_deleted': 0,
    });
  }

  Future<void> updateSubject({
    required int subjectId,
    required String name,
  }) async {
    final cleanedName = name.trim();
    if (cleanedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Tên môn học không được để trống.');
    }

    final db = await database;
    final updatedRows = await db.update(
      'subjects',
      {
        'name': cleanedName,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        'is_synced': 0,
      },
      where: 'id = ? AND is_deleted = 0',
      whereArgs: [subjectId],
    );
    if (updatedRows == 0) {
      throw StateError('Không tìm thấy môn học ID: $subjectId');
    }
  }

  Future<void> deleteSubject(int subjectId) async {
    final db = await database;
    final rows = await db.query(
      'subjects',
      columns: ['remote_id'],
      where: 'id = ?',
      whereArgs: [subjectId],
      limit: 1,
    );
    if (rows.isEmpty) return;

    final hasRemote = rows.first['remote_id'] != null;
    if (hasRemote) {
      final now = DateTime.now().toUtc().toIso8601String();
      await db.update(
        'subjects',
        {'is_deleted': 1, 'is_synced': 0, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [subjectId],
      );
      await db.update(
        'flashcards',
        {'is_deleted': 1, 'is_synced': 0, 'updated_at': now},
        where: 'subject_id = ?',
        whereArgs: [subjectId],
      );
      await db.update(
        'subject_documents',
        {'is_deleted': 1, 'is_synced': 0, 'updated_at': now},
        where: 'subject_id = ?',
        whereArgs: [subjectId],
      );
    } else {
      await db.delete(
        'subjects',
        where: 'id = ?',
        whereArgs: [subjectId],
      );
    }
  }

  Future<int> insertFlashcard({
    required int subjectId,
    required String front,
    required String back,
    String? ipa,
    String? example,
    DateTime? nextReviewDate,
  }) async {
    final cleanedFront = front.trim();
    final cleanedBack = back.trim();
    if (cleanedFront.isEmpty || cleanedBack.isEmpty) {
      throw ArgumentError('Mặt trước và mặt sau thẻ không được để trống.');
    }

    final dueDate = (nextReviewDate ?? DateTime.now())
        .toIso8601String()
        .substring(0, 10);
    final db = await database;
    return db.insert('flashcards', {
      'subject_id': subjectId,
      'front_text': cleanedFront,
      'back_text': cleanedBack,
      'ipa': ipa?.trim().isEmpty == true ? null : ipa?.trim(),
      'example': example?.trim().isEmpty == true ? null : example?.trim(),
      'next_review_date': dueDate,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
      'is_synced': 0,
      'is_deleted': 0,
    });
  }

  Future<void> updateFlashcard({
    required int flashcardId,
    required String front,
    required String back,
    String? ipa,
    String? example,
  }) async {
    final cleanedFront = front.trim();
    final cleanedBack = back.trim();
    if (cleanedFront.isEmpty || cleanedBack.isEmpty) {
      throw ArgumentError('Mặt trước và mặt sau thẻ không được để trống.');
    }

    final db = await database;
    final updatedRows = await db.update(
      'flashcards',
      {
        'front_text': cleanedFront,
        'back_text': cleanedBack,
        'ipa': ipa?.trim().isEmpty == true ? null : ipa?.trim(),
        'example': example?.trim().isEmpty == true ? null : example?.trim(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        'is_synced': 0,
      },
      where: 'id = ? AND is_deleted = 0',
      whereArgs: [flashcardId],
    );
    if (updatedRows == 0) {
      throw StateError('Không tìm thấy flashcard ID: $flashcardId');
    }
  }

  Future<void> deleteFlashcard(int flashcardId) async {
    final db = await database;
    final rows = await db.query(
      'flashcards',
      columns: ['remote_id'],
      where: 'id = ?',
      whereArgs: [flashcardId],
      limit: 1,
    );
    if (rows.isEmpty) return;

    if (rows.first['remote_id'] != null) {
      await db.update(
        'flashcards',
        {
          'is_deleted': 1,
          'is_synced': 0,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [flashcardId],
      );
    } else {
      await db.delete(
        'flashcards',
        where: 'id = ?',
        whereArgs: [flashcardId],
      );
    }
  }

  // ==========================================
  // 8. LAY FLASHCARDS DEN HAN ON TAP
  // ==========================================

  Future<List<Map<String, Object?>>> getDueFlashcards({
    DateTime? date,
  }) async {
    final db = await database;

    // Mac dinh lay ngay hien tai
    final today = (date ?? DateTime.now())
        .toIso8601String()
        .substring(0, 10);

    // Lay cac the co ngay on <= hom nay
    return db.query(
      'flashcards',
      where: 'next_review_date <= ? AND is_deleted = 0',
      whereArgs: [today],
      orderBy: 'next_review_date ASC, id ASC',
    );
  }

  // ==========================================
  // 9. DANH GIA FLASHCARD BANG THUAT TOAN SM-2
  // ==========================================

  Future<Sm2Result> reviewFlashcard({
    required int flashcardId,
    required int quality,
    DateTime? reviewDate,
  }) async {
    final db = await database;

    // Su dung transaction de dam bao
    // viec doc va cap nhat du lieu nhat quan

    return db.transaction((txn) async {
      // 1. Lay flashcard theo ID

      final cards = await txn.query(
        'flashcards',
        where: 'id = ?',
        whereArgs: [flashcardId],
        limit: 1,
      );

      // Kiem tra flashcard co ton tai khong

      if (cards.isEmpty) {
        throw StateError(
          'Khong tim thay flashcard ID: $flashcardId',
        );
      }

      final card = cards.first;

      // 2. Lay trang thai SM-2 hien tai

      final repetitions = card['repetitions'] as int;

      final easeFactor =
          (card['ease_factor'] as num).toDouble();

      final interval = card['interval'] as int;

      // 3. Tinh toan lich on tap bang SM-2

      final result = Sm2Service.calculate(
        quality: quality,
        repetitions: repetitions,
        easeFactor: easeFactor,
        interval: interval,
        reviewDate: reviewDate,
      );

      // 4. Chuyen ngay on tiep theo sang TEXT
      // Dinh dang YYYY-MM-DD

      final nextReviewDate = result.nextReviewDate
          .toIso8601String()
          .substring(0, 10);

      // 5. Cap nhat trang thai flashcard vao SQLite

      await txn.update(
        'flashcards',
        {
          'repetitions': result.repetitions,
          'ease_factor': result.easeFactor,
          'interval': result.nextInterval,
          'next_review_date': nextReviewDate,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
          'is_synced': 0,
        },
        where: 'id = ?',
        whereArgs: [flashcardId],
      );

      // 6. Tra ve ket qua tinh toan SM-2

      return result;
    });
  }

  // ==========================================
  // 10. POMODORO SESSIONS & DAILY HABITS
  // ==========================================

  Future<int> insertPomodoroSession({
    required String mode,
    required int durationMinutes,
    required DateTime startTime,
    String quote = '',
    bool isCompleted = true,
  }) async {
    final db = await database;
    return db.insert('pomodoro_sessions', {
      'mode': mode,
      'start_time': startTime.toIso8601String(),
      'duration': durationMinutes,
      'quote': quote,
      'is_completed': isCompleted ? 1 : 0,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
      'is_synced': 0,
    });
  }

  Future<List<Map<String, Object?>>> getPomodoroSessions() async {
    final db = await database;
    return db.query(
      'pomodoro_sessions',
      orderBy: 'id DESC',
    );
  }

  Future<void> upsertDailyHabit({
    required String studyDate,
    required int studyMinutes,
    required bool isGoalCompleted,
    required int streakCount,
  }) async {
    final db = await database;
    final now = DateTime.now().toUtc().toIso8601String();
    final updated = await db.update(
      'daily_habits',
      {
        'study_minutes': studyMinutes,
        'is_goal_completed': isGoalCompleted ? 1 : 0,
        'streak_count': streakCount,
        'updated_at': now,
        'is_synced': 0,
      },
      where: 'study_date = ?',
      whereArgs: [studyDate],
    );
    if (updated == 0) {
      await db.insert('daily_habits', {
        'study_date': studyDate,
        'study_minutes': studyMinutes,
        'is_goal_completed': isGoalCompleted ? 1 : 0,
        'streak_count': streakCount,
        'updated_at': now,
        'is_synced': 0,
      });
    }
  }

  Future<List<Map<String, Object?>>> getDailyHabits({int limitDays = 60}) async {
    final db = await database;
    return db.query(
      'daily_habits',
      orderBy: 'study_date DESC',
      limit: limitDays,
    );
  }

  // ==========================================
  // 11. CLOUD SYNC HELPERS (SUPABASE)
  // ==========================================

  Future<List<Map<String, Object?>>> getUnsyncedRows(String table) async {
    final db = await database;
    return db.query(table, where: 'is_synced = 0', orderBy: 'id ASC');
  }

  Future<void> markRowSynced({
    required String table,
    required int localId,
    required String remoteId,
    required String updatedAt,
  }) async {
    final db = await database;
    await db.update(
      table,
      {
        'remote_id': remoteId,
        'updated_at': updatedAt,
        'is_synced': 1,
      },
      where: 'id = ?',
      whereArgs: [localId],
    );
  }

  Future<void> purgeLocalRow(String table, int localId) async {
    final db = await database;
    await db.delete(table, where: 'id = ?', whereArgs: [localId]);
  }

  Future<String?> getSubjectRemoteId(int localSubjectId) async {
    final db = await database;
    final rows = await db.query(
      'subjects',
      columns: ['remote_id'],
      where: 'id = ?',
      whereArgs: [localSubjectId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['remote_id'] as String?;
  }

  Future<int?> getLocalSubjectIdByRemoteId(String remoteId) async {
    final db = await database;
    final rows = await db.query(
      'subjects',
      columns: ['id'],
      where: 'remote_id = ?',
      whereArgs: [remoteId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['id'] as int;
  }

  Future<int?> upsertSubjectFromRemote(Map<String, dynamic> remote) async {
    final db = await database;
    final remoteId = remote['id'] as String;
    final deletedAt = remote['deleted_at'] as String?;
    final remoteUpdated = (remote['updated_at'] as String?) ??
        DateTime.now().toUtc().toIso8601String();

    final existing = await db.query(
      'subjects',
      where: 'remote_id = ?',
      whereArgs: [remoteId],
      limit: 1,
    );

    if (deletedAt != null) {
      if (existing.isNotEmpty) {
        await db.delete('subjects', where: 'id = ?', whereArgs: [existing.first['id']]);
      }
      return null;
    }

    if (existing.isEmpty) {
      return db.insert('subjects', {
        'name': (remote['name'] as String?) ?? 'Môn học',
        'color': (remote['color'] as String?) ?? '#4F46E5',
        'icon': (remote['icon'] as String?) ?? 'auto_stories',
        'remote_id': remoteId,
        'updated_at': remoteUpdated,
        'is_synced': 1,
        'is_deleted': 0,
      });
    }

    final local = existing.first;
    final localUpdated = local['updated_at'] as String?;
    if (localUpdated != null && localUpdated.compareTo(remoteUpdated) > 0) {
      return local['id'] as int;
    }

    final localId = local['id'] as int;
    await db.update(
      'subjects',
      {
        'name': (remote['name'] as String?) ?? local['name'],
        'color': (remote['color'] as String?) ?? local['color'],
        'icon': (remote['icon'] as String?) ?? local['icon'],
        'updated_at': remoteUpdated,
        'is_synced': 1,
        'is_deleted': 0,
      },
      where: 'id = ?',
      whereArgs: [localId],
    );
    return localId;
  }

  Future<void> upsertFlashcardFromRemote(Map<String, dynamic> remote) async {
    final db = await database;
    final remoteId = remote['id'] as String;
    final deletedAt = remote['deleted_at'] as String?;
    final remoteUpdated = (remote['updated_at'] as String?) ??
        DateTime.now().toUtc().toIso8601String();

    final existing = await db.query(
      'flashcards',
      where: 'remote_id = ?',
      whereArgs: [remoteId],
      limit: 1,
    );

    if (deletedAt != null) {
      if (existing.isNotEmpty) {
        await db.delete('flashcards', where: 'id = ?', whereArgs: [existing.first['id']]);
      }
      return;
    }

    final subjectRemoteId = remote['subject_id'] as String?;
    if (subjectRemoteId == null) return;
    final localSubjectId = await getLocalSubjectIdByRemoteId(subjectRemoteId);
    if (localSubjectId == null) return;

    final values = <String, Object?>{
      'subject_id': localSubjectId,
      'front_text': (remote['front_text'] as String?) ?? '',
      'back_text': (remote['back_text'] as String?) ?? '',
      'ipa': remote['ipa'] as String?,
      'example': remote['example'] as String?,
      'repetition_level': (remote['repetition_level'] as num?)?.toInt() ?? 0,
      'repetitions': (remote['repetitions'] as num?)?.toInt() ?? 0,
      'ease_factor': (remote['ease_factor'] as num?)?.toDouble() ?? 2.5,
      'interval': (remote['interval'] as num?)?.toInt() ?? 0,
      'next_review_date': ((remote['next_review_date'] as String?) ??
              DateTime.now().toIso8601String())
          .substring(0, 10),
      'remote_id': remoteId,
      'updated_at': remoteUpdated,
      'is_synced': 1,
      'is_deleted': 0,
    };

    if (existing.isEmpty) {
      await db.insert('flashcards', values);
      return;
    }

    final local = existing.first;
    final localUpdated = local['updated_at'] as String?;
    if (localUpdated != null && localUpdated.compareTo(remoteUpdated) > 0) {
      return;
    }
    await db.update(
      'flashcards',
      values,
      where: 'id = ?',
      whereArgs: [local['id']],
    );
  }

  Future<void> upsertPomodoroFromRemote(Map<String, dynamic> remote) async {
    final db = await database;
    final remoteId = remote['id'] as String;
    final existing = await db.query(
      'pomodoro_sessions',
      where: 'remote_id = ?',
      whereArgs: [remoteId],
      limit: 1,
    );
    if (existing.isNotEmpty) return;

    await db.insert('pomodoro_sessions', {
      'mode': (remote['mode'] as String?) ?? 'focus',
      'start_time': (remote['start_time'] as String?) ??
          DateTime.now().toUtc().toIso8601String(),
      'duration': (remote['duration'] as num?)?.toInt() ?? 25,
      'quote': (remote['quote'] as String?) ?? '',
      'is_completed': (remote['is_completed'] == true || remote['is_completed'] == 1)
          ? 1
          : 0,
      'remote_id': remoteId,
      'updated_at': (remote['updated_at'] as String?) ??
          DateTime.now().toUtc().toIso8601String(),
      'is_synced': 1,
    });
  }

  Future<void> upsertDailyHabitFromRemote(Map<String, dynamic> remote) async {
    final db = await database;
    final studyDate = ((remote['study_date'] as String?) ?? '').substring(0, 10);
    if (studyDate.isEmpty) return;

    final remoteId = remote['id'] as String?;
    final remoteUpdated = (remote['updated_at'] as String?) ??
        DateTime.now().toUtc().toIso8601String();
    final remoteMinutes = (remote['study_minutes'] as num?)?.toInt() ?? 0;
    final remoteStreak = (remote['streak_count'] as num?)?.toInt() ?? 0;
    final remoteCompleted =
        (remote['is_goal_completed'] == true || remote['is_goal_completed'] == 1)
            ? 1
            : 0;

    final existing = await db.query(
      'daily_habits',
      where: 'study_date = ?',
      whereArgs: [studyDate],
      limit: 1,
    );

    if (existing.isEmpty) {
      await db.insert('daily_habits', {
        'study_date': studyDate,
        'study_minutes': remoteMinutes,
        'is_goal_completed': remoteCompleted,
        'streak_count': remoteStreak,
        'remote_id': remoteId,
        'updated_at': remoteUpdated,
        'is_synced': 1,
      });
      return;
    }

    final local = existing.first;
    final localUpdated = local['updated_at'] as String?;
    if (localUpdated != null && localUpdated.compareTo(remoteUpdated) > 0) {
      return;
    }
    await db.update(
      'daily_habits',
      {
        'study_minutes': remoteMinutes,
        'is_goal_completed': remoteCompleted,
        'streak_count': remoteStreak,
        'remote_id': remoteId ?? local['remote_id'],
        'updated_at': remoteUpdated,
        'is_synced': 1,
      },
      where: 'id = ?',
      whereArgs: [local['id']],
    );
  }

  Future<void> markSubjectDocumentSynced({
    required int localId,
    required String remoteId,
    required String updatedAt,
    String? remotePath,
  }) async {
    final db = await database;
    await db.update(
      'subject_documents',
      {
        'remote_id': remoteId,
        'updated_at': updatedAt,
        if (remotePath != null) 'remote_path': remotePath,
        'is_synced': 1,
      },
      where: 'id = ?',
      whereArgs: [localId],
    );
  }

  Future<Map<String, Object?>?> getSubjectDocumentByRemoteId(
    String remoteId,
  ) async {
    final db = await database;
    final rows = await db.query(
      'subject_documents',
      where: 'remote_id = ?',
      whereArgs: [remoteId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first;
  }

  Future<void> upsertSubjectDocumentFromRemote(
    Map<String, dynamic> remote, {
    Uint8List? downloadedBytes,
  }) async {
    final db = await database;
    final remoteId = remote['id'] as String;
    final deletedAt = remote['deleted_at'] as String?;
    final remoteUpdated = (remote['updated_at'] as String?) ??
        DateTime.now().toUtc().toIso8601String();

    final existing = await db.query(
      'subject_documents',
      where: 'remote_id = ?',
      whereArgs: [remoteId],
      limit: 1,
    );

    if (deletedAt != null) {
      if (existing.isNotEmpty) {
        await db.delete(
          'subject_documents',
          where: 'id = ?',
          whereArgs: [existing.first['id']],
        );
      }
      return;
    }

    final subjectRemoteId = remote['subject_id'] as String?;
    if (subjectRemoteId == null) return;
    final localSubjectId = await getLocalSubjectIdByRemoteId(subjectRemoteId);
    if (localSubjectId == null) return;

    final existingBytes =
        existing.isNotEmpty ? existing.first['content_bytes'] : null;
    final values = <String, Object?>{
      'subject_id': localSubjectId,
      'file_name': (remote['file_name'] as String?) ?? 'document',
      'file_ext': (remote['file_ext'] as String?) ?? '',
      'file_size': (remote['file_size'] as num?)?.toInt() ?? 0,
      'content_bytes': downloadedBytes ?? existingBytes,
      'notes_text': (remote['notes_text'] as String?) ?? '',
      'summary_text': remote['summary_text'] as String?,
      'remote_path': remote['remote_path'] as String?,
      'remote_id': remoteId,
      'created_at': (remote['created_at'] as String?) ?? remoteUpdated,
      'updated_at': remoteUpdated,
      'is_synced': 1,
      'is_deleted': 0,
    };

    if (existing.isEmpty) {
      await db.insert('subject_documents', values);
      return;
    }

    final local = existing.first;
    final localUpdated = local['updated_at'] as String?;
    if (localUpdated != null && localUpdated.compareTo(remoteUpdated) > 0) {
      return;
    }
    await db.update(
      'subject_documents',
      values,
      where: 'id = ?',
      whereArgs: [local['id']],
    );
  }

  // ==========================================
  // 11. DONG DATABASE & RESET USER DATA
  // ==========================================

  /// Xóa dữ liệu học tập gắn với người dùng hiện tại khi đăng xuất hoặc đổi tài khoản
  Future<void> clearUserScopedData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('daily_habits');
      await txn.delete('pomodoro_sessions');
      await txn.delete('subject_documents');
      await txn.delete('flashcards');
      await txn.delete('subjects');
    });
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }
}
