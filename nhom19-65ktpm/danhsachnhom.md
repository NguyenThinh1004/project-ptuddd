# Danh Sách Thành Viên - Nhóm 19

- **Lớp học phần / Lớp sinh hoạt:** 65KTPM
- **Tên đề tài / Ứng dụng:** StudyMate AI — Ứng dụng Hỗ Trợ Học Tập Thông Minh & Rèn Luyện Kỷ Luật Tích Hợp Trí Tuệ Nhân Tạo
- **Giảng viên hướng dẫn:** Thầy Đỗ Oanh Cường

## Bảng Thông Tin Thành Viên

| STT | Họ và Tên | Mã Sinh Viên | Lớp Sinh Hoạt | Vai Trò | Nhiệm Vụ Phân Công | Đóng Góp (%) | Email |
| :---: | --------- | ------------ | ------------- | ------- | ------------------- | :----------: | ----- |
| 1 | Nguyễn Văn Thịnh | 2351170622 | 65KTPM | Trưởng nhóm | Quản lý repo, kiến trúc Client–Server, Backend FastAPI (JWT/Supabase Auth, Faster-Whisper + CMUDict/g2p-en chấm phát âm, trích xuất tài liệu & Gemini LLM sinh Tóm tắt/Flashcards/Quiz), triển khai Supabase | 40% | thinhtabingo@gmail.com |
| 2 | Đào Thị Yến | 2351170636 | 65KTPM | Thành viên | Frontend Flutter: Auth (Splash, Onboarding, Email & Google OAuth, Light/Dark Theme), Dashboard Kỷ luật (Streak nhiều cấp, Daily Goal Ring chỉnh mục tiêu ngày, Heatmap 30 ngày), Đồng hồ Focus Pomodoro & khóa xao nhãng | 35% | 2351170636.e.edu.tlu.vn |
| 3 | Nguyễn Năng Vũ Hùng | 2151160512 | 63HTTT1 | Thành viên | Frontend Flutter: Luyện phát âm AI (Audio/TTS/STT), Quản lý môn học 3 tab (Thẻ, Tài liệu & AI, Quiz), Kho tài liệu (.txt/.md/.pdf/.docx) & AI sinh Tóm tắt/Flashcards/Quiz, Thẻ lật 3D, Quiz 4 lựa chọn & API Client (Dio) | 0% | 2151160512.e.edu.tlu.vn |
| 4 | Lê Đức Trung | 2251172532 | 64KTPM1 | Thành viên | Cơ sở dữ liệu Offline-First SQLite v7 (tách DB theo tài khoản, 5 bảng), thuật toán SM-2, đồng bộ 2 chiều Supabase PostgreSQL & Storage (`study-materials`), Kiểm thử tự động (29 pytest, 65 Flutter tests) & Tài liệu dự án (`docs/`) | 25% | 2251172532.e.edu.tlu.vn |

---

## Hướng Dẫn Thiết Lập Môi Trường & Các Bước Khởi Chạy Ứng Dụng Di Động

### 1. Yêu cầu môi trường
- **Flutter SDK 3.x** (Dart `^3.0.0`) và **Android Studio / Android SDK** (Android Emulator hoặc điện thoại Android bật USB Debugging).
- **Git** để kéo mã nguồn về máy.
- **Python 3.12** (`uv` hoặc `pip`) — cần thiết nếu khởi chạy Backend AI cục bộ cho tính năng sinh Flashcards/Quiz (Gemini) và chấm điểm phát âm (`Faster-Whisper` + `CMUDict`).

### 2. Lấy mã nguồn
```bash
git clone https://github.com/NguyenThinh1004/project-ptuddd.git
cd project-ptuddd
git checkout nhom19-65ktpm
```

### 3. Khởi chạy Backend AI (tùy chọn cho các tính năng AI & chấm phát âm qua server)
```powershell
cd nhom19-65ktpm/src/backend
uv venv --python 3.12 .venv
uv pip install --python .venv\Scripts\python.exe -r requirements.txt
copy .env.example .env
# Mở tệp .env và điền GEMINI_API_KEY, JWT_SECRET_KEY (tùy chọn thêm SUPABASE_URL, SUPABASE_JWT_SECRET)
.venv\Scripts\uvicorn.exe app.main:app --host 0.0.0.0 --port 8000 --reload
```
- Kiểm tra tài liệu API Swagger tại: `http://localhost:8000/docs`.

### 4. Thiết lập Supabase (tùy chọn cho đồng bộ đám mây & đăng nhập Google OAuth)
1. Tạo project trên Supabase, mở **SQL Editor** và chạy toàn bộ script trong [docs/supabase_schema.sql](docs/supabase_schema.sql) để tạo 5 bảng (`subjects`, `flashcards`, `pomodoro_sessions`, `daily_habits`, `subject_documents`), chính sách Row Level Security (RLS) và private Storage bucket `study-materials`.
2. Trong **Authentication → Providers**, bật Email và Google OAuth; thêm Redirect URL `com.nhom19.studymateai://login-callback` cho Android deep link.

### 5. Cài đặt gói và khởi chạy ứng dụng di động (Flutter)
```bash
cd nhom19-65ktpm/src/mobile
flutter pub get
```

- **Chạy nhanh (Offline-First với SQLite cục bộ):**
  ```bash
  flutter run
  ```

- **Chạy đầy đủ tính năng AI & đồng bộ Supabase trên Android Emulator:**
  ```bash
  flutter run \
    --dart-define=SUPABASE_URL=https://<your-project>.supabase.co \
    --dart-define=SUPABASE_ANON_KEY=<your-supabase-anon-key> \
    --dart-define=STUDYMATE_API_BASE_URL=http://10.0.2.2:8000
  ```
  *(Lưu ý: Nếu chạy trên điện thoại Android thật cùng mạng Wi-Fi, thay `10.0.2.2` bằng địa chỉ IP LAN của máy chạy Backend, hoặc đổi trực tiếp trên giao diện cấu hình máy chủ trong app).*

- **Chạy kiểm tra mã nguồn và đóng gói APK:**
  ```bash
  flutter analyze
  flutter test
  flutter build apk --release
  ```
