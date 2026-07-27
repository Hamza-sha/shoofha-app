using System;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>
    /// Stock compensation.
    ///
    /// `OrdersController.CreateOrder` decrements Product.Stock at order creation.
    /// Nothing ever put it back, so a failed payment, a cancellation, or a refund
    /// left the stock permanently subtracted and the catalogue slowly
    /// under-reported availability.
    ///
    /// The arithmetic is trivial; IDEMPOTENCY is the property under test. Several
    /// independent events can conclude an order will not be fulfilled, and Stripe
    /// may deliver each of them more than once. Restoring twice invents inventory
    /// that does not exist — strictly worse than not restoring at all, because it
    /// oversells.
    /// </summary>
    public class StockCompensationTests
    {
        private static StockCompensationService Build(ApplicationDbContext db) =>
            new(db, NullLogger<StockCompensationService>.Instance);

        private static async Task<ApplicationDbContext> Seed(
            int stockA = 5, int stockB = 1, int qtyA = 2, int qtyB = 1)
        {
            var db = TestDb.New();

            db.Products.AddRange(
                new Product { Id = "pA", StoreId = "s1", Name = "A", Category = "fashion", Price = 10, Stock = stockA },
                new Product { Id = "pB", StoreId = "s1", Name = "B", Category = "fashion", Price = 20, Stock = stockB });

            db.Orders.Add(new Order
            {
                Id = "o1", UserId = "u1", BuyerAccountId = "acc1", StoreId = "s1",
                Currency = "JOD", Total = 40.0, Status = "pending"
            });

            db.OrderItems.AddRange(
                new OrderItem { Id = "i1", OrderId = "o1", ProductId = "pA", Quantity = qtyA, Price = 10, LineTotal = 10 * qtyA },
                new OrderItem { Id = "i2", OrderId = "o1", ProductId = "pB", Quantity = qtyB, Price = 20, LineTotal = 20 * qtyB });

            await db.SaveChangesAsync();
            return db;
        }

        [Fact]
        public async Task Restoring_returns_each_line_items_quantity()
        {
            var db = await Seed(stockA: 5, stockB: 1, qtyA: 2, qtyB: 1);

            var outcome = await Build(db).RestoreAsync("o1", "payment_failed");

            Assert.Equal(StockCompensationOutcome.Restored, outcome);
            Assert.Equal(7, (await db.Products.AsNoTracking().FirstAsync(p => p.Id == "pA")).Stock);
            Assert.Equal(2, (await db.Products.AsNoTracking().FirstAsync(p => p.Id == "pB")).Stock);
        }

        [Fact]
        public async Task Restoring_marks_the_order_so_it_cannot_repeat()
        {
            var db = await Seed();
            await Build(db).RestoreAsync("o1", "payment_failed");

            var order = await db.Orders.AsNoTracking().FirstAsync();
            Assert.NotNull(order.StockRestoredAt);
        }

        [Fact]
        public async Task A_second_restore_is_a_no_op()
        {
            var db = await Seed(stockA: 5, stockB: 1, qtyA: 2, qtyB: 1);
            var svc = Build(db);

            await svc.RestoreAsync("o1", "payment_failed");
            var second = await svc.RestoreAsync("o1", "payment_failed");

            Assert.Equal(StockCompensationOutcome.AlreadyRestored, second);

            // Not 9 — this is the oversell the marker prevents.
            Assert.Equal(7, (await db.Products.AsNoTracking().FirstAsync(p => p.Id == "pA")).Stock);
            Assert.Equal(2, (await db.Products.AsNoTracking().FirstAsync(p => p.Id == "pB")).Stock);
        }

        [Fact]
        public async Task Restores_from_different_causes_still_only_apply_once()
        {
            var db = await Seed(stockA: 5, stockB: 1, qtyA: 2, qtyB: 1);
            var svc = Build(db);

            // A cancellation and a refund can both fire for the same order.
            await svc.RestoreAsync("o1", "cancelled");
            await svc.RestoreAsync("o1", "full_refund");
            await svc.RestoreAsync("o1", "payment_failed");

            Assert.Equal(7, (await db.Products.AsNoTracking().FirstAsync(p => p.Id == "pA")).Stock);
        }

        [Fact]
        public async Task An_unknown_order_restores_nothing()
        {
            var db = await Seed();
            var outcome = await Build(db).RestoreAsync("no-such-order", "cancelled");

            Assert.Equal(StockCompensationOutcome.NothingToRestore, outcome);
            Assert.Equal(5, (await db.Products.AsNoTracking().FirstAsync(p => p.Id == "pA")).Stock);
        }

        [Fact]
        public async Task An_order_with_no_items_is_marked_so_it_does_not_reprocess()
        {
            var db = TestDb.New();
            db.Orders.Add(new Order
            {
                Id = "empty", UserId = "u1", BuyerAccountId = "acc1", StoreId = "s1",
                Currency = "JOD", Total = 0, Status = "cancelled"
            });
            await db.SaveChangesAsync();

            var outcome = await Build(db).RestoreAsync("empty", "cancelled");

            Assert.Equal(StockCompensationOutcome.NothingToRestore, outcome);
            Assert.NotNull((await db.Orders.AsNoTracking().FirstAsync()).StockRestoredAt);
        }

        [Fact]
        public async Task A_missing_product_does_not_block_the_rest_of_the_order()
        {
            var db = await Seed(stockA: 5, stockB: 1, qtyA: 2, qtyB: 1);

            // An order item whose product no longer exists. The item snapshot
            // survives for order history; there is simply nothing to credit back.
            db.OrderItems.Add(new OrderItem
            {
                Id = "i3", OrderId = "o1", ProductId = "pGone",
                Quantity = 3, Price = 5, LineTotal = 15
            });
            await db.SaveChangesAsync();

            var outcome = await Build(db).RestoreAsync("o1", "cancelled");

            Assert.Equal(StockCompensationOutcome.Restored, outcome);
            // The surviving products are still credited back.
            Assert.Equal(7, (await db.Products.AsNoTracking().FirstAsync(p => p.Id == "pA")).Stock);
            Assert.Equal(2, (await db.Products.AsNoTracking().FirstAsync(p => p.Id == "pB")).Stock);
        }

        [Fact]
        public async Task Cancellation_is_honoured()
        {
            var db = await Seed();
            using var cts = new CancellationTokenSource();
            cts.Cancel();

            await Assert.ThrowsAnyAsync<OperationCanceledException>(
                () => Build(db).RestoreAsync("o1", "cancelled", cts.Token));

            // Nothing was credited back.
            Assert.Equal(5, (await db.Products.AsNoTracking().FirstAsync(p => p.Id == "pA")).Stock);
        }
    }
}
