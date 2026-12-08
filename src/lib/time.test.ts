import { describe, expect, it } from "vitest";
import {
  formatHebrewDate,
  formatTime,
  isValidTimezone,
  localDateOf,
  localDatesBetween,
  localToUtc,
  weekdayOf,
} from "./time";

const IL = "Asia/Jerusalem";

describe("localToUtc", () => {
  it("שעון חורף בישראל: UTC+2", () => {
    expect(localToUtc("2026-12-15", "09:00", IL).toISOString()).toBe("2026-12-15T07:00:00.000Z");
  });

  it("שעון קיץ בישראל: UTC+3", () => {
    expect(localToUtc("2026-07-15", "09:00", IL).toISOString()).toBe("2026-07-15T06:00:00.000Z");
  });

  it("מעבר לשעון קיץ (שישי 27.3.2026): 09:00 נשאר 09:00 מקומי", () => {
    expect(localToUtc("2026-03-26", "09:00", IL).toISOString()).toBe("2026-03-26T07:00:00.000Z");
    expect(localToUtc("2026-03-27", "09:00", IL).toISOString()).toBe("2026-03-27T06:00:00.000Z");
  });

  it("מעבר לשעון חורף (ראשון 25.10.2026): 09:00 נשאר 09:00 מקומי", () => {
    expect(localToUtc("2026-10-24", "09:00", IL).toISOString()).toBe("2026-10-24T06:00:00.000Z");
    expect(localToUtc("2026-10-25", "09:00", IL).toISOString()).toBe("2026-10-25T07:00:00.000Z");
  });

  it("ניו יורק", () => {
    expect(localToUtc("2026-12-15", "09:00", "America/New_York").toISOString()).toBe(
      "2026-12-15T14:00:00.000Z",
    );
  });

  it("זורק שגיאה על שעה לא תקינה", () => {
    expect(() => localToUtc("2026-12-15", "25:00", IL)).toThrow();
  });
});

describe("localDateOf", () => {
  it("אותו רגע הוא יום אחר בניו יורק ובישראל", () => {
    const instant = new Date("2026-12-15T23:30:00Z");
    expect(localDateOf(instant, IL)).toBe("2026-12-16");
    expect(localDateOf(instant, "America/New_York")).toBe("2026-12-15");
  });
});

describe("weekdayOf", () => {
  it("0 = ראשון, 6 = שבת", () => {
    expect(weekdayOf("2026-12-13")).toBe(0); // ראשון
    expect(weekdayOf("2026-12-18")).toBe(5); // שישי
    expect(weekdayOf("2026-12-19")).toBe(6); // שבת
  });
});

describe("localDatesBetween", () => {
  it("מחזיר את כל התאריכים המקומיים בטווח", () => {
    const dates = localDatesBetween(
      new Date("2026-12-14T22:00:00Z"), // 15.12 00:00 בישראל
      new Date("2026-12-17T22:00:00Z"), // 18.12 00:00 בישראל
      IL,
    );
    expect(dates).toEqual(["2026-12-15", "2026-12-16", "2026-12-17"]);
  });
});

describe("פורמט", () => {
  it("תאריך עברי ושעה בפורמט 24 שעות", () => {
    const instant = new Date("2026-12-15T13:30:00Z");
    expect(formatHebrewDate(instant, IL)).toBe("יום שלישי, 15 בדצמבר 2026");
    expect(formatTime(instant, IL)).toBe("15:30");
  });

  it("בדיקת אזור זמן", () => {
    expect(isValidTimezone("Asia/Jerusalem")).toBe(true);
    expect(isValidTimezone("Not/AZone")).toBe(false);
  });
});
