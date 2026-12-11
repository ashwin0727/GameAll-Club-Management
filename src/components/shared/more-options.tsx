"use client";

import { useState, type ReactNode } from "react";
import { ChevronDown } from "lucide-react";
import { cn } from "@/lib/utils";

/**
 * A closed-by-default section for the choices most forms leave alone. `summary` says what is set while it is closed, so nothing is hidden
 * from view, only out of the way. `forceOpen` opens it (and keeps it open) when something inside it has an error to show.
 */
export function MoreOptions({
  title,
  summary,
  forceOpen = false,
  children,
  className,
}: {
  title: string;
  summary?: string;
  forceOpen?: boolean;
  children: ReactNode;
  className?: string;
}) {
  const [open, setOpen] = useState(false);
  const shown = open || forceOpen;
  return (
    <div className={cn("rounded-lg border border-input", className)}>
      <button
        type="button"
        onClick={() => setOpen((o) => !o)}
        aria-expanded={shown}
        className="flex w-full items-center justify-between gap-3 px-3 py-2.5 text-left"
      >
        <span className="min-w-0">
          <span className="block text-sm font-semibold text-foreground">{title}</span>
          {summary && !shown && <span className="block truncate text-xs text-muted-foreground">{summary}</span>}
        </span>
        <ChevronDown className={cn("h-4 w-4 shrink-0 text-muted-foreground transition-transform", shown && "rotate-180")} aria-hidden />
      </button>
      {shown && <div className="space-y-5 border-t border-input p-3">{children}</div>}
    </div>
  );
}
