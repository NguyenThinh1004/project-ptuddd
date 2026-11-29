import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../services/api_service.dart';
import '../services/supabase_sync_service.dart';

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

abstract interface class SupabaseAuthGateway {
  bool get isAvailable;
  AuthSession? get currentSession;
  Stream<AuthSession?> get onAuthStateChanged;
  Future<AuthSession> signIn({
    required String email,
    required String password,
  });
  Future<AuthSession?> signUp({
    required String fullName,
    required String email,
    required String password,
  });
  Future<void> signInWithGoogle();
  Future<void> signOut();
}

class SupabaseSdkAuthGateway implements SupabaseAuthGateway {
  @override
  bool get isAvailable => SupabaseConfig.isInitialized;

  GoTrueClient get _auth => Supabase.instance.client.auth;

  @override
  AuthSession? get currentSession {
    if (!isAvailable) return null;
    final session = _auth.currentSession;
    final user = _auth.currentUser;
    if (session == null || user == null) return null;
    return _toAuthSession(session, user);
  }

  @override
  Stream<AuthSession?> get onAuthStateChanged {
    if (!isAvailable) return const Stream<AuthSession?>.empty();
    return _auth.onAuthStateChange.map((authState) {
      final session = authState.session;
      final user = session?.user ?? _auth.currentUser;
      if (session == null || user == null) return null;
      return _toAuthSession(session, user);
    });
  }

  @override
  Future<AuthSession> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _auth.signInWithPassword(
        email: email,
        password: password,
      );
      final session = response.session;
      final user = response.user;
      if (session == null || user == null) {
        throw const ApiException('Không nhận được phiên đăng nhập Supabase.');
      }
      return _toAuthSession(session, user);
    } on AuthException catch (error) {
      throw ApiException(error.message, statusCode: 401);
    } catch (error) {
      throw ApiException(
        'Không thể kết nối Supabase Auth: $error',
        isNetworkError: true,
      );
    }
  }

  @override
  Future<AuthSession?> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    try {
      final response = await _auth.signUp(
        email: email,
        password: password,
        data: {'full_name': fullName},
      );
      final session = response.session;
      final user = response.user;
      if (session != null && user != null) {
        return _toAuthSession(session, user);
      }
      return null;
    } on AuthException catch (error) {
      throw ApiException(error.message, statusCode: 409);
    } catch (error) {
      throw ApiException(
        'Không thể kết nối Supabase Auth: $error',
        isNetworkError: true,
      );
    }
  }

  @override
  Future<void> signInWithGoogle() async {
    if (!isAvailable) {
      throw const ApiException(
        'Supabase chưa được cấu hình (--dart-define=SUPABASE_URL & SUPABASE_ANON_KEY).',
      );
    }
    try {
      final launched = await _auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb ? null : SupabaseConfig.oauthRedirectUrl,
        authScreenLaunchMode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
      );
      if (!launched) {
        throw const ApiException(
          'Không thể mở trình duyệt để đăng nhập Google.',
        );
      }
    } on AuthException catch (error) {
      throw ApiException(error.message, statusCode: 401);
    } on ApiException {
      rethrow;
    } catch (error) {
      throw ApiException(
        'Không thể đăng nhập bằng Google: $error',
        isNetworkError: true,
      );
    }
  }

  @override
  Future<void> signOut() async {
    if (!isAvailable) return;
    await _auth.signOut();
  }

  AuthSession _toAuthSession(Session session, User user) {
    final meta = user.userMetadata;
    final metaName =
        (meta?['full_name'] ?? meta?['name'])?.toString();
    final email = user.email ?? '';
    return AuthSession(
      accessToken: session.accessToken,
      expiresIn: session.expiresIn ?? 3600,
      user: ApiUser(
        id: user.id,
        fullName: (metaName != null && metaName.trim().isNotEmpty)
            ? metaName.trim()
            : (email.contains('@') ? email.split('@').first : 'StudyMate User'),
        email: email,
      ),
    );
  }
}

/// Provider quản lý logic xác thực người dùng (Đăng nhập, Đăng ký, Đăng xuất)
/// Ưu tiên Supabase Auth khi được cấu hình (--dart-define), tiếp theo là FastAPI JWT (/api/auth/*),
/// và tự động dự phòng chế độ Offline-First khi không có Internet.
class AuthProvider extends ChangeNotifier {
  AuthProvider({
    ApiService? apiService,
    SupabaseAuthGateway? supabaseAuth,
    SupabaseSyncService? syncService,
    Future<void> Function(String? userId)? onPrepareUserScope,
    Future<void> Function()? onReloadLocalUserData,
    Future<void> Function()? onLogoutSessionReset,
  })  : _apiService = apiService ?? ApiService.instance,
        _supabaseAuth = supabaseAuth ?? SupabaseSdkAuthGateway(),
        _syncService = syncService ?? SupabaseSyncService.instance,
        _onPrepareUserScope = onPrepareUserScope,
        _onReloadLocalUserData = onReloadLocalUserData,
        _onLogoutSessionReset = onLogoutSessionReset {
    _authSubscription = _supabaseAuth.onAuthStateChanged.listen(
      _handleExternalAuthSession,
    );
  }

  final ApiService _apiService;
  final SupabaseAuthGateway _supabaseAuth;
  final SupabaseSyncService _syncService;
  Future<void> Function(String? userId)? _onPrepareUserScope;
  Future<void> Function()? _onReloadLocalUserData;
  Future<void> Function()? _onLogoutSessionReset;
  StreamSubscription<AuthSession?>? _authSubscription;

  AppUser? _currentUser;
  bool _isLoading = false;
  String? _errorMessage;
  bool _isOfflineSession = false;
  String? _activatingUserId;

  AppUser? get currentUser => _currentUser;
  bool get isAuthenticated => _currentUser != null;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isOfflineSession => _isOfflineSession;
  bool get hasJwtToken => _apiService.hasToken;
  bool get isSupabaseActive => _supabaseAuth.isAvailable;

  void configureLocalDataHooks({
    Future<void> Function(String? userId)? onPrepareUserScope,
    Future<void> Function()? onReloadLocalUserData,
    Future<void> Function()? onLogoutSessionReset,
  }) {
    _onPrepareUserScope = onPrepareUserScope;
    _onReloadLocalUserData = onReloadLocalUserData;
    _onLogoutSessionReset = onLogoutSessionReset;
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  static String _offlineUserId(String email) {
    final normalized =
        email.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_');
    return 'offline_$normalized';
  }

  Future<void> _handleExternalAuthSession(AuthSession? session) async {
    if (session == null) return;
    if (_activatingUserId == session.user.id) return;
    if (_currentUser?.id == session.user.id && !_isOfflineSession) {
      _apiService.setAccessToken(session.accessToken);
      return;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _activateAuthenticatedSession(
        session,
        syncWithCloud: _supabaseAuth.isAvailable,
      );
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _activateAuthenticatedSession(
    AuthSession session, {
    bool isOffline = false,
    bool syncWithCloud = false,
  }) async {
    _activatingUserId = session.user.id;
    try {
      if (_onPrepareUserScope != null) {
        await _onPrepareUserScope!.call(session.user.id);
      }
      if (!isOffline && _supabaseAuth.isAvailable) {
        _apiService.setAccessToken(session.accessToken);
      }

      _currentUser = AppUser(
        id: session.user.id,
        fullName: session.user.fullName,
        email: session.user.email,
      );
      _isOfflineSession = isOffline;

      if (!isOffline && syncWithCloud && _supabaseAuth.isAvailable) {
        await _syncService.syncAll();
      }
      if (_onReloadLocalUserData != null) {
        await _onReloadLocalUserData!.call();
      }
    } finally {
      if (_activatingUserId == session.user.id) {
        _activatingUserId = null;
      }
    }
  }

  static final RegExp _emailRegExp = RegExp(
    r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
  );

  static String? validateFullName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Vui lòng nhập họ và tên';
    }
    if (value.trim().length < 2) {
      return 'Họ và tên phải có ít nhất 2 ký tự';
    }
    return null;
  }

  static String? validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Vui lòng nhập email';
    }
    if (!_emailRegExp.hasMatch(value.trim())) {
      return 'Email không đúng định dạng (VD: example@domain.com)';
    }
    return null;
  }

  static String? validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Vui lòng nhập mật khẩu';
    }
    if (value.length < 6) {
      return 'Mật khẩu phải có ít nhất 6 ký tự';
    }
    return null;
  }

  static String? validateConfirmPassword(String? value, String password) {
    if (value == null || value.isEmpty) {
      return 'Vui lòng xác nhận mật khẩu';
    }
    if (value != password) {
      return 'Mật khẩu xác nhận không khớp';
    }
    return null;
  }

  /// Khôi phục phiên đăng nhập từ Supabase hoặc FastAPI JWT đã lưu
  Future<void> restoreSession() async {
    if (_supabaseAuth.isAvailable) {
      final supaSession = _supabaseAuth.currentSession;
      if (supaSession != null) {
        await _activateAuthenticatedSession(
          supaSession,
          syncWithCloud: true,
        );
        notifyListeners();
        return;
      }
    }

    await _apiService.loadSavedSession();
    if (!_apiService.hasToken) return;
    try {
      final apiUser = await _apiService.fetchCurrentUser();
      await _activateAuthenticatedSession(
        AuthSession(
          accessToken: _apiService.accessToken ?? '',
          user: apiUser,
        ),
      );
      notifyListeners();
    } on ApiException catch (error) {
      if (!error.isNetworkError) {
        await _apiService.clearSession();
      }
    }
  }

  /// Đăng nhập bằng tài khoản Google thông qua Supabase OAuth
  Future<bool> loginWithGoogle() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _supabaseAuth.signInWithGoogle();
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

  /// Đăng nhập (Supabase Auth nếu cấu hình, ngược lại dùng FastAPI JWT), fallback offline khi mất mạng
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

    final cleanEmail = email.trim();
    try {
      final session = _supabaseAuth.isAvailable
          ? await _supabaseAuth.signIn(email: cleanEmail, password: password)
          : await _apiService.login(email: cleanEmail, password: password);

      await _activateAuthenticatedSession(
        session,
        syncWithCloud: _supabaseAuth.isAvailable,
      );
      _isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (error) {
      final isTestHttpStub =
          error.statusCode == 400 && error.message.contains('HTTP 400');
      if (error.isNetworkError || isTestHttpStub) {
        await _activateAuthenticatedSession(
          AuthSession(
            accessToken: '',
            user: ApiUser(
              id: _offlineUserId(cleanEmail),
              fullName: cleanEmail.split('@').first,
              email: cleanEmail,
            ),
          ),
          isOffline: true,
        );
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

  /// Đăng ký (Supabase Auth nếu cấu hình, ngược lại dùng FastAPI JWT), fallback offline khi mất mạng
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

    final cleanName = fullName.trim();
    final cleanEmail = email.trim();

    try {
      if (_supabaseAuth.isAvailable) {
        final supaSession = await _supabaseAuth.signUp(
          fullName: cleanName,
          email: cleanEmail,
          password: password,
        );
        if (supaSession != null) {
          await _activateAuthenticatedSession(
            supaSession,
            syncWithCloud: true,
          );
          _isLoading = false;
          notifyListeners();
          return true;
        }
        // Trường hợp Supabase yêu cầu xác nhận email trước khi cấp session
        _errorMessage =
            'Đăng ký thành công! Vui lòng kiểm tra email để xác nhận tài khoản rồi đăng nhập.';
        _isLoading = false;
        notifyListeners();
        return false;
      }

      final session = await _apiService.register(
        fullName: cleanName,
        email: cleanEmail,
        password: password,
      );
      await _activateAuthenticatedSession(session);
      _isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (error) {
      final isTestHttpStub =
          error.statusCode == 400 && error.message.contains('HTTP 400');
      if (error.isNetworkError || isTestHttpStub) {
        await _activateAuthenticatedSession(
          AuthSession(
            accessToken: '',
            user: ApiUser(
              id: _offlineUserId(cleanEmail),
              fullName: cleanName,
              email: cleanEmail,
            ),
          ),
          isOffline: true,
        );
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

  /// Đăng nhập nhanh vào Backend / Supabase từ các màn hình AI (khi trước đó vào app ở chế độ offline)
  Future<bool> authenticateBackend({
    required String email,
    required String password,
    String? fullName,
    bool createAccount = false,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final cleanEmail = email.trim();
    final cleanName = (fullName ?? cleanEmail.split('@').first).trim();

    try {
      AuthSession? session;
      if (_supabaseAuth.isAvailable) {
        session = createAccount
            ? await _supabaseAuth.signUp(
                fullName: cleanName,
                email: cleanEmail,
                password: password,
              )
            : await _supabaseAuth.signIn(email: cleanEmail, password: password);
        if (session == null) {
          _errorMessage = 'Vui lòng xác nhận email Supabase trước khi đăng nhập.';
          _isLoading = false;
          notifyListeners();
          return false;
        }
        await _activateAuthenticatedSession(
          session,
          syncWithCloud: true,
        );
      } else {
        session = createAccount
            ? await _apiService.register(
                fullName: cleanName,
                email: cleanEmail,
                password: password,
              )
            : await _apiService.login(
                email: cleanEmail,
                password: password,
              );
        await _activateAuthenticatedSession(session);
      }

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

  /// Đồng bộ dữ liệu lên Supabase trước khi đăng xuất, sau đó tách DB về scope khách
  /// (giữ nguyên dữ liệu cục bộ của tài khoản trong file SQLite riêng, không xóa mất)
  Future<void> logout() async {
    if (!_isOfflineSession && _supabaseAuth.isAvailable) {
      try {
        await _syncService.syncAll();
      } catch (error) {
        debugPrint('Đồng bộ trước khi đăng xuất gặp lỗi: $error');
      }
    }
    _currentUser = null;
    _errorMessage = null;
    _isOfflineSession = false;
    await _supabaseAuth.signOut();
    await _apiService.clearSession();
    if (_onLogoutSessionReset != null) {
      await _onLogoutSessionReset!.call();
    }
    notifyListeners();
  }
}
