"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { useEffect, useState } from "react";
import {
  LayoutDashboard,
  CalendarClock,
  Boxes,
  UserRound,
  CalendarCheck2,
  BadgeIndianRupee,
  BarChart3,
  CalendarRange,
  ChevronDown,
  Wrench,
  ShieldCheck,
  Crown,
  Trophy,
  Users,
  CalendarDays,
  ArrowLeftRight,
  BookOpen,
  ClipboardList,
  GraduationCap,
  History,
  KeyRound,
  Package,
  ShoppingCart,
  Store,
  Tags,
  ClipboardCheck,
  Gauge,
  IndianRupee,
  Receipt,
  TrendingUp,
  Undo2,
  Wallet,
} from "lucide-react";
import { BrandWordmark } from "@/features/auth/components/brand-mark";
import { cn } from "@/lib/utils";
import { NAV_GROUP_LABELS, NAV_GROUP_ORDER, NAV_ITEMS, NAV_SECTIONS, type NavGroup, type NavItem } from "@/lib/constants";
import type { Role } from "@/types/database.types";
import { useUiStore } from "@/stores/ui-store";
import { usePermissionContext } from "@/features/auth/context/permission-provider";
import { activeHrefFor } from "@/lib/nav-active";

const ICONS: Record<string, React.ComponentType<{ className?: string }>> = {
  "/dashboard": LayoutDashboard,
  "/memberships/v1": Crown,
  "/memberships/v1/schedule": CalendarDays,
  "/memberships/v1/plans": Tags,
  "/membership-sessions": CalendarCheck2,
  "/calendar": CalendarClock,
  "/guest-bookings": CalendarRange,
  "/guests": UserRound,
  "/finance": BadgeIndianRupee,
  "/finance/transactions": ArrowLeftRight,
  "/finance/pending-payments": Wallet,
  "/finance/expenses": Receipt,
  "/finance/daily-closing": ClipboardCheck,
  "/finance/profit-loss": TrendingUp,
  "/refunds": Undo2,
  "/reports": BarChart3,
  "/reports/court-utilization": Gauge,
  "/reports/revenue": IndianRupee,
  "/reports/memberships": Crown,
  "/reports/guest-bookings": UserRound,
  "/maintenance": Wrench,
  "/maintenance/tickets": ClipboardList,
  "/maintenance/issue-categories": Tags,
  "/users-roles/staff": ShieldCheck,
  "/users-roles/roles": KeyRound,
  "/users-roles/access-history": History,
  "/inventory": Boxes,
  "/inventory/items": Package,
  "/inventory/movements": ArrowLeftRight,
  "/inventory/purchase-orders": ShoppingCart,
  "/inventory/vendors": Store,
  "/inventory/categories": Tags,
  "/coaching": GraduationCap,
  "/coaching/programs": BookOpen,
  "/coaching/students": Users,
  "/coaching/schedule": CalendarClock,
  "/coaching/reports": BarChart3,
  "/tournaments": Trophy,
};

const GROUP_ICONS: Partial<Record<NavGroup, React.ComponentType<{ className?: string }>>> = {
  memberships: Crown,
  coaching: GraduationCap,
  maintenance: Wrench,
  staff: Users,
  inventory: Boxes,
  finance: Wallet,
  reports: BarChart3,
};

export function Sidebar({ role }: { role: Role }) {
  const pathname = usePathname();
  const sidebarOpen = useUiStore((s) => s.sidebarOpen);
  const setSidebarOpen = useUiStore((s) => s.setSidebarOpen);
  const perms = usePermissionContext();
  const items = NAV_ITEMS.filter(
    (item) =>
      // With a facility context the page-access matrix decides; the account-level role only gates the pre-onboarding shell.
      (perms ? true : item.roles.includes(role)) &&
      // Page access matrix: no View on the page, no menu entry.
      (!perms || perms.canAccessPath(item.href)),
  ).map((item) => ({
    ...item,
    // Sub-pages follow the same rule as their parent: only the ones the role can open.
    children: item.children?.filter((child) => !perms || perms.canAccessPath(child.href)),
  }));

  // One entry is "current": the most specific href matching this page, across flat items and
  // Finance's sub-pages alike.
  const activeHref = activeHrefFor(
    pathname,
    items.flatMap((item) => [item.href, ...(item.children ?? []).map((c) => c.href)]),
  );

  // Accordion: one management open at a time. Opening one closes the rest, and moving to a page in another management opens that one.
  const activeGroup =
    NAV_GROUP_ORDER.find((group) =>
      items.some((item) => item.group === group && (item.href === activeHref || item.children?.some((c) => c.href === activeHref))),
    ) ?? null;
  // Every collapsible section starts collapsed, except the one holding the current page; each opens and closes on its own.
  const [openGroups, setOpenGroups] = useState<Set<string>>(() => new Set(activeGroup ? [activeGroup] : []));
  useEffect(() => {
    // Moving to a page inside a collapsed section opens it.
    if (activeGroup) setOpenGroups((cur) => (cur.has(activeGroup) ? cur : new Set([...cur, activeGroup])));
  }, [activeGroup]);

  const renderGroup = (group: NavGroup) => {
    const groupItems = items.filter((item) => item.group === group);
    if (groupItems.length === 0) return null;
    const heading = NAV_GROUP_LABELS[group];
    const nodes = groupItems.map((item) =>
      item.children?.length ? (
        <NavSection key={item.href} item={item} activeHref={activeHref} onNavigate={() => setSidebarOpen(false)} />
      ) : (
        <NavLink
          key={item.href}
          href={item.href}
          label={item.label}
          icon={ICONS[item.href] ?? LayoutDashboard}
          active={activeHref === item.href}
          onNavigate={() => setSidebarOpen(false)}
        />
      ),
    );
    if (!heading) return <div key={group} className="space-y-1">{nodes}</div>;
    return (
      <CollapsibleGroup
        key={group}
        label={heading}
        icon={GROUP_ICONS[group] ?? LayoutDashboard}
        containsActive={group === activeGroup}
        open={openGroups.has(group)}
        onToggle={() =>
          setOpenGroups((cur) => {
            const next = new Set(cur);
            if (!next.delete(group)) next.add(group);
            return next;
          })
        }
      >
        {nodes}
      </CollapsibleGroup>
    );
  };

  return (
    <>
      {sidebarOpen && (
        <div className="fixed inset-0 z-40 bg-black/50 lg:hidden" onClick={() => setSidebarOpen(false)} />
      )}
      <aside
        className={cn(
          "fixed inset-y-0 left-0 z-50 flex w-56 flex-col border-r border-border/40 bg-[var(--light-page-bg)] transition-transform dark:bg-card lg:static lg:translate-x-0",
          sidebarOpen ? "translate-x-0" : "-translate-x-full",
        )}
      >
        <div className="flex h-16 items-center border-b border-border/40 px-4">
          <BrandWordmark className="h-8 sm:h-8" />
        </div>

        <nav data-tour="sidebar-nav" className="flex-1 space-y-1.5 overflow-y-auto p-3">
          {renderGroup("main")}
          {NAV_SECTIONS.map((section) => {
            const rendered = section.groups.map(renderGroup).filter(Boolean);
            if (rendered.length === 0) return null;
            return (
              <div key={section.title} className="space-y-1 pt-4">
                <p className="px-3 pb-1 text-[12px] font-semibold uppercase tracking-wider text-primary">{section.title}</p>
                {rendered}
              </div>
            );
          })}
        </nav>

        {!perms?.coachLogin && (
        <div className="m-3 space-y-2 rounded-xl border border-border bg-secondary/40 p-3">
          <Crown className="h-4 w-4 text-warning" aria-hidden />
          <p className="text-xs font-semibold text-foreground">Upgrade Your Club</p>
          <p className="text-[11px] leading-snug text-muted-foreground">
            Unlock advanced features and grow faster.
          </p>
          <Link
            href="/plans"
            onClick={() => setSidebarOpen(false)}
            className="flex h-8 w-full items-center justify-center rounded-md border border-border bg-card text-xs font-medium text-foreground transition-colors hover:bg-secondary"
          >
            View Plans
          </Link>
        </div>
        )}
      </aside>
    </>
  );
}

/** A row (icon + name) that expands to its pages. Open/closed is owned by the sidebar; each row opens and closes on its own. */
function CollapsibleGroup({
  label,
  icon: Icon,
  containsActive,
  open,
  onToggle,
  children,
}: {
  label: string;
  icon: React.ComponentType<{ className?: string }>;
  containsActive: boolean;
  open: boolean;
  onToggle: () => void;
  children: React.ReactNode;
}) {
  return (
    <div>
      <button
        type="button"
        onClick={onToggle}
        aria-expanded={open}
        className={cn(
          "flex w-full items-center gap-3 rounded-md px-3 py-2 text-left text-sm font-medium transition-colors hover:bg-accent",
          containsActive ? "text-primary" : "text-muted-foreground",
        )}
      >
        <Icon className="h-4 w-4 shrink-0" />
        <span className="flex-1">{label}</span>
        <ChevronDown className={cn("h-4 w-4 shrink-0 transition-transform", open && "rotate-180")} aria-hidden />
      </button>
      {open && <div className="mt-1 space-y-1 pl-4">{children}</div>}
    </div>
  );
}

/**
 * A section that expands to reveal its pages. It opens itself whenever one
 * of them is the current page, so arriving by link or reload never leaves
 * the section collapsed around the page you are on.
 */
function NavSection({
  item,
  activeHref,
  onNavigate,
}: {
  item: NavItem;
  activeHref: string | null;
  onNavigate: () => void;
}) {
  const children = item.children ?? [];
  const sectionActive = activeHref === item.href || children.some((child) => child.href === activeHref);
  const [open, setOpen] = useState(sectionActive);

  useEffect(() => {
    if (sectionActive) setOpen(true);
  }, [sectionActive]);

  const Icon = ICONS[item.href] ?? LayoutDashboard;

  return (
    <div>
      <button
        type="button"
        onClick={() => setOpen((v) => !v)}
        aria-expanded={open}
        className={cn(
          "flex w-full items-center gap-3 rounded-md px-3 py-2 text-sm font-medium transition-colors",
          sectionActive
            ? "bg-primary/10 text-primary"
            : "text-muted-foreground hover:bg-accent hover:text-accent-foreground",
        )}
      >
        <Icon className="h-4 w-4 shrink-0" />
        <span className="flex-1 text-left">{item.label}</span>
        <ChevronDown className={cn("h-4 w-4 shrink-0 transition-transform", open && "rotate-180")} aria-hidden />
      </button>

      {open && (
        <ul className="mt-1 space-y-0.5">
          {children.map((child) => {
            const active = child.href === activeHref;
            return (
              <li key={child.href}>
                <Link
                  href={child.href}
                  onClick={onNavigate}
                  className={cn(
                    "block rounded-md py-1.5 pl-10 pr-3 text-sm transition-colors",
                    active
                      ? "font-medium text-primary"
                      : "text-muted-foreground hover:bg-accent hover:text-accent-foreground",
                  )}
                >
                  {child.label}
                </Link>
              </li>
            );
          })}
        </ul>
      )}
    </div>
  );
}

function NavLink({
  href,
  label,
  icon: Icon,
  active,
  onNavigate,
}: {
  href: string;
  label: string;
  icon: React.ComponentType<{ className?: string }>;
  active: boolean;
  onNavigate: () => void;
}) {
  return (
    <Link
      href={href}
      onClick={onNavigate}
      className={cn(
        "flex items-center gap-3 rounded-md px-3 py-2 text-sm font-medium transition-colors",
        active
          ? "bg-primary text-primary-foreground"
          : "text-muted-foreground hover:bg-accent hover:text-accent-foreground",
      )}
    >
      <Icon className="h-4 w-4" />
      {label}
    </Link>
  );
}
