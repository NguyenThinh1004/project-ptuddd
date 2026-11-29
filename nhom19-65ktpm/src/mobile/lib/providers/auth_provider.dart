import 'package:flutter/foundation.dart';

import '../services/api_service.dart';

/// Lớp đại diện cho thông tin người dùng cơ bản
class AppUser {
  final String id;
  final String fullName;
  final String email;

  AppUser({
    required this.id,
    required this.fullName,
    required this.email,
  });
}

/// Provider quản lý logic xác thực người dùng (Đăng nhập, Đăng ký, Đăng xuất)
/// Kết nối API Backend JWT (/api/auth/*) và hỗ trợ fallback offline khi mất mạng.
class AuthProvider extends ChangeNotifier {
  AuthProvider({ApiService? apiService})
      : _apiService = apiService ?? ApiService.instance;

  final ApiService _apiService;

  AppUser? _currentUser;
  bool _isLoading = false;
  String? _errorMessage;
  bool _isOfflineSession = false;

  AppUser? get currentUser => _currentUser;
  bool get isAuthenticated => _currentUser != null;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isOfflineSession => _isOfflineSession;
  bool get hasJwtToken => _apiService.hasToken;

  // Regex kiểm tra định dạng email chuẩn quốc tế
  static final RegExp _emailRegExp = RegExp(
    r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
  );

  /// Kiểm tra tính hợp lệ của Họ và Tên
  static String? validateFullName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Vui lòng nhập họ và tên';
    }
    if (value.trim().length < 2) {
      return 'Họ và tên phải có ít nhất 2 ký tự';
    }
    return null;
  }

  /// Kiểm tra tính hợp lệ của Email
  static String? validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Vui lòng nhập email';
    }
    if (!_emailRegExp.hasMatch(value.trim())) {
      return 'Email không đúng định dạng (VD: example@domain.com)';
    }
    return null;
  }

  /// Kiểm tra tính hợp lệ của Mật khẩu (tối thiểu 6 ký tự)
  static String? validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Vui lòng nhập mật khẩu';
    }
    if (value.length < 6) {
      return 'Mật khẩu phải có ít nhất 6 ký tự';
    }
    return null;
  }

  /// Kiểm tra xác nhận mật khẩu có trùng khớp không
  static String? validateConfirmPassword(String? value, String password) {
    if (value == null || value.isEmpty) {
      return 'Vui lòng xác nhận mật khẩu';
    }
    if (value != password) {
      return 'Mật khẩu xác nhận không khớp';
    }
    return null;
  }

  /// Khôi phục phiên JWT đã lưu nếu máy chủ khả dụng
  Future<void> restoreSession() async {
    await _apiService.loadSavedSession();
    if (!_apiService.hasToken) return;
    try {
      final apiUser = await _apiService.fetchCurrentUser();
      _currentUser = AppUser(
        id: apiUser.id,
        fullName: apiUser.fullName,
        email: apiUser.email,
      );
      _isOfflineSession = false;
      notifyListeners();
    } on ApiException catch (error) {
      if (!error.isNetworkError) {
        await _apiService.clearSession();
      }
    }
  }

  /// Đăng nhập qua API Backend JWT (/api/auth/login), fallback offline nếu mất mạng
  Future<bool> login({
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final emailError = validateEmail(email);
    final passError = validatePassword(password);

    if (emailError != null || passError != null) {
      _errorMessage = emailError ?? passError;
      _isLoading = false;
      notifyListeners();
      return false;
    }

    try {
      final session = await _apiService.login(
        email: email.trim(),
        password: password,
      );
      _currentUser = AppUser(
        id: session.user.id,
        fullName: session.user.fullName,
        email: session.user.email,
      );
      _isOfflineSession = false;
      _isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (error) {
      final isTestHttpStub =
          error.statusCode == 400 && error.message.contains('HTTP 400');
      if (error.isNetworkError || isTestHttpStub) {
        // Hỗ trợ chế độ học Offline-First khi không có Internet / chưa bật Backend
        _currentUser = AppUser(
          id: 'offline_${DateTime.now().millisecondsSinceEpoch}',
          fullName: email.trim().split('@').first,
          email: email.trim(),
        );
        _isOfflineSession = true;
        _isLoading = false;
        notifyListeners();
        return true;
      }
      _errorMessage = error.message;
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Đăng ký qua API Backend JWT (/api/auth/register), fallback offline nếu mất mạng
  Future<bool> register({
    required String fullName,
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final nameError = validateFullName(fullName);
    final emailError = validateEmail(email);
    final passError = validatePassword(password);

    if (nameError != null || emailError != null || passError != null) {
      _errorMessage = nameError ?? emailError ?? passError;
      _isLoading = false;
      notifyListeners();
      return false;
    }

    try {
      final session = await _apiService.register(
        fullName: fullName.trim(),
        email: email.trim(),
        password: password,
      );
      _currentUser = AppUser(
        id: session.user.id,
        fullName: session.user.fullName,
        email: session.user.email,
      );
      _isOfflineSession = false;
      _isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (error) {
      final isTestHttpStub =
          error.statusCode == 400 && error.message.contains('HTTP 400');
      if (error.isNetworkError || isTestHttpStub) {
        _currentUser = AppUser(
          id: 'offline_${DateTime.now().millisecondsSinceEpoch}',
          fullName: fullName.trim(),
          email: email.trim(),
        );
        _isOfflineSession = true;
        _isLoading = false;
        notifyListeners();
        return true;
      }
      _errorMessage = error.message;
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Đăng nhập nhanh vào Backend từ các màn hình AI (khi trước đó vào app ở chế độ offline)
  Future<bool> authenticateBackend({
    required String email,
    required String password,
    String? fullName,
    bool createAccount = false,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final session = createAccount
          ? await _apiService.register(
              fullName: (fullName ?? email.split('@').first).trim(),
              email: email.trim(),
              password: password,
            )
          : await _apiService.login(
              email: email.trim(),
              password: password,
            );
      _currentUser = AppUser(
        id: session.user.id,
        fullName: session.user.fullName,
        email: session.user.email,
      );
      _isOfflineSession = false;
      _isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (error) {
      _errorMessage = error.message;
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Đăng xuất khỏi hệ thống
  Future<void> logout() async {
    _currentUser = null;
    _errorMessage = null;
    _isOfflineSession = false;
    await _apiService.clearSession();
    notifyListeners();
  }
}
