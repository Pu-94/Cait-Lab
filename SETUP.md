# Supabase 接入指南（账号 + 文件存储）

本站账号与文件存储基于 **Supabase**（GitHub Pages 是纯静态，不保存账号和文件）。
账号使用 Supabase Auth 官方认证，密码由 Supabase 服务端用强哈希存储，前端不保存明文密码。

## 一、准备 Supabase 项目

1. 登录 https://supabase.com ，新建一个项目（已有项目可跳过）。
2. 记下项目连接信息：进入 **Project Settings → API**，复制：
   - `Project URL`
   - `anon / public` key

3. 打开本站 `assets/config.js`，填入这两项：

```js
const SUPABASE_CONFIG = {
  url: "https://xxxxxxxx.supabase.co",
  anonKey: "eyJhbGciOi...."
};
```

> anon key 本就会出现在前端代码里，安全由下面的 RLS 策略保证，不要泄露 `service_role` key。

## 二、执行建表 SQL

仓库根目录的 `setup.sql` 与下面这段完全一致，可直接打开复制。
进入 Supabase 后台 **SQL Editor → New Query**，粘贴下面整段并运行：

```sql
-- ============ 1. 用户资料表（关联 Auth 用户） ============
create table public.profiles (
  id         uuid primary key references auth.users(id) on delete cascade,
  username   text unique not null,
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

create policy "profiles: 本人可读" on public.profiles
  for select using (auth.uid() = id);
create policy "profiles: 本人可写" on public.profiles
  for insert with check (auth.uid() = id);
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

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ============ 2. 文件元数据表 ============
create table public.files (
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

-- 公开文件所有人可见；私有文件仅本人可见
create policy "files: 公开或本人可读" on public.files
  for select using (is_public = true or auth.uid() = user_id);
-- 仅本人可上传记录
create policy "files: 本人可上传" on public.files
  for insert with check (auth.uid() = user_id);
-- 仅本人可删除记录
create policy "files: 本人可删除" on public.files
  for delete using (auth.uid() = user_id);

-- 表级基础授权（RLS 之外，把权限授予公开 / 登录角色）
grant usage on schema public to anon, authenticated;
grant select on public.files to anon, authenticated;
grant insert, delete on public.files to authenticated;
grant select on public.profiles to anon, authenticated;
grant insert, update on public.profiles to authenticated;

-- ============ 3. 存储桶 ============
insert into storage.buckets (id, name, public) values
  ('public-files',  'public-files',  true),
  ('private-files', 'private-files', false)
on conflict (id) do nothing;

-- 公开桶：所有人可读
create policy "public-files read" on storage.objects
  for select using (bucket_id = 'public-files');

-- 公开桶：登录用户只能写自己的目录
create policy "public-files insert own" on storage.objects
  for insert to authenticated with check (
    bucket_id = 'public-files' and (storage.foldername(name))[1] = auth.uid()::text
  );
create policy "public-files delete own" on storage.objects
  for delete to authenticated using (
    bucket_id = 'public-files' and (storage.foldername(name))[1] = auth.uid()::text
  );

-- 私有桶：仅本人可读 / 写 / 删
create policy "private-files read own" on storage.objects
  for select using (
    bucket_id = 'private-files' and (storage.foldername(name))[1] = auth.uid()::text
  );
create policy "private-files insert own" on storage.objects
  for insert to authenticated with check (
    bucket_id = 'private-files' and (storage.foldername(name))[1] = auth.uid()::text
  );
create policy "private-files delete own" on storage.objects
  for delete using (
    bucket_id = 'private-files' and (storage.foldername(name))[1] = auth.uid()::text
  );
```

## 三、认证设置（可选）

进入 **Authentication → Providers → Email**：

- 如果希望**注册后直接登录**（不用点邮箱验证链接），关闭 **Confirm email**。
- 保留开启时，注册后需要先查收邮件完成验证，再回来登录。

## 四、文件与权限对应关系

| 上传时选择 | 存储桶 | 可见性 |
| --- | --- | --- |
| 私有 | `private-files` | 仅上传者本人可下载（临时签名链接） |
| 公开 | `public-files` | 所有人可通过公共链接下载 |

文件物理路径为 `{用户 ID}/{时间戳}-文件名`，每个人的文件按用户 ID 隔离。

## 五、本地预览

```powershell
python -m http.server 8080
# 打开 http://localhost:8080/
```

未填写 `config.js` 时，页面会显示「未配置 Supabase」，登录与上传功能不可用。
