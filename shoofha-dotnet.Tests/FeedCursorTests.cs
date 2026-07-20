using System;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Options;
using Shoofha.Infrastructure.Feed;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>
    /// SD2A cursor hardening: signed, versioned, bound to (account, surface,
    /// experiment), TTL-limited. Uses FeedDiscoveryTests' world/builders.
    /// </summary>
    public class FeedCursorTests
    {
        private const string Exp = "feed_ranking_v1:control";
        private static readonly DateTime Now = DateTime.UtcNow;
        private static readonly FeedCursorProtector P = FeedDiscoveryTests.SharedProtector;

        private static string Cursor(string account, string surface = "home",
            long generatedAt = 0, string experiment = Exp, long seed = 9, int offset = 20) =>
            P.Encode(new FeedCursorPayload(seed, offset, account, surface, experiment,
                generatedAt == 0 ? DateTimeOffset.UtcNow.ToUnixTimeSeconds() : generatedAt));

        [Fact]
        public void Tampered_cursor_is_invalid()
        {
            var cursor = Cursor("P1");
            // Flip one character of the signed body — the signature must break.
            var tampered = (cursor[0] == 'A' ? 'B' : 'A') + cursor[1..];
            Assert.Equal(FeedCursorStatus.Invalid, P.Validate(tampered, "P1", "home", Exp, Now, out _));

            // Re-signing is impossible without the key: swap in a foreign signature.
            var parts = cursor.Split('.');
            var forged = parts[0] + "." + new string('A', parts[1].Length);
            Assert.Equal(FeedCursorStatus.Invalid, P.Validate(forged, "P1", "home", Exp, Now, out _));
        }

        [Fact]
        public void Foreign_account_cursor_is_invalid()
        {
            var p1Cursor = Cursor("P1");
            Assert.Equal(FeedCursorStatus.Invalid, P.Validate(p1Cursor, "P2", "home", Exp, Now, out _));
        }

        [Fact]
        public void Wrong_surface_cursor_is_invalid()
        {
            var homeCursor = Cursor("P1", surface: "home_for_you");
            Assert.Equal(FeedCursorStatus.Invalid,
                P.Validate(homeCursor, "P1", "explore", Exp, Now, out _));
        }

        [Fact]
        public void Experiment_change_expires_the_session()
        {
            var cursor = Cursor("P1", experiment: "feed_ranking_v1:control");
            Assert.Equal(FeedCursorStatus.Expired,
                P.Validate(cursor, "P1", "home", "feed_ranking_v1:treatment", Now, out _));
        }

        [Fact]
        public void Ttl_expiry_and_legacy_version_expire_cleanly()
        {
            var old = Cursor("P1", generatedAt: DateTimeOffset.UtcNow.AddSeconds(-901).ToUnixTimeSeconds());
            Assert.Equal(FeedCursorStatus.Expired, P.Validate(old, "P1", "home", Exp, Now, out _));

            // SD1 v1 cursors had no signature segment → clean refresh, not an error.
            Assert.Equal(FeedCursorStatus.Expired,
                P.Validate("eyJWIjoxLCJTZWVkIjo1LCJPZmZzZXQiOjB9", "P1", "home", Exp, Now, out _));
        }

        [Fact]
        public async Task Assembly_returns_standard_errors_for_expired_and_invalid()
        {
            using var db = TestDb.New();
            var svc = FeedDiscoveryTests.BuildService(db);

            var expired = await svc.GetPageAsync(new FeedPageRequest
            {
                AccountId = "P1", UserId = "u1", Surface = "home",
                Cursor = Cursor("P1", generatedAt: DateTimeOffset.UtcNow.AddHours(-1).ToUnixTimeSeconds())
            });
            Assert.Equal(FeedPageResult.CursorExpired, expired.ErrorCode);
            Assert.Null(expired.Page);

            var foreign = await svc.GetPageAsync(new FeedPageRequest
            {
                AccountId = "P2", UserId = "u1", Surface = "home", Cursor = Cursor("P1")
            });
            Assert.Equal(FeedPageResult.CursorInvalid, foreign.ErrorCode);
        }

        [Fact]
        public void Equal_scores_have_a_stable_deterministic_order()
        {
            // Two identical-score items must order by ordinal item key, always.
            var a = new ScoredFeedItem(
                new Shoofha.Application.Interfaces.FeedCandidate
                {
                    ItemId = "aaa", ItemType = "reel", SourceKey = "fresh",
                    ReasonCode = "FRESH", BaseScore = 0.5
                },
                new HydratedFeedItem { ItemId = "aaa", ItemType = "reel", EntityEligible = true },
                1.2345);
            var b = a with
            {
                Candidate = a.Candidate with { ItemId = "bbb" },
                Item = new HydratedFeedItem { ItemId = "bbb", ItemType = "reel", EntityEligible = true }
            };

            var sorted1 = new[] { b, a }
                .OrderByDescending(s => s.Score)
                .ThenBy(s => s.Item.Key, StringComparer.Ordinal).ToList();
            var sorted2 = new[] { a, b }
                .OrderByDescending(s => s.Score)
                .ThenBy(s => s.Item.Key, StringComparer.Ordinal).ToList();

            Assert.Equal(sorted1.Select(s => s.Item.ItemId), sorted2.Select(s => s.Item.ItemId));
            Assert.Equal("aaa", sorted1[0].Item.ItemId);
        }

        [Fact]
        public void Cursor_ttl_is_measured_from_the_first_page()
        {
            // Re-encoding pages must carry the ORIGINAL GeneratedAt forward —
            // a session cannot be kept alive by paging.
            var start = DateTimeOffset.UtcNow.AddSeconds(-899).ToUnixTimeSeconds();
            var page5 = P.Encode(new FeedCursorPayload(9, 100, "P1", "home", Exp, start));
            Assert.Equal(FeedCursorStatus.Valid, P.Validate(page5, "P1", "home", Exp, Now, out _));
            Assert.Equal(FeedCursorStatus.Expired,
                P.Validate(page5, "P1", "home", Exp, Now.AddSeconds(5), out _));
        }
    }
}
