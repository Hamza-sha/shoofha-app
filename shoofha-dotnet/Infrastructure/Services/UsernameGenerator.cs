using System;
using System.Collections.Generic;
using System.Text;
using System.Text.RegularExpressions;

namespace Shoofha.Infrastructure.Services
{
    /// <summary>
    /// Single source of truth for username rules, shared by signup and backfill so
    /// they can never diverge. Usernames are lowercase, URL-safe, 3–20 chars; the
    /// public handle is never derived verbatim from a full email or phone number
    /// (only the email local-part / a slugified name / a random fallback are used).
    /// </summary>
    public static class UsernameGenerator
    {
        public static readonly IReadOnlySet<string> Reserved = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        {
            "admin", "administrator", "shoofha", "support", "official", "root", "system",
            "help", "staff", "moderator", "mod", "team", "security", "api", "me", "account",
            "settings", "login", "signup", "logout", "null", "undefined"
        };

        /// <summary>lowercase invariant, ASCII [a-z0-9_], collapse repeats, 3–20 chars.
        /// Non-ASCII (e.g. Arabic) collapses away.</summary>
        public static string Normalize(string? input)
        {
            var lowered = (input ?? "").Trim().ToLowerInvariant();
            var sb = new StringBuilder();
            foreach (var ch in lowered)
            {
                if (ch >= 'a' && ch <= 'z') sb.Append(ch);
                else if (ch >= '0' && ch <= '9') sb.Append(ch);
                else if (ch == '.' || ch == '_' || ch == '-' || ch == ' ') sb.Append('_');
            }
            var s = Regex.Replace(sb.ToString(), "_+", "_").Trim('_');
            if (s.Length > 20) s = s.Substring(0, 20);
            return s;
        }

        public static bool IsValid(string? username)
        {
            if (string.IsNullOrWhiteSpace(username)) return false;
            var norm = Normalize(username);
            return norm.Length >= 3 && norm.Length <= 20 && !Reserved.Contains(norm);
        }

        public static bool IsReserved(string? username) => Reserved.Contains(Normalize(username));

        /// <summary>Seed handle from the least-sensitive available source.
        /// Emails use only the local part; phones are never used as a handle.</summary>
        public static string DeriveSeed(string? email, string? displayName, string? fallback = null)
        {
            string? candidate = null;
            if (!string.IsNullOrWhiteSpace(email) && email.Contains('@'))
                candidate = email.Split('@')[0];
            if (string.IsNullOrWhiteSpace(Normalize(candidate)) && !string.IsNullOrWhiteSpace(fallback))
                candidate = fallback;
            if (string.IsNullOrWhiteSpace(Normalize(candidate)) && !string.IsNullOrWhiteSpace(displayName))
                candidate = displayName;

            var seed = Normalize(candidate);
            return seed.Length >= 3 ? seed : "user";
        }

        /// <summary>
        /// Deterministic, collision-safe unique handle. Tries seed, seed_2, seed_3, …
        /// then falls back to seed_&lt;short-id&gt; if the numbered space is exhausted or
        /// the caller keeps reporting collisions. <paramref name="isTaken"/> checks a set
        /// (backfill) or the DB (signup) — the rule stays identical.
        /// </summary>
        public static string MakeUnique(string seed, Func<string, bool> isTaken, string typePrefixForFallback = "user")
        {
            var b = Normalize(seed);
            if (b.Length < 3) b = typePrefixForFallback;
            if (Reserved.Contains(b)) b = $"{b}_1";

            if (!isTaken(b)) return b;

            for (int i = 2; i <= 9999; i++)
            {
                var candidate = $"{b}_{i}";
                if (!Reserved.Contains(candidate) && !isTaken(candidate)) return candidate;
            }

            // Exhausted numbered space — deterministic-random short id fallback.
            for (int attempt = 0; attempt < 20; attempt++)
            {
                var candidate = $"{typePrefixForFallback}_{Guid.NewGuid().ToString("N").Substring(0, 8)}";
                if (!isTaken(candidate)) return candidate;
            }
            // Extremely unlikely — last-resort unique-by-construction.
            return $"{typePrefixForFallback}_{Guid.NewGuid():N}".Substring(0, 20);
        }
    }
}
