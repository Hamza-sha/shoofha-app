using System;
using System.Linq;
using System.Security.Claims;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;

namespace Shoofha.WebApi.Controllers
{
    [ApiController]
    [Route("api/v1/marketing")]
    public class MarketingController : ControllerBase
    {
        private readonly ApplicationDbContext _db;

        public MarketingController(ApplicationDbContext db)
        {
            _db = db;
        }

        [HttpGet("coupons/validate")]
        public async Task<IActionResult> ValidateCoupon([FromQuery] string code)
        {
            if (string.IsNullOrEmpty(code))
            {
                return BadRequest(new { detail = "يجب إدخال كود الكوبون" });
            }

            var coupon = await _db.Coupons
                .FirstOrDefaultAsync(c => c.Code.ToUpper() == code.ToUpper() && c.IsActive);

            if (coupon == null || coupon.ExpiryDate < DateTime.UtcNow)
            {
                return BadRequest(new { detail = "كود الخصم غير صحيح أو منتهي الصلاحية" });
            }

            if (coupon.UsesCount >= coupon.MaxUses)
            {
                return BadRequest(new { detail = "كود الخصم وصل للحد الأقصى للاستخدام" });
            }

            return Ok(new
            {
                id = coupon.Id,
                code = coupon.Code,
                discount_type = coupon.DiscountType,
                discount_value = coupon.DiscountValue
            });
        }

        [Authorize]
        [HttpGet("referrals/stats")]
        public async Task<IActionResult> GetReferralStats()
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return Unauthorized();

            var referrals = await _db.Referrals
                .AsNoTracking()
                .Where(r => r.ReferrerId == userId)
                .ToListAsync();

            var completedCount = referrals.Count(r => r.Status == "completed");
            var pendingCount = referrals.Count(r => r.Status == "pending");

            // Generate referral code
            var user = await _db.Users.FindAsync(userId);
            var refCode = $"REF_{user?.Name.Replace(" ", "").ToUpper()}_{userId.Substring(0, 4)}";

            return Ok(new
            {
                referral_code = refCode,
                completed_referrals = completedCount,
                pending_referrals = pendingCount,
                earnings = completedCount * 10.0 // $10 per successful referral
            });
        }

        [Authorize]
        [HttpGet("affiliates/stats")]
        public async Task<IActionResult> GetAffiliateStats()
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return Unauthorized();

            var links = await _db.AffiliateLinks
                .AsNoTracking()
                .Include(al => al.Product)
                .Where(al => al.InfluencerId == userId)
                .ToListAsync();

            var response = links.Select(l => new
            {
                id = l.Id,
                product_id = l.ProductId,
                product_name = l.Product.Name,
                code = l.Code,
                clicks = l.ClicksCount,
                sales = l.SalesCount,
                revenue = l.RevenueGenerated,
                affiliate_url = $"https://shoofha.com/affiliate/{l.Code}"
            }).ToList();

            return Ok(response);
        }

        [HttpGet("campaigns")]
        public async Task<IActionResult> ListCampaigns()
        {
            var campaigns = await _db.Campaigns
                .AsNoTracking()
                .Where(c => c.IsActive && c.StartDate <= DateTime.UtcNow && c.EndDate >= DateTime.UtcNow)
                .ToListAsync();

            return Ok(campaigns);
        }
    }
}
