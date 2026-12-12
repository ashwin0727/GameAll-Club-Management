import { describe, expect, it, vi, beforeEach } from "vitest";
import { render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";

const rpc = vi.fn();
let signedIn = "2026-01-01T00:00:00Z";
vi.mock("@/lib/supabase/client", () => ({ createClient: () => ({ rpc, auth: { getSession: async () => ({ data: { session: { user: { last_sign_in_at: signedIn } } } }) } }) }));
vi.mock("@/features/auth/context/permission-provider", () => ({ usePermissionContext: () => ({ facilityId: "f1", coachLogin: false }) }));

import { SetupProgressPopup } from "./setup-progress-popup";

function show(counts: Record<string, number | null>) {
  rpc.mockResolvedValue({ data: { plans: 1, members: 1, programs: 1, coaches: 1, students: 1, ...counts }, error: null });
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(
    <QueryClientProvider client={client}>
      <SetupProgressPopup />
    </QueryClientProvider>,
  );
}

describe("SetupProgressPopup", () => {
  beforeEach(() => {
    window.localStorage.clear();
    signedIn = "2026-01-01T00:00:00Z";
    rpc.mockReset();
  });

  it("asks a club with no plan to create one, with a button to the plan page", async () => {
    show({ plans: 0 });
    expect(await screen.findByText(/Create a Plan for Memberships/)).toBeInTheDocument();
    expect(screen.getByRole("link", { name: /Create Membership Plan/ })).toHaveAttribute("href", "/memberships/v1/plans/new");
    expect(screen.getByRole("button", { name: "Close" })).toBeInTheDocument();
  });

  it("shows one popup per module as slides when both still have set-up to do, with no slides for a single popup", async () => {
    const { unmount } = show({ plans: 0 });
    await screen.findByTestId("setup-slide-no-plan");
    expect(screen.queryByRole("tablist")).not.toBeInTheDocument();
    unmount();
    window.localStorage.clear();
    show({ plans: 0, programs: 0 });
    expect(await screen.findByTestId("setup-slide-no-plan")).toBeInTheDocument();
    expect(screen.getAllByRole("tab")).toHaveLength(2);
    await userEvent.click(screen.getByRole("button", { name: "Next" }));
    expect(await screen.findByText(/Start a Coaching Program/)).toBeInTheDocument();
    expect(screen.getByRole("link", { name: /Create Coaching Program/ })).toHaveAttribute("href", "/coaching/programs/new");
  });

  it("asks for students once a coach is there", async () => {
    show({ students: 0 });
    expect(await screen.findByText(/Now Add Students/)).toBeInTheDocument();
    expect(screen.getByRole("link", { name: /Add Students/ })).toHaveAttribute("href", "/coaching/students/new");
  });

  it("Maybe Later hides it until the next sign-in", async () => {
    const { unmount } = show({ members: 0 });
    await userEvent.click(await screen.findByRole("button", { name: "Maybe Later" }));
    await waitFor(() => expect(screen.queryByText(/Now Add Members/)).not.toBeInTheDocument());
    unmount();
    show({ members: 0 });
    await waitFor(() => expect(rpc).toHaveBeenCalledTimes(2));
    expect(screen.queryByText(/Now Add Members/)).not.toBeInTheDocument();
  });

  it("shows again after signing out and in", async () => {
    const { unmount } = show({ members: 0 });
    await userEvent.click(await screen.findByRole("button", { name: "Maybe Later" }));
    unmount();
    signedIn = "2026-01-02T09:00:00Z";
    show({ members: 0 });
    expect(await screen.findByText(/Now Add Members/)).toBeInTheDocument();
  });

  it("shows nothing when everything is in place", async () => {
    show({});
    await waitFor(() => expect(rpc).toHaveBeenCalled());
    expect(screen.queryByTestId("setup-progress-popup")).not.toBeInTheDocument();
  });
});
