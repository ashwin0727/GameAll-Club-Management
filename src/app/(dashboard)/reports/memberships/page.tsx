import type { Metadata } from "next";
import { MembershipReport } from "@/features/reports/components/membership-report";

export const metadata: Metadata = { title: `Membership Report` };

export default function ReportsMembershipsPage() {
  return (
    <div className="space-y-4">
      <MembershipReport />
    </div>
  );
}
