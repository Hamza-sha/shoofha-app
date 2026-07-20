using System;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Feed;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Controllers;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>SD2A surface policies + the real /reels legacy-contract endpoints.</summary>
    public class FeedSurfaceAndReelsTests
    {
        private static readonly AccountPermissionResolver Perms = new();

        private static AccountContext Ctx(string userId, string accountId, string type = "personal", string role = "owner")
        {
            var c = new AccountContext();
            c.Populate(userId, accountId, type, role, "active", Perms.ForRole(role));
            return c;
        }

        private static async Task<ApplicationDbContext> SeedWorld()
        {
            var db = TestDb.New();
            var now = DateTime.UtcNow;
            foreach (var (id, cat) in new[] { ("A", "fashion"), ("B", "tech"), ("C", "gifts") })
                db.Stores.Add(new Store
                {
                    Id = id, OwnerId = "seller_" + id, AccountId = "acc_" + id,
                    Name = "Store " + id, Slug = "store-" + id.ToLowerInvariant(), Category = cat,
                    IsActive = true, VerificationStatus = "approved", CreatedAt = now.AddDays(-30)
                });
            for (var i = 0; i < 4; i++)
            {
                db.Reels.Add(new Reel { Id = $"rA{i}", StoreId = "A", VideoUrl = $"https://cdn.example/rA{i}.mp4", Caption = $"صيف A {i}", CreatedAt = now.AddHours(-i) });
                db.Reels.Add(new Reel { Id = $"rB{i}", StoreId = "B", VideoUrl = $"https://cdn.example/rB{i}.mp4", Caption = $"tech B {i}", LikesCount = 10 * i, CreatedAt = now.AddHours(-i - 1) });
            }
            db.Products.Add(new Product { Id = "pA1", StoreId = "A", Name = "Shirt", Category = "fashion", Price = 10, Stock = 4, IsActive = true, CreatedAt = now.AddDays(-1) });
            db.Products.Add(new Product { Id = "pB1", StoreId = "B", Name = "Mouse", Category = "tech", Price = 20, Stock = 6, IsActive = true, CreatedAt = now.AddDays(-2) });
            await db.SaveChangesAsync();
            return db;
        }

        private static FeedPageRequest Request(string accountId, string surface, int limit = 30)
            => new() { AccountId = accountId, UserId = "u1", Surface = surface, Limit = limit };

        // ---------------- Surface policies ----------------

        [Fact]
        public async Task Home_following_surface_serves_only_followed_store_content()
        {
            using var db = await SeedWorld();
            db.StoreFollows.Add(new StoreFollow { UserId = "u1", FollowerAccountId = "P1", StoreId = "A" });
            await db.SaveChangesAsync();
            var svc = FeedDiscoveryTests.BuildService(db);

            var p1 = (await svc.GetPageAsync(Request("P1", "home_following"))).Page!;
            Assert.NotEmpty(p1.Items);
            Assert.All(p1.Items, i => Assert.Equal("following", i.CandidateSource));
            Assert.All(p1.Items, i => Assert.Equal("A",
                i.Reel?.StoreId ?? i.Product?.StoreId ?? i.Store?.Id));

            // No follows ⇒ a STRICT following surface is empty, never backfilled.
            var p2 = (await svc.GetPageAsync(Request("P2", "home_following"))).Page!;
            Assert.Empty(p2.Items);
            Assert.False(p2.HasMore);
        }

        [Fact]
        public async Task Explore_surface_never_uses_the_following_source()
        {
            using var db = await SeedWorld();
            db.StoreFollows.Add(new StoreFollow { UserId = "u1", FollowerAccountId = "P1", StoreId = "A" });
            await db.SaveChangesAsync();
            var svc = FeedDiscoveryTests.BuildService(db);

            var page = (await svc.GetPageAsync(Request("P1", "explore"))).Page!;
            Assert.NotEmpty(page.Items);
            Assert.DoesNotContain(page.Items, i => i.CandidateSource == "following");
        }

        [Fact]
        public async Task Products_surface_returns_products_only()
        {
            using var db = await SeedWorld();
            // Give P1 commerce intent so the intent/affinity sources have signal.
            db.CartItems.Add(new CartItem { UserId = "u1", AccountId = "P1", ProductId = "pA1" });
            await db.SaveChangesAsync();
            var svc = FeedDiscoveryTests.BuildService(db);

            var page = (await svc.GetPageAsync(new FeedPageRequest
            {
                AccountId = "P1", UserId = "u1", Surface = "products",
                ContentTypes = new System.Collections.Generic.HashSet<string> { FeedItemTypes.Product }
            })).Page!;

            Assert.NotEmpty(page.Items);
            Assert.All(page.Items, i => Assert.Equal(FeedItemTypes.Product, i.ItemType));
        }

        // ---------------- Real /reels endpoints (legacy contract) ----------------

        [Fact]
        public async Task Reels_list_keeps_legacy_contract_keys_and_filters()
        {
            using var db = await SeedWorld();
            var ctrl = new ReelsController(db, Ctx("u1", "P1"));

            var res = Assert.IsType<OkObjectResult>(
                await ctrl.ListReels(page: 1, perPage: 3, category: "tech"));
            var json = System.Text.Json.JsonSerializer.Serialize(res.Value,
                new System.Text.Json.JsonSerializerOptions
                {
                    PropertyNamingPolicy = System.Text.Json.JsonNamingPolicy.SnakeCaseLower
                });
            using var doc = System.Text.Json.JsonDocument.Parse(json);
            var root = doc.RootElement;

            Assert.Equal(4, root.GetProperty("total").GetInt32());
            Assert.Equal(1, root.GetProperty("page").GetInt32());
            Assert.Equal(3, root.GetProperty("per_page").GetInt32());
            var reels = root.GetProperty("reels").EnumerateArray().ToList();
            Assert.Equal(3, reels.Count);
            Assert.All(reels, r => Assert.Equal("B", r.GetProperty("store_id").GetString()));
            Assert.All(reels, r => Assert.False(string.IsNullOrEmpty(r.GetProperty("video_url").GetString())));
        }

        [Fact]
        public async Task Reels_search_is_literal_text_match()
        {
            using var db = await SeedWorld();
            var ctrl = new ReelsController(db, Ctx("u1", "P1"));

            var res = Assert.IsType<OkObjectResult>(
                await ctrl.ListReels(search: "صيف"));
            var json = System.Text.Json.JsonSerializer.Serialize(res.Value);
            using var doc = System.Text.Json.JsonDocument.Parse(json);
            Assert.Equal(4, doc.RootElement.GetProperty("total").GetInt32()); // A captions only
        }

        [Fact]
        public async Task Create_reel_requires_business_account_with_store()
        {
            using var db = await SeedWorld();

            // Personal account → rejected.
            var personal = new ReelsController(db, Ctx("u1", "P1"));
            var denied = await personal.CreateReel(
                new ReelsController.CreateReelDto { Title = "x", VideoUrl = "https://v/x.mp4" }, default);
            Assert.Equal(403, (denied as ObjectResult)?.StatusCode);

            // Business account owning store A → created for store A.
            var business = new ReelsController(db, Ctx("seller_A", "acc_A", "business"));
            var created = await business.CreateReel(
                new ReelsController.CreateReelDto { Title = "جديد", VideoUrl = "https://v/new.mp4" }, default);
            Assert.Equal(201, (created as ObjectResult)?.StatusCode);
            Assert.True(await db.Reels.AnyAsync(r => r.StoreId == "A" && r.Caption == "جديد"));
        }

        [Fact]
        public async Task Like_toggles_and_save_is_account_scoped()
        {
            using var db = await SeedWorld();

            var p1 = new ReelsController(db, Ctx("u1", "P1"));
            Assert.IsType<OkObjectResult>(await p1.ToggleLike("rA0", default));
            Assert.Equal(1, (await db.Reels.SingleAsync(r => r.Id == "rA0")).LikesCount);
            Assert.IsType<OkObjectResult>(await p1.ToggleLike("rA0", default));
            Assert.Equal(0, (await db.Reels.SingleAsync(r => r.Id == "rA0")).LikesCount);

            await p1.ToggleSave("rA0", default);
            Assert.True(await db.AccountSavedContents.AnyAsync(
                s => s.AccountId == "P1" && s.ContentType == "reel" && s.ContentId == "rA0"));
            Assert.False(await db.AccountSavedContents.AnyAsync(s => s.AccountId == "P2"));

            // Same user acting as P2 saves independently.
            var p2 = new ReelsController(db, Ctx("u1", "P2"));
            await p2.ToggleSave("rA0", default);
            Assert.Equal(2, await db.AccountSavedContents.CountAsync(s => s.ContentId == "rA0"));
        }

        [Fact]
        public async Task View_increments_counter_and_missing_reel_404s()
        {
            using var db = await SeedWorld();
            var ctrl = new ReelsController(db, Ctx("u1", "P1"));

            Assert.IsType<OkObjectResult>(await ctrl.RecordView("rA0"));
            Assert.Equal(1, (await db.Reels.SingleAsync(r => r.Id == "rA0")).ViewsCount);
            Assert.Equal(404, (await ctrl.RecordView("missing") as ObjectResult)?.StatusCode);
        }
    }
}
