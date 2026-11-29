import type { Metadata } from "next";
import { GuestBookingReport } from "@/features/reports/components/guest-booking-report";

export const metadata: Metadata = { title: `Guest Booking Report` };

export default function ReportsGuestBookingsPage() {
  return (
    <div className="space-y-4">
      <GuestBookingReport />
    </div>
  );
}
