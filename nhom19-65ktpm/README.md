# StudyMate AI — Nhóm 19 (65KTPM)

Ứng dụng di động hỗ trợ học tập thông minh và rèn luyện kỷ luật cá nhân (**Flutter Material 3** + **FastAPI AI Microservice** + **Supabase**), kết hợp AI chấm điểm phát âm âm vị, quản lý tài liệu môn học, AI chuyển đổi văn bản/tài liệu sang Flashcards (SM-2) & Quiz, đồng hồ Focus Pomodoro và hệ thống theo dõi Streak / Heatmap.

---

## 1. Cấu Trúc Thư Mục Dự Án

```text
project-ptuddd/
├── .gitignore
├── README.md                  # File gốc của giảng viên (KHÔNG chỉnh sửa)
└── nhom19-65ktpm/
    ├── README.md              # Tài liệu tổng quan & quy trình làm việc nhóm
    ├── danhsachnhom.md        # Danh sách thành viên & phân công nhóm 19
    ├── docs/                  # Tài liệu đặc tả & cơ sở dữ liệu
    │   ├── docs.md            # Tài liệu đặc tả kỹ thuật tổng thể dự án
    │   ├── database_erd.md    # Sơ đồ ERD cơ sở dữ liệu
    │   └── supabase_schema.sql# Script PostgreSQL, RLS & Storage bucket
    └── src/
        ├── mobile/            # Ứng dụng Flutter (Android / iOS / Web / Desktop)
        │   └── README.md      # Chi tiết phân hệ Mobile & hướng dẫn build
        └── backend/           # Microservice AI Python 3.12 + FastAPI
            └── README.md      # Chi tiết REST API, Gemini LLM & Faster-Whisper
```

---

## 2. Hướng Dẫn Cài Đặt & Chạy Nhanh

### Yêu cầu môi trường
- **Git**, **Flutter SDK 3.x** (Dart `^3.0.0`), **Android Studio / SDK**, **Python 3.12** (`uv` hoặc `pip`).

### Chạy Backend AI (`nhom19-65ktpm/src/backend`)
```powershell
cd nhom19-65ktpm/src/backend
uv venv --python 3.12 .venv
uv pip install --python .venv\Scripts\python.exe -r requirements.txt
copy .env.example .env
# Điền GEMINI_API_KEY và JWT_SECRET_KEY vào .env
.venv\Scripts\uvicorn.exe app.main:app --host 0.0.0.0 --port 8000 --reload
```
- Tài liệu Swagger UI: `http://localhost:8000/docs`
- Chạy kiểm thử backend (`29` test):
  ```powershell
  .venv\Scripts\pytest.exe -v
  ```
> Chi tiết xem tại [src/backend/README.md](src/backend/README.md).

### Chạy Mobile App (`nhom19-65ktpm/src/mobile`)
```bash
cd nhom19-65ktpm/src/mobile
flutter pub get

# Chạy trên Android Emulator (10.0.2.2 trỏ về localhost máy host)
flutter run \
  --dart-define=SUPABASE_URL=https://<your-project>.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=<your-supabase-anon-key> \
  --dart-define=STUDYMATE_API_BASE_URL=http://10.0.2.2:8000
```
- Chạy kiểm tra phân tích tĩnh & toàn bộ test (`65` test):
  ```bash
  flutter analyze
  flutter test
  ```
> Chi tiết xem tại [src/mobile/README.md](src/mobile/README.md).

### Thiết lập Supabase Cloud (tùy chọn đồng bộ & Google OAuth)
1. Chạy toàn bộ script SQL trong [docs/supabase_schema.sql](docs/supabase_schema.sql) tại **Supabase Dashboard → SQL Editor** để tạo 5 bảng (`subjects`, `flashcards`, `pomodoro_sessions`, `daily_habits`, `subject_documents`), các policy Row Level Security (RLS) và private bucket `study-materials`.
2. Bật Google Provider trong **Authentication → Providers** và thêm Redirect URL `com.nhom19.studymateai://login-callback` cho Android deep link.

---

## 3. Phân Công Thành Viên & Các Phân Hệ

### 1. Nguyễn Văn Thịnh — Trưởng nhóm / System Architect & Fullstack AI Lead
- Quản trị repository, kiến trúc Client–Server, định nghĩa RESTful API & đồng bộ Supabase.
- Phát triển Backend FastAPI ([src/backend](src/backend)):
  - Xác thực JWT (Local HS256 & tùy chọn xác thực Supabase Auth JWT).
  - Chấm điểm phát âm âm vị tiếng Anh (Faster-Whisper + PyAV + NLTK CMUDict / `g2p-en` + Levenshtein Alignment).
  - Trích xuất tài liệu (`.txt`, `.md`, `.pdf`, `.docx`) và kết nối Google Gemini API (`google-genai`) kèm cơ chế failover đa model, cooldown và Fallback Parser đa tầng để sinh Tóm tắt + Flashcards + Quiz.

### 2. Đào Thị Yến — Frontend Developer (Flutter Core UI, Auth & Discipline)
- **Hệ thống & Xác thực (`views/auth/`):** Splash hoạt họa, Onboarding 3 bước, Đăng nhập / Đăng ký (Email & Google OAuth qua Supabase), chuyển đổi Light/Dark Theme (`ThemeProvider`).
- **Trang chủ & Kỷ luật (`views/dashboard/`):** Ngọn lửa Streak theo cấp độ, vòng tròn mục tiêu ngày (`DailyGoalProgressRing` cho phép chỉnh số phút mục tiêu/ngày), bản đồ nhiệt 30 ngày (`MonthlyHeatmapGrid`), dải chọn ngày (`DateSelectorStrip`).
- **Đồng hồ Focus Pomodoro (`views/pomodoro/`):** Vòng tròn đếm ngược hoạt họa, Start/Pause/Reset/Skip, cài đặt thời lượng Focus / Nghỉ ngắn / Nghỉ dài, chế độ khóa xao nhãng giữ sáng màn hình (`wakelock_plus`), chuông báo và lưu SQLite.

### 3. Nguyễn Năng Vũ Hùng — Frontend Developer (Flutter AI Speech & Smart Learning)
- **AI Luyện phát âm (`views/pronunciation/`):** Ghi âm bằng `record`, chấm điểm qua Backend `/api/speech/evaluate` hoặc On-Device STT (`speech_to_text`), phát âm mẫu với `flutter_tts`, tô màu từng từ theo mức độ chuẩn âm vị.
- **Môn học, Flashcards 3D, Tài liệu & Quiz (`views/flashcards/`):**
  - Danh sách môn học với thao tác chạm mở trang chi tiết môn học và 3 nút tác vụ ngang hàng (`Tài liệu`, `Ôn tập`, `Làm Quiz`).
  - Trang chi tiết môn học (`FlashcardDeckScreen`) gồm 3 tab: `Thẻ`, `Tài liệu & AI`, `Quiz`.
  - Lưu trữ tài liệu môn học (`.txt`, `.md`, `.pdf`, `.docx`) + ghi chú, dùng AI chuyển đổi văn bản/tài liệu thành Tóm tắt + Flashcards + Quiz, thẻ lật 3D 2 mặt và trắc nghiệm Quiz 4 lựa chọn.
- Kết nối tầng API Client (`ApiService` với `dio`).

### 4. Lê Đức Trung — Database Specialist, QA / Tester & Technical Writer
- **Cơ sở dữ liệu Offline-First SQLite (`database/database_helper.dart`):**
  - SQLite schema v7 gồm 5 bảng (`subjects`, `flashcards`, `pomodoro_sessions`, `daily_habits`, `subject_documents`), tách file DB riêng theo tài khoản (`studymate_user_<userId>.db`) để không mất hoặc lẫn dữ liệu khi đăng xuất/đổi tài khoản.
  - Thuật toán lặp lại ngắt quãng **SM-2** (`services/sm2_service.dart`) với 3 mức đánh giá (`Khó`, `Vừa`, `Dễ`).
  - Phối hợp đồng bộ 2 chiều lên Supabase PostgreSQL & Storage (`services/supabase_sync_service.dart`).
- **Kiểm thử & Tài liệu:** Duy trì bộ unit/widget tests (`src/mobile/test/`, `src/backend/tests/`), kiểm thử responsive, cập nhật `danhsachnhom.md` và `docs/`.

---

## 4. Quy Chuẩn Git & Kỷ Luật Mã Nguồn

### Cấu hình Git & Branch
```bash
git clone https://github.com/NguyenThinh1004/project-ptuddd.git
cd project-ptuddd
git checkout nhom19-65ktpm
git pull origin nhom19-65ktpm

# Tạo nhánh tính năng riêng (KHÔNG commit trực tiếp lên nhom19-65ktpm hoặc main)
git checkout -b feature/nhom19/<ten-ban>-<tinh-nang>
```

### 5 Quy tắc bắt buộc
1. **CHỈ thao tác bên trong thư mục `nhom19-65ktpm/`** — không sửa file ở root hoặc thư mục của nhóm khác.
2. **KHÔNG dùng `git add .` ở root** — luôn stage đích danh `git add nhom19-65ktpm/`.
3. **KHÔNG commit tệp build, cache hoặc bí mật:** `build/`, `.dart_tool/`, `.gradle/`, `Pods/`, `*.apk`, `.env`, `.venv/`, `data/*.db`.
4. **Quy chuẩn Commit Message:** `<loại>(nhom19-65ktpm): <mô tả ngắn không dấu>` (`feat`, `fix`, `docs`, `refactor`).
5. **Quy trình Pull Request:** Đẩy lên `feature/nhom19/...`, mở PR vào nhánh `nhom19-65ktpm`, liên kết Issue (`Closes #<so-issue>`) và có ít nhất 1 thành viên review chéo trước khi **Squash and merge**.