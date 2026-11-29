import type { Metadata } from "next";
import { TransactionsList } from "@/features/finance/components/transactions-list";

export const metadata: Metadata = {
  title: `Transactions`,
};

export default function FinanceTransactionsPage() {
  return (
    <div className="space-y-4">
      <TransactionsList />
    </div>
  );
}
