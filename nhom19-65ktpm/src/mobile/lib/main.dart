import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'config/supabase_config.dart';
import 'database/database_helper.dart';
import 'providers/auth_provider.dart';
import 'providers/discipline_provider.dart';
import 'providers/pomodoro_provider.dart';
import 'providers/theme_provider.dart';
import 'services/api_service.dart';
import 'services/pomodoro_database_helper.dart';
import 'theme/app_theme.dart';
import 'views/auth/home_preview_screen.dart';
import 'views/auth/login_screen.dart';
import 'views/auth/onboarding_screen.dart';
import 'views/auth/register_screen.dart';
import 'views/auth/splash_screen.dart';
import 'views/dashboard/dashboard_screen.dart';
import 'views/flashcards/flashcards_screen.dart';
import 'views/pomodoro/pomodoro_screen.dart';
import 'views/pronunciation/pronunciation_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWeb;
  }

  // Khoi tao Supabase (neu duoc cau hinh) va nap phien dang nhap + DB rieng theo tai khoan
  await SupabaseConfig.initializeIfConfigured();
  await ApiService.instance.loadSavedSession();
  final authProvider = AuthProvider();
  final disciplineProvider = DisciplineProvider();
  final pomodoroProvider = PomodoroProvider(
    disciplineProvider: disciplineProvider,
  );
  Future<void> resetUiForScope(String? userId) async {
    await DatabaseHelper.instance.switchUserScope(userId);
    PomodoroDatabaseHelper.instance.clearMemoryCache();
    disciplineProvider.resetAll();
    pomodoroProvider.resetStats();
  }

  authProvider.configureLocalDataHooks(
    onPrepareUserScope: resetUiForScope,
    onReloadLocalUserData: () async {
      await disciplineProvider.loadFromDatabase();
      await pomodoroProvider.loadFromDatabase();
    },
    onLogoutSessionReset: () => resetUiForScope(null),
  );
  await authProvider.restoreSession();
  await DatabaseHelper.instance.database;
  await disciplineProvider.loadFromDatabase();
  await pomodoroProvider.loadFromDatabase();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider.value(value: authProvider),
        ChangeNotifierProvider.value(value: disciplineProvider),
        ChangeNotifierProvider.value(value: pomodoroProvider),
      ],
      child: const StudyMateApp(),
    ),
  );
}

/// Ứng dụng chính StudyMate AI
/// Bắt đầu từ luồng Splash, Onboarding, Xác thực trước khi vào Dashboard
class StudyMateApp extends StatelessWidget {
  const StudyMateApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);

    return MaterialApp(
      title: 'StudyMate AI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeProvider.themeMode,
      initialRoute: '/',
      routes: {
        '/': (context) => const SplashScreen(),
        '/dashboard': (context) => const DashboardScreen(),
        '/pomodoro': (context) => const PomodoroScreen(),
        '/pronunciation': (context) => const PronunciationScreen(),
        '/flashcards': (context) => const FlashcardsScreen(),
        '/splash': (context) => const SplashScreen(),
        '/onboarding': (context) => const OnboardingScreen(),
        '/login': (context) => const LoginScreen(),
        '/register': (context) => const RegisterScreen(),
        '/home': (context) => const HomePreviewScreen(),
      },
    );
  }
}
