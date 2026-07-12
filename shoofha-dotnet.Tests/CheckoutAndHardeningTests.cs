using System.Threading.Tasks;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Controllers;
using Xunit;

namespace Shoofha.Tests
{
    public class CheckoutAndHardeningTests
    {
        private static readonly AccountPermissionResolver Perms = new();

        private static AccountContext Ctx(string userId, string accountId, string type = "personal", string role = "owner")
        {
            var c = new AccountContext();
            c.Populate(userId, accountId, type, role, "active", Perms.ForRole(role));
            return c;
        }

        private static int StatusOf(IActionResult r) =>
            (r as ObjectResult)?.StatusCode ?? (r as StatusCodeResult)?.StatusCode ?? 200;

        private static async Task<ApplicationDbContext> SeedCart(string accountId)
        {
            var db = TestDb.New();
            db.Accounts.Add(new Account { Id = accountId, Username = "u", NormalizedUsername = "u", DisplayName = "Buyer", AccountType = "personal", Status = "active" });
            db.Stores.Add(new Store { Id = "s1", AccountId = "accStore", OwnerId = "seller", Name = "Shop", Slug = "shop", Category = "fashion" });
            db.Products.Add(new Product { Id = "p1", StoreId = "s1", Name = "Shirt", Category = "tops", Price = 10, Stock = 50, IsActive = true });
            db.CartItems.Add(new CartItem { AccountId = accountId, UserId = "u1", ProductId = "p1", Quantity = 2 });
            await db.SaveChangesAsync();
            return db;
        }

        private static CheckoutController Checkout(ApplicationDbContext db, IAccountContext ctx) =>
            new(db, ctx, new ConfigurationBuilder().Build());

        [Fact]
        public async Task Checkout_completion_is_idempotent()
        {
            using var db = await SeedCart("P1");
            var create = Assert.IsType<ObjectResult>(await Checkout(db, Ctx("u1", "P1")).CreateSession());
            var sid = ((CheckoutSessionResponseDto)create.Value!).Id;

            var first = await Checkout(db, Ctx("u1", "P1")).Complete(sid, new CompleteCheckoutRequestDto { IdempotencyKey = "key-1", PaymentMethod = "cod" });
            Assert.Equal(200, StatusOf(first));
            // Cart was cleared → re-completing with the same key returns the same result, no new order.
            var second = await Checkout(db, Ctx("u1", "P1")).Complete(sid, new CompleteCheckoutRequestDto { IdempotencyKey = "key-1", PaymentMethod = "cod" });
            Assert.Equal(200, StatusOf(second));

            Assert.Equal(1, await db.Orders.CountAsync()); // exactly one order
        }

        [Fact]
        public async Task Checkout_session_cannot_be_completed_by_another_account()
        {
            using var db = await SeedCart("P1");
            var create = Assert.IsType<ObjectResult>(await Checkout(db, Ctx("u1", "P1")).CreateSession());
            var sid = ((CheckoutSessionResponseDto)create.Value!).Id;

            // Same user, different account.
            var res = await Checkout(db, Ctx("u1", "P2")).Complete(sid, new CompleteCheckoutRequestDto { IdempotencyKey = "k", PaymentMethod = "cod" });
            Assert.Equal(403, StatusOf(res));
            Assert.Equal(0, await db.Orders.CountAsync());
        }

        [Fact]
        public async Task Checkout_creates_order_with_server_totals()
        {
            using var db = await SeedCart("P1");
            var create = Assert.IsType<ObjectResult>(await Checkout(db, Ctx("u1", "P1")).CreateSession());
            var dto = (CheckoutSessionResponseDto)create.Value!;
            Assert.Equal(20, dto.Subtotal);          // 10 * 2
            Assert.True(dto.DeliveryFee > 0);         // server-authoritative
            Assert.Equal(dto.Subtotal + dto.DeliveryFee, dto.Total);

            await Checkout(db, Ctx("u1", "P1")).Complete(dto.Id, new CompleteCheckoutRequestDto { IdempotencyKey = "k", PaymentMethod = "cod" });
            var order = await db.Orders.FirstAsync();
            Assert.Equal(20, order.Subtotal);
            Assert.Equal(order.Subtotal + order.DeliveryFee, order.Total);
        }

        [Fact]
        public async Task Empty_cart_cannot_start_checkout()
        {
            using var db = TestDb.New();
            db.Accounts.Add(new Account { Id = "P1", Username = "u", NormalizedUsername = "u", DisplayName = "B", AccountType = "personal", Status = "active" });
            await db.SaveChangesAsync();
            var res = await Checkout(db, Ctx("u1", "P1")).CreateSession();
            Assert.Equal(400, StatusOf(res));
        }

        // ---- A4: idempotent follow ----
        [Fact]
        public async Task Follow_put_and_delete_are_idempotent()
        {
            using var db = TestDb.New();
            db.Stores.Add(new Store { Id = "s1", AccountId = "a", OwnerId = "o", Name = "S", Slug = "s", Category = "fashion" });
            await db.SaveChangesAsync();

            StoresController Ctrl() => new(db, new FakeRedisCache(), new FakeStorage(), Ctx("u1", "P1"));
            await Ctrl().PutFollow("s1");
            await Ctrl().PutFollow("s1"); // still followed, no duplicate
            Assert.Equal(1, await db.StoreFollows.CountAsync(f => f.FollowerAccountId == "P1" && f.StoreId == "s1"));

            await Ctrl().UnfollowStore("s1");
            await Ctrl().UnfollowStore("s1"); // still unfollowed
            Assert.Equal(0, await db.StoreFollows.CountAsync(f => f.FollowerAccountId == "P1" && f.StoreId == "s1"));
        }
    }
}
