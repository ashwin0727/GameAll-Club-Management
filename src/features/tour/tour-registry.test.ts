import { describe, expect, it } from "vitest";
import { ALL_TOURS, PAGE_TOURS, WELCOME_TOUR, tourForPath } from "@/features/tour/tour-registry";

describe("tour registry", () => {
  it("has unique tour keys, and the keys the database and the phone app rely on", () => {
    const keys = ALL_TOURS.map((t) => t.key);
    expect(new Set(keys).size).toBe(keys.length);
    expect(keys).toContain("welcome");
    expect(keys.filter((k) => k !== "welcome").every((k) => k.startsWith("page:"))).toBe(true);
  });

  it("has unique step ids inside each tour", () => {
    for (const t of ALL_TOURS) {
      const ids = t.steps.map((s) => s.id);
      expect(new Set(ids).size, t.key).toBe(ids.length);
    }
  });

  it("keeps every step short enough to read in a small card", () => {
    for (const t of ALL_TOURS) {
      expect(t.steps.length, t.key).toBeGreaterThan(0);
      expect(t.steps.length, t.key).toBeLessThanOrEqual(8);
      for (const s of t.steps) {
        expect(s.title.length, `${t.key}/${s.id} title`).toBeLessThanOrEqual(40);
        expect(s.body.length, `${t.key}/${s.id} body`).toBeLessThanOrEqual(200);
        expect(s.title.trim(), `${t.key}/${s.id}`).not.toBe("");
      }
    }
  });

  it("uses valid selectors and text patterns", () => {
    for (const t of ALL_TOURS) {
      for (const s of t.steps) {
        if (!s.target) continue;
        expect(() => document.querySelectorAll(s.target!.css), `${t.key}/${s.id}`).not.toThrow();
        if (s.target.text) expect(() => new RegExp(s.target!.text!, "i"), `${t.key}/${s.id}`).not.toThrow();
      }
    }
  });

  it("starts the welcome tour with a message, so it never opens on a missing element", () => {
    expect(WELCOME_TOUR.steps[0]!.target).toBeUndefined();
  });

  it("finds the tour of a page, and none for a page without one", () => {
    expect(tourForPath("/calendar")?.key).toBe("page:calendar");
    expect(tourForPath("/finance/expenses")?.key).toBe("page:expenses");
    expect(tourForPath("/reports/revenue")?.key).toBe("page:report-detail");
    expect(tourForPath("/coaching/programs")?.key).toBe("page:coaching-programs");
    expect(tourForPath("/coaching/programs/new")).toBeNull(); // wizards are not toured
    expect(tourForPath("/somewhere/else")).toBeNull();
    expect(PAGE_TOURS.length).toBeGreaterThan(20);
  });
});
