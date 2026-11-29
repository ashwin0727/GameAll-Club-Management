import type { Metadata } from "next";
import { PendingPaymentsPage } from "@/features/finance/components/pending-payments-page";

export const metadata: Metadata = {
  title: `Pending Payments`,
};

export default function FinancePendingPaymentsPage() {
  return (
    <div className="space-y-4">
      <PendingPaymentsPage />
    </div>
  );
}
