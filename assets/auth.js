/* ============================================================
   Cait-Lab · Supabase 认证封装
   依赖：config.js（配置） + 页面引入 supabase-js UMD SDK
   ============================================================ */

(function () {
  "use strict";

  let client = null;
  let configReady = false;

  function getClient() {
    if (client) return client;

    if (typeof SUPABASE_CONFIG === "undefined" || !SUPABASE_CONFIG) {
      throw new Error("缺少 Supabase 配置（config.js）");
    }
    if (
      !SUPABASE_CONFIG.url ||
      SUPABASE_CONFIG.url.indexOf("YOUR-PROJECT-REF") !== -1 ||
      !SUPABASE_CONFIG.anonKey ||
      SUPABASE_CONFIG.anonKey.indexOf("YOUR-ANON") !== -1
    ) {
      throw new Error("Supabase URL / anon key 尚未填写");
    }
    if (typeof supabase === "undefined") {
      throw new Error("Supabase SDK 未加载（检查 CDN 网络）");
    }

    client = supabase.createClient(SUPABASE_CONFIG.url, SUPABASE_CONFIG.anonKey);
    configReady = true;
    return client;
  }

  function isConfigReady() {
    try { getClient(); return true; } catch (e) { return false; }
  }

  // 本地会话优先：读取 localStorage 中的 session，不发网络请求，切换页面时立即渲染
  async function getCurrentUser() {
    const sb = getClient();
    const { data } = await sb.auth.getSession();
    return data && data.session ? data.session.user : null;
  }

  // 向后端校验当前用户（会发网络请求），仅在需要确认 token 有效性时调用
  async function getFreshUser() {
    const sb = getClient();
    const { data } = await sb.auth.getUser();
    return data && data.user ? data.user : null;
  }

  function usernameOf(user) {
    if (!user) return "";
    return (
      (user.user_metadata && user.user_metadata.username) ||
      user.email ||
      "用户"
    );
  }

  // 占位邮箱域：本站不使用真实邮箱，登录标识为用户名，邮箱由用户名派生
  const PLACEHOLDER_DOMAIN = "caitlab.local";

  function placeholderEmail(username) {
    return String(username).trim().toLowerCase() + "@" + PLACEHOLDER_DOMAIN;
  }

  // 读取当前用户的资料（角色 / 审批状态）
  async function getProfile(user) {
    if (!user) return null;
    const sb = getClient();
    const { data } = await sb
      .from("profiles")
      .select("username, role, status")
      .eq("id", user.id)
      .single();
    return data || null;
  }

  async function signOut() {
    const sb = getClient();
    await sb.auth.signOut();
  }

  /* ---------- 导航账号区渲染 ---------- */
  async function renderAccountNav() {
    const mount = document.getElementById("navAccount");
    if (!mount) return;

    if (!isConfigReady()) {
      mount.innerHTML = '<span class="nav-hint">未配置 Supabase</span>';
      return;
    }

    let user = null;
    try { user = await getCurrentUser(); } catch (e) { user = null; }

    if (!user) {
      mount.innerHTML =
        '<a class="btn btn-ghost btn-sm" href="auth.html">登录 / 注册</a>';
      return;
    }

    let profile = null;
    try { profile = await getProfile(user); } catch (e) { profile = null; }
    const isAdmin = profile && profile.role === "admin";

    const name = (profile && profile.username) || usernameOf(user);
    const initial = (name || "U").charAt(0).toUpperCase();
    mount.innerHTML =
      (isAdmin
        ? '<a class="btn btn-ghost btn-sm" href="admin.html">审批</a>'
        : "") +
      '<a class="nav-user" href="chat.html" title="私信">' +
      '<span class="nav-avatar">' + initial + "</span>" +
      '<span class="nav-name">' + escapeHtml(name) + "</span>" +
      '<span class="badge nav-dm-badge" id="navDmBadge" hidden></span>' +
      "</a>" +
      '<button class="icon-btn" id="logoutBtn" aria-label="退出登录" title="退出登录">' +
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><path d="M16 17l5-5-5-5M21 12H9"/></svg>' +
      "</button>";

    loadDmBadge(user.id);

    const logout = document.getElementById("logoutBtn");
    if (logout) {
      logout.addEventListener("click", async function () {
        await signOut();
        location.href = "index.html";
      });
    }
  }

  /* 未读私信角标（异步查询，不阻塞导航渲染） */
  async function loadDmBadge(uid) {
    const badge = document.getElementById("navDmBadge");
    if (!badge) return;
    try {
      const sb = getClient();
      const { count } = await sb.from("direct_messages")
        .select("id", { count: "exact", head: true })
        .eq("receiver_id", uid)
        .is("read_at", null);
      const n = count || 0;
      if (n > 0) {
        badge.textContent = n > 99 ? "99+" : String(n);
        badge.hidden = false;
      } else {
        badge.hidden = true;
      }
    } catch (e) {
      badge.hidden = true;
    }
  }

  function escapeHtml(str) {
    return String(str).replace(/[&<>"']/g, function (c) {
      return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c];
    });
  }

  /* ---------- 会话变化监听 ---------- */
  function onAuthChange(cb) {
    if (!isConfigReady()) return;
    const sb = getClient();
    sb.auth.onAuthStateChange(function (_event, session) {
      cb(session && session.user ? session.user : null);
    });
  }

  /* ---------- 自动渲染导航账号区 ---------- */
  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", renderAccountNav);
  } else {
    renderAccountNav();
  }

  /* ---------- 暴露给全局 ---------- */
  window.CaitAuth = {
    getClient: getClient,
    isConfigReady: isConfigReady,
    getCurrentUser: getCurrentUser,
    getFreshUser: getFreshUser,
    usernameOf: usernameOf,
    placeholderEmail: placeholderEmail,
    getProfile: getProfile,
    signOut: signOut,
    renderAccountNav: renderAccountNav,
    onAuthChange: onAuthChange,
    escapeHtml: escapeHtml
  };
})();
