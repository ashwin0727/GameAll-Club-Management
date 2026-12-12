import type { SetupPrompt } from "@/features/setup-progress/setup-progress";

export type PromptArt = "membership" | "coaching" | "member-card" | "coach" | "students";
export type PromptIcon = "layers" | "user-plus" | "refresh" | "graduation" | "users" | "calendar" | "chart" | "bell";

export interface PromptCta {
  label: string;
  href: string;
}

export interface PromptContent {
  art: PromptArt;
  title: string;
  body: string;
  /** What GameAll can do for them here — three small tiles. */
  perks: { icon: PromptIcon; label: string }[];
  /** The button that goes straight to the page that does it. */
  cta: PromptCta;
}

export const PLAN_NEW = "/memberships/v1/plans/new";
export const MEMBER_NEW = "/memberships/v1/new";
export const PROGRAM_NEW = "/coaching/programs/new";
export const COACH_NEW = "/coaching/coaches/add";
export const STUDENT_NEW = "/coaching/students/new";

export const PROMPT_CONTENT: Record<SetupPrompt, PromptContent> = {
  "no-plan": {
    art: "membership",
    title: "Create a Plan for Memberships & Track Your Members Easily",
    body: "Set up membership plans, enroll players, manage validity and keep your club running on auto-pilot.",
    perks: [
      { icon: "layers", label: "Create Plans" },
      { icon: "user-plus", label: "Add Members" },
      { icon: "refresh", label: "Track & Renew" },
    ],
    cta: { label: "Create Membership Plan", href: PLAN_NEW },
  },
  "no-program": {
    art: "coaching",
    title: "Start a Coaching Program & Grow Your Academy",
    body: "Create coaching programs, add coaches, schedule batches and bring more players to your venue.",
    perks: [
      { icon: "graduation", label: "Create Program" },
      { icon: "users", label: "Add Coaches" },
      { icon: "calendar", label: "Schedule Batches" },
    ],
    cta: { label: "Create Coaching Program", href: PROGRAM_NEW },
  },
  "no-members": {
    art: "member-card",
    title: "Your Membership Plan is Ready! Now Add Members",
    body: "Start enrolling members, track their activity, and manage renewals effortlessly.",
    perks: [
      { icon: "users", label: "Add Members" },
      { icon: "chart", label: "Track Usage" },
      { icon: "bell", label: "Get Renewal Alerts" },
    ],
    cta: { label: "Add Member", href: MEMBER_NEW },
  },
  "no-coach": {
    art: "coach",
    title: "Your Coaching Program is Ready! Add a Coach to Get Started",
    body: "Assign a coach to your program, set schedules and start taking student enrollments.",
    perks: [
      { icon: "user-plus", label: "Add Coach" },
      { icon: "calendar", label: "Set Schedule" },
      { icon: "users", label: "Invite Students" },
    ],
    cta: { label: "Add Coach", href: COACH_NEW },
  },
  "no-students": {
    art: "students",
    title: "Your Coaching is All Set! Now Add Students",
    body: "Enroll students to your coaching program and start your training sessions.",
    perks: [
      { icon: "user-plus", label: "Add Students" },
      { icon: "calendar", label: "Manage Batches" },
      { icon: "chart", label: "Track Progress" },
    ],
    cta: { label: "Add Students", href: STUDENT_NEW },
  },
};
