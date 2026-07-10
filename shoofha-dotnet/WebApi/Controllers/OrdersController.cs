using System;
using System.Collections.Generic;
using System.Linq;
using System.Security.Claims;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Stripe;
using Shoofha.Application.DTOs;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;

namespace Shoofha.WebApi.Controllers
{
    [Authorize]
    [ApiController]
    [Route("api/v1/orders")]
    public class OrdersController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IConfiguration _config;

        public OrdersController(ApplicationDbContext db, IConfiguration config)
        {
            _db = db;
            _config = config;
        }

        [HttpGet]
        public async Task<IActionResult> ListOrders([FromQuery] int page = 1, [FromQuery] int perPage = 20)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return Unauthorized();

            var query = _db.Orders
                .AsNoTracking()
                .Include(o => o.Store)
                .Include(o => o.Items)
                .ThenInclude(oi => oi.Product)
                .Where(o => o.UserId == userId);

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
                StoreName = o.Store.Name,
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
                    ProductName = oi.Product.Name,
                    Price = oi.Price,
                    Quantity = oi.Quantity,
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
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            var order = await _db.Orders
                .AsNoTracking()
                .Include(o => o.Store)
                .Include(o => o.Items)
                .ThenInclude(oi => oi.Product)
                .FirstOrDefaultAsync(o => o.Id == id);

            if (order == null)
            {
                return NotFound(new { detail = "الطلب غير موجود" });
            }

            if (order.UserId != userId && User.FindFirst(ClaimTypes.Role)?.Value != "admin")
            {
                return Forbid();
            }

            var response = new OrderResponseDto
            {
                Id = order.Id,
                UserId = order.UserId,
                StoreId = order.StoreId,
                StoreName = order.Store.Name,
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
                    ProductName = oi.Product.Name,
                    Price = oi.Price,
                    Quantity = oi.Quantity,
                    SelectedSize = oi.SelectedSize,
                    SelectedColor = oi.SelectedColor
                }).ToList()
            };

            return Ok(response);
        }

        [HttpPost]
        public async Task<IActionResult> CreateOrder([FromBody] OrderCreateDto req)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return Unauthorized();

            if (req.Items == null || req.Items.Count == 0)
            {
                return BadRequest(new { detail = "يجب إضافة منتجات لإنشاء الطلب" });
            }

            using var transaction = await _db.Database.BeginTransactionAsync();

            try
            {
                double total = 0.0;
                var order = new Order
                {
                    UserId = userId,
                    StoreId = req.StoreId,
                    DeliveryAddress = req.DeliveryAddress,
                    Notes = req.Notes,
                    PaymentMethod = req.PaymentMethod,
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
                    {
                        return NotFound(new { detail = $"المنتج {reqItem.ProductId} غير موجود" });
                    }

                    if (product.Stock < reqItem.Quantity)
                    {
                        return BadRequest(new { detail = $"المخزون غير كافٍ للمنتج {product.Name} (المتبقي: {product.Stock})" });
                    }

                    // Subtract stock atomically inside transaction
                    product.Stock -= reqItem.Quantity;

                    var price = product.DiscountPrice ?? product.Price;
                    total += price * reqItem.Quantity;

                    var orderItem = new OrderItem
                    {
                        OrderId = order.Id,
                        ProductId = reqItem.ProductId,
                        Quantity = reqItem.Quantity,
                        Price = price,
                        SelectedSize = reqItem.SelectedSize,
                        SelectedColor = reqItem.SelectedColor
                    };
                    orderItems.Add(orderItem);
                }

                _db.OrderItems.AddRange(orderItems);
                order.Total = Math.Round(total, 2);

                // Clear user's CartItems for the ordered products
                var orderedProductIds = req.Items.Select(i => i.ProductId).ToList();
                var cartItemsToRemove = _db.CartItems
                    .Where(ci => ci.UserId == userId && orderedProductIds.Contains(ci.ProductId));
                _db.CartItems.RemoveRange(cartItemsToRemove);

                await _db.SaveChangesAsync();

                string? clientSecret = null;
                if (req.PaymentMethod.ToLower() == "card")
                {
                    // Integrate Stripe Payment Intent
                    var stripeSecret = _config["Stripe:SecretKey"] ?? "sk_test_placeholder";
                    StripeConfiguration.ApiKey = stripeSecret;

                    var options = new PaymentIntentCreateOptions
                    {
                        Amount = (long)(order.Total * 100), // in cents
                        Currency = "usd",
                        PaymentMethodTypes = new List<string> { "card" },
                        Metadata = new Dictionary<string, string>
                        {
                            { "order_id", order.Id },
                            { "user_id", userId }
                        }
                    };

                    var service = new PaymentIntentService();
                    var intent = await service.CreateAsync(options);

                    order.StripePaymentIntentId = intent.Id;
                    clientSecret = intent.ClientSecret;
                    await _db.SaveChangesAsync();
                }

                await transaction.CommitAsync();

                var store = await _db.Stores.FindAsync(req.StoreId);

                return StatusCode(201, new OrderResponseDto
                {
                    Id = order.Id,
                    UserId = order.UserId,
                    StoreId = order.StoreId,
                    StoreName = store?.Name ?? "متجر شوفها",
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
                        Price = oi.Price,
                        Quantity = oi.Quantity,
                        SelectedSize = oi.SelectedSize,
                        SelectedColor = oi.SelectedColor
                    }).ToList()
                });
            }
            catch (Exception ex)
            {
                await transaction.RollbackAsync();
                return StatusCode(500, new { detail = $"حدث خطأ أثناء إتمام الطلب: {ex.Message}" });
            }
        }
    }
}
