import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile/providers/auth_provider.dart';
import 'package:mobile/services/api_service.dart';
import 'package:mobile/services/audio_services.dart';
import 'package:mobile/services/flashcard_repository.dart';
import 'package:mobile/services/pomodoro_database_helper.dart';
import 'package:mobile/services/pronunciation_service.dart';
import 'package:mobile/services/sm2_service.dart';
import 'package:mobile/views/flashcards/ai_flashcards_screen.dart';
import 'package:mobile/views/flashcards/flashcard_deck_screen.dart';
import 'package:mobile/views/pronunciation/pronunciation_screen.dart';
import 'package:provider/provider.dart';

typedef _DioResponder = Future<ResponseBody> Function(
  RequestOptions options,
  Uint8List bodyBytes,
);

class _MockDioAdapter implements HttpClientAdapter {
  _MockDioAdapter(this._responder);

  final _DioResponder _responder;
  final List<RequestOptions> recordedRequests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    recordedRequests.add(options);
    final builder = BytesBuilder(copy: false);
    if (requestStream != null) {
      await for (final chunk in requestStream) {
        builder.add(chunk);
      }
    }
    return _responder(options, builder.takeBytes());
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Object data, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(data),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

class _FakeTtsService implements EnglishTtsService {
  final List<String> spokenTexts = [];
  bool stopped = false;

  @override
  Future<void> speak(String text) async {
    spokenTexts.add(text);
  }

  @override
  Future<void> stop() async {
    stopped = true;
  }
}

class _FakeSttService implements OnDeviceSttService {
  final String simulatedWords = 'practice makes perfect every single day';
  bool _listening = false;

  @override
  bool get isListening => _listening;

  @override
  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String message)? onError,
  }) async {
    return true;
  }

  @override
  Future<void> startListening({
    required void Function(String words, bool isFinal) onResult,
    String localeId = 'en_US',
  }) async {
    _listening = true;
    onResult(simulatedWords, false);
  }

  @override
  Future<void> stopListening() async {
    _listening = false;
  }

  @override
  Future<void> cancel() async {
    _listening = false;
  }
}

class _InMemoryFlashcardRepo implements FlashcardRepository {
  final List<FlashcardCategory> categories = [
    const FlashcardCategory(id: 1, name: 'Tiếng Anh', cardCount: 0),
  ];
  final List<StudyFlashcard> savedCards = [];
  final List<SubjectDocument> documents = [];

  @override
  Future<int> createCard({
    required int subjectId,
    required String front,
    required String back,
    String? ipa,
    String? example,
  }) async {
    final id = savedCards.length + 1;
    savedCards.add(
      StudyFlashcard(
        id: id,
        subjectId: subjectId,
        front: front,
        back: back,
        ipa: ipa,
        example: example,
        repetitions: 0,
        easeFactor: 2.5,
        interval: 0,
        nextReviewDate: DateTime(2026),
      ),
    );
    return id;
  }

  @override
  Future<int> createCategory(String name) async {
    final id = categories.length + 1;
    categories.add(FlashcardCategory(id: id, name: name, cardCount: 0));
    return id;
  }

  @override
  Future<void> deleteCard(int cardId) async {}

  @override
  Future<void> deleteCategory(int subjectId) async {}

  @override
  Future<List<StudyFlashcard>> getCards(int subjectId) async => savedCards;

  @override
  Future<List<FlashcardCategory>> getCategories() async => categories;

  @override
  Future<List<StudyFlashcard>> getDueCards(int subjectId) async => savedCards;

  @override
  Future<void> renameCategory(int subjectId, String name) async {}

  @override
  Future<Sm2Result> reviewCard({
    required StudyFlashcard card,
    required int quality,
  }) async {
    return Sm2Result(
      repetitions: 1,
      easeFactor: 2.5,
      nextInterval: 1,
      nextReviewDate: DateTime(2026),
    );
  }

  @override
  Future<void> updateCard({
    required int cardId,
    required String front,
    required String back,
    String? ipa,
    String? example,
  }) async {}

  @override
  Future<List<SubjectDocument>> getDocuments(int subjectId) async =>
      documents.where((d) => d.subjectId == subjectId).toList();

  @override
  Future<int> saveDocument({
    required int subjectId,
    required String fileName,
    String fileExt = '',
    int fileSize = 0,
    Uint8List? contentBytes,
    String notesText = '',
    String? summaryText,
    String? remotePath,
  }) async {
    final docId = documents.length + 1;
    documents.insert(
      0,
      SubjectDocument(
        id: docId,
        subjectId: subjectId,
        fileName: fileName,
        fileExt: fileExt,
        fileSize: fileSize,
        contentBytes: contentBytes,
        notesText: notesText,
        summaryText: summaryText,
        remotePath: remotePath,
        createdAt: DateTime(2026, 11, 30),
      ),
    );
    return docId;
  }

  @override
  Future<void> deleteDocument(int documentId) async {
    documents.removeWhere((d) => d.id == documentId);
  }

  @override
  Future<void> updateDocumentSummary({
    required int documentId,
    required String summaryText,
  }) async {
    final idx = documents.indexWhere((d) => d.id == documentId);
    if (idx < 0) return;
    final old = documents[idx];
    documents[idx] = SubjectDocument(
      id: old.id,
      subjectId: old.subjectId,
      fileName: old.fileName,
      fileExt: old.fileExt,
      fileSize: old.fileSize,
      contentBytes: old.contentBytes,
      notesText: old.notesText,
      summaryText: summaryText,
      remotePath: old.remotePath,
      createdAt: old.createdAt,
    );
  }
}

void main() {
  group('ApiService (Dio) & Network Error Handling', () {
    test('login stores JWT and generateFlashcards attaches Bearer header',
        () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000'));
      late _MockDioAdapter adapter;
      adapter = _MockDioAdapter((options, bodyBytes) async {
        if (options.path == '/api/auth/login') {
          return _jsonResponse({
            'access_token': 'jwt_token_123',
            'token_type': 'bearer',
            'expires_in': 86400,
            'user': {
              'id': 'usr_1',
              'full_name': 'Thinh',
              'email': 'thinh@studymate.ai',
            },
          });
        }
        if (options.path == '/api/ai/generate-flashcards') {
          expect(options.headers['Authorization'], 'Bearer jwt_token_123');
          return _jsonResponse({
            'summary': 'Tom tat bai hoc ve Spaced Repetition.',
            'key_points': ['On tap ngat quang giup nho lau'],
            'flashcards': [
              {
                'front': 'Spaced Repetition',
                'back': 'Lap lai ngat quang',
                'ipa': '/speɪst ˌrep.əˈtɪʃ.ən/',
              }
            ],
            'quiz': [
              {
                'question': 'Spaced repetition dung de lam gi?',
                'options': ['Tang tri nho dai han', 'Nen file', 'Ve do thi', 'Gui mail'],
                'correct_option': 'A',
                'correct_index': 0,
                'explanation': 'Giup chong quen theo duong cong Ebbinghaus.',
              }
            ],
            'source_char_count': 64,
            'used_fallback_parser': false,
            'model': 'gemini-2.5-flash',
          });
        }
        throw StateError('Unexpected path: ${options.path}');
      });
      dio.httpClientAdapter = adapter;

      final api = ApiService(dio: dio);
      final session = await api.login(
        email: 'thinh@studymate.ai',
        password: 'Password123',
      );
      expect(session.accessToken, 'jwt_token_123');
      expect(api.hasToken, isTrue);

      final kit = await api.generateFlashcards(
        text: 'Spaced repetition is an evidence-based learning technique.',
        fileBytes: Uint8List.fromList(utf8.encode('extra note')),
        fileName: 'note.txt',
      );
      expect(kit.summary, contains('Spaced Repetition'));
      expect(kit.flashcards.single.front, 'Spaced Repetition');
      expect(kit.quiz.single.correctOption, 'A');
    });

    test('evaluateSpeech calls /api/speech/evaluate and maps network errors',
        () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000'));
      dio.httpClientAdapter = _MockDioAdapter((options, bodyBytes) async {
        expect(options.path, '/api/speech/evaluate');
        return _jsonResponse({
          'overall_score': 88.5,
          'score': 88.5,
          'target_text': 'hello world',
          'transcript': 'hello world',
          'words': [
            {
              'word': 'hello',
              'ipa': '/həˈloʊ/',
              'score': 100,
              'status': 'correct',
            }
          ],
        });
      });

      final api = ApiService(dio: dio);
      final speechResult = await api.evaluateSpeech(
        audioBytes: Uint8List.fromList([1, 2, 3, 4]),
        targetText: 'hello world',
      );
      expect(speechResult.score, 88.5);
      expect(speechResult.words.single.status, PronunciationWordStatus.correct);

      // Network timeout produces friendly Vietnamese ApiException
      final offlineDio = Dio(BaseOptions(baseUrl: 'http://localhost:8000'));
      offlineDio.httpClientAdapter = _MockDioAdapter((options, _) async {
        throw DioException.connectionTimeout(
          timeout: const Duration(seconds: 8),
          requestOptions: options,
        );
      });
      final offlineApi = ApiService(dio: offlineDio);
      expect(
        () => offlineApi.generateFlashcards(text: 'Valid content over twenty chars.'),
        throwsA(
          isA<ApiException>().having((e) => e.isNetworkError, 'isNetworkError', isTrue),
        ),
      );
    });
  });

  group('AuthProvider Backend & Offline Fallback', () {
    test('authenticates online with JWT and handles 401 vs network offline',
        () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000'));
      dio.httpClientAdapter = _MockDioAdapter((options, _) async {
        final payload = jsonDecode(utf8.decode(
          // options.data is Map here
          utf8.encode(jsonEncode(options.data)),
        )) as Map<String, dynamic>;
        if (payload['password'] == 'wrongpass') {
          throw DioException.badResponse(
            statusCode: 401,
            requestOptions: options,
            response: Response(
              requestOptions: options,
              statusCode: 401,
              data: {'detail': 'Email hoặc mật khẩu không chính xác.'},
            ),
          );
        }
        return _jsonResponse({
          'access_token': 'jwt_abc',
          'expires_in': 3600,
          'user': {
            'id': 'usr_2',
            'full_name': 'Yen',
            'email': 'yen@studymate.ai',
          },
        });
      });
      final provider = AuthProvider(apiService: ApiService(dio: dio));

      final bad = await provider.login(
        email: 'yen@studymate.ai',
        password: 'wrongpass',
      );
      expect(bad, isFalse);
      expect(provider.errorMessage, contains('không chính xác'));

      final ok = await provider.login(
        email: 'yen@studymate.ai',
        password: 'Password123',
      );
      expect(ok, isTrue);
      expect(provider.hasJwtToken, isTrue);
      expect(provider.isOfflineSession, isFalse);
    });
  });

  group('Audio Plugins & UI Integration Tests', () {
    testWidgets('PronunciationScreen speaks TTS and supports On-Device STT mode',
        (tester) async {
      final tts = _FakeTtsService();
      final stt = _FakeSttService();
      final service = PronunciationService(
        client: MockClient((_) async => http.Response('{}', 200)),
        apiBaseUri: Uri.parse('http://127.0.0.1:8000'),
      );
      addTearDown(service.close);

      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: PronunciationScreen(
            service: service,
            ttsService: tts,
            sttService: stt,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Nghe giọng đọc mẫu'));
      await tester.pump();
      expect(tts.spokenTexts, [pronunciationReferenceText]);

      await tester.tap(find.text('STT On-Device (Offline)'));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.mic_rounded));
      await tester.pump();
      expect(find.textContaining('Nghe được (On-Device):'), findsOneWidget);

      await tester.ensureVisible(find.byIcon(Icons.stop_rounded));
      await tester.tap(find.byIcon(Icons.stop_rounded));
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('Kết quả STT On-Device'), findsOneWidget);

      // Verify custom sentence picker updates the active practice sentence
      await tester.ensureVisible(find.text('Đổi câu'));
      await tester.tap(find.text('Đổi câu'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).first,
        'Knowledge is power',
      );
      await tester.tap(find.text('Dùng câu này'));
      await tester.pumpAndSettle();
      expect(find.text('Knowledge is power'), findsOneWidget);

      await tester.ensureVisible(find.text('Nghe giọng đọc mẫu'));
      await tester.tap(find.text('Nghe giọng đọc mẫu'));
      await tester.pump();
      expect(tts.spokenTexts.last, 'Knowledge is power');
    });

    testWidgets('AiFlashcardsScreen generates flashcards & quiz and saves to repo',
        (tester) async {
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000'));
      dio.httpClientAdapter = _MockDioAdapter((options, _) async {
        return _jsonResponse({
          'summary': 'Tom tat: Pomodoro giup hoc tap trung trong 25 phut.',
          'key_points': ['25 phut hoc, 5 phut nghi'],
          'flashcards': [
            {
              'front': 'Pomodoro',
              'back': 'Ky thuat quan ly thoi gian 25/5',
              'ipa': null,
            }
          ],
          'quiz': [
            {
              'question': 'Mot phien Pomodoro tieu chuan dai bao lau?',
              'options': ['25 phut', '5 phut', '60 phut', '120 phut'],
              'correct_option': 'A',
              'correct_index': 0,
              'explanation': 'Tieu chuan la 25 phut tap trung.',
            }
          ],
          'source_char_count': 55,
          'used_fallback_parser': false,
          'model': 'gemini-2.5-flash',
        });
      });

      final api = ApiService(dio: dio, accessToken: 'valid_jwt');
      final repo = _InMemoryFlashcardRepo();
      final tts = _FakeTtsService();

      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AuthProvider(apiService: api)),
          ],
          child: MaterialApp(
            home: AiFlashcardsScreen(
              categories: repo.categories,
              repository: repo,
              apiService: api,
              ttsService: tts,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField).first,
        'Ky thuat Pomodoro chia thoi gian hoc thanh cac phien 25 phut.',
      );
      await tester.tap(find.text('Tạo tóm tắt, Flashcards & Quiz'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Tom tat: Pomodoro'), findsOneWidget);
      expect(find.text('Pomodoro'), findsOneWidget);
      expect(find.text('Làm Quiz AI (1 câu)'), findsOneWidget);

      await tester.tap(find.text('Lưu tất cả thẻ vào SQLite'));
      await tester.pumpAndSettle();
      expect(repo.savedCards, hasLength(1));
      expect(repo.savedCards.single.front, 'Pomodoro');
    });

    testWidgets(
        'FlashcardDeckScreen stores documents and uses them with text for AI flashcards',
        (tester) async {
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000'));
      dio.httpClientAdapter = _MockDioAdapter((options, _) async {
        return _jsonResponse({
          'summary': 'Tom tat tai lieu PDF: Spaced repetition.',
          'key_points': ['On tap ngat quang'],
          'flashcards': [
            {
              'front': 'SM-2',
              'back': 'Thuat toan lap lai ngat quang',
              'ipa': null,
            }
          ],
          'quiz': [
            {
              'question': 'SM-2 dung de lam gi?',
              'options': ['On tap', 'Nghe nhac', 'Ve tranh', 'Choigame'],
              'correct_option': 'A',
              'correct_index': 0,
              'explanation': 'SM-2 toi uu lich on tap.',
            }
          ],
          'source_char_count': 42,
          'used_fallback_parser': false,
          'model': 'gemini-3.8-flash',
        });
      });

      final api = ApiService(dio: dio, accessToken: 'valid_jwt');
      final repo = _InMemoryFlashcardRepo();
      final tts = _FakeTtsService();

      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AuthProvider(apiService: api)),
          ],
          child: MaterialApp(
            home: FlashcardDeckScreen(
              category: repo.categories.first,
              repository: repo,
              initialTabIndex: 1,
              apiService: api,
              ttsService: tts,
              documentPicker: () async => PickedDocumentData(
                fileName: 'lecture_sm2.pdf',
                bytes: Uint8List.fromList([37, 80, 68, 70]),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Lưu tài liệu vào kho môn học
      await tester.tap(find.text('Lưu tài liệu'));
      await tester.pumpAndSettle();
      // Đóng SnackBar nếu đang che vùng thao tác phía dưới
      ScaffoldMessenger.of(
        tester.element(find.byType(SubjectDocumentsAiView)),
      ).clearSnackBars();
      await tester.pumpAndSettle();
      expect(repo.documents, hasLength(1));
      expect(repo.documents.single.fileName, 'lecture_sm2.pdf');
      expect(find.text('Kho tài liệu Tiếng Anh (1)'), findsOneWidget);

      // Kết hợp thêm văn bản + file đã lưu để AI tạo thẻ và quiz
      final verticalScrollable = find
          .descendant(
            of: find.byType(SubjectDocumentsAiView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byType(TextField).first,
        200,
        scrollable: verticalScrollable,
      );
      await tester.enterText(
        find.byType(TextField).first,
        'Chu thich them ve SM-2 de AI tao the chinh xac hon.',
      );
      final generateBtn = find.text('Tạo tóm tắt, Flashcards & Quiz');
      await tester.scrollUntilVisible(
        generateBtn,
        200,
        scrollable: verticalScrollable,
      );
      await tester.drag(verticalScrollable, const Offset(0, -160));
      await tester.pumpAndSettle();
      await tester.tap(generateBtn);
      await tester.pumpAndSettle();

      final saveBtn = find.text('Lưu tất cả thẻ vào môn Tiếng Anh');
      await tester.scrollUntilVisible(
        saveBtn,
        200,
        scrollable: verticalScrollable,
      );
      await tester.ensureVisible(saveBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('Tom tat tai lieu PDF'), findsWidgets);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();
      expect(repo.savedCards, hasLength(1));
      expect(repo.savedCards.single.front, 'SM-2');
    });

    test('PomodoroRecord maps cleanly to DatabaseHelper v4 pomodoro_sessions schema',
        () {
      final now = DateTime(2026, 11, 29, 23, 30);
      final record = PomodoroRecord(
        id: 10,
        mode: 'focus',
        durationMinutes: 25,
        completedAt: now,
        quote: 'Stay focused',
      );
      final map = record.toMap();
      expect(map['mode'], 'focus');
      expect(map['duration'], 25);
      expect(map['start_time'], now.toIso8601String());
      expect(map['quote'], 'Stay focused');
      expect(map['is_completed'], 1);

      final restored = PomodoroRecord.fromMap(map);
      expect(restored.id, 10);
      expect(restored.mode, 'focus');
      expect(restored.durationMinutes, 25);
      expect(restored.quote, 'Stay focused');
    });
  });
}
