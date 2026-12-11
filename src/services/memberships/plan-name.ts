const COURT_WORD = /\b(court|turf|ground|pitch|field|arena|table|lane|rink|box)\b/i;

/**
 * Plans saved for a while had their court(s) appended ("Monthly - Court A, Court B"). Only the plan name should show, so a trailing
 * " - <court>[, <court>...]" is dropped, but only when every part reads as a court name — "Pro - Elite" is left alone.
 */
export function plainPlanName(name: string): string {
  const m = name.match(/^(.*\S)\s+-\s+([^-]+)$/);
  if (!m) return name;
  const parts = m[2]!.split(",").map((p) => p.trim());
  return parts.every((p) => p && COURT_WORD.test(p)) ? m[1]!.trim() : name;
}
