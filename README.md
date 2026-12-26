# Cait-Lab

个人技术实验空间 —— 围绕人工智能、Web 工具、交互与游戏、数据可视化的项目集合。

站点为纯静态页面（HTML / CSS / 原生 JavaScript，无框架、无构建工具），托管在 GitHub Pages。

## 在线访问

- 站点地址：https://pu-94.github.io/Cait-Lab/
- 仓库地址：https://github.com/Pu-94/Cait-Lab

## 目录结构

```
Cait-Lab/
├── index.html        # 首页
├── projects.html     # 作品与实验
├── about.html        # 关于与联系
├── assets/
│   ├── style.css     # 共享样式（含明暗主题、响应式）
│   └── main.js       # 共享脚本（主题切换、导航高亮、年份）
├── .github/
│   └── workflows/
│       └── static.yml # GitHub Pages 部署工作流
└── bak/              # 历史版本存档（不参与线上导航）
```

## 本地预览

直接用浏览器打开 `index.html` 即可；或在仓库根目录启动一个静态服务器：

```powershell
# 任选其一
python -m http.server 8080
# 然后访问 http://localhost:8080/
```

## 部署

推送 `main` 分支后，`.github/workflows/static.yml` 会自动把站点发布到 GitHub Pages。
首次使用时，在仓库 **Settings → Pages** 中将部署来源选为 **GitHub Actions**。

## 许可

代码以仓库内 LICENSE 为准。
