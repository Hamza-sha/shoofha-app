/// Phone number normalization utilities.
///
/// Firebase Phone Auth (and most phone-based APIs) require E.164 format:
/// `+[country code][subscriber number]`. Users naturally type local formats —
/// `07785222`, `0778-5222-XXX`, `00962778...` — so we centralize the
/// conversion here instead of duplicating fragile string-twiddling at every
/// call site.
///
/// Default country: Jordan (+962). When the country picker is added, expose
/// the picked country code as a parameter.
library;

/// Convert a user-entered phone string to E.164 format.
///
/// Returns null if the input is empty or otherwise invalid (too short to be
/// a real phone). Callers should treat null as "show validation error".
///
/// Rules (in order):
///   - Strip spaces, dashes, parens (Jordan UI sometimes shows `0778-555-XXXX`)
///   - `+962XXXXXXXXX`         → unchanged
///   - `00962XXXXXXXXX`        → `+962XXXXXXXXX`
///   - `962XXXXXXXXX`          → `+962XXXXXXXXX`
///   - `0XXXXXXXXX`            → `+962XXXXXXXXX` (drop leading 0, prepend Jordan code)
///   - `XXXXXXXXX` (9 digits)  → `+962XXXXXXXXX`
///   - anything else           → null
String? normalizeJordanPhone(String? raw) {
  if (raw == null) return null;
  // Strip every non-digit except a leading '+'.
  final hasPlus = raw.trim().startsWith('+');
  final digits = raw.replaceAll(RegExp(r'[^\d]'), '');
  if (digits.isEmpty) return null;

  String e164;
  if (hasPlus && digits.startsWith('962')) {
    e164 = '+$digits';
  } else if (digits.startsWith('00962')) {
    e164 = '+${digits.substring(2)}';
  } else if (digits.startsWith('962')) {
    e164 = '+$digits';
  } else if (digits.startsWith('0')) {
    e164 = '+962${digits.substring(1)}';
  } else if (digits.length == 9) {
    // Bare subscriber number (e.g. "778222333").
    e164 = '+962$digits';
  } else {
    return null;
  }

  // Jordan mobile numbers are +962 followed by 9 digits → total 13 chars
  // including the '+'. Anything shorter is a typo.
  if (e164.length < 12) return null;
  return e164;
}
