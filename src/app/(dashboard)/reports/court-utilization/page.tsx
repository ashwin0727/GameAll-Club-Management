import type { Metadata } from "next";
import { CourtUtilizationReport } from "@/features/reports/components/court-utilization-report";

export const metadata: Metadata = { title: `Court Utilization` };

export default function ReportsCourtUtilizationPage() {
  return (
    <div className="space-y-4">
      <CourtUtilizationReport />
    </div>
  );
}
