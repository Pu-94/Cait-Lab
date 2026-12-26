/* ============================================================
   Cait-Lab · Supabase 配置
   在 Supabase 后台：Project Settings → API
   复制 Project URL 和 anon / public key 填到下面。
   anon key 本就会暴露在前端，安全由 RLS 策略保证。
   ============================================================ */

const SUPABASE_CONFIG = {
  url: "https://YOUR-PROJECT-REF.supabase.co",
  anonKey: "YOUR-ANON-PUBLIC-KEY"
};
