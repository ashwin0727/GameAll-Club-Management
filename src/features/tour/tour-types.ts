/**
 * Venue product tour: the shapes shared by the registry, the engine and the popover.
 *
 * A TOUR is one guided walk (the welcome tour, or one page's tour). A STEP points at one element on the screen, found by a CSS selector
 * (optionally narrowed by the element's text), and explains it. A step whose element is not on the screen (a button the person's role
 * does not have, a section that is empty) is dropped quietly, so a tour never points at nothing.
 */

export type TourPlacement = "top" | "bottom" | "left" | "right" | "auto";

export interface TourTargetSpec {
  /** CSS selector. The first VISIBLE match is used. */
  css: string;
  /** Narrow the matches to elements whose text matches this pattern (case-insensitive), e.g. "^create booking$". */
  text?: string;
}

export interface TourStep {
  /** Unique within its tour. */
  id: string;
  /** Without a target the step is a centred message (no spotlight). */
  target?: TourTargetSpec;
  title: string;
  body: string;
  placement?: TourPlacement;
}

export interface TourDef {
  /** Stored once seen. "welcome" or "page:<name>". Never change a key once shipped: it would show the tour again. */
  key: string;
  /** Pages: does this tour belong to the current URL path? The welcome tour has none (it is shown on the first page opened). */
  match?: (pathname: string) => boolean;
  steps: TourStep[];
}

export interface TourState {
  /** False = this email already knows the application (or chose "Skip all tours"): nothing is shown. */
  active: boolean;
  seen: string[];
}
