import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Cấu hình kết nối Supabase (đọc từ --dart-define=SUPABASE_URL=... & SUPABASE_ANON_KEY=...)
class SupabaseConfig {
  static const String url = String.fromEnvironment('SUPABASE_URL');
  static const String anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const String studyMaterialsBucket = 'study-materials';
  static const String oauthRedirectUrl = 'com.nhom19.studymateai://login-callback';

  static bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;

  static bool _initialized = false;
  static bool get isInitialized => _initialized;

  static Future<void> initializeIfConfigured() async {
    if (!isConfigured || _initialized) return;
    try {
      await Supabase.initialize(url: url, publishableKey: anonKey);
      _initialized = true;
    } catch (error) {
      debugPrint('Không thể khởi tạo Supabase: $error');
    }
  }
}
