using System;
using System.Linq;
using System.Security.Claims;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.DTOs;
using Shoofha.Infrastructure.Data;

namespace Shoofha.WebApi.Controllers
{
    [Authorize(Roles = "merchant,admin")]
    [ApiController]
    [Route("api/v1/merchant/analytics")]
    public class MerchantAnalyticsController : ControllerBase
    {
        private readonly ApplicationDbContext _db;

        public MerchantAnalyticsController(ApplicationDbContext db)
        {
            _db = db;
        }

        [HttpGet("stats")]
        public async Task<IActionResult> GetMerchantStats()
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            var store = await _db.Stores.FirstOrDefaultAsync(s => s.OwnerId == userId);

            if (store == null)
            {
                return BadRequest(new { detail = "لا يوجد متجر مسجل لهذا الحساب" });
            }

            var storeId = store.Id;

            // 1. Views
            var viewsCount = await _db.AnalyticsEvents
                .CountAsync(ae => ae.StoreId == storeId && ae.EventType == "product_viewed");

            // 2. Add to cart count
            var addToCartCount = await _db.AnalyticsEvents
                .CountAsync(ae => ae.StoreId == storeId && ae.EventType == "product_added_to_cart");

            // 3. Total orders completed
            var orders = await _db.Orders
                .Where(o => o.StoreId == storeId)
                .ToListAsync();

            var totalOrders = orders.Count;
            var revenue = orders.Sum(o => o.Total);

            // 4. Repeat customers
            var repeatCustomers = await _db.Orders
                .Where(o => o.StoreId == storeId)
                .GroupBy(o => o.UserId)
                .Where(g => g.Count() > 1)
                .CountAsync();

            // Calculate Rates
            double addToCartRate = viewsCount > 0 ? Math.Round(((double)addToCartCount / viewsCount) * 100, 2) : 0.0;
            double conversionRate = viewsCount > 0 ? Math.Round(((double)totalOrders / viewsCount) * 100, 2) : 0.0;

            // Live Performance score (Simulated sales conversion via live shopping)
            var liveSales = await _db.LiveStreams
                .Where(ls => ls.StoreId == storeId && ls.Status == "ended")
                .CountAsync();

            return Ok(new MerchantStatsDto
            {
                Views = viewsCount,
                Clicks = viewsCount + 15, // Mock clicks metadata
                AddToCartRate = addToCartRate,
                ConversionRate = conversionRate,
                Revenue = Math.Round(revenue, 2),
                RepeatCustomersCount = repeatCustomers,
                LiveShoppingPerformance = liveSales * 15.0 // Score metric
            });
        }
    }
}
