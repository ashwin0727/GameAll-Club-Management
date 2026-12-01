import type { TourPlacement } from "@/features/tour/tour-types";

export interface Rect {
  top: number;
  left: number;
  width: number;
  height: number;
}

export interface Size {
  w: number;
  h: number;
}

export interface Placed {
  top: number;
  left: number;
  /** Which side of the target the card sits on; "center" = no target, or nowhere beside it fits (the card is docked instead). */
  placement: "top" | "bottom" | "left" | "right" | "center";
  /** Where the little pointer sits along the card's edge (px from its left edge for top/bottom, from its top for left/right); null = no pointer. */
  arrow: number | null;
}

const clamp = (v: number, lo: number, hi: number) => Math.min(Math.max(v, lo), Math.max(lo, hi));

/**
 * Where the card goes. It sits beside the highlighted element on the preferred side when it fits, otherwise on another side; it is always
 * kept fully inside the screen, and it never covers the element it explains. When there is no room beside the element (a section as tall
 * as the screen), it is docked at the bottom centre of the screen instead.
 */
export function placePopover(opts: {
  target: Rect | null;
  size: Size;
  viewport: Size;
  preferred?: TourPlacement;
  gap?: number;
  margin?: number;
}): Placed {
  const { target, size, viewport } = opts;
  const gap = opts.gap ?? 14;
  const margin = opts.margin ?? 12;
  const centered: Placed = {
    top: Math.max(margin, (viewport.h - size.h) / 2),
    left: Math.max(margin, (viewport.w - size.w) / 2),
    placement: "center",
    arrow: null,
  };
  if (!target) return centered;

  const cx = target.left + target.width / 2;
  const cy = target.top + target.height / 2;
  const fits = (top: number, left: number) =>
    top >= margin && left >= margin && top + size.h <= viewport.h - margin && left + size.w <= viewport.w - margin;

  const tryBottom = (): Placed | null => {
    const top = target.top + target.height + gap;
    const left = clamp(cx - size.w / 2, margin, viewport.w - size.w - margin);
    return fits(top, left) ? { top, left, placement: "bottom", arrow: clamp(cx - left, 18, size.w - 18) } : null;
  };
  const tryTop = (): Placed | null => {
    const top = target.top - gap - size.h;
    const left = clamp(cx - size.w / 2, margin, viewport.w - size.w - margin);
    return fits(top, left) ? { top, left, placement: "top", arrow: clamp(cx - left, 18, size.w - 18) } : null;
  };
  const tryRight = (): Placed | null => {
    const left = target.left + target.width + gap;
    const top = clamp(cy - size.h / 2, margin, viewport.h - size.h - margin);
    return fits(top, left) ? { top, left, placement: "right", arrow: clamp(cy - top, 18, size.h - 18) } : null;
  };
  const tryLeft = (): Placed | null => {
    const left = target.left - gap - size.w;
    const top = clamp(cy - size.h / 2, margin, viewport.h - size.h - margin);
    return fits(top, left) ? { top, left, placement: "left", arrow: clamp(cy - top, 18, size.h - 18) } : null;
  };

  const by = { top: tryTop, bottom: tryBottom, left: tryLeft, right: tryRight };
  const preferred = opts.preferred && opts.preferred !== "auto" ? opts.preferred : "bottom";
  const opposite = { top: "bottom", bottom: "top", left: "right", right: "left" } as const;
  const order = [preferred, opposite[preferred], "bottom", "top", "right", "left"] as const;
  for (const side of order) {
    const placed = by[side]();
    if (placed) return placed;
  }
  // Nothing fits beside it: dock at the bottom centre, with no pointer.
  return {
    top: Math.max(margin, viewport.h - size.h - margin),
    left: clamp((viewport.w - size.w) / 2, margin, viewport.w - size.w - margin),
    placement: "center",
    arrow: null,
  };
}

/** How much of the element is on screen, 0..1. An element scrolled out of view (or an off-screen drawer) counts as not visible. */
export function visibleFraction(rect: Rect, viewport: Size): number {
  if (rect.width <= 0 || rect.height <= 0) return 0;
  const w = Math.min(rect.left + rect.width, viewport.w) - Math.max(rect.left, 0);
  const h = Math.min(rect.top + rect.height, viewport.h) - Math.max(rect.top, 0);
  if (w <= 0 || h <= 0) return 0;
  return (w * h) / (rect.width * rect.height);
}
