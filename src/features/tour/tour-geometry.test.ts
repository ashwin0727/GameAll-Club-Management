import { describe, expect, it } from "vitest";
import { placePopover, visibleFraction } from "@/features/tour/tour-geometry";

const VIEW = { w: 1280, h: 800 };
const CARD = { w: 340, h: 200 };

function overlaps(p: { top: number; left: number }, t: { top: number; left: number; width: number; height: number }, size = CARD) {
  return p.left < t.left + t.width && p.left + size.w > t.left && p.top < t.top + t.height && p.top + size.h > t.top;
}

describe("placePopover", () => {
  it("centres the card when there is nothing to point at", () => {
    const p = placePopover({ target: null, size: CARD, viewport: VIEW });
    expect(p.placement).toBe("center");
    expect(p.left).toBe((1280 - 340) / 2);
    expect(p.arrow).toBeNull();
  });

  it("sits below the element by default, with its pointer under the element's centre", () => {
    const target = { top: 100, left: 600, width: 100, height: 40 };
    const p = placePopover({ target, size: CARD, viewport: VIEW });
    expect(p.placement).toBe("bottom");
    expect(p.top).toBeGreaterThanOrEqual(140);
    expect(p.left + (p.arrow ?? 0)).toBeCloseTo(650);
  });

  it("never covers the element it explains", () => {
    const target = { top: 300, left: 400, width: 200, height: 100 };
    for (const preferred of ["top", "bottom", "left", "right"] as const) {
      const p = placePopover({ target, size: CARD, viewport: VIEW, preferred });
      expect(overlaps(p, target), preferred).toBe(false);
    }
  });

  it("flips to the other side when the preferred one has no room", () => {
    const p = placePopover({ target: { top: 740, left: 600, width: 100, height: 40 }, size: CARD, viewport: VIEW, preferred: "bottom" });
    expect(p.placement).toBe("top");
  });

  it("keeps the card inside the screen for an element at the right edge", () => {
    const p = placePopover({ target: { top: 20, left: 1230, width: 40, height: 40 }, size: CARD, viewport: VIEW });
    expect(p.left + CARD.w).toBeLessThanOrEqual(1280 - 12);
    expect(p.left).toBeGreaterThanOrEqual(12);
  });

  it("puts the card beside a tall element such as the side menu", () => {
    const p = placePopover({ target: { top: 64, left: 0, width: 224, height: 700 }, size: CARD, viewport: VIEW, preferred: "right" });
    expect(p.placement).toBe("right");
    expect(p.left).toBeGreaterThanOrEqual(224);
  });

  it("docks at the bottom centre when an element fills the screen", () => {
    const p = placePopover({ target: { top: 0, left: 0, width: 1280, height: 800 }, size: CARD, viewport: VIEW });
    expect(p.placement).toBe("center");
    expect(p.top + CARD.h).toBeLessThanOrEqual(800 - 12);
  });

  it("fits a small phone: the card stays inside the margins", () => {
    const phone = { w: 320, h: 568 };
    const size = { w: 296, h: 190 };
    const p = placePopover({ target: { top: 100, left: 16, width: 288, height: 60 }, size, viewport: phone });
    expect(p.left).toBeGreaterThanOrEqual(12);
    expect(p.left + size.w).toBeLessThanOrEqual(320 - 12);
    expect(p.top).toBeGreaterThanOrEqual(12);
  });
});

describe("visibleFraction", () => {
  it("is 1 for an element fully on screen, 0 for one off screen or empty", () => {
    expect(visibleFraction({ top: 10, left: 10, width: 100, height: 50 }, VIEW)).toBe(1);
    expect(visibleFraction({ top: 10, left: -300, width: 100, height: 50 }, VIEW)).toBe(0);
    expect(visibleFraction({ top: 10, left: 10, width: 0, height: 0 }, VIEW)).toBe(0);
  });
  it("is partial for an element half off the screen", () => {
    expect(visibleFraction({ top: 10, left: -50, width: 100, height: 50 }, VIEW)).toBeCloseTo(0.5);
  });
});
