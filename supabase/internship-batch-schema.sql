-- CWO Student Hub: internship-batch model (no course catalogue required).
-- Apply after supabase/schema.sql in the Supabase SQL Editor.
-- Student passwords and secret keys must never be stored in these tables.

create table if not exists public.internship_batches (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  code text not null unique,
  description text not null default '',
  status text not null default 'active' check (status in ('active','archived')),
  starts_on date,
  ends_on date,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_on is null or starts_on is null or ends_on >= starts_on)
);

create table if not exists public.internship_batch_members (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.internship_batches(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'active' check (status in ('pending','active','completed','removed')),
  added_by uuid references public.profiles(id) on delete set null,
  joined_at timestamptz not null default now(),
  unique(batch_id, user_id)
);

create table if not exists public.internship_assignments (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.internship_batches(id) on delete cascade,
  title text not null,
  description text not null default '',
  due_at timestamptz,
  max_score integer not null default 100 check (max_score > 0),
  published boolean not null default false,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.internship_submissions (
  id uuid primary key default gen_random_uuid(),
  assignment_id uuid not null references public.internship_assignments(id) on delete cascade,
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

create table if not exists public.internship_resources (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid references public.internship_batches(id) on delete cascade,
  title text not null,
  type text not null default 'link' check (type in ('link','document','pdf','video','article','other')),
  url text,
  description text not null default '',
  published boolean not null default false,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.internship_announcements (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid references public.internship_batches(id) on delete cascade,
  title text not null,
  body text not null default '',
  published boolean not null default false,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.internship_certificates (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.internship_batches(id) on delete restrict,
  user_id uuid not null references public.profiles(id) on delete cascade,
  title text not null,
  verification_code text not null unique default upper(encode(gen_random_bytes(8), 'hex')),
  issued_at timestamptz not null default now(),
  issued_by uuid references public.profiles(id) on delete set null,
  unique(batch_id, user_id)
);

create index if not exists internship_batch_members_user_idx on public.internship_batch_members(user_id);
create index if not exists internship_assignments_batch_idx on public.internship_assignments(batch_id);
create index if not exists internship_submissions_user_idx on public.internship_submissions(user_id);
create index if not exists internship_submissions_assignment_idx on public.internship_submissions(assignment_id);
create index if not exists internship_certificates_user_idx on public.internship_certificates(user_id);

alter table public.internship_batches enable row level security;
alter table public.internship_batch_members enable row level security;
alter table public.internship_assignments enable row level security;
alter table public.internship_submissions enable row level security;
alter table public.internship_resources enable row level security;
alter table public.internship_announcements enable row level security;
alter table public.internship_certificates enable row level security;

-- Any of the four individual admin accounts has the same batch-management permissions.
drop policy if exists "staff read internship batches" on public.internship_batches;
create policy "staff read internship batches" on public.internship_batches for select to authenticated
using (public.is_staff() or exists (
  select 1 from public.internship_batch_members m
  where m.batch_id = id and m.user_id = auth.uid() and m.status in ('active','completed')
));
drop policy if exists "admins manage internship batches" on public.internship_batches;
create policy "admins manage internship batches" on public.internship_batches for all to authenticated
using (public.is_admin()) with check (public.is_admin());

drop policy if exists "members read batch memberships" on public.internship_batch_members;
create policy "members read batch memberships" on public.internship_batch_members for select to authenticated
using (user_id = auth.uid() or public.is_staff());
drop policy if exists "admins manage batch memberships" on public.internship_batch_members;
create policy "admins manage batch memberships" on public.internship_batch_members for all to authenticated
using (public.is_admin()) with check (public.is_admin());

drop policy if exists "members read published assignments" on public.internship_assignments;
create policy "members read published assignments" on public.internship_assignments for select to authenticated
using (
  public.is_staff() or (published and exists (
    select 1 from public.internship_batch_members m
    where m.batch_id = internship_assignments.batch_id and m.user_id = auth.uid() and m.status = 'active'
  ))
);
drop policy if exists "staff manage internship assignments" on public.internship_assignments;
create policy "staff manage internship assignments" on public.internship_assignments for all to authenticated
using (public.is_staff()) with check (public.is_staff());

drop policy if exists "students read own internship submissions" on public.internship_submissions;
create policy "students read own internship submissions" on public.internship_submissions for select to authenticated
using (user_id = auth.uid() or public.is_staff());
drop policy if exists "active members submit internship work" on public.internship_submissions;
create policy "active members submit internship work" on public.internship_submissions for insert to authenticated
with check (
  user_id = auth.uid() and exists (
    select 1 from public.internship_assignments a
    join public.internship_batch_members m on m.batch_id = a.batch_id
    where a.id = internship_submissions.assignment_id and a.published and m.user_id = auth.uid() and m.status = 'active'
  )
);
drop policy if exists "staff review internship submissions" on public.internship_submissions;
create policy "staff review internship submissions" on public.internship_submissions for update to authenticated
using (public.is_staff()) with check (public.is_staff());

drop policy if exists "members read published internship resources" on public.internship_resources;
create policy "members read published internship resources" on public.internship_resources for select to authenticated
using (
  public.is_staff() or (published and (
    batch_id is null or exists (
      select 1 from public.internship_batch_members m
      where m.batch_id = internship_resources.batch_id and m.user_id = auth.uid() and m.status in ('active','completed')
    )
  ))
);
drop policy if exists "staff manage internship resources" on public.internship_resources;
create policy "staff manage internship resources" on public.internship_resources for all to authenticated
using (public.is_staff()) with check (public.is_staff());

drop policy if exists "members read published internship announcements" on public.internship_announcements;
create policy "members read published internship announcements" on public.internship_announcements for select to authenticated
using (
  public.is_staff() or (published and (
    batch_id is null or exists (
      select 1 from public.internship_batch_members m
      where m.batch_id = internship_announcements.batch_id and m.user_id = auth.uid() and m.status in ('active','completed')
    )
  ))
);
drop policy if exists "staff manage internship announcements" on public.internship_announcements;
create policy "staff manage internship announcements" on public.internship_announcements for all to authenticated
using (public.is_staff()) with check (public.is_staff());

drop policy if exists "students read own internship certificates" on public.internship_certificates;
create policy "students read own internship certificates" on public.internship_certificates for select to authenticated
using (user_id = auth.uid() or public.is_staff());
drop policy if exists "admins issue internship certificates" on public.internship_certificates;
create policy "admins issue internship certificates" on public.internship_certificates for insert to authenticated
with check (public.is_admin() and issued_by = auth.uid());
drop policy if exists "admins delete internship certificates" on public.internship_certificates;
create policy "admins delete internship certificates" on public.internship_certificates for delete to authenticated
using (public.is_admin());

create or replace view public.public_internship_certificate_verification as
select c.verification_code, c.title, c.issued_at,
       coalesce(nullif(p.full_name,''),'CWO intern') as recipient_name,
       b.name as batch_name, b.code as batch_code
from public.internship_certificates c
join public.profiles p on p.id = c.user_id
join public.internship_batches b on b.id = c.batch_id;
grant select on public.public_internship_certificate_verification to anon, authenticated;

-- Seed the first batch once, using an idempotent insert.
insert into public.internship_batches (name, code, description)
values (
  'JIP-CCA | DFOT | Internship Batch - U027',
  'U027',
  'CWO internship batch for JIP-CCA / DFOT.'
)
on conflict (code) do update set
  name = excluded.name,
  description = excluded.description;
