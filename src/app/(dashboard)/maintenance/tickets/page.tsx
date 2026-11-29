import type { Metadata } from "next";
import { MaintenanceTicketsPage } from "@/features/maintenance/components/maintenance-tickets-page";

export const metadata: Metadata = {
  title: `Maintenance Tickets`,
};

export default function TicketsPage() {
  return (
    <div className="space-y-4">
      <MaintenanceTicketsPage />
    </div>
  );
}
