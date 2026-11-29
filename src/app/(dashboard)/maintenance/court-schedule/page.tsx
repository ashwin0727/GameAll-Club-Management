import type { Metadata } from "next";
import { CourtSchedulePage } from "@/features/maintenance/components/court-schedule-page";

export const metadata: Metadata = {
  title: `Court Schedule`,
};

export default function Page() {
  return (
    <div className="space-y-4">
      <CourtSchedulePage />
    </div>
  );
}
