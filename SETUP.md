# Supabase 接入指南（账号审批 + 文件存储）

本站基于 **Supabase**（GitHub Pages 是纯静态，不保存账号和文件）。

- 登录标识为**用户名 + 密码**，不使用真实邮箱；内部由用户名派生占位邮箱。
- 新注册账号默认 **待审批（pending）**，管理员在审批页通过后才能登录。
- 密码由 Supabase 服务端加密存储，前端不保存明文密码。

## 一、准备 Supabase 项目

1. 登录 https://supabase.com ，新建项目（已有项目可跳过）。
2. 进入 **Project Settings → API**，复制：
   - `Project URL`
   - `anon / public`（publishable）key
3. 填入 `assets/config.js`：

```js
const SUPABASE_CONFIG = {
  url: "https://xxxxxxxx.supabase.co",
  anonKey: "sb_publishable_...."
};
```

> publishable key 本就会出现在前端代码里，安全由 RLS 策略保证；**切勿泄露 `service_role` key**。

## 二、执行建表 SQL

仓库根目录的 **`setup.sql`** 即为完整脚本，二选一执行：

**方式 A：后台 SQL Editor**
进入 Supabase 后台 **SQL Editor → New Query**，把 `setup.sql` 全部内容粘贴运行。

**方式 B：Supabase CLI（本地命令，免浏览器）**

```powershell
# 首次：登录并关联项目（token 在 https://supabase.com/dashboard/account/tokens 生成）
supabase login
supabase link --project-ref uynfsmubmegtqkoqwfsi

# 执行建表脚本到远端库
supabase db query --remote --file setup.sql --yes
```

脚本包含：

- `profiles` 表：`username`、`role`（admin / member）、`status`（pending / approved / rejected）
- `files` 表：文件元数据、公开 / 私有标记与下载计数 `downloads`
- `messages` 表：留言内容、作者与状态，公开展示已通过留言，本人 / 管理员可删
- `notes` 表：笔记内容、作者与公开 / 私有标记，仅本人可见私有笔记
- `direct_messages` 表：一对一私信收发方、内容与已读时间，仅收发双方可见
- RLS 策略：本人可读自己、管理员可读全部；留言 / 笔记 / 文件按本人隔离
- `bump_download` RPC：以 security definer 递增文件下载计数，无需给文件表开放更新权限
- 两个存储桶：`public-files`（公开）、`private-files`（私有）及对应策略

> 如果是在已建过旧表的库上升级，脚本里的 `alter table ... add column if not exists` 会自动补齐 `role`、`status` 两列，可重复运行。

## 三、认证设置

进入 **Authentication → Providers → Email**：

- **关闭 Confirm email**（本站不发送验证邮件，审批由站内 `status` 控制）。
- 本站不收集真实邮箱，登录只用用户名。

## 四、审批流程

| 角色 | 行为 |
| --- | --- |
| 新注册成员 | 写入 `status = pending`，登录时被拦截，提示等待审批 |
| 管理员 | 打开「审批」页（`admin.html`），查看全部账号，通过 / 拒绝 |
| 被拒绝账号 | `status = rejected`，无法登录 |

管理员判定依据 `profiles.role = 'admin'`，该角色只能由高权限初始化时写入。

### 初始化第一个管理员

1. 后台 **Authentication → Users → Add user**：
   - 邮箱填占位邮箱：`cinderonkyn@caitlab.local`（规则：用户名小写 + `@caitlab.local`）
   - 密码设为 6 位以上，勾选 **Auto Confirm**（跳过邮件验证）。
2. 在 **SQL Editor** 执行下面语句，把该账号写入 `profiles` 并提权为已通过的管理员：

```sql
insert into public.profiles (id, username, role, status)
select id, 'CinderonKyn', 'admin', 'approved'
from auth.users
where email = 'cinderonkyn@caitlab.local'
on conflict (id)
do update set role = 'admin', status = 'approved', username = 'CinderonKyn';
```

完成后用用户名 `CinderonKyn` + 设定密码登录，导航区会出现「审批」入口。

## 五、文件与权限对应

| 上传选择 | 存储桶 | 可见性 |
| --- | --- | --- |
| 私有 | `private-files` | 仅本人可下载（临时签名链接） |
| 公开 | `public-files` | 所有人可通过公共链接下载 |

文件物理路径为 `{用户 ID}/{时间戳}-文件名`，按用户 ID 隔离。

## 六、本地预览

```powershell
python -m http.server 8080
# 打开 http://localhost:8080/
```

未填写 `config.js` 时，页面会提示「未配置 Supabase」，登录与上传不可用。
