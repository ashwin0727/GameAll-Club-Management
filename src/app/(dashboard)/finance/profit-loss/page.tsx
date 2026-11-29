import type { Metadata } from "next";
import { ProfitLossPage } from "@/features/finance/components/profit-loss-page";

export const metadata: Metadata = {
  title: `Profit & Loss`,
};

export default function FinanceProfitLossPage() {
  return (
    <div className="space-y-4">
      <ProfitLossPage />
    </div>
  );
}
