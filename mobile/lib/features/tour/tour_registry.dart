import '../../core/routing/app_routes.dart';
import 'tour_models.dart';

/// The guided tours on the phone. The keys are the SAME as the web's, so a tour seen on one is not shown again on the other.
///
/// Copy rules: a title is a few words; a body is one or two short sentences saying what the thing is FOR and what to do with it. A step with
/// no [TourStep.targetId] is a centred message. Target ids: `nav.bottom` (the bottom bar), `home.bell`, `page.fab` (the screen's main
/// "add / create" button), `page.search`, `page.tabs`.
const welcomeTour = TourDef(key: 'welcome', steps: [
  TourStep(
    id: 'hello',
    title: 'Welcome to GameAll Venue',
    body: 'A quick tour of how things are laid out. It takes under a minute and you will only see it once. Close it any time.',
  ),
  TourStep(
    id: 'nav',
    targetId: 'nav.bottom',
    title: 'Move around here',
    body: 'Your main pages are in this bar. Tap the + button for everything else: Finance, Staff, Reports, Maintenance and Profile.',
  ),
  TourStep(
    id: 'bell',
    targetId: 'home.bell',
    title: 'Notifications',
    body: 'New bookings, payments and anything that needs your attention show up here.',
  ),
  TourStep(
    id: 'more',
    title: 'Page guides',
    body: 'Each page also shows a short guide the first time you open it. You can skip them all from any guide.',
  ),
]);

const _home = TourDef(key: 'page:home', steps: [
  TourStep(id: 'title', title: 'Your day at a glance', body: "Today's bookings, money in, and what needs attention, in one place."),
  TourStep(id: 'bell', targetId: 'home.bell', title: 'Notifications', body: 'Tap to see new bookings, payments and alerts.'),
]);

const _calendar = TourDef(key: 'page:calendar', steps: [
  TourStep(id: 'title', title: 'Calendar', body: 'Every court and time slot. Bookings, memberships, coaching and maintenance blocks all show here.'),
  TourStep(id: 'fab', targetId: 'page.fab', title: 'Create a booking', body: 'Pick a court and a time to book it for a walk-in or a phone booking.'),
]);

const _guestBookings = TourDef(key: 'page:guest-bookings', steps: [
  TourStep(id: 'title', title: 'Guest bookings', body: 'All single bookings made by guests: online, on the phone or at the desk.'),
  TourStep(id: 'fab', targetId: 'page.fab', title: 'Create a booking', body: 'Walk through guest, court, time and payment in four short steps.'),
  TourStep(id: 'search', targetId: 'page.search', title: 'Find a booking', body: 'Search by guest name, phone number or booking code.'),
  TourStep(id: 'tabs', targetId: 'page.tabs', title: 'Switch views', body: 'Move between the dashboard and the full list.'),
]);

const _guests = TourDef(key: 'page:guests', steps: [
  TourStep(id: 'title', title: 'Guest players', body: 'Everyone who has booked with you, with their contact details and history.'),
  TourStep(id: 'search', targetId: 'page.search', title: 'Find a guest', body: 'Search by name or phone number.'),
]);

const _memberships = TourDef(key: 'page:memberships', steps: [
  TourStep(id: 'title', title: 'Memberships', body: 'Recurring players with a plan: their sessions, payments and renewals.'),
  TourStep(id: 'fab', targetId: 'page.fab', title: 'Create a membership', body: "Choose a plan, pick the member's slots and take the first payment."),
  TourStep(id: 'tabs', targetId: 'page.tabs', title: 'Switch views', body: 'Move between the dashboard, members and plans.'),
  TourStep(id: 'search', targetId: 'page.search', title: 'Find a member', body: 'Search by name or phone number.'),
]);

const _membershipSchedule = TourDef(key: 'page:membership-schedule', steps: [
  TourStep(id: 'title', title: 'Membership schedule', body: 'Which members hold which court and time each week.'),
]);

const _membershipSessions = TourDef(key: 'page:membership-sessions', steps: [
  TourStep(id: 'title', title: 'Membership sessions', body: "Each member's session balance: used, remaining and paused."),
  TourStep(id: 'search', targetId: 'page.search', title: 'Find a member', body: 'Search by name or phone number.'),
]);

const _finance = TourDef(key: 'page:finance', steps: [
  TourStep(id: 'title', title: 'Finance overview', body: 'Money in, money out and what is still to be collected.'),
  TourStep(id: 'tabs', targetId: 'page.tabs', title: 'Switch views', body: 'Move between the finance pages from here.'),
]);

const _transactions = TourDef(key: 'page:transactions', steps: [
  TourStep(id: 'title', title: 'Transactions', body: 'Every payment and refund in one ledger. Open one to see its details and a receipt.'),
  TourStep(id: 'search', targetId: 'page.search', title: 'Find a transaction', body: 'Search by payer, booking or reference.'),
]);

const _pendingPayments = TourDef(key: 'page:pending-payments', steps: [
  TourStep(id: 'title', title: 'Pending payments', body: 'Everything customers still owe you: bookings, memberships and coaching. Open a row to record the payment.'),
  TourStep(id: 'search', targetId: 'page.search', title: 'Find who owes', body: 'Search by name or phone number.'),
]);

const _expenses = TourDef(key: 'page:expenses', steps: [
  TourStep(id: 'title', title: 'Expenses', body: 'Rent, salaries, equipment and other costs of running the venue. Open one to mark it paid.'),
  TourStep(id: 'fab', targetId: 'page.fab', title: 'Add an expense', body: 'Enter the amount, category and whether it is paid or still due.'),
]);

const _dailyClosing = TourDef(key: 'page:daily-closing', steps: [
  TourStep(id: 'title', title: 'Daily closing', body: "Tally the day's cash and online money against what the system expects."),
]);

const _profitLoss = TourDef(key: 'page:profit-loss', steps: [
  TourStep(id: 'title', title: 'Profit & loss', body: 'What you earned minus what you spent, for the period you choose.'),
]);

const _refunds = TourDef(key: 'page:refunds', steps: [
  TourStep(id: 'title', title: 'Refunds', body: 'Money returned to customers for cancelled bookings. See which are done and which are still processing.'),
]);

const _reports = TourDef(key: 'page:reports', steps: [
  TourStep(id: 'title', title: 'Reports & analytics', body: 'How your courts, revenue and memberships are doing. Pick a report to open it.'),
]);

const _reportDetail = TourDef(key: 'page:report-detail', steps: [
  TourStep(id: 'title', title: 'Report', body: 'Charts and numbers for this part of your business. Change the period and everything updates.'),
]);

const _maintenance = TourDef(key: 'page:maintenance', steps: [
  TourStep(id: 'title', title: 'Maintenance', body: 'Keep courts in shape. Blocked time is taken off the Calendar so nobody can book it.'),
  TourStep(id: 'fab', targetId: 'page.fab', title: 'Raise a ticket', body: 'Report a problem or schedule work on a court.'),
]);

const _maintenanceTickets = TourDef(key: 'page:maintenance-tickets', steps: [
  TourStep(id: 'title', title: 'Maintenance tickets', body: 'Every issue raised, who it is assigned to and its status. Open one to assign it and close it.'),
  TourStep(id: 'fab', targetId: 'page.fab', title: 'Raise a ticket', body: 'Describe the problem and pick the court.'),
  TourStep(id: 'search', targetId: 'page.search', title: 'Find a ticket', body: 'Search by title or court.'),
]);

const _staff = TourDef(key: 'page:staff', steps: [
  TourStep(id: 'title', title: 'Staff', body: 'The people who work at your venue and what each can do. Open a person to change their role or reset their password.'),
  TourStep(id: 'search', targetId: 'page.search', title: 'Find a person', body: 'Search by name or email.'),
  TourStep(id: 'fab', targetId: 'page.fab', title: 'Add staff', body: 'Creates a login with a temporary password. They set their own at first sign-in.'),
]);

const _roles = TourDef(key: 'page:roles', steps: [
  TourStep(id: 'title', title: 'Roles & permissions', body: 'A role decides which pages a person can see and what they can change.'),
]);

const _accessHistory = TourDef(key: 'page:access-history', steps: [
  TourStep(id: 'title', title: 'Access history', body: 'A record of who was added, changed or signed in, for your own audit.'),
]);

const _inventory = TourDef(key: 'page:inventory', steps: [
  TourStep(id: 'title', title: 'Inventory', body: 'Track equipment and consumables, and be told when stock runs low.'),
  TourStep(id: 'search', targetId: 'page.search', title: 'Find an item', body: 'Search by name or code.'),
  TourStep(id: 'fab', targetId: 'page.fab', title: 'Add new', body: 'Add an item, a purchase order or a vendor, depending on this page.'),
]);

const _coaching = TourDef(key: 'page:coaching', steps: [
  TourStep(id: 'title', title: 'Coaching', body: 'Programs, batches, students and sessions, all in one place.'),
  TourStep(id: 'fab', targetId: 'page.fab', title: 'New session', body: 'Add a one-off coaching session to the calendar.'),
  TourStep(id: 'tabs', targetId: 'page.tabs', title: 'Switch views', body: 'Move between overview, programs, students and sessions.'),
]);

const _coachingPrograms = TourDef(key: 'page:coaching-programs', steps: [
  TourStep(id: 'title', title: 'Programs', body: 'Each program has batches. Students are enrolled into a batch. Use Start to begin a program; courts are blocked automatically.'),
  TourStep(id: 'search', targetId: 'page.search', title: 'Find a program', body: 'Search by program name.'),
  TourStep(id: 'fab', targetId: 'page.fab', title: 'Create a program', body: 'Four short steps: basics, details, batches, pricing.'),
]);

const _coachingStudents = TourDef(key: 'page:coaching-students', steps: [
  TourStep(id: 'title', title: 'Students', body: 'Everyone enrolled in coaching. Each student has their own end date. Open one to record payments or mark a missed session Not Joined.'),
  TourStep(id: 'search', targetId: 'page.search', title: 'Find a student', body: 'Search by name or phone number.'),
  TourStep(id: 'fab', targetId: 'page.fab', title: 'Add a student', body: "Pick a program and a batch. The student's end date is worked out for you."),
]);

const _coachingSchedule = TourDef(key: 'page:coaching-schedule', steps: [
  TourStep(id: 'title', title: 'Coaching schedule', body: 'Every coaching session on a calendar, by batch.'),
]);

const _coachingSessions = TourDef(key: 'page:coaching-sessions', steps: [
  TourStep(id: 'title', title: 'Sessions', body: "Each batch's sessions. Mark a session Completed or Skipped once it has started."),
  TourStep(id: 'tabs', targetId: 'page.tabs', title: 'Batches', body: 'Switch between batches to see their sessions.'),
]);

const _coachingCoaches = TourDef(key: 'page:coaching-coaches', steps: [
  TourStep(id: 'title', title: 'Coaches', body: 'Your coaching team and their availability. Open a coach to see their batches and sessions.'),
  TourStep(id: 'search', targetId: 'page.search', title: 'Find a coach', body: 'Search by name.'),
]);

const _coachingReports = TourDef(key: 'page:coaching-reports', steps: [
  TourStep(id: 'title', title: 'Coaching reports', body: 'Enrolments, attendance and revenue for coaching.'),
]);

const _profile = TourDef(key: 'page:profile', steps: [
  TourStep(id: 'title', title: 'Profile & venue settings', body: 'Your details, venue information, payment methods and appearance.'),
]);

/// Exact route path -> its tour. Detail and wizard screens (with an id in the path, or a "new" page) have none.
final Map<String, TourDef> _pageTours = {
  AppRoutes.dashboard: _home,
  AppRoutes.bookings: _calendar,
  AppRoutes.guestBookings: _guestBookings,
  AppRoutes.guests: _guests,
  AppRoutes.memberships: _memberships,
  AppRoutes.membershipSchedule: _membershipSchedule,
  AppRoutes.membershipSessions: _membershipSessions,
  AppRoutes.finance: _finance,
  AppRoutes.financeTransactions: _transactions,
  AppRoutes.financePendingPayments: _pendingPayments,
  AppRoutes.financeExpenses: _expenses,
  AppRoutes.financeDailyClosing: _dailyClosing,
  AppRoutes.financeProfitLoss: _profitLoss,
  AppRoutes.refunds: _refunds,
  AppRoutes.reports: _reports,
  AppRoutes.reportsOverview: _reportDetail,
  AppRoutes.reportsBookings: _reportDetail,
  AppRoutes.reportsCourtUtilization: _reportDetail,
  AppRoutes.reportsRevenue: _reportDetail,
  AppRoutes.reportsMemberships: _reportDetail,
  AppRoutes.reportsGuestBookings: _reportDetail,
  AppRoutes.maintenance: _maintenance,
  AppRoutes.maintenanceTickets: _maintenanceTickets,
  AppRoutes.usersRoles: _staff,
  AppRoutes.roles: _roles,
  AppRoutes.accessHistory: _accessHistory,
  AppRoutes.inventory: _inventory,
  AppRoutes.inventoryItems: _inventory,
  AppRoutes.inventoryMovements: _inventory,
  AppRoutes.inventoryPurchaseOrders: _inventory,
  AppRoutes.inventoryVendors: _inventory,
  AppRoutes.inventoryCategories: _inventory,
  AppRoutes.coaching: _coaching,
  AppRoutes.coachingPrograms: _coachingPrograms,
  AppRoutes.coachingStudents: _coachingStudents,
  AppRoutes.coachingSchedule: _coachingSchedule,
  AppRoutes.coachingSessions: _coachingSessions,
  AppRoutes.coachingCoaches: _coachingCoaches,
  AppRoutes.coachingReports: _coachingReports,
  AppRoutes.profile: _profile,
};

String _clean(String path) => path.length > 1 && path.endsWith('/') ? path.substring(0, path.length - 1) : path;

/// The tour that belongs to this page, or null.
TourDef? tourForPath(String path) => _pageTours[_clean(path)];

/// Pages the welcome tour may open on: a main page of the signed-in app, never a sign-in, setup or detail screen.
bool isTourPage(String path) => _pageTours.containsKey(_clean(path));

final List<TourDef> allTours = [welcomeTour, ...{..._pageTours.values}];
