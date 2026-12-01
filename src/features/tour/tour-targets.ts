import { visibleFraction } from "@/features/tour/tour-geometry";
import type { TourStep, TourTargetSpec } from "@/features/tour/tour-types";

/** An element the person can actually see: it has size and (mostly) lies on the screen. A closed drawer or a hidden panel does not count. */
export function isShown(el: Element): boolean {
  const r = el.getBoundingClientRect();
  if (r.width < 2 || r.height < 2) return false;
  const style = window.getComputedStyle(el);
  if (style.visibility === "hidden" || style.display === "none") return false;
  // Allow elements further down the page (they are scrolled to); reject ones off to the side, such as a closed mobile menu.
  const horizontal = visibleFraction({ top: 0, left: r.left, width: r.width, height: 1 }, { w: window.innerWidth, h: 1 });
  return horizontal > 0.5;
}

/** The first visible element for a target, or null. */
export function resolveTarget(spec: TourTargetSpec | undefined): HTMLElement | null {
  if (!spec) return null;
  let matches: Element[];
  try {
    matches = Array.from(document.querySelectorAll(spec.css));
  } catch {
    return null;
  }
  const re = spec.text ? new RegExp(spec.text, "i") : null;
  for (const el of matches) {
    if (re && !re.test((el.textContent ?? "").trim().replace(/\s+/g, " "))) continue;
    if (isShown(el)) return el as HTMLElement;
  }
  return null;
}

/** The steps that can be shown right now: a step with no target is a message; a step whose target is not on the screen is dropped. */
export function playableSteps(steps: TourStep[]): TourStep[] {
  return steps.filter((s) => !s.target || resolveTarget(s.target) !== null);
}
