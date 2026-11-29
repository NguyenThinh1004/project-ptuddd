# StudyMate AI — Mobile Application (Flutter Material 3)

Ứng dụng di động hỗ trợ học tập thông minh, lưu trữ tài liệu môn học, ôn tập Flashcards 3D (SM-2), làm Quiz, luyện phát âm AI và rèn luyện kỷ luật cá nhân.

---

## 1. Các Phân Hệ Đã Hoàn Thiện

### 1. Hệ thống, Xác thực & Giao diện (`lib/views/auth/`, `lib/theme/`)
- **Splash & Onboarding (`splash_screen.dart`, `onboarding_screen.dart`):** Logo hoạt họa và `PageView` 3 bước giới thiệu Luyện phát âm AI, Đồng hồ Pomodoro, và Flashcards SM-2.
- **Đăng nhập & Đăng ký (`login_screen.dart`, `register_screen.dart`, `providers/auth_provider.dart`):**
  - Hỗ trợ Email + Mật khẩu và **Google OAuth** qua Supabase Auth (`com.nhom19.studymateai://login-callback`), kèm chế độ dùng offline.
  - Tự động giữ dữ liệu riêng theo từng tài khoản (`studymate_user_<userId>.db`) và đồng bộ trước khi đăng xuất (`SupabaseSyncService.syncAll()`).
- **Light / Dark Theme (`theme/app_theme.dart`, `providers/theme_provider.dart`, `theme_toggle_button.dart`):** Giao diện Material 3 chuyển đổi mượt mà.

### 2. Trang chủ & Rèn luyện Kỷ luật (`lib/views/dashboard/`)
- **Chuỗi kỷ luật (`widgets/streak_card.dart`):** Ngọn lửa Streak đổi trạng thái theo chuỗi ngày học (`0` ngày xám, `1–2` ngày vàng cam, `3–6` ngày cam ấm, `>= 7` ngày đỏ rực) và kỷ lục chuỗi dài nhất.
- **Mục tiêu ngày (`widgets/daily_goal_progress_ring.dart`):** Vòng tròn tiến độ `TweenAnimationBuilder`, cho phép chạm để chỉnh sửa mục tiêu số phút học hằng ngày (`dailyGoalMinutes`).
- **Bản đồ nhiệt & Lịch tuần (`widgets/monthly_heatmap_grid.dart`, `widgets/date_selector_strip.dart`):** Heatmap 30 ngày theo 5 mức độ và dải chọn 7 ngày gần nhất, đồng bộ thời gian thực qua `DisciplineProvider`.

### 3. Đồng hồ Focus Pomodoro (`lib/views/pomodoro/`)
- **Đếm ngược hoạt họa (`widgets/circular_timer_widget.dart`, `widgets/timer_controls.dart`):** Chế độ Tập trung / Nghỉ ngắn / Nghỉ dài với nút Bắt đầu, Tạm dừng, Đặt lại, Bỏ qua.
- **Tùy chỉnh & Khóa xao nhãng (`widgets/pomodoro_settings_sheet.dart`, `widgets/distraction_lock_view.dart`):** Tùy chỉnh thời lượng, bật/tắt âm báo `assets/audio/pomodoro_bell.wav`, giữ sáng màn hình (`wakelock_plus`) kèm trích dẫn động lực.
- **Lưu trữ phiên học (`services/pomodoro_database_helper.dart`, `providers/pomodoro_provider.dart`):** Tự động lưu phiên vào SQLite và cộng phút học vào `DisciplineProvider`.

### 4. Luyện phát âm AI (`lib/views/pronunciation/`)
- **Phát âm & Thu âm (`pronunciation_screen.dart`, `services/pronunciation_service.dart`, `services/audio_services.dart`):** Phát âm mẫu bằng `flutter_tts`, thu âm qua `record`.
- **2 chế độ đánh giá:** Gửi file âm thanh lên Backend `/api/speech/evaluate` (Faster-Whisper + CMUDict/IPA) hoặc dùng On-Device STT (`speech_to_text`), tô màu từng từ chuẩn / gần đúng / sai.

### 5. Môn học, Flashcards 3D, Tài liệu & Quiz AI (`lib/views/flashcards/`)
- **Danh sách môn học (`flashcards_screen.dart`):** Chạm vào khu vực môn học để mở trang chính môn học; mỗi thẻ môn học hiển thị 3 nút ngang hàng (`Tài liệu`, `Ôn tập`, `Làm Quiz`) và menu đổi tên / xóa môn học.
- **Trang chính môn học (`flashcard_deck_screen.dart` — 3 tab):**
  1. **`Thẻ`:** Thêm, sửa, xóa Flashcard 2 mặt (`front`, `back`, `ipa`, `example`).
  2. **`Tài liệu & AI` (`ai_flashcards_screen.dart` — `SubjectDocumentsAiView`):** Lưu trữ tài liệu `.txt`, `.md`, `.pdf`, `.docx` và ghi chú văn bản vào kho môn học; dùng văn bản và/hoặc tài liệu để gọi `/api/ai/generate-flashcards` sinh đồng thời Tóm tắt, Flashcards & Quiz, tự động đẩy câu hỏi Quiz sang tab `Quiz`.
  3. **`Quiz` (`flashcard_quiz_screen.dart` — `FlashcardQuizView`):** Làm trắc nghiệm 4 lựa chọn từ thẻ nhớ của môn học hoặc từ bộ câu hỏi AI mới sinh.
- **Ôn tập SM-2 (`flashcard_review_screen.dart`, `services/sm2_service.dart`):** Thẻ lật 3D 2 mặt với 3 mức đánh giá (`Khó`, `Vừa`, `Dễ`).

### 6. Lưu trữ SQLite v7 & Đồng bộ Supabase (`lib/database/`, `lib/services/`)
- `database/database_helper.dart`: SQLite v7 quản lý 5 bảng (`subjects`, `flashcards`, `pomodoro_sessions`, `daily_habits`, `subject_documents`), cô lập tệp DB theo từng user (`studymate_user_<userId>.db`), tài khoản mới khởi tạo sạch không có dữ liệu mẫu giả.
- `services/supabase_sync_service.dart`: Đồng bộ 2 chiều lên 5 bảng Supabase PostgreSQL (RLS) và backup/khôi phục tệp tài liệu trên private bucket `study-materials`.

---

## 2. Cấu Trúc Thư Mục `lib/`

```text
lib/
├── main.dart
├── config/          # supabase_config.dart
├── database/        # database_helper.dart (SQLite v7)
├── providers/       # auth_provider, discipline_provider, pomodoro_provider, theme_provider
├── services/        # api_service, audio_services, flashcard_repository, pomodoro_alarm_player,
│                    # pomodoro_database_helper, pronunciation_service, sm2_service, supabase_sync_service
├── theme/           # app_theme.dart
└── views/
    ├── auth/        # splash, onboarding, login, register, home_preview, theme_toggle_button
    ├── dashboard/   # dashboard_screen + widgets/ (streak_card, daily_goal_progress_ring, monthly_heatmap_grid, date_selector_strip)
    ├── flashcards/  # flashcards_screen, flashcard_deck_screen, flashcard_review_screen, flashcard_quiz_screen, ai_flashcards_screen
    ├── pomodoro/    # pomodoro_screen + widgets/
    └── pronunciation/ # pronunciation_screen
```

---

## 3. Hướng Dẫn Chạy & Kiểm Thử

```bash
cd nhom19-65ktpm/src/mobile
flutter pub get

# Chạy trên Android Emulator (Backend local qua 10.0.2.2)
flutter run \
  --dart-define=SUPABASE_URL=https://<your-project>.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=<your-supabase-anon-key> \
  --dart-define=STUDYMATE_API_BASE_URL=http://10.0.2.2:8000

# Chạy trên Chrome / Desktop
flutter run -d chrome

# Kiểm tra phân tích tĩnh và toàn bộ 65 test
flutter analyze
flutter test

# Đóng gói Release APK
flutter build apk --release \
  --dart-define=STUDYMATE_API_BASE_URL=https://<your-backend-host> \
  --dart-define=SUPABASE_URL=https://<your-project>.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=<your-supabase-anon-key>
```

### Danh sách bộ kiểm thử (`test/`)
- `api_and_audio_test.dart`
- `auth_validation_test.dart`
- `discipline_dashboard_test.dart`
- `flashcards_test.dart`
- `pomodoro_timer_test.dart`
- `pronunciation_screen_test.dart`
- `sm2_service_test.dart`
- `supabase_sync_test.dart`
