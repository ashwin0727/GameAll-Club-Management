import type { Metadata } from "next";
import { OwnerDashboard } from "@/features/dashboard/components/owner-dashboard";
import { SetupProgressPopup } from "@/features/setup-progress/components/setup-progress-popup";
import { getCurrentAuthUser } from "@/features/auth/api/auth.api";

export const metadata: Metadata = {
  title: `Dashboard`,
};

export default async function DashboardPage() {
  const user = await getCurrentAuthUser();
  const firstName = user?.name?.split(" ")[0] ?? null;

  return (
    <>
      <OwnerDashboard ownerFirstName={firstName} />
      <SetupProgressPopup />
    </>
  );
}
