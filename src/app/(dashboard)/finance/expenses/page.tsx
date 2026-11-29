import type { Metadata } from "next";
import { ExpensesPage } from "@/features/finance/components/expenses-page";

export const metadata: Metadata = {
  title: `Expenses`,
};

export default function FinanceExpensesPage() {
  return (
    <div className="space-y-4">
      <ExpensesPage />
    </div>
  );
}
