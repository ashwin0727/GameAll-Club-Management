# Venue product tour — design

**Status:** implemented (web + Flutter), migration `0218` not yet applied. **Scope:** the Venue application only (not the Player app, not the admin back-office).

## Intent
A person new to GameAll Venue should be walked through the application once: the frame (menu, venue and sport selectors, search, notifications, account) and then each page and its main sections the first time they open it. It must be readable and calm: never overlap the thing it explains, never point at something that is not there, and never come back once seen.

## Who is "new"
Decided by the **sign-in email**, in the database, so it holds across web and phone and across browsers/devices.
- `venue_tour_progress(email_key pk, active, seen_keys[])` — RLS on, no policies; reached only through three security-definer functions: `get_my_tour_state()`, `mark_tour_seen(key)`, `dismiss_all_tours()`.
- Migration 0218 writes every email that already exists as `active = false` (existing users get no tour). An email never seen before gets a row, `active = true`, the first time the app asks.
- A staff/coach login is its own email, so each new login gets its own tour, limited to the pages their role may open.

## Experience
- **Welcome tour** on the first main page opened (message → menu/bottom bar → venue → sports → search → bell → account on web; message → bottom bar → bell → note on phone).
- **Page tours**, once per page, the first time the page is opened. Keys are shared by web and phone (`welcome`, `page:<name>`), never renamed.
- Card: step counter, close (X), Back/Next/Done, progress dots, "Skip all tours". Opens/closes with a short fade-and-scale; the light glides between sections. Esc / Back button closes; arrows move on web. Respects reduced motion.
- Closing the welcome tour early postpones the current page's tour to the next visit (no pop-up straight after).
- Replay: a `?` button in the web top bar (this page's tour); "Take the app tour" in the phone's Profile. Replays are never recorded.
- Waits for any open dialog (setup reminder, a coach's mark-your-session prompt) instead of stacking on it.

## Not messy: layout rules
- Card max 340 px wide, `min(340, screen − 24)` on small phones; 12 px margins.
- `placePopover` / `placeTourCard` (same algorithm in TS and Dart, both unit-tested): preferred side → opposite → others; always inside the screen; **never overlaps the lit element**; when nothing fits beside it (a section as tall as the screen) the card docks at the bottom centre.
- Lit area is clipped to the screen; targets are scrolled into view; the page behind is click-blocked while open.
- Copy limits enforced by tests: title ≤ 40 chars, body ≤ 200, ≤ 8 steps per tour.

## Robustness
- A step whose element is not on the screen (button this role lacks, empty section, closed drawer) is dropped; a tour with nothing to show is marked seen, not retried.
- Any failure reading tour state means "no tour". Nothing in the tour can block the application.
- Web: steps find elements by CSS selector (+ optional text pattern); `data-tour` hooks on the menu, search and account. Phone: `TourTarget(id)` widgets; the screen's floating action button is found in the widget tree; search field and tabs are tagged once in their shared widgets; the card is hosted in the Navigator overlay so the Back button works.

## Approaches considered
1. **Library (react-joyride / driver.js, tutorial_coach_mark)** — fast, but a third-party look, hard to keep within our layout/no-overlap rules, none shared between web and Flutter. Rejected.
2. **Per-device flag (localStorage / shared prefs)** — simplest, but re-shows on every new browser/phone and cannot satisfy "new by email". Rejected.
3. **Chosen:** small in-house engine on each platform + one table keyed by email.

## Testing
Web: geometry, registry rules, service, provider behaviour (new / known / seen / error / skip-all / no-venue / replay). Flutter: geometry, registry, overlay (steps, close, Back key, no overlap, 320 px at large text), gate (new / known / seen / skip-all / sign-in screen). Full suites green (web 1523, Flutter 1156).

## Open / not done
- Migration 0218 must be applied by the owner. SQL itself has not been executed here.
- Not seen in a running browser or on a device; selectors on pages were written from the code and are verified only by unit tests (missing ones drop out silently), so a first pass on real screens is the next step.
- Wizards and detail screens have no tour (by design).
