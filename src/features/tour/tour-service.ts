import { createClient } from "@/lib/supabase/client";
import type { TourState } from "@/features/tour/tour-types";

type Rpc = { rpc: (fn: string, args?: Record<string, unknown>) => Promise<{ data: unknown; error: { message: string } | null }> };

/** Parses what get_my_tour_state returns; anything unexpected means "no tour" (a tour must never get in the way). */
export function parseTourState(data: unknown): TourState {
  if (!data || typeof data !== "object") return { active: false, seen: [] };
  const d = data as { active?: unknown; seen?: unknown };
  return {
    active: d.active === true,
    seen: Array.isArray(d.seen) ? d.seen.filter((k): k is string => typeof k === "string") : [],
  };
}

/** The signed-in person's tour progress, found by their sign-in email (migration 0218). A new email starts with tours on. */
export async function getMyTourState(client: Rpc = createClient() as unknown as Rpc): Promise<TourState> {
  const { data, error } = await client.rpc("get_my_tour_state");
  if (error) return { active: false, seen: [] };
  return parseTourState(data);
}

/** This tour has been shown (finished or closed): it is not shown again, on the web or the phone. */
export async function markTourSeen(key: string, client: Rpc = createClient() as unknown as Rpc): Promise<void> {
  await client.rpc("mark_tour_seen", { p_key: key });
}

/** "Skip all tours". */
export async function dismissAllTours(client: Rpc = createClient() as unknown as Rpc): Promise<void> {
  await client.rpc("dismiss_all_tours");
}
