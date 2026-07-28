using System;
using System.Collections.Generic;
using System.Linq;
using System.Security.Claims;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;
using Stripe;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Domain.Payments;
using Shoofha.Infrastructure.Data;
using Shoofha.WebApi.Filters;

namespace Shoofha.WebApi.Controllers
{
    [Authorize]
    [RequireAccountContext]
    [ApiController]
    [Route("api/v1/orders")]
    public class OrdersController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IConfiguration _config;
        private readonly IAccountContext _ctx;
        private readonly ILogger<OrdersController> _logger;

        public OrdersController(
            ApplicationDbContext db,
            IConfiguration config,
            IAccountContext ctx,
            ILogger<OrdersController> logger)
        {
            _db = db;
            _config = config;
            _ctx = ctx;
            _logger = logger;
        }

        [HttpGet]
        public async Task<IActionResult> ListOrders([FromQuery] int page = 1, [FromQuery] int perPage = 20)
        {
            if (!_ctx.HasPermission(Permissions.OrdersViewOwn)) return Denied();

            // Buyer order history scoped to the active account.
            var query = _db.Orders
                .AsNoTracking()
                .Include(o => o.Store)
                .Include(o => o.Items)
                .ThenInclude(oi => oi.Product)
                .Where(o => o.BuyerAccountId == _ctx.AccountId);

            var total = await query.CountAsync();

            var orders = await query
                .OrderByDescending(o => o.CreatedAt)
                .Skip((page - 1) * perPage)
                .Take(perPage)
                .ToListAsync();

            var orderDtos = orders.Select(o => new OrderResponseDto
            {
                Id = o.Id,
                UserId = o.UserId,
                StoreId = o.StoreId,
                StoreName = o.StoreName ?? o.Store.Name,
                Currency = o.Currency,
                Subtotal = o.Subtotal,
                Discount = o.Discount,
                Tax = o.Tax,
                DeliveryFee = o.DeliveryFee,
                Total = o.Total,
                Status = o.Status,
                DeliveryAddress = o.DeliveryAddress,
                Notes = o.Notes,
                PaymentMethod = o.PaymentMethod ?? "cash_on_delivery",
                IsPaid = o.IsPaid,
                CreatedAt = o.CreatedAt,
                Items = o.Items.Select(oi => new OrderItemResponseDto
                {
                    Id = oi.Id,
                    ProductId = oi.ProductId,
                    ProductName = oi.ProductName ?? oi.Product.Name,
                    ProductImageUrl = oi.ProductImageUrl ?? oi.Product.ImageUrl,
                    Price = oi.Price,
                    Quantity = oi.Quantity,
                    LineTotal = oi.LineTotal,
                    SelectedSize = oi.SelectedSize,
                    SelectedColor = oi.SelectedColor
                }).ToList()
            }).ToList();

            return Ok(new OrderListResponseDto
            {
                Orders = orderDtos,
                Total = total,
                Page = page,
                PerPage = perPage
            });
        }

        [HttpGet("{id}")]
        public async Task<IActionResult> GetOrder(string id)
        {
            var order = await _db.Orders
                .AsNoTracking()
                .Include(o => o.Store)
                .Include(o => o.Items)
                .ThenInclude(oi => oi.Product)
                .FirstOrDefaultAsync(o => o.Id == id);

            if (order == null) return Error(404, "ORDER_NOT_FOUND", "الطلب غير موجود");

            // Buyer (own account) OR seller (the order's store belongs to the active account).
            var isBuyer = order.BuyerAccountId == _ctx.AccountId && _ctx.HasPermission(Permissions.OrdersViewOwn);
            var isSeller = order.Store.AccountId == _ctx.AccountId && _ctx.HasPermission(Permissions.OrdersView);
            if (!isBuyer && !isSeller)
                return Error(403, "ACCOUNT_ACCESS_DENIED", "لا تملك صلاحية الوصول إلى هذا الطلب");

            return Ok(new OrderResponseDto
            {
                Id = order.Id,
                UserId = order.UserId,
                StoreId = order.StoreId,
                StoreName = order.StoreName ?? order.Store.Name,
                Currency = order.Currency,
                Subtotal = order.Subtotal,
                Discount = order.Discount,
                Tax = order.Tax,
                DeliveryFee = order.DeliveryFee,
                Total = order.Total,
                Status = order.Status,
                DeliveryAddress = order.DeliveryAddress,
                Notes = order.Notes,
                PaymentMethod = order.PaymentMethod ?? "cash_on_delivery",
                IsPaid = order.IsPaid,
                CreatedAt = order.CreatedAt,
                Items = order.Items.Select(oi => new OrderItemResponseDto
                {
                    Id = oi.Id,
                    ProductId = oi.ProductId,
                    ProductName = oi.ProductName ?? oi.Product.Name,
                    ProductImageUrl = oi.ProductImageUrl ?? oi.Product.ImageUrl,
                    Price = oi.Price,
                    Quantity = oi.Quantity,
                    LineTotal = oi.LineTotal,
                    SelectedSize = oi.SelectedSize,
                    SelectedColor = oi.SelectedColor
                }).ToList()
            });
        }

        /// <param name="req">Order contents. Pricing is never taken from here.</param>
        /// <remarks>
        /// Send an `Idempotency-Key` header to make a retry safe. Optional, so
        /// already-released clients keep working; see <see cref="IdempotentAttribute"/>
        /// for why the previous Stripe-side key did not provide this.
        /// </remarks>
        [HttpPost]
        [Idempotent]
        public async Task<IActionResult> CreateOrder([FromBody] OrderCreateDto req)
        {
            // Spending money requires the purchase permission (owner/admin on shared business accounts).
            if (!_ctx.HasPermission(Permissions.PurchasesCreate)) return Denied();

            if (req.Items == null || req.Items.Count == 0)
                return Error(400, "EMPTY_ORDER", "يجب إضافة منتجات لإنشاء الطلب");

            // Validate the target store exists (seller side is Store.AccountId; buyer is the active account).
            var store = await _db.Stores.FindAsync(req.StoreId);
            if (store == null) return Error(404, "STORE_NOT_FOUND", "المتجر غير موجود");

            // P1-PAY-VOCAB: normalise the payment method to the canonical
            // vocabulary before anything branches on it. The client sends
            // "stripe"/"cod", this controller used to test == "card", and two DTOs
            // defaulted to two other spellings — so the card branch was
            // unreachable from the real client and COD worked only because it also
            // failed that comparison. An unrecognised value is rejected rather than
            // defaulted: defaulting to COD would create a plausible-looking unpaid
            // order, and defaulting to card would attempt an unrequested charge.
            if (!PaymentMethods.TryNormalize(req.PaymentMethod, out var paymentMethod))
                return Error(400, "PAYMENT_METHOD_INVALID", "طريقة الدفع غير مدعومة");

            var buyerAccount = await _db.Accounts.AsNoTracking().FirstOrDefaultAsync(a => a.Id == _ctx.AccountId);
            var buyerUser = await _db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == _ctx.UserId);
            var deliveryFee = _config.GetValue<double?>("Checkout:DeliveryFeePerStore") ?? 1.5;

            using var transaction = await _db.Database.BeginTransactionAsync();
            try
            {
                double subtotal = 0.0;
                var order = new Order
                {
                    UserId = _ctx.UserId,            // compat/audit
                    BuyerAccountId = _ctx.AccountId,  // authoritative buyer identity
                    BuyerDisplayName = buyerAccount?.DisplayName, // immutable snapshot
                    BuyerPhone = buyerUser?.Phone,               // immutable snapshot
                    StoreId = req.StoreId,
                    StoreName = store.Name,           // immutable snapshot
                    Currency = "JOD",
                    DeliveryAddress = req.DeliveryAddress,
                    Notes = req.Notes,
                    PaymentMethod = paymentMethod, // canonical, never the raw client string
                    Status = "pending",
                    IsPaid = false
                };

                _db.Orders.Add(order);
                await _db.SaveChangesAsync(); // Generates order ID

                var orderItems = new List<OrderItem>();
                foreach (var reqItem in req.Items)
                {
                    var product = await _db.Products.FindAsync(reqItem.ProductId);
                    if (product == null)
                        return Error(404, "PRODUCT_NOT_FOUND", $"المنتج {reqItem.ProductId} غير موجود");
                    if (product.Stock < reqItem.Quantity)
                        return Error(400, "INSUFFICIENT_STOCK", $"المخزون غير كافٍ للمنتج {product.Name} (المتبقي: {product.Stock})");

                    product.Stock -= reqItem.Quantity; // atomic inside transaction
                    var price = product.DiscountPrice ?? product.Price;
                    var lineTotal = price * reqItem.Quantity;
                    subtotal += lineTotal;

                    orderItems.Add(new OrderItem
                    {
                        OrderId = order.Id,
                        ProductId = reqItem.ProductId,
                        ProductName = product.Name,          // immutable snapshot
                        ProductImageUrl = product.ImageUrl,  // immutable snapshot
                        Quantity = reqItem.Quantity,
                        Price = price,
                        LineTotal = Math.Round(lineTotal, 2),
                        SelectedSize = reqItem.SelectedSize,
                        SelectedColor = reqItem.SelectedColor
                    });
                }

                _db.OrderItems.AddRange(orderItems);
                order.Subtotal = Math.Round(subtotal, 2);
                order.DeliveryFee = deliveryFee;           // server-authoritative, never from client
                order.Total = Math.Round(subtotal + deliveryFee, 2);

                // Clear the ACTIVE ACCOUNT's cart for the ordered products.
                var orderedProductIds = req.Items.Select(i => i.ProductId).ToList();
                _db.CartItems.RemoveRange(_db.CartItems
                    .Where(ci => ci.AccountId == _ctx.AccountId && orderedProductIds.Contains(ci.ProductId)));

                await _db.SaveChangesAsync();

                string? clientSecret = null;
                if (PaymentMethods.IsCard(order.PaymentMethod))
                {
                    // P0-PAY-CONTAINMENT: fail closed when Stripe is not
                    // configured. This previously fell back to the literal
                    // "sk_test_placeholder", which turned a missing-secret
                    // deployment error into a confusing Stripe API failure
                    // AFTER the order row had already been written.
                    var stripeSecret = _config["Stripe:SecretKey"];
                    if (string.IsNullOrWhiteSpace(stripeSecret) ||
                        stripeSecret.Contains("placeholder"))
                    {
                        // Roll back the order: nothing is persisted, and no
                        // unpaid order is left looking like a card order.
                        await transaction.RollbackAsync();
                        return Error(503, "PAYMENTS_UNAVAILABLE",
                            "الدفع الإلكتروني غير متاح حالياً. يرجى اختيار الدفع عند الاستلام.");
                    }

                    StripeConfiguration.ApiKey = stripeSecret;

                    // P1-PAY-CURRENCY: the amount is now derived from the ORDER's
                    // own currency instead of a hardcoded "usd".
                    //
                    // The previous expression was `Amount = (long)(order.Total * 100)`
                    // with `Currency = "usd"`, on a row written as JOD. Two bugs at
                    // once: a dinar total charged as dollars, and `* 100` applied to
                    // a THREE-decimal currency (1 JOD = 1000 fils), which
                    // undercharges by 10x. PaymentCurrency owns the exponent table.
                    long amountMinorUnits;
                    try
                    {
                        amountMinorUnits = PaymentCurrency.ToMinorUnits(
                            (decimal)order.Total, order.Currency);
                    }
                    catch (Exception ex) when (
                        ex is NotSupportedException or InvalidOperationException or ArgumentException)
                    {
                        // Never guess an amount. Roll back rather than charge a
                        // figure we cannot compute exactly.
                        await transaction.RollbackAsync();

                        // Structured logger, not Console.WriteLine: Console output
                        // bypasses Serilog entirely, so this never reached the log
                        // sink the rest of the service writes to and was invisible
                        // in production. Type name only — an exception MESSAGE from
                        // the payment path can carry amounts and processor detail,
                        // and this line is not the place to decide it is safe.
                        _logger.LogError(
                            "[PAYMENT] Amount conversion refused for order {OrderId}: {ExceptionType}",
                            order.Id, ex.GetType().Name);

                        return Error(503, "PAYMENTS_UNAVAILABLE",
                            "الدفع الإلكتروني غير متاح حالياً. يرجى اختيار الدفع عند الاستلام.");
                    }

                    if (!PaymentCurrency.IsStripeSubmittable(
                            amountMinorUnits, order.Currency, out var reason))
                    {
                        // e.g. a JOD amount that is not a multiple of 10 fils.
                        // Stripe would reject it opaquely; refuse locally instead.
                        await transaction.RollbackAsync();

                        // `reason` is generated by PaymentCurrency from the order's
                        // own currency and rounding rule — no card, customer or
                        // processor data — so it is safe to record and is what makes
                        // the refusal diagnosable.
                        _logger.LogError(
                            "[PAYMENT] Amount not submittable for order {OrderId}: {Reason}",
                            order.Id, reason);

                        return Error(503, "PAYMENTS_UNAVAILABLE",
                            "الدفع الإلكتروني غير متاح حالياً. يرجى اختيار الدفع عند الاستلام.");
                    }

                    var options = new PaymentIntentCreateOptions
                    {
                        Amount = amountMinorUnits,
                        Currency = order.Currency.ToLowerInvariant(),
                        PaymentMethodTypes = new List<string> { "card" },
                        Metadata = new Dictionary<string, string>
                        {
                            { "order_id", order.Id },
                            { "buyer_account_id", _ctx.AccountId },
                            // Recorded so a webhook can verify the amount it is told
                            // about against what we actually asked for.
                            { "expected_amount_minor", amountMinorUnits.ToString() },
                            { "expected_currency", order.Currency }
                        }
                    };

                    var service = new PaymentIntentService();

                    // P1-PAY-IDEMPOTENCY: keyed on the order id, so a retried
                    // request (client retry, proxy replay, our own retry policy)
                    // returns the SAME PaymentIntent instead of creating a second
                    // one. Without this a network blip during checkout could leave
                    // two intents against one order and double-charge the buyer.
                    var requestOptions = new RequestOptions
                    {
                        IdempotencyKey = $"order_intent_{order.Id}"
                    };

                    var intent = await service.CreateAsync(options, requestOptions);

                    order.StripePaymentIntentId = intent.Id;
                    clientSecret = intent.ClientSecret;
                    await _db.SaveChangesAsync();
                }

                await transaction.CommitAsync();

                return StatusCode(201, new OrderResponseDto
                {
                    Id = order.Id,
                    UserId = order.UserId,
                    StoreId = order.StoreId,
                    StoreName = order.StoreName ?? "متجر شوفها",
                    Currency = order.Currency,
                    Subtotal = order.Subtotal,
                    Discount = order.Discount,
                    Tax = order.Tax,
                    DeliveryFee = order.DeliveryFee,
                    Total = order.Total,
                    Status = order.Status,
                    DeliveryAddress = order.DeliveryAddress,
                    Notes = order.Notes,
                    PaymentMethod = order.PaymentMethod,
                    IsPaid = order.IsPaid,
                    ClientSecret = clientSecret,
                    CreatedAt = order.CreatedAt,
                    Items = orderItems.Select(oi => new OrderItemResponseDto
                    {
                        Id = oi.Id,
                        ProductId = oi.ProductId,
                        ProductName = oi.ProductName,
                        ProductImageUrl = oi.ProductImageUrl,
                        Price = oi.Price,
                        Quantity = oi.Quantity,
                        LineTotal = oi.LineTotal,
                        SelectedSize = oi.SelectedSize,
                        SelectedColor = oi.SelectedColor
                    }).ToList()
                });
            }
            catch (Exception ex)
            {
                await transaction.RollbackAsync();

                // Logged server-side with the exception so the failure is
                // diagnosable at all — it was previously swallowed entirely. The
                // CLIENT still receives only the generic Arabic message: an
                // exception from this path can carry Stripe detail, connection
                // strings or amounts, none of which belongs in a response body.
                _logger.LogError(ex, "[ORDER] Order creation failed for account {AccountId}", _ctx.AccountId);

                return Error(500, "ORDER_FAILED", "حدث خطأ أثناء إتمام الطلب");
            }
        }

        // ---- helpers ----
        private IActionResult Denied() => Error(403, "ACCOUNT_PERMISSION_DENIED", "لا تملك الصلاحية المطلوبة");
        private IActionResult Error(int status, string code, string message) =>
            StatusCode(status, new { code, message, detail = message, errors = new { } });
    }
}
