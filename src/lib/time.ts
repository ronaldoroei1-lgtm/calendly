import { DateTime } from "luxon";

// כלי עזר לאזורי זמן. כל הזמנים במערכת נשמרים ב-UTC,
// וההמרה לשעה מקומית נעשית כאן, לפי חוקי שעון הקיץ של כל אזור זמן.

export const DEFAULT_TIMEZONE = "Asia/Jerusalem";

/** "2026-03-27" + "09:00" באזור זמן מסוים -> רגע ב-UTC */
export function localToUtc(date: string, time: string, timezone: string): Date {
  const dt = DateTime.fromISO(`${date}T${time}`, { zone: timezone });
  if (!dt.isValid) {
    throw new Error(`תאריך או שעה לא תקינים: ${date} ${time} (${timezone})`);
  }
  return dt.toUTC().toJSDate();
}

/** התאריך המקומי ("yyyy-MM-dd") של רגע מסוים באזור זמן מסוים */
export function localDateOf(instant: Date, timezone: string): string {
  return DateTime.fromJSDate(instant, { zone: timezone }).toISODate()!;
}

/** היום בשבוע של תאריך מקומי: 0 = ראשון, 6 = שבת */
export function weekdayOf(date: string): number {
  return DateTime.fromISO(date, { zone: "UTC" }).weekday % 7;
}

/** כל התאריכים המקומיים שנוגעים בטווח [start, end) באזור הזמן הנתון */
export function localDatesBetween(start: Date, end: Date, timezone: string): string[] {
  const result: string[] = [];
  let day = DateTime.fromJSDate(start, { zone: timezone }).startOf("day");
  const last = DateTime.fromJSDate(end, { zone: timezone });
  while (day < last) {
    result.push(day.toISODate()!);
    day = day.plus({ days: 1 });
  }
  return result;
}

/** האם מחרוזת היא אזור זמן תקין, למשל "America/New_York" */
export function isValidTimezone(timezone: string): boolean {
  return DateTime.local().setZone(timezone).isValid;
}

/** תאריך בעברית: "יום שלישי, 15 בדצמבר 2026" */
export function formatHebrewDate(instant: Date, timezone: string): string {
  return new Intl.DateTimeFormat("he-IL", {
    weekday: "long",
    day: "numeric",
    month: "long",
    year: "numeric",
    timeZone: timezone,
  }).format(instant);
}

/** שעה בפורמט 24 שעות: "09:30" */
export function formatTime(instant: Date, timezone: string): string {
  return DateTime.fromJSDate(instant, { zone: timezone }).toFormat("HH:mm");
}
