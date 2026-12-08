# מערכת קביעת פגישות

מערכת בסגנון Calendly, בעברית וב-RTL, שמתחברת לשני חשבונות Google Calendar.
האפיון המלא נמצא ב-[`docs/spec.md`](docs/spec.md).

## סטאק
Next.js 16 (App Router) + TypeScript, Tailwind CSS + shadcn/ui, Supabase (Postgres, Auth),
Google Calendar API, Resend למיילים, Vercel לאחסון. אזורי זמן: luxon.

## מצב הפיתוח
| שלב | תיאור | מצב |
|---|---|---|
| 0 | הקמת פרויקט, RTL, סכמת מסד נתונים | ✅ |
| 1 | התחברות מארח, סוגי פגישות | ⏳ |
| 2 | זמינות | |
| 3 | חיבור Google Calendar (שני חשבונות) | |
| 4 | חישוב משבצות (כולל תקרה יומית) ודף הזמנה | |
| 5 | שמירת הזמנה ודף תודה | |
| 6 | מיילים ו-.ics | |
| 7 | ביטול ושינוי מועד | |
| 8 | תזכורות | |
| 9 | ליטוש והעלאה לאוויר | |

## הקמת מסד הנתונים ב-Supabase (פעם אחת)
1. נכנסים ל-[supabase.com](https://supabase.com) ונרשמים (אפשר עם חשבון GitHub).
2. **New project**. שם: `calendly`. סיסמה למסד הנתונים: לוחצים **Generate a password**
   ושומרים אותה במקום בטוח. אזור (Region): **Frankfurt (eu-central-1)**, הקרוב לישראל.
3. אחרי שהפרויקט מוכן (כדקה), בתפריט הצד: **SQL Editor** ואז **New query**.
4. מעתיקים את כל התוכן של הקובץ
   [`supabase/migrations/20261208000000_init.sql`](supabase/migrations/20261208000000_init.sql),
   מדביקים ולוחצים **Run**. אמורה להופיע ההודעה `Success. No rows returned`.
5. בתפריט הצד: **Table Editor**. אמורות להופיע 14 טבלאות (hosts, bookings וכו').

## הרצה מקומית (למפתחים)
```bash
cp .env.example .env.local   # וממלאים ערכים
npm install
npm run dev                  # http://localhost:3000
npm test                     # בדיקות אוטומטיות
```
