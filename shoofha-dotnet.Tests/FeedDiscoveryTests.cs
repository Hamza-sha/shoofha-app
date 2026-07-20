using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Feed;
using Shoofha.Infrastructure.Feed.Sources;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Controllers;
using Xunit;

namespace Shoofha.Tests
{
    public class FeedDiscoveryTests
    {
        private static readonly AccountPermissionResolver Perms = new();

        private static AccountContext Ctx(string userId, string accountId, string type = "personal", string role = "owner")
        {
            var c = new AccountContext();
            c.Populate(userId, accountId, type, role, "active", Perms.ForRole(role));
            return c;
        }

        /// <summary>Signing key depends only on config JWT:SecretKey ("" in tests),
        /// so one shared protector signs cursors every built service accepts.</summary>
        internal static readonly FeedCursorProtector SharedProtector =
            new(new ConfigurationBuilder().Build(), Options.Create(new FeedOptions()));

        internal static TrendingVelocityService BuildVelocity(
            InMemoryTrendingBackend? backend = null, TrendingOptions? trendingOptions = null,
            Func<DateTime>? clock = null) =>
            new(backend ?? new InMemoryTrendingBackend(),
                Options.Create(trendingOptions ?? new TrendingOptions()),
                NullLogger<TrendingVelocityService>.Instance, clock);

        internal static FeedAssemblyService BuildService(
            ApplicationDbContext db, FakeRedisCache? cache = null,
            FeedOptions? feedOptions = null, IConfiguration? config = null,
            ITrendingVelocityService? velocity = null)
        {
            var options = Options.Create(feedOptions ?? new FeedOptions());
            cache ??= new FakeRedisCache();
            var configuration = config ?? new ConfigurationBuilder().Build();
            var sources = new List<IFeedCandidateSource>
            {
                new FollowingCandidateSource(db),
                new FreshCandidateSource(db, options),
                new TrendingCandidateSource(db, options, velocity ?? BuildVelocity()),
                new NearbyCandidateSource(db, options),
                new CategoryAffinityCandidateSource(db),
                new StoreAffinityCandidateSource(db),
                new CommerceIntentCandidateSource(db),
                new ExplorationCandidateSource(db)
            };
            var experiments = new ExperimentService(
                db, configuration, NullLogger<ExperimentService>.Instance);
            return new FeedAssemblyService(
                db, sources, new FeedEligibilityFilter(db), new FeedPersonalizationLoader(db),
                new FeedScorer(options), new FeedDiversityReranker(options), experiments,
                cache, new FeedCursorProtector(configuration, options), options,
                NullLogger<FeedAssemblyService>.Instance);
        }

        /// <summary>Unwraps a successful page (fails the test on cursor errors).</summary>
        private static async Task<FeedResponseDto> GetPage(FeedAssemblyService svc, FeedPageRequest req)
        {
            var result = await svc.GetPageAsync(req);
            Assert.Null(result.ErrorCode);
            return result.Page!;
        }

        /// <summary>
        /// World: stores A,B (followed-able, fashion), C (tech, trending), D..H
        /// (old "exploration" stores, gifts, old low-engagement reels), X
        /// (inactive), Y (pending verification). Products incl. out-of-stock.
        /// </summary>
        private static async Task<ApplicationDbContext> SeedWorld()
        {
            var db = TestDb.New();
            var now = DateTime.UtcNow;

            void AddStore(string id, string category, bool active = true, string verification = "approved")
                => db.Stores.Add(new Store
                {
                    Id = id, OwnerId = "seller_" + id, AccountId = "acc_" + id,
                    Name = "Store " + id, Slug = "store-" + id.ToLowerInvariant(),
                    Category = category, IsActive = active, VerificationStatus = verification,
                    CreatedAt = now.AddDays(-60)
                });

            AddStore("A", "fashion");
            AddStore("B", "fashion");
            AddStore("C", "tech");
            AddStore("X", "fashion", active: false);
            AddStore("Y", "fashion", verification: "pending");
            // Distinct categories, mirroring a real catalog — keeps the diversity
            // category cap from dead-ending the tiny test world.
            foreach (var (id, cat) in new[]
                     { ("D", "gifts"), ("E", "books"), ("F", "pets"), ("G", "sports"), ("H", "handmade") })
                AddStore(id, cat);

            void AddReel(string id, string storeId, int ageDays, int likes = 0, int views = 0)
                => db.Reels.Add(new Reel
                {
                    Id = id, StoreId = storeId, VideoUrl = $"https://cdn.example/{id}.mp4",
                    Caption = "reel " + id, LikesCount = likes, ViewsCount = views,
                    CreatedAt = now.AddDays(-ageDays)
                });

            // Fresh + followed store reels
            AddReel("rA1", "A", 1, likes: 5, views: 40);
            AddReel("rA2", "A", 2, likes: 3, views: 20);
            AddReel("rA3", "A", 3);
            AddReel("rB1", "B", 1, likes: 2, views: 15);
            AddReel("rB2", "B", 4);
            // Trending tech reel (also fresh) — dedup candidate
            AddReel("rC1", "C", 2, likes: 500, views: 9000);
            AddReel("rC2", "C", 5, likes: 100, views: 2000);
            // Ineligible stores' reels
            AddReel("rX1", "X", 1, likes: 900, views: 9999);
            AddReel("rY1", "Y", 1, likes: 900, views: 9999);
            // Old exploration reels (outside fresh/trending window = 14d)
            foreach (var (sid, i) in new[] { "D", "E", "F", "G", "H" }.Select((s, i) => (s, i)))
                AddReel($"r{sid}1", sid, 30 + i);

            void AddProduct(string id, string storeId, string category, int stock, bool active = true, int ageDays = 3)
                => db.Products.Add(new Product
                {
                    Id = id, StoreId = storeId, Name = "P" + id, Category = category,
                    Price = 10, Stock = stock, IsActive = active, CreatedAt = now.AddDays(-ageDays)
                });

            AddProduct("pA1", "A", "fashion", stock: 5);
            AddProduct("pB1", "B", "fashion", stock: 0);          // out of stock ⇒ ineligible
            AddProduct("pC1", "C", "tech", stock: 3, active: false); // inactive ⇒ ineligible
            AddProduct("pC2", "C", "tech", stock: 7);

            await db.SaveChangesAsync();
            return db;
        }

        /// <summary>Signed session cursor for (seed, account) on the test surface.</summary>
        internal static string FixedCursor(long seed, string accountId, int offset = 0,
            string surface = "home", string experimentId = "feed_ranking_v1:control") =>
            SharedProtector.Encode(new FeedCursorPayload(
                seed, offset, accountId, surface, experimentId,
                DateTimeOffset.UtcNow.ToUnixTimeSeconds()));

        private static FeedPageRequest Request(string accountId, long? seed = null,
            int limit = 20, string? cursor = null)
            => new()
            {
                AccountId = accountId, UserId = "u1", Surface = "home",
                Cursor = cursor ?? (seed.HasValue ? FixedCursor(seed.Value, accountId) : null),
                Limit = limit
            };

        // ---------------- Eligibility & integrity ----------------

        [Fact]
        public async Task Ineligible_content_never_served()
        {
            using var db = await SeedWorld();
            var svc = BuildService(db);

            var page = await GetPage(svc, Request("P1", 42, limit: 50));
            var ids = page.Items.Select(i => i.Id).ToHashSet();

            Assert.DoesNotContain("rX1", ids); // inactive store
            Assert.DoesNotContain("rY1", ids); // unapproved store
            Assert.DoesNotContain("pB1", ids); // out of stock
            Assert.DoesNotContain("pC1", ids); // inactive product
            Assert.DoesNotContain("X", ids);   // store card of inactive store
            Assert.DoesNotContain("Y", ids);
            Assert.NotEmpty(page.Items);
        }

        [Fact]
        public async Task Hidden_content_removed_for_that_account_only()
        {
            using var db = await SeedWorld();
            db.AccountContentFeedbacks.Add(new AccountContentFeedback
            {
                AccountId = "P1", ItemType = "reel", ItemId = "rC1", FeedbackType = "hidden"
            });
            await db.SaveChangesAsync();
            var svc = BuildService(db);

            var p1 = await GetPage(svc, Request("P1", 7, limit: 50));
            var p2 = await GetPage(svc, Request("P2", 7, limit: 50));

            Assert.DoesNotContain("rC1", p1.Items.Select(i => i.Id));
            Assert.Contains("rC1", p2.Items.Select(i => i.Id)); // isolation: P2 unaffected
        }

        [Fact]
        public async Task Reported_store_suppresses_all_its_content()
        {
            using var db = await SeedWorld();
            db.AccountContentFeedbacks.Add(new AccountContentFeedback
            {
                AccountId = "P1", ItemType = "store", ItemId = "C", FeedbackType = "reported"
            });
            await db.SaveChangesAsync();
            var svc = BuildService(db);

            var page = await GetPage(svc, Request("P1", 7, limit: 50));
            var ids = page.Items.Select(i => i.Id).ToHashSet();

            Assert.DoesNotContain("C", ids);
            Assert.DoesNotContain("rC1", ids);
            Assert.DoesNotContain("rC2", ids);
            Assert.DoesNotContain("pC2", ids);
        }

        // ---------------- Dedup & cursor ----------------

        [Fact]
        public async Task Same_entity_from_multiple_sources_appears_once()
        {
            using var db = await SeedWorld();
            // rC1 is fresh AND trending AND (for P1) followed-store content.
            db.StoreFollows.Add(new StoreFollow { UserId = "u1", FollowerAccountId = "P1", StoreId = "C" });
            await db.SaveChangesAsync();
            var svc = BuildService(db);

            var page = await GetPage(svc, Request("P1", 11, limit: 50));

            Assert.Equal(1, page.Items.Count(i => i.Id == "rC1"));
            Assert.Equal(page.Items.Count, page.Items.Select(i => $"{i.ItemType}:{i.Id}").Distinct().Count());
        }

        [Fact]
        public async Task Cursor_pages_are_stable_and_disjoint()
        {
            using var db = await SeedWorld();
            var cache = new FakeRedisCache();
            var svc = BuildService(db, cache);

            var page1 = await GetPage(svc, Request("P1", 99, limit: 5));
            Assert.True(page1.HasMore);
            Assert.NotNull(page1.NextCursor);

            var page2 = await GetPage(svc, Request("P1", cursor: page1.NextCursor, limit: 5));

            var ids1 = page1.Items.Select(i => i.Id).ToHashSet();
            Assert.DoesNotContain(page2.Items, i => ids1.Contains(i.Id)); // disjoint

            // Same session re-request returns the same slice (assembly cache).
            var page1Again = await GetPage(svc, Request("P1", 99, limit: 5));
            Assert.Equal(page1.Items.Select(i => i.Id), page1Again.Items.Select(i => i.Id));
        }

        [Fact]
        public async Task Ranking_is_deterministic_for_same_seed_and_data()
        {
            using var db = await SeedWorld();
            // Two services with SEPARATE caches ⇒ two full assemblies.
            var a = await GetPage(BuildService(db, new FakeRedisCache()), Request("P1", 1234, limit: 30));
            var b = await GetPage(BuildService(db, new FakeRedisCache()), Request("P1", 1234, limit: 30));

            Assert.Equal(a.Items.Select(i => i.Id), b.Items.Select(i => i.Id));
            Assert.Equal(a.Items.Select(i => i.ReasonCode), b.Items.Select(i => i.ReasonCode));
        }

        [Fact]
        public void Cursor_roundtrip_and_garbage_rejection()
        {
            var now = DateTime.UtcNow;
            Assert.Equal(FeedCursorStatus.None,
                SharedProtector.Validate(null, "P1", "home", "e:c", now, out _));
            Assert.Equal(FeedCursorStatus.Invalid,
                SharedProtector.Validate("not-a-cursor!!!", "P1", "home", "e:c", now, out _));

            var cursor = FixedCursor(5, "P1", offset: 40);
            Assert.Equal(FeedCursorStatus.Valid,
                SharedProtector.Validate(cursor, "P1", "home", "feed_ranking_v1:control", now, out var payload));
            Assert.Equal(5, payload.Seed);
            Assert.Equal(40, payload.Offset);
        }

        // ---------------- Personalization & isolation ----------------

        [Fact]
        public async Task Followed_store_content_ranks_higher_for_follower_only()
        {
            using var db = await SeedWorld();
            db.StoreFollows.Add(new StoreFollow { UserId = "u1", FollowerAccountId = "P1", StoreId = "A" });
            await db.SaveChangesAsync();
            var svc = BuildService(db);

            var p1 = await GetPage(svc, Request("P1", 5, limit: 50));
            var p2 = await GetPage(svc, Request("P2", 5, limit: 50));

            var p1FirstA = p1.Items.FindIndex(i => i.Reel?.StoreId == "A");
            Assert.True(p1FirstA >= 0);
            Assert.True(p1FirstA <= 2, $"followed store should rank near top, was {p1FirstA}");
            Assert.Contains(p1.Items, i => i.ReasonCode == "FOLLOWING" || i.ReasonCode == "NEW_FROM_FOLLOWED_STORE");
            // P2 never sees a FOLLOWING reason — its personalization is independent.
            Assert.DoesNotContain(p2.Items, i => i.ReasonCode == "FOLLOWING" || i.ReasonCode == "NEW_FROM_FOLLOWED_STORE");
        }

        [Fact]
        public async Task Assembly_cache_keys_are_account_scoped()
        {
            using var db = await SeedWorld();
            var cache = new FakeRedisCache();
            var svc = BuildService(db, cache);

            await GetPage(svc, Request("P1", 77));
            await GetPage(svc, Request("B", 77));

            var feedKeys = cache.Store.Keys.Where(k => k.StartsWith("feed:asm:")).ToList();
            Assert.Contains(feedKeys, k => k.Contains(":P1:"));
            Assert.Contains(feedKeys, k => k.Contains(":B:"));
            // Same seed, different account ⇒ different cache entries, no sharing.
            Assert.Equal(2, feedKeys.Count);
        }

        // ---------------- Diversity & exploration ----------------

        private static async Task<ApplicationDbContext> SeedStoreHeavyWorld()
        {
            var db = await SeedWorld();
            var now = DateTime.UtcNow;
            // Store A floods with 10 more fresh reels.
            for (var i = 10; i < 20; i++)
                db.Reels.Add(new Reel
                {
                    Id = $"rA{i}", StoreId = "A", VideoUrl = $"https://cdn.example/rA{i}.mp4",
                    LikesCount = 50 - i, ViewsCount = 500, CreatedAt = now.AddHours(-i)
                });
            await db.SaveChangesAsync();
            return db;
        }

        [Fact]
        public async Task Diversity_caps_same_store_in_window_and_blocks_adjacency()
        {
            using var db = await SeedStoreHeavyWorld();
            var svc = BuildService(db);
            var options = new FeedDiversityOptions(); // defaults under test

            // limit 20: enough non-A candidates exist that the caps are satisfiable
            // without constraint relaxation (relaxation semantics are documented).
            var page = await GetPage(svc, Request("P1", 3, limit: 20));
            var storeSequence = page.Items
                .Select(i => i.Reel?.StoreId ?? i.Product?.StoreId ?? i.Store?.Id)
                .ToList();

            for (var i = 1; i < storeSequence.Count; i++)
                Assert.False(storeSequence[i] != null && storeSequence[i] == storeSequence[i - 1],
                    $"same store back-to-back at {i}");

            for (var start = 0; start + options.WindowSize <= storeSequence.Count; start++)
            {
                var window = storeSequence.Skip(start).Take(options.WindowSize);
                var maxPerStore = window.Where(s => s != null).GroupBy(s => s)
                    .Select(g => g.Count()).DefaultIfEmpty(0).Max();
                Assert.True(maxPerStore <= options.MaxPerStoreInWindow,
                    $"store cap exceeded in window at {start}: {maxPerStore}");
            }
        }

        [Fact]
        public async Task Exploration_share_is_preserved()
        {
            using var db = await SeedWorld();
            var svc = BuildService(db);

            var page = await GetPage(svc, Request("P1", 21, limit: 20));
            var exploration = page.Items.Count(i => i.CandidateSource == "exploration");

            // 10% default ⇒ at least ⌊20×0.10⌋ exploration items when candidates exist.
            Assert.True(exploration >= 2, $"expected ≥2 exploration items, got {exploration}");
        }

        [Fact]
        public async Task Disabled_source_stops_contributing()
        {
            using var db = await SeedWorld();
            var options = new FeedOptions();
            options.Sources["exploration"] = new FeedSourceOptions { Enabled = false };
            var svc = BuildService(db, feedOptions: options);

            var page = await GetPage(svc, Request("P1", 21, limit: 50));
            Assert.DoesNotContain(page.Items, i => i.CandidateSource == "exploration");
        }

        // ---------------- Response contract safety ----------------

        [Fact]
        public async Task Feed_response_contains_no_sensitive_fields()
        {
            using var db = await SeedWorld();
            db.Stores.First(s => s.Id == "A").Iban = "JO94CBJO0010000000000131000302";
            await db.SaveChangesAsync();
            var svc = BuildService(db);

            var page = await GetPage(svc, Request("P1", 13, limit: 50));
            var json = JsonSerializer.Serialize(page, new JsonSerializerOptions
            {
                PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower
            }).ToLowerInvariant();

            foreach (var forbidden in new[]
                     { "password", "fcm", "iban", "jwt", "secret", "email", "phone", "owner_id", "user_id" })
                Assert.DoesNotContain(forbidden, json);
        }

        // ---------------- Experiments ----------------

        [Fact]
        public void Experiment_bucketing_is_deterministic_and_account_based()
        {
            var b1 = ExperimentService.ComputeBucket("P1", "feed_ranking_v1");
            var b2 = ExperimentService.ComputeBucket("P1", "feed_ranking_v1");
            var b3 = ExperimentService.ComputeBucket("P2", "feed_ranking_v1");
            Assert.Equal(b1, b2);
            Assert.InRange(b1, 0, 99);
            Assert.InRange(b3, 0, 99);
        }

        [Fact]
        public async Task Experiment_disabled_means_control_and_no_exposure_row()
        {
            using var db = TestDb.New();
            var svc = new ExperimentService(db, new ConfigurationBuilder().Build(),
                NullLogger<ExperimentService>.Instance);

            var variant = await svc.GetVariantAsync("P1", "feed_ranking_v1");

            Assert.Equal("control", variant.Variant);
            Assert.False(variant.Enabled);
            Assert.Equal(0, await db.ExperimentAssignments.CountAsync());
        }

        [Fact]
        public async Task Experiment_enabled_records_one_exposure_and_is_stable()
        {
            using var db = TestDb.New();
            var config = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Experiments:feed_ranking_v1:Enabled"] = "true",
                ["Experiments:feed_ranking_v1:TreatmentPercent"] = "50"
            }).Build();
            var svc = new ExperimentService(db, config, NullLogger<ExperimentService>.Instance);

            var v1 = await svc.GetVariantAsync("P1", "feed_ranking_v1");
            var v2 = await svc.GetVariantAsync("P1", "feed_ranking_v1");

            Assert.Equal(v1.Variant, v2.Variant);
            Assert.Equal(1, await db.ExperimentAssignments.CountAsync());
            var row = await db.ExperimentAssignments.SingleAsync();
            Assert.Equal("P1", row.AccountId);
            Assert.Equal(v1.Variant, row.Variant);
        }

        // ---------------- Events ingest ----------------

        private static EventsController Events(ApplicationDbContext db, IAccountContext ctx)
            => new(db, ctx, BuildVelocity(), NullLogger<EventsController>.Instance);

        private static ClientEventDto Impression(string eventId, string itemId = "rA1")
            => new()
            {
                EventId = eventId, EventType = "item_impression", Surface = "home",
                ItemId = itemId, ItemType = "reel", Position = 0,
                CandidateSource = "following", ReasonCode = "FOLLOWING"
            };

        [Fact]
        public async Task Events_are_idempotent_per_account()
        {
            using var db = await SeedWorld();
            var ctrl = Events(db, Ctx("u1", "P1"));

            var first = Assert.IsType<OkObjectResult>(await ctrl.IngestBatch(
                new EventsBatchDto { Events = new List<ClientEventDto> { Impression("e1"), Impression("e1") } },
                default));
            var r1 = (EventsIngestResponseDto)first.Value!;
            Assert.Equal(1, r1.Accepted);
            Assert.Equal(1, r1.Duplicates);

            var second = Assert.IsType<OkObjectResult>(await ctrl.IngestBatch(
                new EventsBatchDto { Events = new List<ClientEventDto> { Impression("e1") } }, default));
            var r2 = (EventsIngestResponseDto)second.Value!;
            Assert.Equal(0, r2.Accepted);
            Assert.Equal(1, r2.Duplicates);

            Assert.Equal(1, await db.FeedInteractionEvents.CountAsync());

            // Same event id under ANOTHER account is a separate fact.
            var other = Assert.IsType<OkObjectResult>(await Events(db, Ctx("u1", "P2")).IngestBatch(
                new EventsBatchDto { Events = new List<ClientEventDto> { Impression("e1") } }, default));
            Assert.Equal(1, ((EventsIngestResponseDto)other.Value!).Accepted);
        }

        [Fact]
        public async Task Event_identity_comes_from_context_not_payload()
        {
            using var db = await SeedWorld();
            await Events(db, Ctx("u9", "B", "business")).IngestBatch(
                new EventsBatchDto { Events = new List<ClientEventDto> { Impression("e2") } }, default);

            var row = await db.FeedInteractionEvents.SingleAsync();
            Assert.Equal("u9", row.UserId);
            Assert.Equal("B", row.AccountId);
        }

        [Fact]
        public async Task Unknown_event_type_is_rejected()
        {
            using var db = await SeedWorld();
            var res = Assert.IsType<OkObjectResult>(await Events(db, Ctx("u1", "P1")).IngestBatch(
                new EventsBatchDto
                {
                    Events = new List<ClientEventDto>
                    {
                        new() { EventId = "e3", EventType = "totally_made_up" },
                        Impression("e4")
                    }
                }, default));
            var body = (EventsIngestResponseDto)res.Value!;
            Assert.Equal(1, body.Accepted);
            Assert.Equal(1, body.Rejected);
        }

        [Fact]
        public async Task Oversized_batch_is_rejected()
        {
            using var db = await SeedWorld();
            var events = Enumerable.Range(0, 101).Select(i => Impression($"e{i}")).ToList();
            var res = await Events(db, Ctx("u1", "P1")).IngestBatch(new EventsBatchDto { Events = events }, default);
            Assert.Equal(400, (res as ObjectResult)?.StatusCode);
        }

        [Fact]
        public async Task Content_hidden_event_gates_the_next_feed_page()
        {
            using var db = await SeedWorld();
            await Events(db, Ctx("u1", "P1")).IngestBatch(new EventsBatchDto
            {
                Events = new List<ClientEventDto>
                {
                    new()
                    {
                        EventId = "hide1", EventType = "content_hidden",
                        ItemId = "rC1", ItemType = "reel", Surface = "home"
                    }
                }
            }, default);

            Assert.True(await db.AccountContentFeedbacks.AnyAsync(f =>
                f.AccountId == "P1" && f.ItemId == "rC1" && f.FeedbackType == "hidden"));

            var page = await GetPage(BuildService(db), Request("P1", 31, limit: 50));
            Assert.DoesNotContain("rC1", page.Items.Select(i => i.Id));
        }

        [Fact]
        public async Task Feed_request_is_logged_for_measurement()
        {
            using var db = await SeedWorld();
            var svc = BuildService(db);

            var page = await GetPage(svc, Request("P1", 51, limit: 10));

            var log = await db.FeedRequestLogs.SingleAsync();
            Assert.Equal(page.FeedRequestId, log.Id);
            Assert.Equal("P1", log.AccountId);
            Assert.Equal("home", log.Surface);
            Assert.Equal(page.Items.Count, log.ReturnedCount);
            Assert.True(log.CandidateCount >= log.EligibleCount);
            Assert.True(log.EligibleCount >= log.ReturnedCount);
        }
    }
}
