# StudyMate AI — Backend AI Microservice

Backend **Python 3.12 + FastAPI** của hệ thống **StudyMate AI**, cung cấp 3 phân hệ chính:
1. **Xác thực JWT Bearer (`app/routers/auth.py`):** Cấp phát & xác thực JWT `HS256` với SQLite (`data/auth.db`), đồng thời hỗ trợ xác thực token từ **Supabase Auth** (`HS256` hoặc JWKS).
2. **Tóm tắt tài liệu & Sinh Flashcards / Quiz (`app/routers/ai.py`):** Trích xuất văn bản từ `.txt`, `.md`, `.pdf`, `.docx` và gọi **Google Gemini API (`google-genai`)** theo Strict JSON Schema kèm Fallback Parser đa tầng và failover đa model tự động.
3. **Chấm điểm phát âm âm vị tiếng Anh (`app/routers/speech.py`):** Giải mã âm thanh in-memory (`PyAV`), nhận dạng giọng nói offline (`Faster-Whisper`) và đối chiếu âm vị bằng **NLTK CMUDict + `g2p-en` + Levenshtein Alignment**.

---

## 1. Các Endpoint Chính

### Xác thực JWT
- `POST /api/auth/register` — Đăng ký tài khoản mới (`full_name`, `email`, `password`) và nhận JWT Bearer token.
- `POST /api/auth/login` — Đăng nhập bằng JSON (`email`, `password`).
- `POST /api/auth/token` — Đăng nhập theo chuẩn OAuth2 Password form (hỗ trợ nút **Authorize** trên Swagger `/docs`).
- `GET /api/auth/me` — Lấy thông tin tài khoản hiện tại từ Bearer token.

### AI Tóm tắt & Sinh Flashcards / Quiz (Yêu cầu Bearer JWT)
- `POST /api/ai/generate-flashcards` — Nhận `multipart/form-data` gồm `text` và/hoặc `file` (`.txt`, `.md`, `.pdf`, `.docx`), tùy chọn `num_flashcards` (1–20, mặc định 6), `num_quiz` (1–15, mặc định 4), `language` (`auto` | `vi` | `en`). Trả về `summary`, `key_points`, `flashcards`, `quiz` (4 phương án A/B/C/D, `correct_option`, `correct_index`, `explanation`), `model`.
- `POST /api/ai/flashcards` — Alias nhận JSON cho client cũ.

#### Cơ chế ổn định Gemini LLM (`app/services/llm_service.py`)
- Model mặc định: `gemini-3.8-flash` (`GEMINI_MODEL`), timeout mỗi lần gọi model là `15s` (`PER_REQUEST_TIMEOUT_MS = 15_000`).
- Khi model gặp `404/NOT_FOUND`, `503 UNAVAILABLE`, `504 DEADLINE_EXCEEDED`, `429 RESOURCE_EXHAUSTED` hoặc `TimeoutError`, dịch vụ tự động chuyển sang chuỗi `FALLBACK_MODELS` (`gemini-3.5-flash-lite`, `gemini-3.7-flash`, `gemini-3.5-flash`, `gemini-3.6-flash`, `gemini-3.1-flash-lite`) và đặt cooldown `300s` cho model đang nghẽn để tránh lặp lại độ trễ ở các yêu cầu kế tiếp.

### Chấm điểm phát âm âm vị & Kiểm tra hệ thống
- `POST /api/speech/evaluate` — Nhận tệp âm thanh (`WAV`, `MP3`, `M4A`, `OGG`, `FLAC`) và `target_text`, trả về `overall_score` (`0–100`) và phân tích từng từ (`correct` | `warning` | `error`, `expected_phonemes`, `user_phonemes`).
- `POST /api/speech/assess` — Alias tương thích (`correct` | `close` | `wrong`).
- `GET /health` — Kiểm tra trạng thái CMUDict và Faster-Whisper.

> Mặc định Mobile App gọi `http://127.0.0.1:8000` trên web/desktop và `http://10.0.2.2:8000` trên Android Emulator (có thể đổi qua `--dart-define=STUDYMATE_API_BASE_URL=...` hoặc trực tiếp trên app).

---

## 2. Cấu Trúc Thư Mục

```text
src/backend/
├── app/
│   ├── config.py                  # Settings từ .env
│   ├── main.py                    # Khởi tạo FastAPI, lifespan, CORS
│   ├── routers/                   # auth.py, ai.py, speech.py
│   ├── schemas/                   # auth.py, ai.py, speech.py
│   └── services/
│       ├── alignment_service.py   # Needleman-Wunsch + Levenshtein âm vị
│       ├── asr_service.py         # Faster-Whisper ASR
│       ├── audio_service.py       # Giải mã audio in-memory với PyAV
│       ├── auth_service.py        # Quản lý user SQLite & JWT HS256 / Supabase JWT
│       ├── document_service.py    # Trích xuất .txt, .md, .pdf, .docx
│       ├── llm_service.py         # Google Gemini + Fallback Parser + Failover/Cooldown
│       └── phoneme_service.py     # NLTK CMUDict + g2p-en
├── tests/                         # 29 tests (ai, audio/api, auth, parser/docs, phoneme)
├── .env.example
├── Dockerfile
├── pyproject.toml
├── render.yaml
└── requirements.txt
```

---

## 3. Cài Đặt & Chạy Local (Python 3.12 + `uv`)

```powershell
cd nhom19-65ktpm/src/backend
uv venv --python 3.12 .venv
uv pip install --python .venv\Scripts\python.exe -r requirements.txt
copy .env.example .env
# Mở .env điền GEMINI_API_KEY và JWT_SECRET_KEY (tùy chọn thêm SUPABASE_URL / SUPABASE_JWT_SECRET)
.venv\Scripts\uvicorn.exe app.main:app --host 0.0.0.0 --port 8000 --reload
```

Mở Swagger UI tại: `http://localhost:8000/docs`.

---

## 4. Chạy Kiểm Thử

```powershell
cd nhom19-65ktpm/src/backend
.venv\Scripts\pytest.exe -v
```

---

## 5. Đóng Gói Docker / Deploy Render

```bash
docker build -t studymate-ai-backend .
docker run -p 8000:8000 --env-file .env studymate-ai-backend
```

Cấu hình triển khai mẫu trên Render xem tại [render.yaml](render.yaml).
