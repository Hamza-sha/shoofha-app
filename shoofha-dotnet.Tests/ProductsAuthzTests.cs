using System.Threading.Tasks;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Controllers;
using Xunit;

namespace Shoofha.Tests
{
    public class ProductsAuthzTests
    {
        private static readonly AccountPermissionResolver Perms = new();

        private static AccountContext Ctx(string userId, string accountId, string type, string role)
        {
            var ctx = new AccountContext();
            ctx.Populate(userId, accountId, type, role, "active", Perms.ForRole(role));
            return ctx;
        }

        private static ProductsController Build(ApplicationDbContext db, IAccountContext ctx) =>
            new(db, new FakeRedisCache(), new FakeFashionDna(), ctx);

        private static int StatusOf(IActionResult r) =>
            (r as ObjectResult)?.StatusCode ?? (r as StatusCodeResult)?.StatusCode ?? 200;

        // Business account "accB" owns store "s1".
        private static async Task<ApplicationDbContext> SeedStore()
        {
            var db = TestDb.New();
            db.Accounts.Add(new Account { Id = "accB", Username = "shop", NormalizedUsername = "shop", DisplayName = "Shop", AccountType = "business", Status = "active" });
            db.Stores.Add(new Store { Id = "s1", AccountId = "accB", OwnerId = "u1", Name = "Shop", Slug = "shop", Category = "fashion" });
            await db.SaveChangesAsync();
            return db;
        }

        [Fact]
        public async Task Create_product_succeeds_for_matching_business_account()
        {
            using var db = await SeedStore();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"));
            var res = await ctrl.CreateProduct(new ProductCreateDto { Name = "Shirt", Category = "tops", Price = 10, Stock = 5 });
            var dto = Assert.IsType<ProductResponseDto>(Assert.IsType<ObjectResult>(res).Value);
            Assert.Equal("s1", dto.StoreId);
        }

        [Fact]
        public async Task Create_product_under_personal_account_denied()
        {
            using var db = await SeedStore();
            var ctrl = Build(db, Ctx("u1", "accP", "personal", "owner"));
            var res = await ctrl.CreateProduct(new ProductCreateDto { Name = "Shirt", Category = "tops", Price = 10 });
            Assert.Equal(403, StatusOf(res));
        }

        [Fact]
        public async Task Create_product_for_foreign_store_id_denied()
        {
            using var db = await SeedStore();
            // Acting under a different business account that has no store.
            var ctrl = Build(db, Ctx("u2", "accOther", "business", "owner"));
            var res = await ctrl.CreateProduct(new ProductCreateDto { Name = "X", Category = "tops", Price = 1, StoreId = "s1" });
            // No store for accOther → STORE_NOT_FOUND (cannot target s1).
            Assert.Equal(404, StatusOf(res));
        }

        [Fact]
        public async Task Update_product_of_foreign_account_denied()
        {
            using var db = await SeedStore();
            db.Products.Add(new Product { Id = "p1", StoreId = "s1", Name = "P", Category = "tops", Price = 5 });
            await db.SaveChangesAsync();

            var ctrl = Build(db, Ctx("u2", "accOther", "business", "owner"));
            var res = await ctrl.UpdateProduct("p1", new ProductUpdateDto { Name = "hacked", Category = "tops", Price = 1, Stock = 0, IsActive = true });
            Assert.Equal(403, StatusOf(res));
        }

        [Fact]
        public async Task Staff_cannot_delete_product()
        {
            using var db = await SeedStore();
            db.Products.Add(new Product { Id = "p1", StoreId = "s1", Name = "P", Category = "tops", Price = 5 });
            await db.SaveChangesAsync();

            var ctrl = Build(db, Ctx("u1", "accB", "business", "staff"));
            var res = await ctrl.DeleteProduct("p1");
            Assert.Equal(403, StatusOf(res)); // staff lacks products.delete
        }

        [Fact]
        public async Task Manager_can_delete_product()
        {
            using var db = await SeedStore();
            db.Products.Add(new Product { Id = "p1", StoreId = "s1", Name = "P", Category = "tops", Price = 5 });
            await db.SaveChangesAsync();

            var ctrl = Build(db, Ctx("u1", "accB", "business", "manager"));
            var res = await ctrl.DeleteProduct("p1");
            Assert.Equal(204, StatusOf(res));
            Assert.False((await db.Products.FindAsync("p1"))!.IsActive);
        }
    }

    /// <summary>Fake fashion-DNA service (no ranking needed for authz tests).</summary>
    public class FakeFashionDna : IFashionDnaService
    {
        public Task<ProductDnaMatchDto> CalculateProductMatchAsync(string userId, string productId)
            => Task.FromResult(new ProductDnaMatchDto { DnaMatchScore = 50 });
        public Task<StoreDnaMatchDto> CalculateStoreMatchAsync(string userId, string storeId)
            => Task.FromResult(new StoreDnaMatchDto { DnaMatchScore = 50 });
        public Task<System.Collections.Generic.List<ProductResponseDto>> RankProductsByDnaAsync(string userId, System.Collections.Generic.List<ProductResponseDto> products)
            => Task.FromResult(products);
        public Task<System.Collections.Generic.List<StoreResponseDto>> RankStoresByDnaAsync(string userId, System.Collections.Generic.List<StoreResponseDto> stores)
            => Task.FromResult(stores);
        public Task InvalidateUserFeedCacheAsync(string userId) => Task.CompletedTask;
    }
}
