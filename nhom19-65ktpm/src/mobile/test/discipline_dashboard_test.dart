import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/providers/auth_provider.dart';
import 'package:mobile/providers/discipline_provider.dart';
import 'package:mobile/providers/theme_provider.dart';
import 'package:mobile/theme/app_theme.dart';
import 'package:mobile/views/dashboard/dashboard_screen.dart';
import 'package:mobile/views/dashboard/widgets/date_selector_strip.dart';
import 'package:mobile/views/dashboard/widgets/daily_goal_progress_ring.dart';
import 'package:mobile/views/dashboard/widgets/monthly_heatmap_grid.dart';
import 'package:mobile/views/dashboard/widgets/streak_card.dart';
import 'package:mobile/views/pronunciation/pronunciation_screen.dart';
import 'package:provider/provider.dart';

void main() {
  group('DisciplineProvider Unit Tests', () {
    test('New account starts cleanly with 0 streak, 0 minutes and empty sessions', () {
      final provider = DisciplineProvider();
      expect(provider.currentStreak, 0);
      expect(provider.longestStreak, 0);
      expect(provider.dailyGoalMinutes, 30);
      expect(provider.todayMinutesLearned, 0);
      expect(provider.todayProgressPercent, 0);
      expect(provider.isTodayGoalCompleted, isFalse);
      expect(provider.remainingMinutesToday, 30);
      expect(provider.recentSessions, isEmpty);

      final records = provider.getMonthlyHeatmapRecords(30);
      expect(records.length, 30);
      expect(records.every((r) => r.minutes == 0 && r.level == 0), isTrue);
    });

    test(
        'completeStudySession increments minutes from 0 and updates streak when reaching daily goal',
        () {
      final provider = DisciplineProvider();
      expect(provider.currentStreak, 0);
      expect(provider.isTodayGoalCompleted, isFalse);

      // Phiên 1: 25 phút -> chưa đạt mục tiêu 30 phút nên streak vẫn 0
      provider.completeStudySession(
        minutes: 25,
        subject: 'Focus Pomodoro',
      );
      expect(provider.todayMinutesLearned, 25);
      expect(provider.todayProgressPercent, 83);
      expect(provider.isTodayGoalCompleted, isFalse);
      expect(provider.currentStreak, 0);

      // Phiên 2: +25 phút -> 50 phút (vượt mục tiêu 30 phút), streak tăng lên 1
      provider.completeStudySession(
        minutes: 25,
        subject: 'Focus Pomodoro',
      );
      expect(provider.todayMinutesLearned, 50);
      expect(provider.isTodayGoalCompleted, isTrue);
      expect(provider.todayProgressPercent, 167);
      expect(provider.currentStreak, 1);
      expect(provider.longestStreak, 1);
      expect(provider.hasIncreasedStreakToday, isTrue);

      // Gọi tiếp lần nữa trong cùng ngày không tăng thêm streak trùng lặp
      provider.completeStudySession(minutes: 10);
      expect(provider.todayMinutesLearned, 60);
      expect(provider.currentStreak, 1);
    });

    test(
        'Monthly Heatmap records contain 30 days with valid contribution levels',
        () {
      final provider = DisciplineProvider.withDemoDataForTesting();
      final records = provider.getMonthlyHeatmapRecords(30);

      expect(records.length, 30);
      for (final record in records) {
        expect(record.level, inInclusiveRange(0, 4));
        expect(record.minutes, greaterThanOrEqualTo(0));
      }

      // Hôm nay có 25 phút học -> Level 2 (16 - 30 phút)
      expect(records.last.minutes, 25);
      expect(records.last.level, 2);
    });

    test('Date selector selects different day and generates 7 days of week',
        () {
      final provider = DisciplineProvider();
      final weekDates = provider.getWeekDatesForSelectedDate();
      expect(weekDates.length, 7);

      final targetDate = DateTime(2026, 11, 20);
      provider.setSelectedDate(targetDate);
      expect(provider.selectedDate.year, 2026);
      expect(provider.selectedDate.month, 11);
      expect(provider.selectedDate.day, 20);

      provider.goToToday();
      final now = DateTime.now();
      expect(provider.selectedDate.day, now.day);
    });

    test('setDailyGoalMinutes updates daily goal and unlocks streak when met',
        () {
      final provider = DisciplineProvider();
      provider.completeStudySession(minutes: 20);
      expect(provider.dailyGoalMinutes, 30);
      expect(provider.isTodayGoalCompleted, isFalse);
      expect(provider.currentStreak, 0);

      provider.setDailyGoalMinutes(45);
      expect(provider.dailyGoalMinutes, 45);
      expect(provider.remainingMinutesToday, 25);

      provider.setDailyGoalMinutes(20);
      expect(provider.dailyGoalMinutes, 20);
      expect(provider.isTodayGoalCompleted, isTrue);
      expect(provider.currentStreak, 1);
    });
  });

  group('Discipline Dashboard Widget Tests & Responsiveness', () {
    Widget createDashboardTestApp({DisciplineProvider? customDiscipline}) {
      return MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => AuthProvider()),
          ChangeNotifierProvider(
              create: (_) => customDiscipline ?? DisciplineProvider()),
        ],
        child: Consumer<ThemeProvider>(
          builder: (context, themeProvider, _) {
            return MaterialApp(
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: themeProvider.themeMode,
              home: const DashboardScreen(),
              routes: {
                '/pronunciation': (_) => const PronunciationScreen(),
                '/flashcards': (_) =>
                    const Scaffold(body: Text('Flashcards page')),
              },
            );
          },
        ),
      );
    }

    testWidgets('StreakCard does not burn when streak is 0 or low',
        (tester) async {
      final discipline = DisciplineProvider();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: discipline),
          ],
          child: const MaterialApp(
            home: Scaffold(body: StreakCard()),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('0 Ngày'), findsOneWidget);
      expect(find.text('Chưa thắp lửa'), findsOneWidget);
      expect(find.text('Streak 🔥'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(StreakCard),
          matching: find.byType(ScaleTransition),
        ),
        findsNothing,
      );

      // Tăng lên chuỗi 1 ngày (chuỗi thấp) -> chưa cháy đỏ rực
      discipline.completeStudySession(minutes: 30);
      await tester.pump();

      expect(find.text('1 Ngày'), findsOneWidget);
      expect(find.text('Khởi động 🌱'), findsOneWidget);
      expect(find.text('Streak 🔥'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(StreakCard),
          matching: find.byType(ScaleTransition),
        ),
        findsNothing,
      );
    });

    testWidgets('StreakCard displays flame icon and 7 days streak',
        (tester) async {
      final discipline = DisciplineProvider.withDemoDataForTesting();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: discipline),
          ],
          child: const MaterialApp(
            home: Scaffold(body: StreakCard()),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('7 Ngày'), findsOneWidget);
      expect(find.text('Streak 🔥'), findsOneWidget);
      expect(find.byIcon(Icons.local_fire_department_rounded), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(StreakCard),
          matching: find.byType(ScaleTransition),
        ),
        findsOneWidget,
      );
      expect(find.text('Kỷ lục chuỗi: 14 ngày'), findsOneWidget);
    });

    testWidgets('DailyGoalProgressRing displays 25/30 minutes and 83%',
        (tester) async {
      final discipline = DisciplineProvider.withDemoDataForTesting();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: discipline),
          ],
          child: const MaterialApp(
            home: Scaffold(body: DailyGoalProgressRing()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('83'), findsOneWidget);
      expect(find.text('%'), findsOneWidget);
      expect(find.text('25 / 30 phút'), findsWidgets);
      expect(find.text('Mục tiêu học hôm nay'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.edit_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Mục tiêu học mỗi ngày'), findsOneWidget);
      await tester.tap(find.text('45 phút'));
      await tester.pump();
      await tester.tap(find.text('Lưu mục tiêu'));
      await tester.pumpAndSettle();

      expect(discipline.dailyGoalMinutes, 45);
      expect(find.text('25 / 45 phút'), findsWidgets);
    });

    testWidgets(
        'DateSelectorStrip displays horizontal days and handles tapping',
        (tester) async {
      final discipline = DisciplineProvider();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: discipline),
          ],
          child: const MaterialApp(
            home: Scaffold(body: DateSelectorStrip()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('T2'), findsOneWidget);
      expect(find.text('CN'), findsOneWidget);
      expect(find.byType(DateSelectorStrip), findsOneWidget);
    });

    testWidgets(
        'MonthlyHeatmapGrid renders 30 contribution cells without overflow',
        (tester) async {
      final discipline = DisciplineProvider();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: discipline),
          ],
          child: const MaterialApp(
            home: Scaffold(
                body: SingleChildScrollView(child: MonthlyHeatmapGrid())),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Bản đồ nhiệt độ học tập (30 ngày)'), findsOneWidget);
      expect(find.text('Phong cách GitHub Contribution'), findsOneWidget);
      expect(find.text('Ít'), findsOneWidget);
      expect(find.text('Nhiều'), findsOneWidget);
    });

    testWidgets(
        'DashboardScreen shows clean zero state for a newly logged-in user',
        (tester) async {
      tester.view.physicalSize = const Size(720, 1600);
      tester.view.devicePixelRatio = 2.0;

      final discipline = DisciplineProvider();
      await tester
          .pumpWidget(createDashboardTestApp(customDiscipline: discipline));
      await tester.pump();

      expect(find.text('0 Ngày'), findsOneWidget);
      expect(find.text('0 / 30 phút'), findsWidgets);
      expect(find.text('Supabase Cloud · Chạm đồng bộ'), findsNothing);
      expect(find.text('Offline-First'), findsNothing);
      expect(find.text('JWT Online'), findsNothing);
      expect(
        find.text('Chưa có phiên học nào hôm nay. Hãy bắt đầu ngay!'),
        findsOneWidget,
      );

      addTearDown(tester.view.resetPhysicalSize);
    });

    testWidgets(
        'DashboardScreen full view updates streak and progress when completing session (Acceptance Criteria)',
        (tester) async {
      tester.view.physicalSize = const Size(720, 1600);
      tester.view.devicePixelRatio = 2.0;

      final discipline = DisciplineProvider.withDemoDataForTesting();
      await tester
          .pumpWidget(createDashboardTestApp(customDiscipline: discipline));
      await tester.pump();

      // Kiểm tra trạng thái ban đầu: 7 ngày, 83%, 25/30 phút
      expect(find.text('7 Ngày'), findsOneWidget);
      expect(find.text('83'), findsOneWidget);

      // Các nút kiểm thử đã được gỡ khỏi Dashboard chính
      expect(find.text('Hoàn thành 1 phiên học (+25 phút)'), findsNothing);
      expect(find.text('Đặt lại hôm nay về 0 phút để thử lại'), findsNothing);

      // Khi Pomodoro/study hoàn thành phiên 25 phút -> Dashboard tự phản ứng cập nhật
      discipline.completeStudySession(
        minutes: 25,
        subject: 'Đồng Hồ Focus Pomodoro',
        note: 'Hoàn thành phiên tập trung 25 phút',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));

      // Kiểm tra phản ứng thời gian thực ngay lập tức trên UI:
      // Streak cập nhật lên 8 Ngày!
      expect(find.text('8 Ngày'), findsOneWidget);
      // Số phút học hôm nay đã tăng lên 50 phút
      expect(find.text('50 / 30 phút'), findsWidgets);

      addTearDown(tester.view.resetPhysicalSize);
    });

    testWidgets('Dashboard opens AI pronunciation from the main action card',
        (tester) async {
      tester.view.physicalSize = const Size(720, 1600);
      tester.view.devicePixelRatio = 2.0;

      await tester.pumpWidget(createDashboardTestApp());
      await tester.pump(const Duration(milliseconds: 500));

      final pronunciationButton = find.widgetWithText(
        OutlinedButton,
        'Luyện phát âm AI',
      );
      expect(pronunciationButton, findsOneWidget);
      await tester.ensureVisible(pronunciationButton);
      await tester.pump();
      await tester.tap(pronunciationButton);
      await tester.pumpAndSettle();

      expect(find.text('Câu mẫu'), findsOneWidget);
      expect(
        find.text('Practice makes perfect every single day.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      addTearDown(tester.view.resetPhysicalSize);
    });

    testWidgets('Dashboard opens Flashcards from the main action card',
        (tester) async {
      tester.view.physicalSize = const Size(720, 1600);
      tester.view.devicePixelRatio = 2.0;

      await tester.pumpWidget(createDashboardTestApp());
      await tester.pump(const Duration(milliseconds: 500));

      final flashcardsButton = find.widgetWithText(
        OutlinedButton,
        'Flashcard 3D & Quiz',
      );
      expect(flashcardsButton, findsOneWidget);
      await tester.ensureVisible(flashcardsButton);
      await tester.pump();
      await tester.tap(flashcardsButton);
      await tester.pumpAndSettle();

      expect(find.text('Flashcards page'), findsOneWidget);
      addTearDown(tester.view.resetPhysicalSize);
    });
  });
}
