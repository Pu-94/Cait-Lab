-- ============================================================
-- Cait-Lab · Supabase 初始化脚本
-- 在 Supabase 后台：SQL Editor → New query → 粘贴本文件全部内容 → Run
-- 包含：profiles 表、files 表、RLS 策略、两个存储桶及其策略
-- ============================================================

-- ---------- 1. 用户资料表（关联 Auth 用户） ----------
create table if not exists public.profiles (
  id         uuid primary key references auth.users(id) on delete cascade,
  username   text unique not null,
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

drop policy if exists "profiles: 本人可读" on public.profiles;
create policy "profiles: 本人可读" on public.profiles
  for select using (auth.uid() = id);

drop policy if exists "profiles: 本人可写" on public.profiles;
create policy "profiles: 本人可写" on public.profiles
  for insert with check (auth.uid() = id);

drop policy if exists "profiles: 本人可更新" on public.profiles;
create policy "profiles: 本人可更新" on public.profiles
  for update using (auth.uid() = id);

-- 注册成功后自动写入资料
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = public
as $$
begin
  insert into public.profiles (id, username)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'username', split_part(new.email, '@', 1))
  );
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- 2. 文件元数据表 ----------
create table if not exists public.files (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users(id) on delete cascade,
  name       text not null,
  size       bigint not null,
  path       text not null,
  bucket     text not null,
  is_public  boolean not null default false,
  created_at timestamptz not null default now()
);

alter table public.files enable row level security;

drop policy if exists "files: 公开或本人可读" on public.files;
create policy "files: 公开或本人可读" on public.files
  for select using (is_public = true or auth.uid() = user_id);

drop policy if exists "files: 本人可上传" on public.files;
create policy "files: 本人可上传" on public.files
  for insert with check (auth.uid() = user_id);

drop policy if exists "files: 本人可删除" on public.files;
create policy "files: 本人可删除" on public.files
  for delete using (auth.uid() = user_id);

-- ---------- 2.1 表级基础授权（RLS 之外，把权限授予公开/登录角色） ----------
grant usage on schema public to anon, authenticated;

grant select on public.files to anon, authenticated;
grant insert, delete on public.files to authenticated;

grant select on public.profiles to anon, authenticated;
grant insert, update on public.profiles to authenticated;

-- ---------- 3. 存储桶 ----------
insert into storage.buckets (id, name, public) values
  ('public-files',  'public-files',  true),
  ('private-files', 'private-files', false)
on conflict (id) do nothing;

-- 公开桶：所有人可读
drop policy if exists "public-files read" on storage.objects;
create policy "public-files read" on storage.objects
  for select using (bucket_id = 'public-files');

drop policy if exists "public-files insert own" on storage.objects;
create policy "public-files insert own" on storage.objects
  for insert to authenticated with check (
    bucket_id = 'public-files' and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "public-files delete own" on storage.objects;
create policy "public-files delete own" on storage.objects
  for delete to authenticated using (
    bucket_id = 'public-files' and (storage.foldername(name))[1] = auth.uid()::text
  );

-- 私有桶：仅本人可读 / 写 / 删
drop policy if exists "private-files read own" on storage.objects;
create policy "private-files read own" on storage.objects
  for select using (
    bucket_id = 'private-files' and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "private-files insert own" on storage.objects;
create policy "private-files insert own" on storage.objects
  for insert to authenticated with check (
    bucket_id = 'private-files' and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "private-files delete own" on storage.objects;
create policy "private-files delete own" on storage.objects
  for delete using (
    bucket_id = 'private-files' and (storage.foldername(name))[1] = auth.uid()::text
  );
