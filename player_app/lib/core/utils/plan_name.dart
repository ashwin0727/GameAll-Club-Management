final RegExp _courtWord = RegExp(r'\b(court|turf|ground|pitch|field|arena|table|lane|rink|box)\b', caseSensitive: false);

/// Plans saved for a while had their court(s) appended ("Monthly - Court A, Court B"). Only the plan name should show, so a trailing
/// court list is dropped, but only when every part reads as a court name; "Pro - Elite" is left alone.
String plainPlanName(String name) {
  final m = RegExp(r'^(.*\S)\s+-\s+([^-]+)$').firstMatch(name);
  if (m == null) return name;
  final parts = m.group(2)!.split(',').map((p) => p.trim());
  return parts.every((p) => p.isNotEmpty && _courtWord.hasMatch(p)) ? m.group(1)!.trim() : name;
}
