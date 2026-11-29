import type { Metadata } from "next";
import { DailyClosingPage } from "@/features/finance/components/daily-closing-page";

export const metadata: Metadata = {
  title: `Daily Closing`,
};

export default function FinanceDailyClosingPage() {
  return (
    <div className="space-y-4">
      <DailyClosingPage />
    </div>
  );
}
