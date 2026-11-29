import type { Metadata } from "next";
import { IssueCategoriesPage } from "@/features/maintenance/components/issue-categories-page";

export const metadata: Metadata = {
  title: `Issue Categories`,
};

export default function Page() {
  return (
    <div className="space-y-4">
      <IssueCategoriesPage />
    </div>
  );
}
