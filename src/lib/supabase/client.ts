import { createBrowserClient } from "@supabase/ssr";

// לקוח Supabase לדפדפן. משתמש רק במפתח הציבורי (anon), וההרשאות נאכפות ב-RLS.
export function createClient() {
  return createBrowserClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
  );
}
