using System;
using System.Text;
using System.Text.Json;

namespace Shoofha.Infrastructure.Feed
{
    /// <summary>
    /// Opaque cursor for feed pagination. Encodes (version, session seed, offset).
    /// The seed pins one assembly session: the ranked list is assembled
    /// deterministically for (account, surface, seed) and cached briefly, so
    /// successive pages slice the SAME ordering — no duplicates, no reshuffle
    /// mid-scroll. A request without a cursor starts a new session (new seed).
    /// The cursor carries no identity and is validated server-side; tampering
    /// only yields an empty/fresh session, never another account's feed.
    /// </summary>
    public static class FeedCursor
    {
        private const int Version = 1;

        private sealed record Payload(int V, long Seed, int Offset);

        public static string Encode(long seed, int offset)
        {
            var json = JsonSerializer.Serialize(new Payload(Version, seed, offset));
            return Convert.ToBase64String(Encoding.UTF8.GetBytes(json))
                .TrimEnd('=').Replace('+', '-').Replace('/', '_');
        }

        /// <summary>Returns false for missing/corrupt/foreign-version cursors.</summary>
        public static bool TryDecode(string? cursor, out long seed, out int offset)
        {
            seed = 0;
            offset = 0;
            if (string.IsNullOrWhiteSpace(cursor) || cursor.Length > 256) return false;
            try
            {
                var b64 = cursor.Replace('-', '+').Replace('_', '/');
                switch (b64.Length % 4)
                {
                    case 2: b64 += "=="; break;
                    case 3: b64 += "="; break;
                }
                var payload = JsonSerializer.Deserialize<Payload>(
                    Encoding.UTF8.GetString(Convert.FromBase64String(b64)));
                if (payload is null || payload.V != Version || payload.Offset < 0) return false;
                seed = payload.Seed;
                offset = payload.Offset;
                return true;
            }
            catch
            {
                return false;
            }
        }
    }
}
