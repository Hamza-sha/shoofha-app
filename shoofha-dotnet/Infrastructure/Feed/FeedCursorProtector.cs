using System;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Options;

namespace Shoofha.Infrastructure.Feed
{
    public enum FeedCursorStatus
    {
        /// <summary>No cursor supplied — start a fresh assembly session.</summary>
        None,
        Valid,
        /// <summary>Session ended (TTL, experiment change, legacy/newer version) — client must refresh.</summary>
        Expired,
        /// <summary>Tampered/foreign cursor — rejected outright.</summary>
        Invalid
    }

    public sealed record FeedCursorPayload(
        long Seed, int Offset, string AccountId, string Surface,
        string ExperimentId, long GeneratedAtUnix);

    /// <summary>
    /// Versioned, HMAC-SHA256-signed feed cursor (v2). The signed payload binds
    /// the pagination session to the ACTIVE account, the surface, the experiment
    /// variant and a server-set generation time, so:
    ///  • the client cannot alter offset/seed (signature breaks → Invalid);
    ///  • P2 cannot replay P1's cursor (account mismatch → Invalid);
    ///  • a cursor from one surface is useless on another (→ Invalid);
    ///  • an experiment change ends the session instead of silently mixing
    ///    assemblies (→ Expired);
    ///  • sessions expire after Feed:CursorTtlSeconds measured from the FIRST
    ///    page (GeneratedAt is carried through re-encoding) → Expired.
    /// The signing key is derived from JWT:SecretKey (HMAC only — the cursor
    /// stays opaque-but-inspectable; it carries no data the caller doesn't
    /// already know about itself). Unknown versions map to Expired so future
    /// format changes degrade to a clean client refresh.
    /// </summary>
    public class FeedCursorProtector
    {
        private const int Version = 2;

        private readonly byte[] _key;
        private readonly FeedOptions _options;

        public FeedCursorProtector(IConfiguration config, IOptions<FeedOptions> options)
        {
            var secret = config["JWT:SecretKey"] ?? "";
            _key = SHA256.HashData(Encoding.UTF8.GetBytes("shoofha-feed-cursor-v2:" + secret));
            _options = options.Value;
        }

        private sealed record Body(int V, long S, int O, string A, string Sf, string E, long G);

        public string Encode(FeedCursorPayload p)
        {
            var json = JsonSerializer.Serialize(new Body(Version, p.Seed, p.Offset, p.AccountId, p.Surface, p.ExperimentId, p.GeneratedAtUnix));
            var body = Base64Url(Encoding.UTF8.GetBytes(json));
            return body + "." + Base64Url(HMACSHA256.HashData(_key, Encoding.UTF8.GetBytes(body)));
        }

        public FeedCursorStatus Validate(
            string? cursor, string accountId, string surface, string experimentId,
            DateTime utcNow, out FeedCursorPayload payload)
        {
            payload = default!;
            if (string.IsNullOrWhiteSpace(cursor)) return FeedCursorStatus.None;
            if (cursor.Length > 512) return FeedCursorStatus.Invalid;

            var dot = cursor.IndexOf('.');
            if (dot <= 0)
            {
                // No signature segment. A well-formed SD1 v1 payload gets a clean
                // refresh (Expired); anything else is plain garbage (Invalid).
                try
                {
                    using var doc = JsonDocument.Parse(Encoding.UTF8.GetString(FromBase64Url(cursor)));
                    if (doc.RootElement.TryGetProperty("V", out var v) && v.GetInt32() == 1)
                        return FeedCursorStatus.Expired;
                }
                catch
                {
                    // fall through
                }
                return FeedCursorStatus.Invalid;
            }

            var body = cursor[..dot];
            var sig = cursor[(dot + 1)..];
            byte[] sigBytes;
            try
            {
                sigBytes = FromBase64Url(sig);
            }
            catch
            {
                return FeedCursorStatus.Invalid;
            }

            var expected = HMACSHA256.HashData(_key, Encoding.UTF8.GetBytes(body));
            if (!CryptographicOperations.FixedTimeEquals(expected, sigBytes))
                return FeedCursorStatus.Invalid;

            Body? decoded;
            try
            {
                decoded = JsonSerializer.Deserialize<Body>(Encoding.UTF8.GetString(FromBase64Url(body)));
            }
            catch
            {
                return FeedCursorStatus.Invalid;
            }
            if (decoded is null || decoded.O < 0) return FeedCursorStatus.Invalid;

            // Signed but from a different format generation → clean refresh.
            if (decoded.V != Version) return FeedCursorStatus.Expired;

            // Binding checks: signature is valid, so mismatches mean the caller
            // is replaying someone else's / another surface's session. Reject.
            if (!string.Equals(decoded.A, accountId, StringComparison.Ordinal)) return FeedCursorStatus.Invalid;
            if (!string.Equals(decoded.Sf, surface, StringComparison.Ordinal)) return FeedCursorStatus.Invalid;

            // Experiment reassignment ends the session — never mix two assemblies.
            if (!string.Equals(decoded.E, experimentId, StringComparison.Ordinal)) return FeedCursorStatus.Expired;

            var age = utcNow - DateTimeOffset.FromUnixTimeSeconds(decoded.G).UtcDateTime;
            if (age > TimeSpan.FromSeconds(_options.CursorTtlSeconds) || age < TimeSpan.FromMinutes(-5))
                return FeedCursorStatus.Expired;

            payload = new FeedCursorPayload(decoded.S, decoded.O, decoded.A, decoded.Sf, decoded.E, decoded.G);
            return FeedCursorStatus.Valid;
        }

        private static string Base64Url(byte[] bytes) =>
            Convert.ToBase64String(bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_');

        private static byte[] FromBase64Url(string value)
        {
            var b64 = value.Replace('-', '+').Replace('_', '/');
            switch (b64.Length % 4)
            {
                case 2: b64 += "=="; break;
                case 3: b64 += "="; break;
            }
            return Convert.FromBase64String(b64);
        }
    }
}
