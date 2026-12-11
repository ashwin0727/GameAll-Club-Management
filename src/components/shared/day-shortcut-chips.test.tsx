import { describe, expect, it, vi } from "vitest";
import { fireEvent, render, screen } from "@testing-library/react";
import { DayShortcutChips } from "@/components/shared/day-shortcut-chips";
import { MoreOptions } from "@/components/shared/more-options";

describe("DayShortcutChips", () => {
  it("picks a shortcut's days, and clicking the one that is on clears the days", () => {
    const onPick = vi.fn();
    const { rerender } = render(<DayShortcutChips selected={[]} onPick={onPick} />);
    fireEvent.click(screen.getByRole("button", { name: "Mon–Fri" }));
    expect(onPick).toHaveBeenLastCalledWith([1, 2, 3, 4, 5]);

    rerender(<DayShortcutChips selected={[5, 4, 3, 2, 1]} onPick={onPick} />);
    expect(screen.getByRole("button", { name: "Mon–Fri" })).toHaveAttribute("aria-pressed", "true");
    fireEvent.click(screen.getByRole("button", { name: "Mon–Fri" }));
    expect(onPick).toHaveBeenLastCalledWith([]);
  });

  it("with an exact day count, offers only matching shortcuts (and nothing when none fits)", () => {
    const { rerender } = render(<DayShortcutChips selected={[]} onPick={() => {}} exactly={3} />);
    expect(screen.getByRole("button", { name: "Mon · Wed · Fri" })).toBeInTheDocument();
    expect(screen.queryByRole("button", { name: "Mon–Fri" })).not.toBeInTheDocument();
    rerender(<DayShortcutChips selected={[]} onPick={() => {}} exactly={1} />);
    expect(screen.queryByRole("group")).not.toBeInTheDocument();
  });
});

describe("MoreOptions", () => {
  it("is closed with its summary showing, opens on click, and stays open when forced", () => {
    const { rerender } = render(
      <MoreOptions title="More options" summary="Category: Regular">
        <p>Hidden field</p>
      </MoreOptions>,
    );
    expect(screen.getByText("Category: Regular")).toBeInTheDocument();
    expect(screen.queryByText("Hidden field")).not.toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: /More options/ }));
    expect(screen.getByText("Hidden field")).toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: /More options/ }));
    expect(screen.queryByText("Hidden field")).not.toBeInTheDocument();

    rerender(
      <MoreOptions title="More options" summary="Category: Regular" forceOpen>
        <p>Hidden field</p>
      </MoreOptions>,
    );
    expect(screen.getByText("Hidden field")).toBeInTheDocument(); // an error inside keeps it open
  });
});
