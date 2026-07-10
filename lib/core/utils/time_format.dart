/// Datetime parsing utilities that handle the backend's quirks.
///
/// The Python backend stores `DateTime(timezone=True)` which on SQLite
/// strips the timezone marker on output. Pydantic then serialises the naive
/// datetime as `"2026-04-26T10:00:00"` (no `Z`, no `+00:00`), and Dart's
/// `DateTime.parse` interprets that as **local** time. Result: every
/// timestamp the user sees is off by exactly the local UTC offset (3 hours
/// in Jordan) — they read "before 3 hours" for an order they just placed.
///
/// `parseBackendTime` treats any naive ISO string as UTC, then converts to
/// the device's local zone — matching the backend's stored intent.
library;

DateTime? parseBackendTime(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  final trimmed = raw.trim();

  // Already has explicit timezone info — Dart parses it correctly.
  final hasZone = trimmed.endsWith('Z') ||
      trimmed.endsWith('z') ||
      // Match `+HH:MM` or `-HH:MM` after position 10 (skip the date dashes).
      RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(trimmed);

  final parsed = DateTime.tryParse(trimmed);
  if (parsed == null) return null;

  if (hasZone) return parsed.toLocal();

  // Naive timestamp from the backend → reinterpret as UTC, then localize.
  return DateTime.utc(
    parsed.year, parsed.month, parsed.day,
    parsed.hour, parsed.minute, parsed.second, parsed.millisecond,
  ).toLocal();
}

/// Convenience wrapper that returns `now` when the input is unparseable —
/// useful when a downstream UI must always have a non-null DateTime.
DateTime parseBackendTimeOrNow(String? raw) =>
    parseBackendTime(raw) ?? DateTime.now();

/// "قبل X" relative format. Falls back to a date for older items.
String relativeArabicTime(DateTime when) {
  final diff = DateTime.now().difference(when);
  if (diff.isNegative) return 'الآن';
  if (diff.inSeconds < 60) return 'الآن';
  if (diff.inMinutes < 60) return 'قبل ${diff.inMinutes} د';
  if (diff.inHours < 24) return 'قبل ${diff.inHours} س';
  if (diff.inDays < 30) return 'قبل ${diff.inDays} ي';
  return '${when.year}/${when.month.toString().padLeft(2, '0')}/${when.day.toString().padLeft(2, '0')}';
}
