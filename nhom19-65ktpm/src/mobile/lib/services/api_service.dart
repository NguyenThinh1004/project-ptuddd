import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pronunciation_service.dart';

class ApiException implements Exception {
  const ApiException(
    this.message, {
    this.statusCode,
    this.isNetworkError = false,
  });

  final String message;
  final int? statusCode;
  final bool isNetworkError;

  @override
  String toString() => message;
}

class ApiUser {
  const ApiUser({
    required this.id,
    required this.fullName,
    required this.email,
  });

  final String id;
  final String fullName;
  final String email;

  factory ApiUser.fromJson(Map<String, dynamic> json) {
    return ApiUser(
      id: json['id']?.toString() ?? '',
      fullName: json['full_name']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
    );
  }
}

class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.user,
    this.expiresIn = 86400,
  });

  final String accessToken;
  final ApiUser user;
  final int expiresIn;

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    final userRaw = json['user'];
    if (userRaw is! Map) {
      throw const FormatException('Thiếu thông tin người dùng từ máy chủ.');
    }
    return AuthSession(
      accessToken: json['access_token']?.toString() ?? '',
      expiresIn: (json['expires_in'] as num?)?.toInt() ?? 86400,
      user: ApiUser.fromJson(Map<String, dynamic>.from(userRaw)),
    );
  }
}

class AiGeneratedFlashcard {
  const AiGeneratedFlashcard({
    required this.front,
    required this.back,
    this.ipa,
  });

  final String front;
  final String back;
  final String? ipa;

  factory AiGeneratedFlashcard.fromJson(Map<String, dynamic> json) {
    return AiGeneratedFlashcard(
      front: json['front']?.toString() ?? '',
      back: json['back']?.toString() ?? '',
      ipa: json['ipa']?.toString(),
    );
  }
}

class AiGeneratedQuizQuestion {
  const AiGeneratedQuizQuestion({
    required this.question,
    required this.options,
    required this.correctOption,
    required this.correctIndex,
    required this.explanation,
  });

  final String question;
  final List<String> options;
  final String correctOption;
  final int correctIndex;
  final String explanation;

  factory AiGeneratedQuizQuestion.fromJson(Map<String, dynamic> json) {
    final rawOptions = (json['options'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList(growable: false);
    return AiGeneratedQuizQuestion(
      question: json['question']?.toString() ?? '',
      options: rawOptions,
      correctOption: json['correct_option']?.toString() ?? 'A',
      correctIndex: (json['correct_index'] as num?)?.toInt() ?? 0,
      explanation: json['explanation']?.toString() ?? '',
    );
  }
}

class AiStudyKitResult {
  const AiStudyKitResult({
    required this.summary,
    required this.keyPoints,
    required this.flashcards,
    required this.quiz,
    required this.sourceCharCount,
    required this.usedFallbackParser,
    required this.model,
  });

  final String summary;
  final List<String> keyPoints;
  final List<AiGeneratedFlashcard> flashcards;
  final List<AiGeneratedQuizQuestion> quiz;
  final int sourceCharCount;
  final bool usedFallbackParser;
  final String model;

  factory AiStudyKitResult.fromJson(Map<String, dynamic> json) {
    final rawPoints = json['key_points'] as List<dynamic>? ?? const [];
    final rawCards = json['flashcards'] as List<dynamic>? ?? const [];
    final rawQuiz = json['quiz'] as List<dynamic>? ?? const [];

    return AiStudyKitResult(
      summary: json['summary']?.toString() ?? '',
      keyPoints: rawPoints.map((e) => e.toString()).toList(growable: false),
      flashcards: rawCards
          .whereType<Map>()
          .map((e) => AiGeneratedFlashcard.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false),
      quiz: rawQuiz
          .whereType<Map>()
          .map((e) => AiGeneratedQuizQuestion.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false),
      sourceCharCount: (json['source_char_count'] as num?)?.toInt() ?? 0,
      usedFallbackParser: json['used_fallback_parser'] as bool? ?? false,
      model: json['model']?.toString() ?? 'gemini-3.8-flash',
    );
  }
}

class ApiService {
  ApiService({
    Dio? dio,
    String? baseUrl,
    String? accessToken,
  })  : _accessToken = accessToken,
        _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl ?? defaultBaseUrl,
                connectTimeout: const Duration(seconds: 8),
                sendTimeout: const Duration(seconds: 30),
                receiveTimeout: const Duration(seconds: 90),
              ),
            ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = _accessToken;
          if (token != null &&
              token.isNotEmpty &&
              !options.path.startsWith('/api/auth/login') &&
              !options.path.startsWith('/api/auth/register')) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
      ),
    );
  }

  static final ApiService instance = ApiService();

  static const String _tokenPrefsKey = 'studymate_jwt_token';
  static const String _baseUrlPrefsKey = 'studymate_api_base_url';

  final Dio _dio;
  String? _accessToken;

  String? get accessToken => _accessToken;
  bool get hasToken => _accessToken != null && _accessToken!.isNotEmpty;
  String get baseUrl => _dio.options.baseUrl;

  static String get defaultBaseUrl {
    const configuredUrl = String.fromEnvironment('STUDYMATE_API_BASE_URL');
    if (configuredUrl.isNotEmpty) {
      return configuredUrl.endsWith('/')
          ? configuredUrl.substring(0, configuredUrl.length - 1)
          : configuredUrl;
    }

    final host = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? '10.0.2.2'
        : '127.0.0.1';
    return 'http://$host:8000';
  }

  void setAccessToken(String? token) {
    _accessToken = token;
  }

  void setBaseUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return;
    _dio.options.baseUrl =
        trimmed.endsWith('/') ? trimmed.substring(0, trimmed.length - 1) : trimmed;
  }

  Future<void> loadSavedSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedToken = prefs.getString(_tokenPrefsKey);
      if (savedToken != null && savedToken.isNotEmpty) {
        _accessToken = savedToken;
      }
      final savedUrl = prefs.getString(_baseUrlPrefsKey);
      if (savedUrl != null && savedUrl.isNotEmpty) {
        setBaseUrl(savedUrl);
      }
    } catch (_) {
      // Ignore storage failures in test/restricted environments.
    }
  }

  Future<void> persistBaseUrl(String url) async {
    setBaseUrl(url);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_baseUrlPrefsKey, baseUrl);
    } catch (_) {}
  }

  Future<void> _persistToken(String? token) async {
    _accessToken = token;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (token == null || token.isEmpty) {
        await prefs.remove(_tokenPrefsKey);
      } else {
        await prefs.setString(_tokenPrefsKey, token);
      }
    } catch (_) {}
  }

  Future<void> clearSession() => _persistToken(null);

  Future<AuthSession> register({
    required String fullName,
    required String email,
    required String password,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/auth/register',
        data: {
          'full_name': fullName,
          'email': email,
          'password': password,
        },
        options: Options(receiveTimeout: const Duration(seconds: 6)),
      );
      final session = AuthSession.fromJson(_requireMap(response.data));
      await _persistToken(session.accessToken);
      return session;
    } on DioException catch (error) {
      throw _mapDioException(error);
    } on FormatException catch (error) {
      throw ApiException(error.message);
    }
  }

  Future<AuthSession> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/auth/login',
        data: {
          'email': email,
          'password': password,
        },
        options: Options(receiveTimeout: const Duration(seconds: 6)),
      );
      final session = AuthSession.fromJson(_requireMap(response.data));
      await _persistToken(session.accessToken);
      return session;
    } on DioException catch (error) {
      throw _mapDioException(error);
    } on FormatException catch (error) {
      throw ApiException(error.message);
    }
  }

  Future<ApiUser> fetchCurrentUser() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/api/auth/me');
      return ApiUser.fromJson(_requireMap(response.data));
    } on DioException catch (error) {
      throw _mapDioException(error);
    }
  }

  Future<PronunciationResult> evaluateSpeech({
    required Uint8List audioBytes,
    required String targetText,
    String filename = 'pronunciation.wav',
  }) async {
    final formData = FormData.fromMap({
      'target_text': targetText,
      'audio': MultipartFile.fromBytes(audioBytes, filename: filename),
    });

    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/speech/evaluate',
        data: formData,
      );
      return PronunciationResult.fromJson(_requireMap(response.data));
    } on DioException catch (error) {
      throw _mapDioException(error);
    } on FormatException {
      throw const ApiException('Backend trả về kết quả phát âm không hợp lệ.');
    }
  }

  Future<AiStudyKitResult> generateFlashcards({
    String? text,
    Uint8List? fileBytes,
    String? fileName,
    int numFlashcards = 6,
    int numQuiz = 4,
    String language = 'auto',
  }) async {
    final map = <String, dynamic>{
      'num_flashcards': numFlashcards,
      'num_quiz': numQuiz,
      'language': language,
    };
    if (text != null && text.trim().isNotEmpty) {
      map['text'] = text.trim();
    }
    if (fileBytes != null && fileBytes.isNotEmpty) {
      map['file'] = MultipartFile.fromBytes(
        fileBytes,
        filename: (fileName != null && fileName.isNotEmpty)
            ? fileName
            : 'lesson.txt',
      );
    }

    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/ai/generate-flashcards',
        data: FormData.fromMap(map),
        options: Options(receiveTimeout: const Duration(seconds: 120)),
      );
      return AiStudyKitResult.fromJson(_requireMap(response.data));
    } on DioException catch (error) {
      throw _mapDioException(error);
    } on FormatException {
      throw const ApiException('Backend trả về dữ liệu Flashcards không hợp lệ.');
    }
  }

  Map<String, dynamic> _requireMap(Object? data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    throw const FormatException('Phản hồi từ máy chủ không đúng định dạng JSON.');
  }

  ApiException _mapDioException(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
        return ApiException(
          'Không thể kết nối tới máy chủ ($baseUrl) — quá thời gian chờ. Hãy kiểm tra Backend đang chạy và đúng địa chỉ.',
          isNetworkError: true,
        );
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const ApiException(
          'Máy chủ AI xử lý quá lâu (quá thời gian phản hồi). Vui lòng thử lại sau ít giây.',
          isNetworkError: true,
        );
      case DioExceptionType.connectionError:
        return const ApiException(
          'Không có kết nối Internet hoặc máy chủ Backend chưa sẵn sàng. Vui lòng thử lại sau.',
          isNetworkError: true,
        );
      case DioExceptionType.cancel:
        return const ApiException('Yêu cầu đã bị hủy.');
      case DioExceptionType.badCertificate:
        return const ApiException(
          'Lỗi chứng chỉ bảo mật khi kết nối máy chủ.',
          isNetworkError: true,
        );
      case DioExceptionType.unknown:
        if (error.error is SocketException ||
            error.error is TimeoutException ||
            (error.message?.contains('SocketException') ?? false)) {
          return const ApiException(
            'Mất kết nối Internet. Vui lòng kiểm tra Wi-Fi/4G hoặc địa chỉ máy chủ.',
            isNetworkError: true,
          );
        }
        return const ApiException(
          'Đã xảy ra sự cố kết nối mạng. Vui lòng thử lại.',
          isNetworkError: true,
        );
      case DioExceptionType.badResponse:
        final statusCode = error.response?.statusCode;
        final data = error.response?.data;
        final detail = data is Map ? data['detail']?.toString() : null;

        if (statusCode == 401) {
          return ApiException(
            detail ?? 'Phiên đăng nhập đã hết hạn hoặc thiếu JWT Token. Vui lòng đăng nhập lại.',
            statusCode: statusCode,
          );
        }
        if (statusCode == 413) {
          return ApiException(
            detail ?? 'Tệp tải lên vượt quá dung lượng cho phép.',
            statusCode: statusCode,
          );
        }
        if (statusCode == 503) {
          return ApiException(
            detail ?? 'Dịch vụ AI trên máy chủ hiện chưa sẵn sàng.',
            statusCode: statusCode,
          );
        }
        return ApiException(
          detail ?? 'Máy chủ gặp lỗi (HTTP ${statusCode ?? 'không xác định'}).',
          statusCode: statusCode,
        );
    }
  }
}
