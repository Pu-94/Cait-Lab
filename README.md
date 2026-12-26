# Cait-Lab

个人技术实验空间 —— 围绕人工智能、Web 工具、交互与游戏、数据可视化的项目集合。

站点为纯静态页面（HTML / CSS / 原生 JavaScript，无框架、无构建工具），托管在 GitHub Pages；
账号与文件存储对接 Supabase。

## 在线访问

- 站点地址：https://pu-94.github.io/Cait-Lab/
- 仓库地址：https://github.com/Pu-94/Cait-Lab

## 目录结构

```
Cait-Lab/
├── index.html        # 首页
├── projects.html     # 作品与实验
├── files.html        # 文件上传与列表（需登录且已审批）
├── auth.html         # 登录 / 注册（用户名 + 密码）
├── admin.html        # 管理员审批页（仅 admin 可见）
├── about.html        # 关于与联系
├── assets/
│   ├── style.css     # 共享样式（明暗主题、响应式、表单与文件列表）
│   ├── main.js       # 共享脚本（主题切换、导航高亮、年份、入场显现）
│   ├── config.js     # Supabase 项目 URL 与 publishable key
│   └── auth.js       # Supabase 认证封装、资料读取与导航账号区
├── setup.sql         # 建表、RLS 策略与存储桶完整脚本
├── SETUP.md          # Supabase 接入与审批流程说明
├── supabase/         # Supabase CLI 项目配置（config.jsonc，不含密钥）
├── .github/
│   └── workflows/
│       └── static.yml # GitHub Pages 部署工作流
└── bak/              # 历史版本存档（已被 .gitignore 忽略，不入库）
```

## 功能

- 账号：用户名 + 密码注册 / 登录 / 退出，会话本地保持；新注册需管理员审批通过。
- 审批：管理员在审批页查看全部账号，通过 / 拒绝待审批成员。
- 文件：登录后上传到 Supabase Storage，可选**私有**（仅本人）或**公开**（所有人可见）。
- 主题：跟随系统明暗色，可手动切换并记忆。

## 接入 Supabase

首次部署前按 [SETUP.md](./SETUP.md) 完成：

1. 在 `assets/config.js` 填入 Supabase Project URL 和 anon key；
2. 在 Supabase SQL Editor 执行建表与 RLS 策略；
3. 创建 `public-files`、`private-files` 两个存储桶（SQL 中已包含）。

## 本地预览

```powershell
python -m http.server 8080
# 然后访问 http://localhost:8080/
```

未填写 `config.js` 时，页面会提示「未配置 Supabase」，登录与上传不可用。

## 部署

推送 `main` 分支后，`.github/workflows/static.yml` 会自动把站点发布到 GitHub Pages。
首次使用时，在仓库 **Settings → Pages** 中将部署来源选为 **GitHub Actions**。
