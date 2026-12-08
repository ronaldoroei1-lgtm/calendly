-- =====================================================================
-- סכמת מסד הנתונים של מערכת קביעת הפגישות (שלב 0)
-- לפי סעיף 5 במסמך האפיון, עם שתי התוספות:
--   1. כמה חיבורי Google לאותו מארח (שני חשבונות). היומן שאליו נכתבות
--      הפגישות נשמר ברמת המארח (hosts.write_connection_id + write_calendar_id).
--   2. תקרת משבצות להצגה ביום (event_types.max_visible_slots_per_day).
-- כל הזמנים נשמרים כ-timestamptz (ב-UTC).
-- =====================================================================

create extension if not exists btree_gist;

-- ---------------------------------------------------------------------
-- פונקציית עזר: עדכון אוטומטי של updated_at
-- ---------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ---------------------------------------------------------------------
-- hosts: מארחים
-- ---------------------------------------------------------------------
create table public.hosts (
  id                  uuid primary key default gen_random_uuid(),
  username            text not null unique
                        check (username ~ '^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$'),
  display_name        text not null,
  email               text not null,              -- מייל לקבלת התראות
  avatar_url          text,
  bio                 text,
  timezone            text not null default 'Asia/Jerusalem',
  -- היומן שאליו נוספות פגישות חדשות (חיבור אחד מתוך כמה)
  write_connection_id uuid,
  write_calendar_id   text,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now()
);

-- רשימת המיילים המורשים להתחבר לדשבורד, וגם המיפוי של כל מייל למארח.
-- שני החשבונות של אותו אדם מצביעים על אותו מארח.
create table public.host_emails (
  id          uuid primary key default gen_random_uuid(),
  host_id     uuid not null references public.hosts(id) on delete cascade,
  email       text not null unique check (email = lower(email)),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

-- קישור בין משתמש מחובר (Supabase Auth) לבין מארח.
create table public.host_users (
  user_id     uuid primary key references auth.users(id) on delete cascade,
  host_id     uuid not null references public.hosts(id) on delete cascade,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index host_users_host_id_idx on public.host_users(host_id);

-- ---------------------------------------------------------------------
-- calendar_connections: חיבורי Google Calendar (אחד או יותר לכל מארח)
-- ---------------------------------------------------------------------
create table public.calendar_connections (
  id                      uuid primary key default gen_random_uuid(),
  host_id                 uuid not null references public.hosts(id) on delete cascade,
  provider                text not null default 'google' check (provider in ('google')),
  google_account_email    text not null,
  refresh_token_encrypted text,                   -- מוצפן, נגיש רק לשרת
  status                  text not null default 'active'
                            check (status in ('active', 'error', 'revoked')),
  last_error              text,
  created_at              timestamptz not null default now(),
  updated_at              timestamptz not null default now(),
  unique (host_id, google_account_email)
);

alter table public.hosts
  add constraint hosts_write_connection_fk
  foreign key (write_connection_id)
  references public.calendar_connections(id) on delete set null;

-- conflict_calendars: יומנים שנבדקים להתנגשויות (מכל החיבורים)
create table public.conflict_calendars (
  id             uuid primary key default gen_random_uuid(),
  connection_id  uuid not null references public.calendar_connections(id) on delete cascade,
  calendar_id    text not null,
  calendar_name  text not null,
  enabled        boolean not null default true,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  unique (connection_id, calendar_id)
);

-- ---------------------------------------------------------------------
-- זמינות
-- ---------------------------------------------------------------------
create table public.schedules (
  id          uuid primary key default gen_random_uuid(),
  host_id     uuid not null references public.hosts(id) on delete cascade,
  name        text not null,
  timezone    text not null default 'Asia/Jerusalem',
  is_default  boolean not null default false,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
-- לכל מארח לכל היותר לוח ברירת מחדל אחד
create unique index schedules_one_default_per_host
  on public.schedules(host_id) where is_default;

-- weekly_rules: שעות שבועיות. כמה שורות לאותו יום = כמה בלוקים.
create table public.weekly_rules (
  id           uuid primary key default gen_random_uuid(),
  schedule_id  uuid not null references public.schedules(id) on delete cascade,
  weekday      smallint not null check (weekday between 0 and 6), -- 0 = ראשון
  start_time   time not null,
  end_time     time not null,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  check (end_time > start_time)
);
create index weekly_rules_schedule_idx on public.weekly_rules(schedule_id, weekday);

-- date_overrides: חריגות לתאריך. כמה שורות לאותו תאריך = כמה בלוקים.
create table public.date_overrides (
  id              uuid primary key default gen_random_uuid(),
  schedule_id     uuid not null references public.schedules(id) on delete cascade,
  date            date not null,
  is_unavailable  boolean not null default false,
  start_time      time,
  end_time        time,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  check (
    (is_unavailable and start_time is null and end_time is null)
    or (not is_unavailable and start_time is not null and end_time is not null
        and end_time > start_time)
  )
);
create index date_overrides_schedule_idx on public.date_overrides(schedule_id, date);

-- ---------------------------------------------------------------------
-- event_types: סוגי פגישות
-- ---------------------------------------------------------------------
create table public.event_types (
  id                         uuid primary key default gen_random_uuid(),
  host_id                    uuid not null references public.hosts(id) on delete cascade,
  schedule_id                uuid references public.schedules(id) on delete set null,
  slug                       text not null check (slug ~ '^[a-z0-9][a-z0-9-]*$'),
  title                      text not null,
  description                text,
  duration_minutes           int not null check (duration_minutes between 5 and 720),
  location_type              text not null default 'google_meet'
                               check (location_type in ('google_meet', 'zoom',
                                 'phone_host_calls', 'phone_invitee_calls',
                                 'in_person', 'custom')),
  location_value             text,
  color                      text not null default '#2563eb',
  is_active                  boolean not null default true,
  is_secret                  boolean not null default false,
  buffer_before_minutes      int not null default 0  check (buffer_before_minutes >= 0),
  buffer_after_minutes       int not null default 15 check (buffer_after_minutes >= 0),
  min_notice_minutes         int not null default 240 check (min_notice_minutes >= 0),
  max_bookings_per_day       int check (max_bookings_per_day > 0),   -- null = ללא הגבלה
  booking_window_days        int not null default 60 check (booking_window_days > 0),
  slot_increment_minutes     int check (slot_increment_minutes > 0), -- null = לפי משך הפגישה
  -- תוספת: כמה משבצות להציג למוזמן בכל יום. null = להציג את כולן.
  max_visible_slots_per_day  int check (max_visible_slots_per_day > 0),
  allow_invitee_cancel       boolean not null default true,
  allow_invitee_reschedule   boolean not null default true,
  cancel_cutoff_hours        int not null default 24 check (cancel_cutoff_hours >= 0),
  remind_1h                  boolean not null default true,
  created_at                 timestamptz not null default now(),
  updated_at                 timestamptz not null default now(),
  unique (host_id, slug)
);

create table public.event_type_questions (
  id             uuid primary key default gen_random_uuid(),
  event_type_id  uuid not null references public.event_types(id) on delete cascade,
  label          text not null,
  type           text not null check (type in ('short_text', 'long_text', 'radio',
                   'checkbox', 'dropdown', 'phone')),
  options        jsonb not null default '[]'::jsonb,
  is_required    boolean not null default false,
  position       int not null default 0,
  is_active      boolean not null default true,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);
create index event_type_questions_et_idx on public.event_type_questions(event_type_id, position);

-- ---------------------------------------------------------------------
-- bookings: פגישות
-- ---------------------------------------------------------------------
create table public.bookings (
  id                     uuid primary key default gen_random_uuid(),
  event_type_id          uuid not null references public.event_types(id) on delete restrict,
  host_id                uuid not null references public.hosts(id) on delete cascade,
  start_at               timestamptz not null,
  end_at                 timestamptz not null,
  buffer_before_minutes  int not null default 0,
  buffer_after_minutes   int not null default 0,
  -- מחושב בטריגר: מתחילת הפגישה פחות חציצה לפני, עד סופה פלוס חציצה אחרי
  blocked_range          tstzrange not null,
  status                 text not null default 'confirmed'
                           check (status in ('confirmed', 'canceled', 'rescheduled')),
  invitee_name           text not null,
  invitee_email          text not null,
  invitee_phone          text,
  invitee_timezone       text not null,
  location_type          text not null,
  location_value         text,
  google_event_id        text,
  google_calendar_id     text,
  google_connection_id   uuid references public.calendar_connections(id) on delete set null,
  google_sync_error      text,
  manage_token_hash      text not null,
  ics_uid                text not null unique,
  ics_sequence           int not null default 0,
  canceled_at            timestamptz,
  canceled_by            text check (canceled_by in ('invitee', 'host')),
  cancel_reason          text,
  rescheduled_from_id    uuid references public.bookings(id) on delete set null,
  created_at             timestamptz not null default now(),
  updated_at             timestamptz not null default now(),
  check (end_at > start_at)
);
create index bookings_host_start_idx on public.bookings(host_id, start_at);
create index bookings_event_type_idx on public.bookings(event_type_id);

create or replace function public.bookings_set_blocked_range()
returns trigger
language plpgsql
as $$
begin
  new.blocked_range := tstzrange(
    new.start_at - make_interval(mins => new.buffer_before_minutes),
    new.end_at   + make_interval(mins => new.buffer_after_minutes),
    '[)'
  );
  return new;
end;
$$;

create trigger bookings_blocked_range
  before insert or update of start_at, end_at, buffer_before_minutes, buffer_after_minutes
  on public.bookings
  for each row execute function public.bookings_set_blocked_range();

-- סעיף 5.3: אי אפשר לשמור שתי פגישות מאושרות חופפות (כולל חציצות) לאותו מארח
alter table public.bookings
  add constraint no_overlapping_bookings
  exclude using gist (
    host_id with =,
    blocked_range with &&
  ) where (status = 'confirmed');

create table public.booking_answers (
  id              uuid primary key default gen_random_uuid(),
  booking_id      uuid not null references public.bookings(id) on delete cascade,
  question_id     uuid references public.event_type_questions(id) on delete set null,
  question_label  text not null,
  answer          jsonb not null,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);
create index booking_answers_booking_idx on public.booking_answers(booking_id);

create table public.scheduled_notifications (
  id          uuid primary key default gen_random_uuid(),
  booking_id  uuid not null references public.bookings(id) on delete cascade,
  type        text not null check (type in ('reminder_24h', 'reminder_1h', 'follow_up')),
  recipient   text not null check (recipient in ('invitee', 'host')),
  send_at     timestamptz not null,
  status      text not null default 'pending'
                check (status in ('pending', 'sent', 'canceled', 'failed')),
  attempts    int not null default 0,
  last_error  text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index scheduled_notifications_due_idx
  on public.scheduled_notifications(send_at) where status = 'pending';

create table public.email_log (
  id                   uuid primary key default gen_random_uuid(),
  booking_id           uuid references public.bookings(id) on delete set null,
  type                 text not null,
  to_email             text not null,
  provider_message_id  text,
  status               text not null,
  error                text,
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now()
);
create index email_log_booking_idx on public.email_log(booking_id);

-- ---------------------------------------------------------------------
-- טריגרים של updated_at לכל הטבלאות
-- ---------------------------------------------------------------------
do $$
declare
  t text;
begin
  foreach t in array array[
    'hosts', 'host_emails', 'host_users', 'calendar_connections',
    'conflict_calendars', 'schedules', 'weekly_rules', 'date_overrides',
    'event_types', 'event_type_questions', 'bookings', 'booking_answers',
    'scheduled_notifications', 'email_log'
  ]
  loop
    execute format(
      'create trigger %I before update on public.%I
         for each row execute function public.set_updated_at()',
      t || '_updated_at', t
    );
  end loop;
end;
$$;

-- =====================================================================
-- הרשאות (RLS)
-- המארח המחובר רואה ועורך רק את הנתונים שלו.
-- כל מה שציבורי (דף ההזמנה, יצירת פגישה, ביטול עם Token) עובר דרך השרת
-- עם מפתח Service Role, ולכן אין כאן הרשאות למשתמש אנונימי.
-- =====================================================================

-- המארח של המשתמש המחובר כרגע
create or replace function public.current_host_id()
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select host_id from public.host_users where user_id = auth.uid()
$$;

revoke all on function public.current_host_id() from public;
grant execute on function public.current_host_id() to authenticated;

alter table public.hosts                   enable row level security;
alter table public.host_emails             enable row level security;
alter table public.host_users              enable row level security;
alter table public.calendar_connections    enable row level security;
alter table public.conflict_calendars      enable row level security;
alter table public.schedules               enable row level security;
alter table public.weekly_rules            enable row level security;
alter table public.date_overrides          enable row level security;
alter table public.event_types             enable row level security;
alter table public.event_type_questions    enable row level security;
alter table public.bookings                enable row level security;
alter table public.booking_answers         enable row level security;
alter table public.scheduled_notifications enable row level security;
alter table public.email_log               enable row level security;

-- מארח: קריאה ועדכון של הפרופיל שלו
create policy hosts_select_own on public.hosts
  for select to authenticated using (id = public.current_host_id());
create policy hosts_update_own on public.hosts
  for update to authenticated
  using (id = public.current_host_id()) with check (id = public.current_host_id());

create policy host_emails_select_own on public.host_emails
  for select to authenticated using (host_id = public.current_host_id());

create policy host_users_select_own on public.host_users
  for select to authenticated using (user_id = auth.uid());

-- חיבורי יומן: המארח רואה סטטוס. הטוקן המוצפן לא נחשף (ראו הרשאות עמודות בהמשך).
create policy calendar_connections_select_own on public.calendar_connections
  for select to authenticated using (host_id = public.current_host_id());
create policy calendar_connections_delete_own on public.calendar_connections
  for delete to authenticated using (host_id = public.current_host_id());

create policy conflict_calendars_all_own on public.conflict_calendars
  for all to authenticated
  using (exists (select 1 from public.calendar_connections c
                 where c.id = connection_id and c.host_id = public.current_host_id()))
  with check (exists (select 1 from public.calendar_connections c
                 where c.id = connection_id and c.host_id = public.current_host_id()));

create policy schedules_all_own on public.schedules
  for all to authenticated
  using (host_id = public.current_host_id())
  with check (host_id = public.current_host_id());

create policy weekly_rules_all_own on public.weekly_rules
  for all to authenticated
  using (exists (select 1 from public.schedules s
                 where s.id = schedule_id and s.host_id = public.current_host_id()))
  with check (exists (select 1 from public.schedules s
                 where s.id = schedule_id and s.host_id = public.current_host_id()));

create policy date_overrides_all_own on public.date_overrides
  for all to authenticated
  using (exists (select 1 from public.schedules s
                 where s.id = schedule_id and s.host_id = public.current_host_id()))
  with check (exists (select 1 from public.schedules s
                 where s.id = schedule_id and s.host_id = public.current_host_id()));

create policy event_types_all_own on public.event_types
  for all to authenticated
  using (host_id = public.current_host_id())
  with check (host_id = public.current_host_id());

create policy event_type_questions_all_own on public.event_type_questions
  for all to authenticated
  using (exists (select 1 from public.event_types e
                 where e.id = event_type_id and e.host_id = public.current_host_id()))
  with check (exists (select 1 from public.event_types e
                 where e.id = event_type_id and e.host_id = public.current_host_id()));

-- פגישות: המארח קורא. ביטול ושינוי מועד עוברים דרך השרת.
create policy bookings_select_own on public.bookings
  for select to authenticated using (host_id = public.current_host_id());

create policy booking_answers_select_own on public.booking_answers
  for select to authenticated
  using (exists (select 1 from public.bookings b
                 where b.id = booking_id and b.host_id = public.current_host_id()));

create policy scheduled_notifications_select_own on public.scheduled_notifications
  for select to authenticated
  using (exists (select 1 from public.bookings b
                 where b.id = booking_id and b.host_id = public.current_host_id()));

create policy email_log_select_own on public.email_log
  for select to authenticated
  using (exists (select 1 from public.bookings b
                 where b.id = booking_id and b.host_id = public.current_host_id()));

-- שדות רגישים: גם משתמש מחובר לא יכול לקרוא אותם מהדפדפן.
revoke select on public.calendar_connections from anon, authenticated;
grant select (id, host_id, provider, google_account_email, status, last_error,
              created_at, updated_at)
  on public.calendar_connections to authenticated;

revoke select on public.bookings from anon, authenticated;
grant select (id, event_type_id, host_id, start_at, end_at, buffer_before_minutes,
              buffer_after_minutes, blocked_range, status, invitee_name, invitee_email,
              invitee_phone, invitee_timezone, location_type, location_value,
              google_event_id, google_calendar_id, google_connection_id,
              google_sync_error, ics_uid, ics_sequence, canceled_at, canceled_by,
              cancel_reason, rescheduled_from_id, created_at, updated_at)
  on public.bookings to authenticated;

-- =====================================================================
-- ברירות מחדל למארח חדש (סעיפים 3.1, 3.2 ו-3.6)
-- נקראת פעם אחת כשנוצר מארח.
-- =====================================================================
create or replace function public.create_default_host_setup(p_host_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_schedule_id uuid;
  v_intro_id uuid;
  v_scoping_id uuid;
  v_phone_id uuid;
  v_et uuid;
  d smallint;
begin
  insert into schedules (host_id, name, timezone, is_default)
  values (p_host_id, 'שעות עבודה', 'Asia/Jerusalem', true)
  returning id into v_schedule_id;

  -- ראשון עד חמישי, 09:00 עד 17:00
  for d in 0..4 loop
    insert into weekly_rules (schedule_id, weekday, start_time, end_time)
    values (v_schedule_id, d, '09:00', '17:00');
  end loop;

  insert into event_types (host_id, schedule_id, slug, title, description,
                           duration_minutes, location_type, color, max_bookings_per_day)
  values (p_host_id, v_schedule_id, 'intro-call', 'שיחת היכרות',
          'נכיר את הצרכים של הצוות ונראה דוגמאות', 30, 'google_meet', '#2563eb', 4)
  returning id into v_intro_id;

  insert into event_types (host_id, schedule_id, slug, title, description,
                           duration_minutes, location_type, color, max_bookings_per_day)
  values (p_host_id, v_schedule_id, 'scoping', 'פגישת אפיון הרצאה או סדנה',
          'נגדיר יחד את המטרות, הקהל והתכנים', 45, 'google_meet', '#7c3aed', 4)
  returning id into v_scoping_id;

  insert into event_types (host_id, schedule_id, slug, title, description,
                           duration_minutes, location_type, color, max_bookings_per_day)
  values (p_host_id, v_schedule_id, 'quick-call', 'שיחת טלפון קצרה',
          null, 15, 'phone_host_calls', '#059669', 4)
  returning id into v_phone_id;

  foreach v_et in array array[v_intro_id, v_scoping_id, v_phone_id] loop
    insert into event_type_questions (event_type_id, label, type, options, is_required, position)
    values
      (v_et, 'שם הארגון', 'short_text', '[]', true, 0),
      (v_et, 'תפקיד', 'short_text', '[]', false, 1),
      (v_et, 'סוג הארגון', 'dropdown',
         '["בנק", "בית השקעות", "חברת ביטוח", "משרד רו״ח", "חברה", "אחר"]', false, 2),
      (v_et, 'במה נוכל לעזור?', 'long_text', '[]', false, 3),
      (v_et, 'טלפון', 'phone', '[]', v_et = v_phone_id, 4);
  end loop;
end;
$$;

revoke all on function public.create_default_host_setup(uuid) from public, anon, authenticated;
