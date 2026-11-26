-- شغّل هذا الملف في SQL Editor داخل مشروع Supabase.
create extension if not exists pgcrypto;
create table if not exists public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 full_name text,
 role text not null default 'teacher' check (role in ('teacher','admin')),
 created_at timestamptz not null default now()
);
create table if not exists public.units (
 id uuid primary key default gen_random_uuid(),
 title text not null, description text default '', sort_order int not null default 1,
 is_published boolean not null default false, created_at timestamptz not null default now()
);
create table if not exists public.lessons (
 id uuid primary key default gen_random_uuid(),
 unit_id uuid not null references public.units(id) on delete cascade,
 title text not null, content text default '', video_url text, file_url text,
 sort_order int not null default 1, is_published boolean not null default false,
 created_at timestamptz not null default now()
);
create table if not exists public.resources (
 id uuid primary key default gen_random_uuid(),
 title text not null, description text default '', kind text not null default 'رابط',
 url text, is_published boolean not null default false, created_at timestamptz not null default now()
);
create table if not exists public.designs (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.profiles(id) on delete cascade,
 need text, need_type text, skill text, verse text, question text, path text, response text,
 created_at timestamptz not null default now()
);
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.profiles where id=auth.uid() and role='admin'); $$;
alter table public.profiles enable row level security;
alter table public.units enable row level security;
alter table public.lessons enable row level security;
alter table public.resources enable row level security;
alter table public.designs enable row level security;
create policy "profile read own or admin" on public.profiles for select to authenticated using (id=auth.uid() or public.is_admin());
-- لا نسمح بتحديث ملفات المستخدمين من واجهة المتصفح؛ تغيير الدور يتم من لوحة Supabase الموثوقة فقط.
create policy "public published units" on public.units for select using (is_published or public.is_admin());
create policy "admin units manage" on public.units for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "published lessons visible" on public.lessons for select using (is_published or public.is_admin());
create policy "admin lessons manage" on public.lessons for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "published resources visible" on public.resources for select using (is_published or public.is_admin());
create policy "admin resources manage" on public.resources for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "teachers read own designs" on public.designs for select to authenticated using (user_id=auth.uid() or public.is_admin());
create policy "teachers create own designs" on public.designs for insert to authenticated with check (user_id=auth.uid());
create policy "admins manage designs" on public.designs for all to authenticated using (public.is_admin()) with check (public.is_admin());
-- إنشاء ملف تلقائي عند إنشاء مستخدم جديد
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path=public
as $$ begin insert into public.profiles(id,full_name) values(new.id,coalesce(new.raw_user_meta_data->>'full_name','')); return new; end; $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute procedure public.handle_new_user();
-- بعد إنشاء حسابك الأول، اجعل حسابك مديراً عبر تنفيذ:
-- update public.profiles set role='admin' where id=(select id from auth.users where email='YOUR_EMAIL');


-- طلبات الالتحاق: يرسل المدرس طلباً واحداً، والإدارة وحدها تغيّر الحالة.
create table if not exists public.enrollments (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null unique references public.profiles(id) on delete cascade,
 full_name text, context text, goal text,
 status text not null default 'pending' check(status in ('pending','approved','rejected')),
 created_at timestamptz not null default now()
);
-- إنجاز الدروس لكل مدرس
create table if not exists public.lesson_completions (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.profiles(id) on delete cascade,
 lesson_id uuid not null references public.lessons(id) on delete cascade,
 completed_at timestamptz not null default now(),
 unique(user_id,lesson_id)
);
alter table public.enrollments enable row level security;
alter table public.lesson_completions enable row level security;
create policy "teacher reads own enrollment or admin" on public.enrollments
 for select to authenticated using(user_id=auth.uid() or public.is_admin());
create policy "teacher requests own enrollment" on public.enrollments
 for insert to authenticated with check(user_id=auth.uid() and status='pending');
create policy "admin reviews enrollments" on public.enrollments
 for update to authenticated using(public.is_admin()) with check(public.is_admin());
create policy "teacher reads own completions or admin" on public.lesson_completions
 for select to authenticated using(user_id=auth.uid() or public.is_admin());
create policy "teacher records own completion" on public.lesson_completions
 for insert to authenticated with check(user_id=auth.uid());
create policy "teacher updates own completion" on public.lesson_completions
 for update to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
