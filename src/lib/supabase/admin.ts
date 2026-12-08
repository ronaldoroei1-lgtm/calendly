import "server-only";
import { createClient } from "@supabase/supabase-js";
import { serverEnv } from "@/lib/env";

// לקוח עם מפתח Service Role: עוקף RLS. משמש רק בשרת, לפעולות הציבוריות
// (חישוב משבצות, יצירת הזמנה, ביטול עם Token) ולמשימות מתוזמנות.
export function createAdminClient() {
  const env = serverEnv();
  return createClient(env.NEXT_PUBLIC_SUPABASE_URL, env.SUPABASE_SERVICE_ROLE_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
}
