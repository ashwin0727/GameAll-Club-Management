import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { act, render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { PermissionProvider } from "@/features/auth/context/permission-provider";
import type { FacilityContext } from "@/features/auth/api/auth.api";

const service = vi.hoisted(() => ({
  getMyTourState: vi.fn(),
  markTourSeen: vi.fn(),
  dismissAllTours: vi.fn(),
}));
vi.mock("@/features/tour/tour-service", () => service);

let pathname = "/dashboard";
vi.mock("next/navigation", () => ({ usePathname: () => pathname, useRouter: () => ({ push: vi.fn(), replace: vi.fn() }) }));

import { TourProvider, useTour } from "@/features/tour/tour-provider";

const owner: FacilityContext = { facilityId: "f1", facilityName: "Club", baseRole: "owner", permissions: [], plan: null };

function Probe() {
  const t = useTour();
  return (
    <button onClick={t.replay} data-available={String(t.available)}>
      replay
    </button>
  );
}

function renderApp(context: FacilityContext | null = owner) {
  const tree = (
    <TourProvider>
      <main>
        <h1>Home</h1>
      </main>
      <Probe />
    </TourProvider>
  );
  return render(context ? <PermissionProvider context={context}>{tree}</PermissionProvider> : tree);
}

/** The welcome tour opens after a short wait for the page to draw. */
async function welcomeShown() {
  return screen.findByText("Welcome to GameAll Venue", {}, { timeout: 4000 });
}

beforeEach(() => {
  pathname = "/dashboard";
  service.getMyTourState.mockReset();
  service.markTourSeen.mockReset().mockResolvedValue(undefined);
  service.dismissAllTours.mockReset().mockResolvedValue(undefined);
});
afterEach(() => vi.useRealTimers());

describe("the venue tour for a new email", () => {
  it("opens the welcome tour on the first page for a new person, and records it once closed", async () => {
    service.getMyTourState.mockResolvedValue({ active: true, seen: [] });
    renderApp();
    await welcomeShown();
    expect(screen.getByRole("dialog", { name: /welcome to gameall venue/i })).toBeInTheDocument();

    await userEvent.click(screen.getByRole("button", { name: /close tour/i }));
    await waitFor(() => expect(service.markTourSeen).toHaveBeenCalledWith("welcome"));
    await waitFor(() => expect(screen.queryByRole("dialog", { name: /welcome/i })).not.toBeInTheDocument());
  });

  it("shows nothing for someone who already knows the application", async () => {
    service.getMyTourState.mockResolvedValue({ active: false, seen: [] });
    renderApp();
    await act(async () => {
      await new Promise((r) => setTimeout(r, 1300));
    });
    expect(screen.queryByText("Welcome to GameAll Venue")).not.toBeInTheDocument();
    expect(service.markTourSeen).not.toHaveBeenCalled();
  });

  it("does not show a tour that was already seen", async () => {
    service.getMyTourState.mockResolvedValue({ active: true, seen: ["welcome", "page:home"] });
    renderApp();
    await act(async () => {
      await new Promise((r) => setTimeout(r, 1300));
    });
    expect(screen.queryByRole("dialog")).not.toBeInTheDocument();
  });

  it("shows nothing when the tour state cannot be read", async () => {
    service.getMyTourState.mockRejectedValue(new Error("offline"));
    renderApp();
    await act(async () => {
      await new Promise((r) => setTimeout(r, 1300));
    });
    expect(screen.queryByRole("dialog")).not.toBeInTheDocument();
  });

  it("'Skip all tours' turns the rest off for this email", async () => {
    service.getMyTourState.mockResolvedValue({ active: true, seen: [] });
    renderApp();
    await welcomeShown();
    await userEvent.click(screen.getByRole("button", { name: /skip all tours/i }));
    await waitFor(() => expect(service.dismissAllTours).toHaveBeenCalled());
    expect(service.markTourSeen).not.toHaveBeenCalled();
  });

  it("does not run outside a venue (no facility): nothing to guide", async () => {
    service.getMyTourState.mockResolvedValue({ active: true, seen: [] });
    renderApp(null);
    await act(async () => {
      await new Promise((r) => setTimeout(r, 1300));
    });
    expect(service.getMyTourState).not.toHaveBeenCalled();
    expect(screen.queryByRole("dialog")).not.toBeInTheDocument();
  });

  it("can be replayed on demand without being recorded again", async () => {
    pathname = "/no-tour-here";
    service.getMyTourState.mockResolvedValue({ active: true, seen: ["welcome", "page:home"] });
    renderApp();
    await userEvent.click(await screen.findByRole("button", { name: "replay" }));
    expect(await screen.findByRole("dialog")).toBeInTheDocument();
    await userEvent.keyboard("{Escape}");
    await waitFor(() => expect(screen.queryByRole("dialog")).not.toBeInTheDocument());
    expect(service.markTourSeen).not.toHaveBeenCalled();
  });
});
