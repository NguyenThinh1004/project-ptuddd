# StudyMate AI - SQLite Database ERD

## 1. Sơ đồ quan hệ dữ liệu

```mermaid
erDiagram
    subjects ||--o{ flashcards : contains

    subjects {
        INTEGER id PK
        TEXT name
        TEXT color
        TEXT icon
    }

    flashcards {
        INTEGER id PK
        INTEGER subject_id FK
        TEXT front_text
        TEXT back_text
        TEXT ipa
        TEXT example
        INTEGER repetition_level
        INTEGER repetitions
        REAL ease_factor
        INTEGER interval
        TEXT next_review_date
    }

    pomodoro_sessions {
        INTEGER id PK
        TEXT mode
        TEXT start_time
        INTEGER duration
        TEXT quote
        INTEGER is_completed
    }

    daily_habits {
        INTEGER id PK
        TEXT study_date UK
        INTEGER study_minutes
        INTEGER is_goal_completed
        INTEGER streak_count
    }
```

## 2. Mô tả

- `subjects`: Lưu danh sách môn học.
- `flashcards`: Lưu thẻ ghi nhớ (bao gồm `ipa`, `example`) và lịch ôn tập theo thuật toán **SM-2**.
- `pomodoro_sessions`: Lưu lịch sử các phiên tập trung Pomodoro (`mode`, `start_time`, `duration`, `quote`, `is_completed`).
- `daily_habits`: Lưu số phút học, trạng thái hoàn thành mục tiêu và chuỗi `streak_count` theo từng ngày (`study_date`).

## 3. Quan hệ

- `subjects (1) -- (N) flashcards`: Mỗi flashcard thuộc về một môn học. Khi xóa môn học, các flashcard liên quan bị xóa theo (`ON DELETE CASCADE`).

## 4. Thông số Database

- **Database cục bộ:** `studymate.db` (SQLite `sqflite`)
- **Version:** `5` (v2 thêm index `idx_flashcards_subject`, v3 thêm `ipa` & `example`, v4 thêm `mode` & `quote`, v5 thêm `remote_id`, `updated_at`, `is_synced`, `is_deleted` phục vụ đồng bộ Supabase)
- **Cloud Sync:** Supabase PostgreSQL + Row Level Security (`supabase_schema.sql`)
- **Framework:** Flutter
