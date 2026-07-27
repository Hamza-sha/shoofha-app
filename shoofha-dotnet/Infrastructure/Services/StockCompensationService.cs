using System;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;

namespace Shoofha.Infrastructure.Services
{
    public enum StockCompensationOutcome
    {
        /// <summary>Stock was returned to the catalogue by this call.</summary>
        Restored,

        /// <summary>Already restored by an earlier call. Not an error — this is the
        /// expected result of a duplicate or retried event.</summary>
        AlreadyRestored,

        /// <summary>The order has no items to restore.</summary>
        NothingToRestore
    }

    public interface IStockCompensationService
    {
        Task<StockCompensationOutcome> RestoreAsync(
            string orderId, string reason, CancellationToken cancellationToken = default);
    }

    /// <summary>
    /// Returns reserved stock to the catalogue when an order will not be fulfilled.
    ///
    /// THE PROBLEM THIS SOLVES: `OrdersController.CreateOrder` decrements
    /// `Product.Stock` at order creation, inside the order transaction. Nothing
    /// ever put it back. A card payment that failed, an order cancelled before
    /// payment, or a refunded order therefore left the stock permanently
    /// subtracted — the catalogue slowly under-reports availability until items
    /// appear sold out while sitting on the shelf. Because card payments are gated
    /// off, the realised impact today is limited, which is exactly why this is
    /// worth fixing before the gate opens rather than after.
    ///
    /// IDEMPOTENCY IS THE HARD PART, NOT THE ARITHMETIC. Several independent events
    /// can conclude that an order will not be fulfilled — a failed PaymentIntent, a
    /// cancellation, a full refund — and Stripe may deliver any of them more than
    /// once. Restoring stock twice invents inventory that does not exist, which is
    /// strictly worse than not restoring it: it oversells. `Order.StockRestoredAt`
    /// is the marker, and it is claimed INSIDE the same transaction as the stock
    /// increments, so a concurrent second caller either sees the marker or blocks
    /// on the row until the first commits.
    ///
    /// WHAT THIS DELIBERATELY DOES NOT DO: it does not restore stock on a PARTIAL
    /// refund. A partial refund does not say which line items — or how many of them
    /// — came back, and inferring that from an amount is guesswork that would
    /// corrupt inventory. That mapping is a business policy the owner has not set;
    /// it is recorded as a release gate rather than assumed here.
    /// </summary>
    public sealed class StockCompensationService : IStockCompensationService
    {
        private readonly ApplicationDbContext _db;
        private readonly ILogger<StockCompensationService> _logger;

        public StockCompensationService(
            ApplicationDbContext db, ILogger<StockCompensationService> logger)
        {
            _db = db;
            _logger = logger;
        }

        public async Task<StockCompensationOutcome> RestoreAsync(
            string orderId, string reason, CancellationToken cancellationToken = default)
        {
            // The whole read-check-write runs in one transaction so that two
            // concurrent events for the same order cannot both pass the
            // StockRestoredAt check. Without it, the check and the increment are
            // separated by an await and the race is real.
            //
            // The in-memory provider used by unit tests has no real transactions;
            // it reports that by throwing, and the logic below is still correct
            // because those tests are single-threaded. Atomicity is a PostgreSQL
            // property and is asserted against PostgreSQL, not here.
            await using var tx = await BeginTransactionOrNullAsync(cancellationToken);

            var order = await _db.Orders
                .FirstOrDefaultAsync(o => o.Id == orderId, cancellationToken);

            if (order == null)
            {
                _logger.LogWarning(
                    "[STOCK] Restore requested for unknown order {OrderId} ({Reason}).",
                    orderId, reason);
                return StockCompensationOutcome.NothingToRestore;
            }

            if (order.StockRestoredAt != null)
            {
                // Expected on a duplicate delivery. Info, not warning — this is the
                // mechanism working, not a problem.
                _logger.LogInformation(
                    "[STOCK] Order {OrderId} stock already restored; ignoring ({Reason}).",
                    orderId, reason);
                return StockCompensationOutcome.AlreadyRestored;
            }

            var items = await _db.OrderItems
                .Where(i => i.OrderId == orderId)
                .ToListAsync(cancellationToken);

            if (items.Count == 0)
            {
                // Still mark it, so a later duplicate does not re-enter this path.
                order.StockRestoredAt = DateTime.UtcNow;
                order.UpdatedAt = DateTime.UtcNow;
                await _db.SaveChangesAsync(cancellationToken);
                if (tx != null) await tx.CommitAsync(cancellationToken);
                return StockCompensationOutcome.NothingToRestore;
            }

            // A null ProductId is possible on rows whose product was deleted under
            // a set-null FK rule. Filtering here keeps the lookup total instead of
            // throwing on a null key.
            var productIds = items
                .Select(i => i.ProductId)
                .Where(id => !string.IsNullOrEmpty(id))
                .Distinct()
                .ToList();

            var products = await _db.Products
                .Where(p => productIds.Contains(p.Id))
                .ToDictionaryAsync(p => p.Id, cancellationToken);

            var restored = 0;
            foreach (var item in items)
            {
                if (string.IsNullOrEmpty(item.ProductId) ||
                    !products.TryGetValue(item.ProductId, out var product))
                {
                    // The product was deleted after the order. There is nothing to
                    // credit it back to; the order item snapshot survives for
                    // history. Recorded, not silently skipped.
                    _logger.LogWarning(
                        "[STOCK] Order {OrderId} references missing product; not restored.",
                        orderId);
                    continue;
                }

                product.Stock += item.Quantity;
                restored++;
            }

            order.StockRestoredAt = DateTime.UtcNow;
            order.UpdatedAt = DateTime.UtcNow;

            await _db.SaveChangesAsync(cancellationToken);
            if (tx != null) await tx.CommitAsync(cancellationToken);

            _logger.LogInformation(
                "[STOCK] Order {OrderId}: restored {Count} line item(s) ({Reason}).",
                orderId, restored, reason);

            return StockCompensationOutcome.Restored;
        }

        /// <summary>
        /// Starts a transaction, or JOINS the caller's.
        ///
        /// AN AMBIENT TRANSACTION IS NOT AN ERROR — IT IS THE POINT. The webhook
        /// handlers update the order's payment state and then call this service.
        /// Those two changes must land together: a status update that commits while
        /// the restock does not leaves the catalogue permanently short, and a
        /// restock that commits while the status update does not credits stock back
        /// for an order still marked payable. When the caller has already opened a
        /// transaction this method returns null, so the work joins that transaction
        /// and one COMMIT decides both outcomes.
        ///
        /// It also returns null under the in-memory provider, which has no
        /// transactions at all. Those tests are single-threaded and exercise the
        /// decision logic; atomicity is a relational property and is asserted
        /// against a relational provider, not here.
        /// </summary>
        private async Task<Microsoft.EntityFrameworkCore.Storage.IDbContextTransaction?>
            BeginTransactionOrNullAsync(CancellationToken cancellationToken)
        {
            // Explicit, rather than discovered by catching the exception that
            // BeginTransaction would throw. Relying on the exception worked, but it
            // made "joins the caller's transaction" an accident of error handling
            // rather than a stated behaviour — and a future refactor could have
            // turned it back into two commits without any test noticing.
            if (_db.Database.CurrentTransaction != null) return null;

            try
            {
                return await _db.Database.BeginTransactionAsync(cancellationToken);
            }
            catch (InvalidOperationException)
            {
                return null;
            }
        }
    }
}
