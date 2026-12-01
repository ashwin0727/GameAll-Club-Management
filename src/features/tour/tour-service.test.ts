import { describe, expect, it, vi } from "vitest";
import { dismissAllTours, getMyTourState, markTourSeen, parseTourState } from "@/features/tour/tour-service";

describe("parseTourState", () => {
  it("reads the database answer", () => {
    expect(parseTourState({ active: true, seen: ["welcome", "page:calendar"] })).toEqual({ active: true, seen: ["welcome", "page:calendar"] });
  });
  it("treats anything unexpected as no tour", () => {
    expect(parseTourState(null)).toEqual({ active: false, seen: [] });
    expect(parseTourState("x")).toEqual({ active: false, seen: [] });
    expect(parseTourState({ active: "yes", seen: [1, "a"] })).toEqual({ active: false, seen: ["a"] });
  });
});

describe("tour service", () => {
  it("asks the database, and shows no tour when it cannot answer", async () => {
    const ok = { rpc: vi.fn().mockResolvedValue({ data: { active: true, seen: [] }, error: null }) };
    expect((await getMyTourState(ok)).active).toBe(true);
    expect(ok.rpc).toHaveBeenCalledWith("get_my_tour_state");
    const failing = { rpc: vi.fn().mockResolvedValue({ data: null, error: { message: "boom" } }) };
    expect(await getMyTourState(failing)).toEqual({ active: false, seen: [] });
  });

  it("records a seen tour and a skip-all", async () => {
    const c = { rpc: vi.fn().mockResolvedValue({ data: null, error: null }) };
    await markTourSeen("page:finance", c);
    expect(c.rpc).toHaveBeenCalledWith("mark_tour_seen", { p_key: "page:finance" });
    await dismissAllTours(c);
    expect(c.rpc).toHaveBeenCalledWith("dismiss_all_tours");
  });
});
