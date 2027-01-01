-- CWO Student Hub database schema for Supabase PostgreSQL.
-- Run this whole file in Supabase SQL Editor for a fresh project.
-- Never expose the service-role key in browser code. RLS is enabled on every app table.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  full_name text not null default '',
  role text not null default 'learner' check (role in ('learner','instructor','admin')),
  status text not null default 'pending' check (status in ('pending','active','suspended')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.courses (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  slug text not null unique,
  category text not null default 'Cybersecurity',
  level text not null default 'Foundations',
  description text not null default '',
  cover_url text,
  published boolean not null default false,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.modules (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  title text not null,
  description text not null default '',
  sort_order integer not null default 0,
  published boolean not null default false,
  created_at timestamptz not null default now(),
  unique(course_id, sort_order)
);

create table if not exists public.lessons (
  id uuid primary key default gen_random_uuid(),
  module_id uuid not null references public.modules(id) on delete cascade,
  title text not null,
  summary text not null default '',
  content text not null default '',
  media_url text,
  media_type text not null default 'text' check (media_type in ('text','video','pdf','external','lab')),
  duration_minutes integer not null default 0 check (duration_minutes >= 0),
  sort_order integer not null default 0,
  published boolean not null default false,
  created_at timestamptz not null default now(),
  unique(module_id, sort_order)
);

create table if not exists public.enrollments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','active','completed','rejected')),
  enrolled_at timestamptz not null default now(),
  approved_by uuid references public.profiles(id) on delete set null,
  approved_at timestamptz,
  unique(user_id, course_id)
);

create table if not exists public.lesson_progress (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete cascade,
  lesson_id uuid not null references public.lessons(id) on delete cascade,
  completed_at timestamptz,
  last_position_seconds integer not null default 0 check (last_position_seconds >= 0),
  updated_at timestamptz not null default now(),
  unique(user_id, lesson_id)
);

create table if not exists public.quizzes (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  module_id uuid references public.modules(id) on delete cascade,
  title text not null,
  description text not null default '',
  passing_score integer not null default 70 check (passing_score between 0 and 100),
  published boolean not null default false,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.quiz_questions (
  id uuid primary key default gen_random_uuid(),
  quiz_id uuid not null references public.quizzes(id) on delete cascade,
  prompt text not null,
  options jsonb not null default '[]'::jsonb,
  correct_option integer not null default 0,
  explanation text not null default '',
  sort_order integer not null default 0
);

create table if not exists public.quiz_attempts (
  id uuid primary key default gen_random_uuid(),
  quiz_id uuid not null references public.quizzes(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  score integer not null default 0 check (score between 0 and 100),
  answers jsonb not null default '{}'::jsonb,
  passed boolean not null default false,
  submitted_at timestamptz not null default now()
);

create table if not exists public.assignments (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  title text not null,
  description text not null default '',
  due_at timestamptz,
  max_score integer not null default 100 check (max_score > 0),
  published boolean not null default false,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.submissions (
  id uuid primary key default gen_random_uuid(),
  assignment_id uuid not null references public.assignments(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  submission_text text not null default '',
  attachment_url text,
  status text not null default 'submitted' check (status in ('submitted','reviewed','returned')),
  score integer,
  feedback text not null default '',
  submitted_at timestamptz not null default now(),
  reviewed_by uuid references public.profiles(id) on delete set null,
  reviewed_at timestamptz,
  unique(assignment_id, user_id)
);

create table if not exists public.resources (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  type text not null default 'article' check (type in ('video','pdf','lab','article','link','document')),
  url text,
  description text not null default '',
  course_id uuid references public.courses(id) on delete cascade,
  published boolean not null default false,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.live_sessions (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text not null default '',
  starts_at timestamptz not null,
  ends_at timestamptz,
  join_url text,
  recording_url text,
  published boolean not null default false,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  body text not null default '',
  audience text not null default 'all' check (audience in ('all','learners','instructors')),
  published boolean not null default false,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.certificates (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete cascade,
  title text not null,
  verification_code text not null unique default upper(encode(gen_random_bytes(8), 'hex')),
  issued_at timestamptz not null default now(),
  issued_by uuid references public.profiles(id) on delete set null,
  unique(user_id, course_id)
);

create table if not exists public.invitations (
  id uuid primary key default gen_random_uuid(),
  email text not null,
  role text not null default 'learner' check (role in ('learner','instructor')),
  token_hash text not null unique,
  expires_at timestamptz not null,
  accepted_at timestamptz,
  created_by uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.audit_logs (
  id bigint generated always as identity primary key,
  actor_id uuid references public.profiles(id) on delete set null,
  action text not null,
  entity_type text not null,
  entity_id text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create or replace function public.current_user_role()
returns text language sql stable security definer set search_path = public
as $$ select role from public.profiles where id = auth.uid() $$;

create or replace function public.is_staff()
returns boolean language sql stable security definer set search_path = public
as $$ select coalesce(public.current_user_role() in ('admin','instructor'), false) $$;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public
as $ select coalesce(public.current_user_role() = 'admin', false) $;

create or replace function public.current_user_status()
returns text language sql stable security definer set search_path = public
as $ select status from public.profiles where id = auth.uid() $;

create or replace function public.has_active_enrollment(target_course uuid)
returns boolean language sql stable security definer set search_path = public
as $$ select exists(select 1 from public.enrollments e where e.user_id = auth.uid() and e.course_id = target_course and e.status in ('active','completed')) $$;

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  insert into public.profiles(id,email,full_name,status)
  values(new.id,new.email,coalesce(new.raw_user_meta_data->>'full_name',''), 'pending')
  on conflict (id) do update set email=excluded.email;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
for each row execute procedure public.handle_new_user();

create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$ begin new.updated_at = now(); return new; end $$;
drop trigger if exists profiles_touch_updated_at on public.profiles;
create trigger profiles_touch_updated_at before update on public.profiles for each row execute procedure public.touch_updated_at();
drop trigger if exists courses_touch_updated_at on public.courses;
create trigger courses_touch_updated_at before update on public.courses for each row execute procedure public.touch_updated_at();

-- Enable RLS on every table.
alter table public.profiles enable row level security;
alter table public.courses enable row level security;
alter table public.modules enable row level security;
alter table public.lessons enable row level security;
alter table public.enrollments enable row level security;
alter table public.lesson_progress enable row level security;
alter table public.quizzes enable row level security;
alter table public.quiz_questions enable row level security;
alter table public.quiz_attempts enable row level security;
alter table public.assignments enable row level security;
alter table public.submissions enable row level security;
alter table public.resources enable row level security;
alter table public.live_sessions enable row level security;
alter table public.announcements enable row level security;
alter table public.certificates enable row level security;
alter table public.invitations enable row level security;
alter table public.audit_logs enable row level security;

-- Profile privacy: learners can read/update only their own basic profile. Role/status are admin-controlled by policy.
drop policy if exists "profiles read own or admin" on public.profiles;
create policy "profiles read own or admin" on public.profiles for select to authenticated using (id=auth.uid() or public.is_admin());
drop policy if exists "profiles update own name" on public.profiles;
create policy "profiles update own name" on public.profiles for update to authenticated using (id=auth.uid()) with check (id=auth.uid() and role=public.current_user_role() and status=public.current_user_status());
drop policy if exists "profiles admin manage" on public.profiles;
create policy "profiles admin manage" on public.profiles for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- Public can discover published courses; staff manage courses.
drop policy if exists "courses read published or staff" on public.courses;
create policy "courses read published or staff" on public.courses for select to anon,authenticated using (published or public.is_staff());
drop policy if exists "courses staff insert" on public.courses;
create policy "courses staff insert" on public.courses for insert to authenticated with check (public.is_staff() and created_by=auth.uid());
drop policy if exists "courses staff update" on public.courses;
create policy "courses staff update" on public.courses for update to authenticated using (public.is_staff()) with check (public.is_staff());
drop policy if exists "courses admin delete" on public.courses;
create policy "courses admin delete" on public.courses for delete to authenticated using (public.is_admin());

drop policy if exists "modules read published course" on public.modules;
create policy "modules read published course" on public.modules for select to anon,authenticated using ((published and exists(select 1 from public.courses c where c.id=course_id and c.published)) or public.is_staff() or public.has_active_enrollment(course_id));
drop policy if exists "modules staff manage" on public.modules;
create policy "modules staff manage" on public.modules for all to authenticated using (public.is_staff()) with check (public.is_staff());
drop policy if exists "lessons read published course" on public.lessons;
create policy "lessons read published course" on public.lessons for select to anon,authenticated using ((published and exists(select 1 from public.modules m join public.courses c on c.id=m.course_id where m.id=module_id and m.published and c.published)) or public.is_staff() or exists(select 1 from public.modules m where m.id=module_id and public.has_active_enrollment(m.course_id)));
drop policy if exists "lessons staff manage" on public.lessons;
create policy "lessons staff manage" on public.lessons for all to authenticated using (public.is_staff()) with check (public.is_staff());

drop policy if exists "enrollments own or staff read" on public.enrollments;
create policy "enrollments own or staff read" on public.enrollments for select to authenticated using (user_id=auth.uid() or public.is_staff());
drop policy if exists "learners request enrollment" on public.enrollments;
create policy "learners request enrollment" on public.enrollments for insert to authenticated with check (user_id=auth.uid() and status='pending' and exists(select 1 from public.profiles p where p.id=auth.uid() and p.status='active'));
drop policy if exists "staff review enrollment" on public.enrollments;
create policy "staff review enrollment" on public.enrollments for update to authenticated using (public.is_staff()) with check (public.is_staff());
drop policy if exists "admin delete enrollment" on public.enrollments;
create policy "admin delete enrollment" on public.enrollments for delete to authenticated using (public.is_admin());

drop policy if exists "progress own or staff read" on public.lesson_progress;
create policy "progress own or staff read" on public.lesson_progress for select to authenticated using (user_id=auth.uid() or public.is_staff());
drop policy if exists "learners write own progress" on public.lesson_progress;
create policy "learners write own progress" on public.lesson_progress for insert to authenticated with check (user_id=auth.uid() and public.has_active_enrollment(course_id));
drop policy if exists "learners update own progress" on public.lesson_progress;
create policy "learners update own progress" on public.lesson_progress for update to authenticated using (user_id=auth.uid() and public.has_active_enrollment(course_id)) with check (user_id=auth.uid() and public.has_active_enrollment(course_id));

drop policy if exists "quizzes read published enrolled or staff" on public.quizzes;
create policy "quizzes read published enrolled or staff" on public.quizzes for select to authenticated using (public.is_staff() or (published and public.has_active_enrollment(course_id)));
drop policy if exists "quizzes staff manage" on public.quizzes;
create policy "quizzes staff manage" on public.quizzes for all to authenticated using (public.is_staff()) with check (public.is_staff());
-- Do not expose answer keys to learners through this table; use a server-side grading function before publishing real quizzes.
drop policy if exists "quiz questions staff only" on public.quiz_questions;
create policy "quiz questions staff only" on public.quiz_questions for all to authenticated using (public.is_staff()) with check (public.is_staff());
drop policy if exists "quiz attempts own or staff" on public.quiz_attempts;
create policy "quiz attempts own or staff" on public.quiz_attempts for select to authenticated using (user_id=auth.uid() or public.is_staff());
drop policy if exists "quiz attempts own insert" on public.quiz_attempts;
drop policy if exists "quiz attempts staff insert" on public.quiz_attempts;
create policy "quiz attempts staff insert" on public.quiz_attempts for insert to authenticated with check (public.is_staff());
-- Learner attempts are inserted by the grade-quiz Edge Function using the server-side service role.
-- This prevents clients from submitting fabricated scores or pass flags.

drop policy if exists "assignments read published enrolled staff" on public.assignments;
create policy "assignments read published enrolled staff" on public.assignments for select to authenticated using (public.is_staff() or (published and public.has_active_enrollment(course_id)));
drop policy if exists "assignments staff manage" on public.assignments;
create policy "assignments staff manage" on public.assignments for all to authenticated using (public.is_staff()) with check (public.is_staff());
drop policy if exists "submissions own or staff read" on public.submissions;
create policy "submissions own or staff read" on public.submissions for select to authenticated using (user_id=auth.uid() or public.is_staff());
drop policy if exists "learners submit own work" on public.submissions;
create policy "learners submit own work" on public.submissions for insert to authenticated with check (user_id=auth.uid() and exists(select 1 from public.assignments a where a.id=assignment_id and public.has_active_enrollment(a.course_id)));
drop policy if exists "learners update own unreviewed submission" on public.submissions;
create policy "learners update own unreviewed submission" on public.submissions for update to authenticated using (user_id=auth.uid() and status='submitted') with check (user_id=auth.uid() and status='submitted');
drop policy if exists "staff review submissions" on public.submissions;
create policy "staff review submissions" on public.submissions for update to authenticated using (public.is_staff()) with check (public.is_staff());

drop policy if exists "resources read published or staff" on public.resources;
create policy "resources read published or staff" on public.resources for select to anon,authenticated using (published or public.is_staff() or (course_id is not null and public.has_active_enrollment(course_id)));
drop policy if exists "resources staff manage" on public.resources;
create policy "resources staff manage" on public.resources for all to authenticated using (public.is_staff()) with check (public.is_staff());
drop policy if exists "sessions read published or staff" on public.live_sessions;
create policy "sessions read published or staff" on public.live_sessions for select to anon,authenticated using (published or public.is_staff());
drop policy if exists "sessions staff manage" on public.live_sessions;
create policy "sessions staff manage" on public.live_sessions for all to authenticated using (public.is_staff()) with check (public.is_staff());
drop policy if exists "announcements read published or staff" on public.announcements;
create policy "announcements read published or staff" on public.announcements for select to anon,authenticated using (published or public.is_staff());
drop policy if exists "announcements staff manage" on public.announcements;
create policy "announcements staff manage" on public.announcements for all to authenticated using (public.is_staff()) with check (public.is_staff());

drop policy if exists "certificates own or staff read" on public.certificates;
create policy "certificates own or staff read" on public.certificates for select to authenticated using (user_id=auth.uid() or public.is_staff());
drop policy if exists "certificates admin issue" on public.certificates;
create policy "certificates admin issue" on public.certificates for insert to authenticated with check (public.is_admin() and issued_by=auth.uid());
drop policy if exists "certificates admin delete" on public.certificates;
create policy "certificates admin delete" on public.certificates for delete to authenticated using (public.is_admin());

drop policy if exists "invitations admin manage" on public.invitations;
create policy "invitations admin manage" on public.invitations for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists "audit logs admin read" on public.audit_logs;
create policy "audit logs admin read" on public.audit_logs for select to authenticated using (public.is_admin());
drop policy if exists "staff insert audit logs" on public.audit_logs;
create policy "staff insert audit logs" on public.audit_logs for insert to authenticated with check (public.is_staff() and actor_id=auth.uid());

-- First admin setup:
-- 1) Register your own account through the app after configuring Supabase.
-- 2) Find that account's UUID in Authentication > Users.
-- 3) In SQL Editor, run this once with your UUID substituted (never expose a service key):
-- update public.profiles set role='admin', status='active' where id='YOUR-AUTH-USER-UUID';
-- New registrations default to status='pending'. Approve learners after reviewing them:
-- update public.profiles set status='active' where id='LEARNER-UUID';
--
-- Notes:
-- * Quizzes are intentionally conservative: question answer keys are staff-only. Add server-side grading (Edge Function) before enabling learner quiz-taking.
-- * Invitations table stores token hashes, not raw invite codes. Generate/validate invitation tokens on a trusted server function.
-- * Use signed/expiring media URLs for private videos/PDFs; never assume hiding a URL protects content.


-- Public certificate verification view exposes only intentional verification fields.
-- The underlying certificates table remains protected by RLS.
create or replace view public.public_certificate_verification as
select cert.verification_code, cert.title, cert.issued_at,
       coalesce(nullif(prof.full_name,''),'CWO learner') as recipient_name,
       course.title as course_title
from public.certificates cert
join public.profiles prof on prof.id=cert.user_id
join public.courses course on course.id=cert.course_id;
grant select on public.public_certificate_verification to anon, authenticated;


-- Learners may read quiz prompts/options for published quizzes when enrolled,
-- but never the correct_option or answer explanations. Grading remains server-side.
create or replace view public.quiz_question_prompts as
select qq.id, qq.quiz_id, qq.prompt, qq.options, qq.sort_order
from public.quiz_questions qq
join public.quizzes q on q.id=qq.quiz_id
where q.published = true and (public.has_active_enrollment(q.course_id) or public.is_staff());
grant select on public.quiz_question_prompts to authenticated;
