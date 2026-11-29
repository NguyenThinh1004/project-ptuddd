# ĐẶC TẢ DỰ ÁN STUDYMATE AI (NHÓM 19 — 65KTPM)

* **Tên đề tài tiếng Việt:** Nghiên cứu và xây dựng ứng dụng di động hỗ trợ học tập thông minh và rèn luyện kỷ luật cá nhân tích hợp Trí tuệ Nhân tạo.
* **Tên đề tài tiếng Anh:** *Development of an AI-Powered Mobile Learning Assistant and Study Discipline Tracking Application.*
* **Tên ứng dụng:** **StudyMate AI**
* **Loại đề tài:** Đồ án môn học Phát triển Ứng dụng Di động — Lớp 65KTPM (Nhóm 19).

---

## 1. Lý Do Chọn Đề Tài & Giá Trị Cốt Lõi

### 1.1. Thực trạng & Nhu cầu thực tế
* **Sự phân tán công cụ:** Người học thường phải dùng nhiều ứng dụng rời rạc: một app bấm giờ tập trung, một app quản lý thẻ ghi nhớ, một công cụ tóm tắt tài liệu và một nơi khác để luyện phát âm.
* **Thiếu tính kỷ luật & theo dõi tiến độ:** Người tự học dễ bỏ dở khi không có công cụ trực quan hóa thói quen hằng ngày (chuỗi ngày liên tục, mục tiêu phút học mỗi ngày, lịch sử tập trung).
* **Nhu cầu tích hợp AI có cấu trúc:** Thay vì chỉ hỏi đáp chung chung, AI cần chuyển đổi trực tiếp tài liệu bài giảng thành bản tóm tắt, Flashcards ôn tập theo SM-2 và câu hỏi trắc nghiệm Quiz để học và ôn lại ngay.

### 1.2. Giá trị giải pháp của StudyMate AI
1. **AI Luyện phát âm âm vị tiếng Anh:** Kết hợp nhận dạng giọng nói offline (`Faster-Whisper`) hoặc STT trên thiết bị với từ điển âm vị **NLTK CMUDict / `g2p-en`** để chấm điểm 0–100% và tô màu từng từ sai/gần đúng/chuẩn.
2. **AI Trợ lý học tập đa môn:** Cho phép lưu trữ tài liệu môn học (`.txt`, `.md`, `.pdf`, `.docx`) và ghi chú, tự động tóm tắt nội dung và sinh đồng thời bộ **Flashcards 2 mặt** + **Quiz 4 lựa chọn**.
3. **Động cơ Kỷ luật (Discipline Engine) & Offline-First:** Đồng hồ Pomodoro, chuỗi **Streak 🔥** nhiều cấp độ, **Daily Goal Ring** tùy chỉnh mục tiêu phút học, **Heatmap 30 ngày**, lưu trữ cục bộ SQLite riêng theo từng tài khoản và đồng bộ 2 chiều với Supabase.

---

## 2. Mục Tiêu & Phạm Vi Hệ Thống

### 2.1. Đối tượng sử dụng
* Học sinh, sinh viên và người tự học có nhu cầu rèn luyện phát âm tiếng Anh, quản lý tài liệu/thẻ nhớ đa môn và duy trì kỷ luật tự học hằng ngày.

### 2.2. Phạm vi chức năng đã triển khai
* **Xác thực & Đa giao diện:** Splash Screen, Onboarding 3 bước, Đăng nhập / Đăng ký (Email + Mật khẩu, Google OAuth qua Supabase deep link), hỗ trợ Light Theme & Dark Theme.
* **Kỷ luật học tập:** Dashboard thống kê Streak, vòng tròn mục tiêu ngày (tùy chỉnh số phút mục tiêu), dải chọn ngày 7 ngày, bản đồ nhiệt 30 ngày, đồng hồ Focus Pomodoro kèm chế độ khóa xao nhãng.
* **Học tập thông minh & AI:**
  * Luyện phát âm tiếng Anh (Backend Faster-Whisper + CMUDict/IPA và chế độ On-Device STT + `flutter_tts`).
  * Quản lý môn học với 3 tab (`Thẻ`, `Tài liệu & AI`, `Quiz`).
  * Kho lưu tài liệu môn học (`.txt`, `.md`, `.pdf`, `.docx`) và ghi chú, tích hợp AI tạo tóm tắt, Flashcards & Quiz.
  * Thẻ lật 3D 2 mặt theo thuật toán lặp lại ngắt quãng **SM-2** (`Khó`, `Vừa`, `Dễ`) và bài kiểm tra **Quiz** (sinh từ thẻ nhớ hoặc từ AI).
* **Lưu trữ & Đồng bộ:** SQLite cục bộ tách riêng theo tài khoản (`studymate_user_<userId>.db`), đồng bộ nền và trước khi đăng xuất lên Supabase PostgreSQL + Storage (`study-materials`).

### 2.3. Giới hạn đề tài (Out of scope)
* Không xây dựng hệ thống thi trực tuyến giám sát chống gian lận (AI Proctoring).
* Không tích hợp thanh toán trực tuyến hay tính năng mạng xã hội cộng đồng.

---

## 3. Phân Hệ & Kiến Trúc Chức Năng

```mermaid
graph TD
    User["Người học (Flutter Mobile App)"]

    subgraph "Phân hệ 1: Xác thực & Giao diện"
        M1_1["Splash & Onboarding 3 bước"]
        M1_2["Đăng nhập / Đăng ký Email & Google OAuth"]
        M1_3["Light / Dark Theme (ThemeProvider)"]
    end

    subgraph "Phân hệ 2: Kỷ luật & Pomodoro"
        M2_1["Dashboard: Streak, Daily Goal Ring, Heatmap 30 ngày"]
        M2_2["Focus Pomodoro (25p / 5p / 15p tùy chỉnh)"]
        M2_3["Chế độ khóa xao nhãng (Wakelock + Quote)"]
    end

    subgraph "Phân hệ 3: AI & Học tập thông minh"
        M3_1["Luyện phát âm AI (Faster-Whisper + CMUDict / On-Device STT)"]
        M3_2["Môn học 3 tab: Thẻ · Tài liệu & AI · Quiz"]
        M3_3["Lưu tài liệu (.txt/.md/.pdf/.docx) & Gemini Flashcard/Quiz"]
        M3_4["Thẻ lật 3D SM-2 & Làm Quiz 4 lựa chọn"]
    end

    subgraph "Phân hệ 4: Dữ liệu Offline-First & Cloud"
        M4_1["SQLite v7 riêng từng user (5 bảng)"]
        M4_2["Backend FastAPI (JWT + AI APIs)"]
        M4_3["Supabase Auth, PostgreSQL RLS & Storage"]
    end

    User --> M1_1
    User --> M2_1
    User --> M3_1
    M1_2 --> M4_3
    M3_1 --> M4_2
    M3_3 --> M4_2
    M2_2 --> M4_1
    M3_2 --> M4_1
    M4_1 <--> M4_3
```

### Chi tiết các phân hệ đã xây dựng

#### 📌 Phân hệ 1: Hệ thống, Tài khoản & Cá nhân hóa (`views/auth/`, `theme/`)
* **Splash & Onboarding:** Màn hình khởi động hoạt họa và `PageView` 3 bước giới thiệu 3 chức năng cốt lõi.
* **Xác thực người dùng:** Đăng ký/đăng nhập Email & Mật khẩu qua Supabase Auth (fallback cục bộ khi ngoại tuyến) và **Google OAuth** với Android deep link `com.nhom19.studymateai://login-callback`.
* **Chế độ sáng/tối:** `ThemeProvider` quản lý `ThemeData` Material 3 đồng bộ toàn ứng dụng.

#### 📌 Phân hệ 2: Trang chủ Kỷ luật & Đồng hồ Pomodoro (`views/dashboard/`, `views/pomodoro/`)
* **StreakCard:** Ngọn lửa kỷ luật hiển thị trạng thái theo số ngày streak (`0` ngày xám chưa thắp lửa, `1–2` ngày vàng cam, `3–6` ngày cam ấm, `>= 7` ngày đỏ rực) kèm kỷ lục chuỗi dài nhất.
* **DailyGoalProgressRing:** Vòng tròn tiến độ học trong ngày, cho phép người dùng chạm để chỉnh mục tiêu phút học hằng ngày (`dailyGoalMinutes`, mặc định 30 phút).
* **MonthlyHeatmapGrid & DateSelectorStrip:** Bản đồ nhiệt 30 ngày 5 cấp độ màu theo số phút học và dải chọn ngày 7 ngày gần nhất.
* **PomodoroScreen:** Đếm ngược Focus / Nghỉ ngắn / Nghỉ dài, tùy chỉnh thời lượng và âm báo trong `PomodoroSettingsSheet`, chế độ khóa xao nhãng giữ sáng màn hình (`wakelock_plus`), phát chuông `pomodoro_bell.wav` và tự động lưu phiên học vào SQLite + cập nhật `DisciplineProvider`.

#### 📌 Phân hệ 3: Luyện phát âm AI (`views/pronunciation/`)
* Thu âm giọng nói (`record`), nghe phát âm chuẩn qua `flutter_tts`.
* **Chế độ Backend AI (`/api/speech/evaluate`):** Gửi tệp âm thanh & câu mẫu; Backend dùng `PyAV` giải mã, `Faster-Whisper` nhận diện lời nói, `NLTK CMUDict` + `g2p-en` tra âm vị và thuật toán đối chiếu chuỗi (`alignment_service.py`) để chấm điểm 0–100%, phân loại từng từ (`correct` / `warning` / `error`).
* **Chế độ On-Device STT (`speech_to_text`):** Hoạt động trực tiếp trên thiết bị khi chưa kết nối Backend.

#### 📌 Phân hệ 4: Môn học, Kho tài liệu, AI Study Kit & SM-2 (`views/flashcards/`)
* **Quản lý môn học (`FlashcardsScreen`):** Chạm vào thẻ môn học để mở trang chính của môn học (`FlashcardDeckScreen`), mỗi môn có 3 nút ngang hàng (`Tài liệu`, `Ôn tập`, `Làm Quiz`) và menu đổi tên/xóa môn học.
* **Trang chính môn học (`FlashcardDeckScreen` — 3 tab):**
  1. **`Thẻ`:** Xem, thêm, sửa, xóa Flashcard 2 mặt (`front`, `back`, `ipa`, `example`).
  2. **`Tài liệu & AI` (`SubjectDocumentsAiView`):** Lưu trữ tài liệu `.txt`, `.md`, `.pdf`, `.docx` và ghi chú văn bản vào kho môn học; dùng văn bản và/hoặc tài liệu đã chọn gọi `/api/ai/generate-flashcards` tạo đồng thời **Tóm tắt bài học**, **Điểm chính**, **Flashcards**, và **Quiz 4 lựa chọn**, đồng thời lưu bản tóm tắt vào tài liệu và đẩy bộ câu hỏi Quiz sang tab `Quiz`.
  3. **`Quiz` (`FlashcardQuizView`):** Làm trắc nghiệm 4 lựa chọn từ bộ Flashcard của môn học hoặc từ bộ câu hỏi AI mới sinh (có bộ chuyển nguồn khi có cả hai).
* **Ôn tập SM-2 (`FlashcardReviewScreen` & `Sm2Service`):** Thẻ lật 3D 2 mặt theo hiệu ứng phối cảnh, đánh giá theo 3 mức `Khó` (quality = 2), `Vừa` (quality = 3), `Dễ` (quality = 5) để tính `repetitions`, `ease_factor`, `interval` và `next_review_date`.

---

## 4. Kiến Trúc Hệ Thống & Công Nghệ Sử Dụng

### 4.1. Mobile Client (Flutter)
* **Framework:** Flutter 3.x / Dart `^3.0.0`, Material 3.
* **Quản lý trạng thái:** `provider` (`AuthProvider`, `DisciplineProvider`, `PomodoroProvider`, `ThemeProvider`).
* **Mạng & Cloud:** `dio` (`ApiService` giao tiếp FastAPI, timeout 120s cho AI), `http`, `supabase_flutter` (Auth, PostgREST, Storage).
* **Lưu trữ cục bộ (SQLite v7):** `sqflite`, `sqflite_common_ffi_web`, `shared_preferences`.
  * Mỗi tài khoản có tệp SQLite riêng (`studymate_user_<userId>.db`, khách dùng `studymate.db`), bảo toàn dữ liệu khi đăng xuất và chỉ tạo môn học/thẻ mới khi người dùng tự thêm (không chèn dữ liệu mẫu giả khi tạo tài khoản mới).
  * 5 bảng cục bộ: `subjects`, `flashcards`, `pomodoro_sessions`, `daily_habits`, `subject_documents` (đều có metadata đồng bộ `remote_id`, `updated_at`, `is_synced`, và `is_deleted` với các bảng có xóa mềm).
* **Âm thanh, File & Tiện ích:** `record`, `just_audio`, `flutter_tts`, `speech_to_text`, `file_picker`, `wakelock_plus`, `uuid`, `path`.

### 4.2. Backend Microservice (Python 3.12 + FastAPI)
* **Web Framework:** FastAPI + Uvicorn + Pydantic Settings (`app/config.py`).
* **Xác thực JWT:** `pyjwt` (HS256 lưu tài khoản trong `data/auth.db`, hỗ trợ xác thực song song token từ Supabase Auth qua `SUPABASE_JWT_SECRET` hoặc JWKS).
* **AI Sinh học liệu (`llm_service.py` & `document_service.py`):**
  * Trích xuất văn bản từ `.txt`, `.md`, `.pdf` (`pypdf`), `.docx` (`python-docx`).
  * Kết nối **Google Gemini API (`google-genai`)** với Strict JSON Schema + **Fallback Parser đa tầng**.
  * Model mặc định `gemini-3.8-flash` kết hợp timeout `15s` mỗi lần gọi (`HttpOptions`), tự động chuyển đổi sang danh sách model dự phòng (`gemini-3.5-flash-lite`, `gemini-3.7-flash`, `gemini-3.5-flash`, `gemini-3.6-flash`, `gemini-3.1-flash-lite`) khi gặp `404`/`503`/`504`/`429`/timeout và cơ chế cooldown `300s` tránh gọi lặp lại model đang nghẽn.
* **AI Chấm điểm phát âm (`speech.py`, `asr_service.py`, `phoneme_service.py`, `alignment_service.py`, `audio_service.py`):** `faster-whisper`, `av` (PyAV), `nltk` (CMUDict), `g2p-en`, `numpy`.
* **Quản lý gói & Deploy:** `uv` / `requirements.txt`, `Dockerfile`, `render.yaml`.

### 4.3. Cloud Backend-as-a-Service (Supabase)
* Chi tiết schema nằm tại [supabase_schema.sql](supabase_schema.sql) và sơ đồ ERD tại [database_erd.md](database_erd.md):
  * 5 bảng PostgreSQL (`subjects`, `flashcards`, `pomodoro_sessions`, `daily_habits`, `subject_documents`) đều bật **Row Level Security (`auth.uid() = user_id`)** và trigger `trg_*_updated_at`.
  * Private Storage bucket `study-materials` phân quyền theo thư mục `<auth.uid()>/...` để sao lưu tệp tài liệu.

---

## 5. Kiểm Thử & Tiêu Chí Nghiệm Thu Đạt Được

### 5.1. Kiểm thử tự động hiện có
* **Backend (`nhom19-65ktpm/src/backend/tests/` — 29 tests):**
  * `test_auth.py`: Đăng ký, đăng nhập, OAuth2 token, xác thực JWT `/api/auth/me` (bao gồm Supabase JWT).
  * `test_ai_endpoints.py`: Endpoint `/api/ai/generate-flashcards` & `/api/ai/flashcards`, repair JSON, trích xuất tài liệu, schema Gemini, failover `404` / `503` & cooldown.
  * `test_llm_parser_and_docs.py`: Fallback parser đa tầng và trích xuất `.txt`, `.pdf`, `.docx`.
  * `test_audio_and_api.py` & `test_phoneme_and_alignment.py`: Kiểm tra đối chiếu âm vị CMUDict/Levenshtein và endpoint `/api/speech/evaluate`.
* **Mobile (`nhom19-65ktpm/src/mobile/test/` — 65 tests):**
  * `auth_validation_test.dart`: Validation form đăng nhập/đăng ký, Splash/Onboarding/LoginScreen responsive.
  * `discipline_dashboard_test.dart`: StreakCard, DailyGoalProgressRing, điều chỉnh mục tiêu ngày, Dashboard integration.
  * `pomodoro_timer_test.dart`: PomodoroProvider, đếm ngược, âm báo, DistractionLockView, lưu SQLite.
  * `flashcards_test.dart` & `sm2_service_test.dart`: Thuật toán SM-2, tạo môn học, CRUD thẻ, thẻ lật 3D, tab `Tài liệu & AI`, tab `Quiz` 4 lựa chọn, kiểm tra 3 nút ngang hàng ở màn hình hẹp `360x800`.
  * `pronunciation_screen_test.dart`, `api_and_audio_test.dart`, `supabase_sync_test.dart`: Luyện phát âm TTS/STT, Dio `ApiService`, kho tài liệu + AI, đồng bộ 2 chiều & cô lập SQLite theo user.

### 5.2. Điểm nổi bật của sản phẩm
1. **Kết hợp AI đa phương thức (Audio Phoneme + Generative LLM):** Vừa xử lý âm vị tiếng Anh ở mức từ/âm tiết bằng CMUDict + Faster-Whisper, vừa tóm tắt & sinh thẻ/Quiz từ nhiều định dạng tài liệu với cơ chế chống lỗi mạng/quá tải model thực tế.
2. **Offline-First & Multi-Account an toàn:** Người dùng vẫn học Pomodoro, ôn thẻ SM-2, xem tài liệu khi mất mạng; dữ liệu cô lập theo từng tài khoản và đồng bộ tự động lên Supabase khi trực tuyến.
3. **Ứng dụng lý thuyết tâm lý học tập:** Phối hợp kỹ thuật **Pomodoro** (giữ tập trung, chống trì hoãn) và **Spaced Repetition SM-2** (tối ưu trí nhớ dài hạn).
