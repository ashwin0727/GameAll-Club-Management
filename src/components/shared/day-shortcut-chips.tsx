"use client";

import { dayShortcutsFor, shortcutMatches } from "@/features/memberships/day-shortcuts";
import { cn } from "@/lib/utils";

/**
 * One-click weekday shortcuts ("Mon–Fri", "Weekends", "Every day") to sit above a day picker. Clicking the one that is already on clears the
 * days, so it behaves like a switch. Renders nothing when there is no shortcut to offer.
 */
export function DayShortcutChips({
  selected,
  onPick,
  exactly,
  className,
}: {
  selected: readonly number[];
  onPick: (days: number[]) => void;
  /** Offer only shortcuts with exactly this many days (coaching: sessions per week). */
  exactly?: number | null;
  className?: string;
}) {
  const shortcuts = dayShortcutsFor(exactly);
  if (shortcuts.length === 0) return null;
  return (
    <div className={cn("flex flex-wrap items-center gap-1.5", className)} role="group" aria-label="Day shortcuts">
      {shortcuts.map((s) => {
        const on = shortcutMatches(s, selected);
        return (
          <button
            key={s.label}
            type="button"
            aria-pressed={on}
            onClick={() => onPick(on ? [] : [...s.days].sort())}
            className={cn(
              "rounded-md border px-2 py-1 text-[11px] font-semibold transition-colors",
              on ? "border-primary bg-primary/10 text-primary" : "border-input text-muted-foreground hover:bg-accent/30",
            )}
          >
            {s.label}
          </button>
        );
      })}
    </div>
  );
}
