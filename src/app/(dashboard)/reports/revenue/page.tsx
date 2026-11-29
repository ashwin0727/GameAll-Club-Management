import type { Metadata } from "next";
import { RevenueReport } from "@/features/reports/components/revenue-report";

export const metadata: Metadata = { title: `Revenue Report` };

export default function ReportsRevenuePage() {
  return (
    <div className="space-y-4">
      <RevenueReport />
    </div>
  );
}
