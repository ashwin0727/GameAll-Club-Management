import type { TourDef, TourStep, TourTargetSpec } from "@/features/tour/tour-types";

/**
 * The guided tours. One WELCOME tour (the frame of the application: menu, venue and sports selectors, search, notifications, account) and
 * one tour per page. Each page tour is shown once, the first time that page is opened by a person new to the application.
 *
 * Copy rules: a title is a few words; a body is one or two short sentences saying what the thing is FOR and what to do with it. Steps point at
 * elements by selector; a step whose element is not on the screen (a button this role does not have, an empty section) is dropped, so a tour
 * adapts to the person and never points at nothing. Keys are stored once seen: never rename one.
 */

const PAGE_TITLE: TourTargetSpec = { css: "main h1" };
const TABS: TourTargetSpec = { css: 'main [role="tablist"]' };
const TABLE: TourTargetSpec = { css: "main table" };
const SEARCH: TourTargetSpec = { css: 'main input[type="search"], main input[placeholder*="earch" i]' };
/** The first button or link in the page whose label starts like a "make a new one" action. */
const PRIMARY_ACTION: TourTargetSpec = {
  css: "main button, main a",
  text: "^\\+?\\s*(create|add|new|record|log|raise|invite|upload|import|enrol|start|book)\\b",
};
const EXPORT_ACTION: TourTargetSpec = { css: "main button, main a", text: "^(export|download)\\b" };
const DATE_RANGE: TourTargetSpec = { css: 'main button[aria-haspopup="listbox"], main [role="combobox"], main input[type="date"]' };

const at = (...paths: string[]) => (pathname: string) => paths.some((p) => pathname === p || pathname === `${p}/`);

function page(name: string, match: TourDef["match"], steps: TourStep[]): TourDef {
  return { key: `page:${name}`, match, steps };
}

const title = (id: string, heading: string, body: string): TourStep => ({ id, target: PAGE_TITLE, title: heading, body, placement: "bottom" });
const action = (id: string, heading: string, body: string, text?: string): TourStep => ({
  id,
  target: text ? { css: PRIMARY_ACTION.css, text } : PRIMARY_ACTION,
  title: heading,
  body,
  placement: "bottom",
});
const tabs = (id: string, heading: string, body: string): TourStep => ({ id, target: TABS, title: heading, body, placement: "bottom" });
const table = (id: string, heading: string, body: string): TourStep => ({ id, target: TABLE, title: heading, body, placement: "top" });
const search = (id: string, heading: string, body: string): TourStep => ({ id, target: SEARCH, title: heading, body, placement: "bottom" });
const exporting = (id: string, body: string): TourStep => ({ id, target: EXPORT_ACTION, title: "Export", body, placement: "bottom" });
const dates = (id: string, body: string): TourStep => ({ id, target: DATE_RANGE, title: "Choose the period", body, placement: "bottom" });

export const WELCOME_TOUR: TourDef = {
  key: "welcome",
  steps: [
    {
      id: "hello",
      title: "Welcome to GameAll Venue",
      body: "A quick tour of how things are laid out. It takes about a minute, and you will only see it once. You can close it at any time.",
    },
    {
      id: "menu-button",
      target: { css: 'header button[aria-label="Open Menu"]' },
      title: "Open the menu",
      body: "Tap here to open the menu with all your pages: Calendar, Bookings, Memberships, Finance and more.",
      placement: "bottom",
    },
    {
      id: "menu",
      target: { css: '[data-tour="sidebar-nav"]' },
      title: "Your menu",
      body: "Every page of your venue is here. Groups such as Finance or Coaching open to show their pages. You only see the pages your role allows.",
      placement: "right",
    },
    {
      id: "venue",
      target: { css: 'header [aria-label="Facility"]' },
      title: "Your venue",
      body: "The venue you are managing.",
      placement: "bottom",
    },
    {
      id: "sports",
      target: { css: 'header button[aria-label="Sports"], header [aria-label^="Sports"]' },
      title: "Filter by sport",
      body: "Show every page for all sports, or tick just the ones you want. The whole application follows this choice.",
      placement: "bottom",
    },
    {
      id: "search",
      target: { css: '[data-tour="topbar-search"]' },
      title: "Search anywhere",
      body: "Type a page or feature name to jump straight to it.",
      placement: "bottom",
    },
    {
      id: "notifications",
      target: { css: 'header button[aria-label^="Notifications"]' },
      title: "Notifications",
      body: "New bookings, payments, and anything that needs your attention show up here.",
      placement: "bottom",
    },
    {
      id: "account",
      target: { css: '[data-tour="account-menu"]' },
      title: "Your account",
      body: "Open your profile, venue details and payment settings, or sign out. You can replay a page guide any time from the ? button beside the bell.",
      placement: "bottom",
    },
  ],
};

export const PAGE_TOURS: TourDef[] = [
  page("home", at("/dashboard"), [
    title("title", "Your day at a glance", "Today's bookings, money in, and what needs attention, in one place."),
    action("action", "Quick actions", "Add a booking, record a payment or add an expense without leaving Home."),
  ]),
  page("calendar", at("/calendar"), [
    title("title", "Calendar", "Every court and every time slot. Bookings, memberships, coaching and maintenance blocks all show here."),
    action("book", "Create a booking", "Pick a court and a time to book it for a walk-in or a phone booking.", "^\\+?\\s*(create|new|add)\\b.*booking|^book\\b"),
    dates("date", "Move between days and weeks to see what is booked."),
  ]),
  page("guest-bookings", at("/guest-bookings"), [
    title("title", "Guest bookings", "All single bookings made by guests: online, on the phone or at the desk."),
    action("action", "Create a booking", "Walk through guest, court, time and payment in four short steps."),
    search("search", "Find a booking", "Search by guest name, phone number or booking code."),
    table("list", "The list", "Open a booking to take payment, reschedule, cancel or refund it."),
    exporting("export", "Download this list as a spreadsheet."),
  ]),
  page("guests", at("/guests"), [
    title("title", "Guest players", "Everyone who has booked with you, with their contact details and history."),
    action("action", "Add a guest", "Save a regular player so booking them next time takes seconds."),
    search("search", "Find a guest", "Search by name or phone number."),
    table("list", "Guest list", "Open a guest to see their bookings and payments."),
  ]),
  page("memberships", at("/memberships/v1", "/memberships"), [
    title("title", "Memberships", "Recurring players with a plan: their sessions, payments and renewals."),
    action("action", "Add a membership", "Choose a plan, pick the member's slots and take the first payment."),
    tabs("tabs", "Switch views", "Move between active, pending and expired memberships."),
    search("search", "Find a member", "Search by name or phone number."),
    table("list", "Members", "Open a member to see sessions, payments and to renew or pause."),
  ]),
  page("membership-plans", at("/memberships/v1/plans"), [
    title("title", "Membership plans", "The plans you sell: price, duration and how many sessions each includes."),
    action("action", "Create a plan", "Set a name, price and duration. Players pick from these when they join."),
  ]),
  page("membership-schedule", at("/memberships/v1/schedule"), [
    title("title", "Membership schedule", "Which members hold which court and time each week."),
  ]),
  page("membership-sessions", at("/membership-sessions"), [
    title("title", "Membership sessions", "Each member's session balance: used, remaining and paused."),
    search("search", "Find a member", "Search by name or phone number."),
    table("list", "Session balances", "Open a row to see the member's sessions."),
  ]),
  page("finance", at("/finance"), [
    title("title", "Finance overview", "Money in, money out and what is still to be collected."),
    dates("period", "Switch the period to compare today, this week or this month."),
    action("action", "Add an expense", "Record what you spend so your profit is always right.", "expense"),
  ]),
  page("transactions", at("/finance/transactions"), [
    title("title", "Transactions", "Every payment and refund in one ledger."),
    search("search", "Find a transaction", "Search by payer, booking or reference."),
    table("list", "The ledger", "Open a transaction to see its details and download a receipt."),
    exporting("export", "Download the ledger as a spreadsheet for your accountant."),
  ]),
  page("pending-payments", at("/finance/pending-payments"), [
    title("title", "Pending payments", "Everything customers still owe you: bookings, memberships and coaching."),
    table("list", "Who owes what", "Open a row and choose Record Payment when the money arrives."),
  ]),
  page("expenses", at("/finance/expenses"), [
    title("title", "Expenses", "Rent, salaries, equipment and other costs of running the venue."),
    action("action", "Add an expense", "Enter the amount, category and whether it is paid or still due."),
    table("list", "Expense list", "Open an expense to mark it paid or see its history."),
  ]),
  page("daily-closing", at("/finance/daily-closing"), [
    title("title", "Daily closing", "Tally the day's cash and online money against what the system expects."),
    dates("date", "Choose the day you are closing."),
  ]),
  page("profit-loss", at("/finance/profit-loss"), [
    title("title", "Profit & loss", "What you earned minus what you spent, for the period you choose."),
    dates("period", "Change the period."),
    exporting("export", "Download this report."),
  ]),
  page("refunds", at("/refunds"), [
    title("title", "Refunds", "Money returned to customers for cancelled bookings."),
    table("list", "Refund list", "See which refunds are done and which are still processing."),
  ]),
  page("reports", at("/reports"), [
    title("title", "Reports & analytics", "How your courts, revenue and memberships are doing."),
    dates("period", "Choose the period to analyse."),
  ]),
  page("report-detail", (p) => p.startsWith("/reports/"), [
    title("title", "Report", "Charts and numbers for this part of your business."),
    dates("period", "Change the period and everything below updates."),
    exporting("export", "Download this report."),
  ]),
  page("maintenance", at("/maintenance"), [
    title("title", "Maintenance", "Keep courts in shape. Blocked time is taken off the Calendar so nobody can book it."),
    action("action", "Raise a ticket", "Report a problem or schedule work on a court."),
  ]),
  page("maintenance-tickets", at("/maintenance/tickets"), [
    title("title", "Maintenance tickets", "Every issue raised, who it is assigned to and its status."),
    action("action", "Raise a ticket", "Describe the problem and pick the court."),
    table("list", "Tickets", "Open a ticket to assign it, add cost and close it."),
  ]),
  page("staff", at("/users-roles/staff"), [
    title("title", "Staff", "The people who work at your venue and what each can do."),
    action("action", "Add staff", "Create a login for a team member. They get a temporary password and set their own at first sign-in."),
    table("list", "Team", "Open a person to change their role or reset their password."),
  ]),
  page("roles", at("/users-roles/roles"), [
    title("title", "Roles & permissions", "A role decides which pages a person can see and what they can change."),
    action("action", "Create a role", "Pick exactly the pages and actions the role needs."),
  ]),
  page("access-history", at("/users-roles/access-history"), [
    title("title", "Access history", "A record of who was added, changed or signed in, for your own audit."),
  ]),
  page("inventory", at("/inventory", "/inventory/items", "/inventory/movements", "/inventory/purchase-orders", "/inventory/vendors", "/inventory/categories"), [
    title("title", "Inventory", "Track equipment and consumables, and be told when stock runs low."),
    action("action", "Add new", "Add an item, a purchase order or a vendor, depending on this page."),
    search("search", "Find an item", "Search by name or code."),
    table("list", "The list", "Open a row for its history and to adjust stock."),
  ]),
  page("coaching", at("/coaching"), [
    title("title", "Coaching", "Programs, batches, students and sessions, all in one place."),
    action("action", "Create a program", "Set up a program once, with batches on different days, courts and coaches."),
  ]),
  page("coaching-programs", at("/coaching/programs"), [
    title("title", "Programs", "Each program has batches. Students are enrolled into a batch."),
    action("action", "Create a program", "Four short steps: basics, details, batches, pricing."),
    search("search", "Find a program", "Search by program name."),
    table("list", "Programs", "Use Start to begin a program. Courts are blocked automatically."),
  ]),
  page("coaching-students", at("/coaching/students"), [
    title("title", "Students", "Everyone enrolled in coaching. Each student has their own end date."),
    action("action", "Add a student", "Pick a program and a batch. The student's end date is worked out for you."),
    search("search", "Find a student", "Search by name or phone number."),
    table("list", "Student list", "Open a student to record payments or mark a missed session as Not Joined."),
  ]),
  page("coaching-schedule", at("/coaching/schedule"), [
    title("title", "Coaching schedule", "Every coaching session on a calendar, by batch."),
  ]),
  page("coaching-sessions", at("/coaching/sessions"), [
    title("title", "Sessions", "Each batch's sessions. Mark a session Completed or Skipped once it has started."),
    tabs("tabs", "Batches", "Switch between batches to see their sessions."),
    table("list", "Session list", "Open a session to see who is on it and add notes."),
  ]),
  page("coaching-coaches", at("/coaching/coaches"), [
    title("title", "Coaches", "Your coaching team and their availability."),
    action("action", "Add a coach", "Creates their profile and a login with a temporary password."),
    table("list", "Coach list", "Open a coach to see their batches and sessions."),
  ]),
  page("coaching-reports", at("/coaching/reports"), [
    title("title", "Coaching reports", "Enrolments, attendance and revenue for coaching."),
    dates("period", "Change the period."),
  ]),
  page("profile", at("/profile"), [
    title("title", "Profile & venue settings", "Your details, venue information, payment methods and appearance."),
    tabs("tabs", "Sections", "Move between your profile, venue details and settings."),
  ]),
  page("plans", at("/plans"), [
    title("title", "Plans", "Compare plans and upgrade to unlock more features."),
  ]),
];

/** The tour that belongs to this page, or null. The first registered match wins, so list the specific pages before the general ones. */
export function tourForPath(pathname: string): TourDef | null {
  return PAGE_TOURS.find((t) => t.match?.(pathname)) ?? null;
}

export const ALL_TOURS: TourDef[] = [WELCOME_TOUR, ...PAGE_TOURS];
