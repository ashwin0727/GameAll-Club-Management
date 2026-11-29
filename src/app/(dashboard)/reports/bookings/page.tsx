import type { Metadata } from "next";
import { BookingReport } from "@/features/reports/components/booking-report";

export const metadata: Metadata = { title: `Booking Report` };

export default function ReportsBookingsPage() {
  return (
    <div className="space-y-4">
      <BookingReport />
    </div>
  );
}
