-- ============================================================
-- Cait-Lab · Supabase 初始化脚本
-- 在 Supabase 后台：SQL Editor → New query → 粘贴本文件全部内容 → Run
-- 包含：profiles 表、files 表、RLS 策略、两个存储桶及其策略
-- ============================================================

-- ---------- 1. 用户资料表（关联 Auth 用户） ----------
-- role: admin / member；status: pending（待审批）/ approved（通过）/ rejected（拒绝）
create table if not exists public.profiles (
  id         uuid primary key references auth.users(id) on delete cascade,
  username   text unique not null,
  role       text not null default 'member',
  status     text not null default 'pending',
  created_at timestamptz not null default now()
);

-- 兼容已建过旧表的库：补齐新增列
alter table public.profiles add column if not exists role   text not null default 'member';
alter table public.profiles add column if not exists status text not null default 'pending';

alter table public.profiles enable row level security;

-- 管理员判定函数：security definer，内部查表绕过调用者 RLS，
-- 避免在 profiles 策略里再查 profiles 导致无限递归（42P17）。
create or replace function public.is_admin()
returns boolean
language plpgsql
security definer
set search_path = public
as $$
begin
  return exists (
    select 1 from public.profiles p
    where p.id = auth.uid() and p.role = 'admin'
  );
end;
$$;

-- 本人可读自己；管理员可读全部
drop policy if exists "profiles: 本人或管理员可读" on public.profiles;
create policy "profiles: 本人或管理员可读" on public.profiles
  for select using (auth.uid() = id or public.is_admin());

-- 本人可插入自己的资料
drop policy if exists "profiles: 本人可写" on public.profiles;
create policy "profiles: 本人可写" on public.profiles
  for insert with check (auth.uid() = id);

-- 仅管理员可更新（审批通过 / 拒绝 / 改角色）
drop policy if exists "profiles: 管理员可更新" on public.profiles;
create policy "profiles: 管理员可更新" on public.profiles
  for update using (public.is_admin());

-- 注册成功后自动写入资料
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = public
as $$
begin
  insert into public.profiles (id, username, role, status)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'username', split_part(new.email, '@', 1)),
    'member',
    'pending'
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

-- 下载计数（默认 0）
alter table public.files add column if not exists downloads bigint not null default 0;

-- 下载计数递增：security definer 绕过 RLS，避免给文件表开放 update 权限
create or replace function public.bump_download(p_id uuid)
returns void
language plpgsql
security definer set search_path = public
as $$
begin
  update public.files set downloads = downloads + 1 where id = p_id;
end;
$$;

drop policy if exists "files: 公开或本人可读" on public.files;
create policy "files: 公开或本人可读" on public.files
  for select using (is_public = true or auth.uid() = user_id);

drop policy if exists "files: 本人可上传" on public.files;
create policy "files: 本人可上传" on public.files
  for insert with check (auth.uid() = user_id);

drop policy if exists "files: 本人可删除" on public.files;
create policy "files: 本人可删除" on public.files
  for delete using (auth.uid() = user_id);

-- ---------- 3. 留言表 ----------
create table if not exists public.messages (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users(id) on delete cascade,
  username   text not null,
  content    text not null check (char_length(content) between 1 and 500),
  status     text not null default 'approved',
  created_at timestamptz not null default now()
);

alter table public.messages enable row level security;

-- 公开可见已通过留言；本人可见自己的；管理员可见全部
drop policy if exists "messages: 可读" on public.messages;
create policy "messages: 可读" on public.messages
  for select using (
    status = 'approved' or auth.uid() = user_id or public.is_admin()
  );

-- 登录用户可留言
drop policy if exists "messages: 本人可写" on public.messages;
create policy "messages: 本人可写" on public.messages
  for insert with check (auth.uid() = user_id);

-- 本人或管理员可删除
drop policy if exists "messages: 本人或管理员可删" on public.messages;
create policy "messages: 本人或管理员可删" on public.messages
  for delete using (auth.uid() = user_id or public.is_admin());

-- ---------- 4. 笔记 / 动态表 ----------
create table if not exists public.notes (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users(id) on delete cascade,
  username   text not null,
  content    text not null check (char_length(content) between 1 and 2000),
  is_public  boolean not null default true,
  created_at timestamptz not null default now()
);

alter table public.notes enable row level security;

-- 公开笔记所有人可读；本人可见私有；管理员可见全部
drop policy if exists "notes: 可读" on public.notes;
create policy "notes: 可读" on public.notes
  for select using (is_public = true or auth.uid() = user_id or public.is_admin());

-- 登录用户可写自己的笔记
drop policy if exists "notes: 本人可写" on public.notes;
create policy "notes: 本人可写" on public.notes
  for insert with check (auth.uid() = user_id);

-- 本人或管理员可改 / 删
drop policy if exists "notes: 本人或管理员可改" on public.notes;
create policy "notes: 本人或管理员可改" on public.notes
  for update using (auth.uid() = user_id or public.is_admin());

drop policy if exists "notes: 本人或管理员可删" on public.notes;
create policy "notes: 本人或管理员可删" on public.notes
  for delete using (auth.uid() = user_id or public.is_admin());

-- ---------- 5. 私聊消息表 ----------
create table if not exists public.direct_messages (
  id          uuid primary key default gen_random_uuid(),
  sender_id   uuid not null references auth.users(id) on delete cascade,
  receiver_id uuid not null references auth.users(id) on delete cascade,
  content     text not null check (char_length(content) between 1 and 2000),
  read_at     timestamptz,
  created_at  timestamptz not null default now()
);

create index if not exists dm_pair_idx on public.direct_messages
  (least(sender_id, receiver_id), greatest(sender_id, receiver_id), created_at desc);
create index if not exists dm_receiver_unread_idx on public.direct_messages
  (receiver_id) where read_at is null;

alter table public.direct_messages enable row level security;

-- 收发双方可读
drop policy if exists "dm: 收发双方可读" on public.direct_messages;
create policy "dm: 收发双方可读" on public.direct_messages
  for select using (auth.uid() = sender_id or auth.uid() = receiver_id);

-- 只能以本人身份发送
drop policy if exists "dm: 本人可发送" on public.direct_messages;
create policy "dm: 本人可发送" on public.direct_messages
  for insert with check (auth.uid() = sender_id);

-- 接收方可标记已读
drop policy if exists "dm: 接收方可标记已读" on public.direct_messages;
create policy "dm: 接收方可标记已读" on public.direct_messages
  for update using (auth.uid() = receiver_id);

-- 收发双方可删除消息
drop policy if exists "dm: 收发双方可删" on public.direct_messages;
create policy "dm: 收发双方可删" on public.direct_messages
  for delete using (auth.uid() = sender_id or auth.uid() = receiver_id);

-- ---------- 2.1 表级基础授权（RLS 之外，把权限授予公开/登录角色） ----------
grant usage on schema public to anon, authenticated;

grant select on public.files to anon, authenticated;
grant insert, delete on public.files to authenticated;

grant select on public.profiles to anon, authenticated;
grant insert, update on public.profiles to authenticated;
grant execute on function public.is_admin() to anon, authenticated;

grant select on public.messages to anon, authenticated;
grant insert, delete on public.messages to authenticated;

grant select on public.notes to anon, authenticated;
grant insert, update, delete on public.notes to authenticated;

grant select on public.direct_messages to authenticated;
grant insert, update, delete on public.direct_messages to authenticated;

grant execute on function public.bump_download(uuid) to anon, authenticated;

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
