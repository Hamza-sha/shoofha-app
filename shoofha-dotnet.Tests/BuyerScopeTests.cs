using System.Threading.Tasks;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Controllers;
using Xunit;

namespace Shoofha.Tests
{
    public class BuyerScopeTests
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

        private static async Task<ApplicationDbContext> SeedProduct()
        {
            var db = TestDb.New();
            db.Stores.Add(new Store { Id = "s1", AccountId = "accStore", OwnerId = "seller", Name = "Shop", Slug = "shop", Category = "fashion" });
            db.Products.Add(new Product { Id = "p1", StoreId = "s1", Name = "Shirt", Category = "tops", Price = 10, Stock = 50, IsActive = true });
            db.Products.Add(new Product { Id = "p2", StoreId = "s1", Name = "Pants", Category = "bottoms", Price = 20, Stock = 50, IsActive = true });
            await db.SaveChangesAsync();
            return db;
        }

        // ---------------- Cart ----------------
        [Fact]
        public async Task Carts_are_independent_per_account_for_same_user()
        {
            using var db = await SeedProduct();

            var cartP1 = new CartController(db, Ctx("u1", "P1"));
            await cartP1.AddToCart(new CartItemAddDto { ProductId = "p1", Quantity = 2 });

            // Same user, different account → empty cart.
            var cartP2 = new CartController(db, Ctx("u1", "P2"));
            var p2 = Assert.IsType<OkObjectResult>(await cartP2.GetCart());
            Assert.Empty(((CartResponseDto)p2.Value!).Items);

            // P1 still has its item.
            var p1 = Assert.IsType<OkObjectResult>(await new CartController(db, Ctx("u1", "P1")).GetCart());
            Assert.Single(((CartResponseDto)p1.Value!).Items);
        }

        [Fact]
        public async Task Cart_item_from_another_account_cannot_be_updated()
        {
            using var db = await SeedProduct();
            var add = Assert.IsType<ObjectResult>(await new CartController(db, Ctx("u1", "P1")).AddToCart(new CartItemAddDto { ProductId = "p1", Quantity = 1 }));
            var itemId = ((CartItemResponseDto)add.Value!).Id;

            var res = await new CartController(db, Ctx("u2", "P2")).UpdateCartItem(itemId, new CartItemUpdateDto { Quantity = 5 });
            Assert.Equal(404, StatusOf(res)); // not visible to another account
        }

        [Fact]
        public async Task Viewer_cannot_edit_cart()
        {
            using var db = await SeedProduct();
            var ctrl = new CartController(db, Ctx("u1", "B", "business", "viewer"));
            var res = await ctrl.AddToCart(new CartItemAddDto { ProductId = "p1", Quantity = 1 });
            Assert.Equal(403, StatusOf(res));
        }

        // ---------------- Follows ----------------
        [Fact]
        public async Task Follow_state_is_independent_per_account()
        {
            using var db = await SeedProduct();
            var stores = new StoresController(db, new FakeRedisCache(), new FakeStorage(), Ctx("u1", "P1"));
            await stores.FollowStore("s1");

            Assert.True(await db.StoreFollows.AnyAsync(f => f.FollowerAccountId == "P1" && f.StoreId == "s1"));
            Assert.False(await db.StoreFollows.AnyAsync(f => f.FollowerAccountId == "P2" && f.StoreId == "s1"));

            // Duplicate follow toggles off (idempotent independent state).
            await new StoresController(db, new FakeRedisCache(), new FakeStorage(), Ctx("u1", "P1")).FollowStore("s1");
            Assert.False(await db.StoreFollows.AnyAsync(f => f.FollowerAccountId == "P1" && f.StoreId == "s1"));
        }

        // ---------------- Saved ----------------
        [Fact]
        public async Task Saved_products_are_independent_and_dedup()
        {
            using var db = await SeedProduct();
            await new SavedController(db, Ctx("u1", "P1")).SaveProduct("p1");
            await new SavedController(db, Ctx("u1", "P1")).SaveProduct("p1"); // dup → no error, one row

            Assert.Equal(1, await db.AccountSavedProducts.CountAsync(s => s.AccountId == "P1"));
            Assert.Equal(0, await db.AccountSavedProducts.CountAsync(s => s.AccountId == "P2"));

            var list = Assert.IsType<OkObjectResult>(await new SavedController(db, Ctx("u1", "P2")).ListSavedProducts());
            Assert.Empty(((ProductListResponseDto)list.Value!).Products);
        }

        [Fact]
        public async Task Save_missing_product_404()
        {
            using var db = await SeedProduct();
            var res = await new SavedController(db, Ctx("u1", "P1")).SaveProduct("nope");
            Assert.Equal(404, StatusOf(res));
        }

        // ---------------- Orders ----------------
        private static OrdersController Orders(ApplicationDbContext db, IAccountContext ctx) =>
            new(db, new ConfigurationBuilder().Build(), ctx,
                Microsoft.Extensions.Logging.Abstractions.NullLogger<OrdersController>.Instance);

        [Fact]
        public async Task Order_sets_BuyerAccountId_and_snapshots()
        {
            using var db = await SeedProduct();
            db.Accounts.Add(new Account { Id = "P1", Username = "u", NormalizedUsername = "u", DisplayName = "Buyer One", AccountType = "personal", Status = "active" });
            await db.SaveChangesAsync();

            var res = await Orders(db, Ctx("u1", "P1")).CreateOrder(new OrderCreateDto
            {
                StoreId = "s1",
                PaymentMethod = "cod",
                Items = new() { new OrderItemCreateDto { ProductId = "p1", Quantity = 1 } }
            });
            Assert.Equal(201, StatusOf(res));

            var order = await db.Orders.Include(o => o.Items).FirstAsync();
            Assert.Equal("P1", order.BuyerAccountId);
            Assert.Equal("Buyer One", order.BuyerDisplayName);
            Assert.Equal("Shop", order.StoreName);
            Assert.Equal("Shirt", order.Items.First().ProductName);
        }

        [Fact]
        public async Task Order_history_is_scoped_to_buyer_account()
        {
            using var db = await SeedProduct();
            db.Orders.Add(new Order { Id = "o1", BuyerAccountId = "P1", UserId = "u1", StoreId = "s1", Total = 10, StoreName = "Shop" });
            await db.SaveChangesAsync();

            var mine = Assert.IsType<OkObjectResult>(await Orders(db, Ctx("u1", "P1")).ListOrders());
            Assert.Single(((OrderListResponseDto)mine.Value!).Orders);

            // Same user, other account → cannot see it.
            var other = Assert.IsType<OkObjectResult>(await Orders(db, Ctx("u1", "P2")).ListOrders());
            Assert.Empty(((OrderListResponseDto)other.Value!).Orders);

            var get = await Orders(db, Ctx("u1", "P2")).GetOrder("o1");
            Assert.Equal(403, StatusOf(get));
        }

        [Fact]
        public async Task Merchant_can_read_order_for_its_store()
        {
            using var db = await SeedProduct();
            db.Orders.Add(new Order { Id = "o1", BuyerAccountId = "P1", UserId = "u1", StoreId = "s1", Total = 10, StoreName = "Shop" });
            await db.SaveChangesAsync();

            // Seller acts under the store's business account (accStore).
            var get = await Orders(db, Ctx("seller", "accStore", "business", "owner")).GetOrder("o1");
            Assert.Equal(200, StatusOf(get));
        }

        [Fact]
        public async Task Manager_cannot_purchase_but_admin_can()
        {
            using var db = await SeedProduct();
            db.Accounts.Add(new Account { Id = "B", Username = "b", NormalizedUsername = "b", DisplayName = "Biz", AccountType = "business", Status = "active" });
            await db.SaveChangesAsync();
            var order = new OrderCreateDto { StoreId = "s1", PaymentMethod = "cod", Items = new() { new OrderItemCreateDto { ProductId = "p1", Quantity = 1 } } };

            var mgr = await Orders(db, Ctx("m", "B", "business", "manager")).CreateOrder(order);
            Assert.Equal(403, StatusOf(mgr)); // manager lacks purchases.create

            var admin = await Orders(db, Ctx("a", "B", "business", "admin")).CreateOrder(order);
            Assert.Equal(201, StatusOf(admin));
        }

        // ---------------- Permission mapping ----------------
        [Fact]
        public void Spend_permissions_are_owner_admin_only()
        {
            Assert.Contains(Permissions.PurchasesCreate, Perms.ForRole("owner"));
            Assert.Contains(Permissions.PurchasesCreate, Perms.ForRole("admin"));
            Assert.DoesNotContain(Permissions.PurchasesCreate, Perms.ForRole("manager"));
            Assert.DoesNotContain(Permissions.PurchasesCreate, Perms.ForRole("staff"));
            Assert.DoesNotContain(Permissions.PurchasesCreate, Perms.ForRole("viewer"));
            // Buyer operational actions are broader.
            Assert.Contains(Permissions.CartEdit, Perms.ForRole("staff"));
            Assert.Contains(Permissions.SocialFollow, Perms.ForRole("staff"));
            Assert.DoesNotContain(Permissions.CartEdit, Perms.ForRole("viewer"));
        }
    }
}
