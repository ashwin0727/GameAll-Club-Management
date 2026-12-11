import type { Metadata } from "next";
import { ProgramWizardPage } from "@/features/coaching/components/program-wizard-page";

export const metadata: Metadata = { title: `Create Program` };

export default async function Page({ searchParams }: { searchParams: Promise<{ from?: string }> }) {
  const { from } = await searchParams;
  return <ProgramWizardPage copyFromProgramId={from ?? null} />;
}
