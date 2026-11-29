-- =============================================================================
-- StudyMate AI — Supabase PostgreSQL Schema, RLS & Private Storage Policies
-- Chạy toàn bộ script này trong Supabase Dashboard -> SQL Editor
-- =============================================================================

create extension if not exists "pgcrypto";

-- Trigger tự động cập nhật cột updated_at
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = timezone('utc', now());
  return new;
end;
$$;

-- =============================================================================
-- 1. BẢNG SUBJECTS (Môn học / Bộ thẻ)
-- =============================================================================
create table if not exists public.subjects (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  color text not null default '#4F46E5',
  icon text not null default 'auto_stories',
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz
);

create index if not exists idx_subjects_user_updated
  on public.subjects(user_id, updated_at desc);

drop trigger if exists trg_subjects_updated_at on public.subjects;
create trigger trg_subjects_updated_at
  before update on public.subjects
  for each row execute function public.set_updated_at();

alter table public.subjects enable row level security;

drop policy if exists "subjects_owner_all" on public.subjects;
create policy "subjects_owner_all"
  on public.subjects
  for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- =============================================================================
-- 2. BẢNG FLASHCARDS (Thẻ ghi nhớ + Lịch ôn SM-2)
-- =============================================================================
create table if not exists public.flashcards (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  subject_id uuid not null references public.subjects(id) on delete cascade,
  front_text text not null,
  back_text text not null,
  ipa text,
  example text,
  repetition_level integer not null default 0,
  repetitions integer not null default 0,
  ease_factor double precision not null default 2.5,
  interval integer not null default 0,
  next_review_date date not null default current_date,
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz
);

create index if not exists idx_flashcards_user_subject
  on public.flashcards(user_id, subject_id);

create index if not exists idx_flashcards_user_review
  on public.flashcards(user_id, next_review_date);

drop trigger if exists trg_flashcards_updated_at on public.flashcards;
create trigger trg_flashcards_updated_at
  before update on public.flashcards
  for each row execute function public.set_updated_at();

alter table public.flashcards enable row level security;

drop policy if exists "flashcards_owner_all" on public.flashcards;
create policy "flashcards_owner_all"
  on public.flashcards
  for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- =============================================================================
-- 3. BẢNG POMODORO_SESSIONS (Lịch sử phiên học tập trung)
-- =============================================================================
create table if not exists public.pomodoro_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  mode text not null default 'focus',
  start_time timestamptz not null,
  duration integer not null,
  quote text not null default '',
  is_completed boolean not null default true,
  updated_at timestamptz not null default timezone('utc', now())
);

create index if not exists idx_pomodoro_user_start
  on public.pomodoro_sessions(user_id, start_time desc);

drop trigger if exists trg_pomodoro_updated_at on public.pomodoro_sessions;
create trigger trg_pomodoro_updated_at
  before update on public.pomodoro_sessions
  for each row execute function public.set_updated_at();

alter table public.pomodoro_sessions enable row level security;

drop policy if exists "pomodoro_owner_all" on public.pomodoro_sessions;
create policy "pomodoro_owner_all"
  on public.pomodoro_sessions
  for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- =============================================================================
-- 4. BẢNG DAILY_HABITS (Thói quen & Streak hàng ngày)
-- =============================================================================
create table if not exists public.daily_habits (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  study_date date not null,
  study_minutes integer not null default 0,
  is_goal_completed boolean not null default false,
  streak_count integer not null default 0,
  updated_at timestamptz not null default timezone('utc', now()),
  unique (user_id, study_date)
);

create index if not exists idx_daily_habits_user_date
  on public.daily_habits(user_id, study_date desc);

drop trigger if exists trg_daily_habits_updated_at on public.daily_habits;
create trigger trg_daily_habits_updated_at
  before update on public.daily_habits
  for each row execute function public.set_updated_at();

alter table public.daily_habits enable row level security;

drop policy if exists "daily_habits_owner_all" on public.daily_habits;
create policy "daily_habits_owner_all"
  on public.daily_habits
  for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- =============================================================================
-- 5. BẢNG SUBJECT_DOCUMENTS (Kho tài liệu môn học)
-- =============================================================================
create table if not exists public.subject_documents (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  subject_id uuid not null references public.subjects(id) on delete cascade,
  file_name text not null,
  file_ext text not null default '',
  file_size integer not null default 0,
  notes_text text not null default '',
  summary_text text,
  remote_path text,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz
);

create index if not exists idx_subject_documents_user_subject
  on public.subject_documents(user_id, subject_id);

drop trigger if exists trg_subject_documents_updated_at on public.subject_documents;
create trigger trg_subject_documents_updated_at
  before update on public.subject_documents
  for each row execute function public.set_updated_at();

alter table public.subject_documents enable row level security;

drop policy if exists "subject_documents_owner_all" on public.subject_documents;
create policy "subject_documents_owner_all"
  on public.subject_documents
  for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- =============================================================================
-- 6. SUPABASE STORAGE: PRIVATE BUCKET 'study-materials'
-- =============================================================================
insert into storage.buckets (id, name, public)
values ('study-materials', 'study-materials', false)
on conflict (id) do nothing;

drop policy if exists "study_materials_owner_select" on storage.objects;
create policy "study_materials_owner_select"
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'study-materials'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "study_materials_owner_insert" on storage.objects;
create policy "study_materials_owner_insert"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'study-materials'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "study_materials_owner_delete" on storage.objects;
create policy "study_materials_owner_delete"
  on storage.objects
  for delete
  to authenticated
  using (
    bucket_id = 'study-materials'
    and (storage.foldername(name))[1] = auth.uid()::text
  );
