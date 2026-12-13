"use client";

import { Check } from "lucide-react";
import { PLAN_WIZARD_STEPS, type PlanWizardStep } from "@/features/memberships/create-plan-wizard";
import { cn } from "@/lib/utils";

/**
 * The step tracker across the top of Create Membership Plan. Each step is a circle with its name and a one-line hint under it; between
 * two circles a rounded connector runs edge to edge (never through them): a purple gradient once that step is behind you, a soft track
 * ahead. The current step glows, done steps are ticked, and steps beyond the furthest reachable one are locked.
 */
export function PlanWizardStepper({
  current,
  furthest,
  isDone,
  onSelect,
}: {
  current: PlanWizardStep;
  furthest: PlanWizardStep;
  isDone: (step: PlanWizardStep) => boolean;
  onSelect: (step: PlanWizardStep) => void;
}) {
  const count = PLAN_WIZARD_STEPS.length;
  return (
    <ol className="mx-auto grid w-full max-w-3xl" style={{ gridTemplateColumns: `repeat(${count}, minmax(0, 1fr))` }}>
      {PLAN_WIZARD_STEPS.map(({ step, title, hint }, i) => {
        const isCurrent = step === current;
        const done = isDone(step);
        const reachable = step <= furthest;
        const last = i === count - 1;
        return (
          <li key={step} className="relative flex justify-center">
            {/* connector: from this circle's right edge to the next circle's left edge (circle = 40px, so 20px + 8px gap each side) */}
            {!last && (
              <span aria-hidden className="absolute left-[calc(50%+28px)] right-[calc(-50%+28px)] top-[18px] h-1 overflow-hidden rounded-full bg-[#ECE5FB] dark:bg-border">
                <span className={cn("block h-full rounded-full bg-gradient-to-r from-[#7B4DF0] to-[#4817C2] transition-all duration-500", step < current ? "w-full" : "w-0")} />
              </span>
            )}
            <button
              type="button"
              disabled={!reachable}
              aria-current={isCurrent ? "step" : undefined}
              onClick={() => reachable && onSelect(step)}
              className={cn("group relative z-10 flex flex-col items-center gap-2 rounded-xl px-2 py-0.5 text-center", reachable ? "cursor-pointer" : "cursor-not-allowed opacity-60")}
            >
              <span
                className={cn(
                  "flex h-10 w-10 items-center justify-center rounded-full text-sm font-bold transition-all",
                  isCurrent
                    ? "bg-gradient-to-br from-[#7B4DF0] to-[#4817C2] text-white shadow-[0_0_0_5px_rgba(72,23,194,0.14),0_6px_14px_rgba(72,23,194,0.35)]"
                    : done
                      ? "bg-[#4817C2] text-white shadow-[0_4px_10px_rgba(72,23,194,0.25)]"
                      : "border-2 border-[#E4DAFB] bg-white text-muted-foreground dark:border-border dark:bg-card",
                  reachable && !isCurrent && "group-hover:scale-105",
                )}
              >
                {done ? <Check className="h-4 w-4" strokeWidth={3.5} aria-hidden /> : step}
              </span>
              <span className="min-w-0">
                <span className={cn("block text-xs font-bold sm:text-sm", isCurrent || done ? "text-[#1B1340] dark:text-foreground" : "text-muted-foreground")}>{title}</span>
                <span className="hidden text-[11px] text-muted-foreground sm:block">{hint}</span>
              </span>
            </button>
          </li>
        );
      })}
    </ol>
  );
}
