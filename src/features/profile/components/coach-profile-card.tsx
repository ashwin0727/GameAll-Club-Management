"use client";

import { useEffect, useState } from "react";
import { Card } from "@/components/ui/card";
import { Skeleton } from "@/components/ui/skeleton";
import { getCoachingService } from "@/services/coaching";
import type { CoachDetail } from "@/features/coaching/types";

/**
 * A coach login's own details on the Profile page: who they are as a coach. Nothing about the club's plan, bookings or revenue,
 * and no rates or payouts. The database returns only this coach's own record to a coach login.
 */
export function CoachProfileCard({ facilityId }: { facilityId: string | undefined }) {
  const [coach, setCoach] = useState<CoachDetail | null>(null);
  const [state, setState] = useState<"loading" | "ready" | "missing">("loading");

  useEffect(() => {
    if (!facilityId) return;
    let cancelled = false;
    getCoachingService()
      .listCoaches({ facilityId, limit: 1 })
      .then((page) => (page.coaches[0] ? getCoachingService().getCoach(page.coaches[0].id) : null))
      .then((c) => {
        if (cancelled) return;
        setCoach(c);
        setState(c ? "ready" : "missing");
      })
      .catch(() => !cancelled && setState("missing"));
    return () => {
      cancelled = true;
    };
  }, [facilityId]);

  const rows: { label: string; value: string }[] = coach
    ? [
        { label: "Name", value: coach.fullName },
        { label: "Phone", value: coach.phone ?? "" },
        { label: "Email", value: coach.email ?? "" },
        { label: "Sports", value: coach.sports.map((s) => s.name).join(", ") },
        { label: "Specialization", value: coach.specialization ?? "" },
        { label: "Experience", value: coach.experienceYears != null ? `${coach.experienceYears} ${coach.experienceYears === 1 ? "year" : "years"}` : "" },
        { label: "Levels", value: coach.expertiseLevels.join(", ") },
        { label: "Certifications", value: coach.certifications ?? "" },
      ].filter((r) => r.value)
    : [];

  return (
    <Card className="p-4 sm:p-5">
      <h2 className="text-sm font-semibold">Coach Details</h2>
      {state === "loading" ? (
        <Skeleton className="mt-3 h-24 w-full rounded-lg" />
      ) : state === "missing" || !coach ? (
        <p className="mt-2 text-sm text-muted-foreground">Your coach details are not available right now.</p>
      ) : (
        <>
          <dl className="mt-3 grid grid-cols-1 gap-x-8 gap-y-2 text-sm sm:grid-cols-2">
            {rows.map((r) => (
              <div key={r.label} className="flex gap-2">
                <dt className="w-32 shrink-0 text-muted-foreground">{r.label}</dt>
                <dd className="min-w-0 flex-1 break-words font-medium">{r.value}</dd>
              </div>
            ))}
          </dl>
          {coach.bio && <p className="mt-3 text-sm text-muted-foreground">{coach.bio}</p>}
        </>
      )}
    </Card>
  );
}
