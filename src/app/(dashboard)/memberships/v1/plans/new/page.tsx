import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { getCurrentProfile, hasDashboardAccess } from "@/features/auth/api/auth.api";
import { CreatePlanWizardPage } from "@/features/memberships/components/create-plan-wizard-page";

export const metadata: Metadata = {
  title: `Create Membership Plan`,
};

// Sits under Membership Plans: /memberships/v1/plans lists them, this creates a new one.
export default async function Page({ searchParams }: { searchParams: Promise<{ from?: string }> }) {
  const { from } = await searchParams;
  const profile = await getCurrentProfile();
  if (!profile || !(await hasDashboardAccess(profile))) {
    redirect("/dashboard");
  }
  return <CreatePlanWizardPage copyFromPlanId={from ?? null} />;
}
