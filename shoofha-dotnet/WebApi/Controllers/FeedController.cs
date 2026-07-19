using System;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Shoofha.Application.Interfaces;
using Shoofha.Infrastructure.Feed;
using Shoofha.WebApi.Filters;

namespace Shoofha.WebApi.Controllers
{
    /// <summary>
    /// GET /api/v1/feed — the account-scoped discovery feed. The acting identity
    /// is ALWAYS the validated active account (IAccountContext via
    /// [RequireAccountContext]); nothing identity-related is read from the query.
    /// Cursor pagination only — see docs/discovery/FEED_API_CONTRACT.md.
    /// </summary>
    [Authorize]
    [ApiController]
    [Route("api/v1/feed")]
    [RequireAccountContext]
    public class FeedController : ControllerBase
    {
        private static readonly string[] AllowedSurfaces = { "home", "explore", "reels", "nearby" };

        private readonly FeedAssemblyService _assembly;
        private readonly IAccountContext _account;

        public FeedController(FeedAssemblyService assembly, IAccountContext account)
        {
            _assembly = assembly;
            _account = account;
        }

        [HttpGet]
        public async Task<IActionResult> GetFeed(
            [FromQuery] string surface = "home",
            [FromQuery] string? cursor = null,
            [FromQuery] int limit = 0,
            [FromQuery] string? locale = null,
            [FromQuery] double? lat = null,
            [FromQuery] double? lng = null,
            [FromQuery] string? category = null,
            [FromQuery(Name = "content_types")] string? contentTypes = null,
            CancellationToken ct = default)
        {
            surface = surface.Trim().ToLowerInvariant();
            if (!AllowedSurfaces.Contains(surface))
            {
                return BadRequest(new
                {
                    code = "FEED_SURFACE_INVALID",
                    message = "السطح المطلوب غير معروف",
                    detail = "السطح المطلوب غير معروف",
                    errors = new { }
                });
            }

            if (lat is < -90 or > 90 || lng is < -180 or > 180)
            {
                return BadRequest(new
                {
                    code = "FEED_LOCATION_INVALID",
                    message = "إحداثيات الموقع غير صالحة",
                    detail = "إحداثيات الموقع غير صالحة",
                    errors = new { }
                });
            }

            var types = (contentTypes ?? "")
                .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
                .Select(t => t.ToLowerInvariant())
                .Where(t => FeedItemTypes.All.Contains(t))
                .ToHashSet();

            var response = await _assembly.GetPageAsync(new FeedPageRequest
            {
                AccountId = _account.AccountId,
                UserId = _account.UserId,
                Surface = surface,
                Cursor = cursor,
                Limit = limit,
                Latitude = lat,
                Longitude = lng,
                Category = string.IsNullOrWhiteSpace(category) ? null : category.Trim(),
                ContentTypes = types.Count > 0 ? types : null
            }, ct);

            _ = locale; // reserved for localized ranking; not used in SD1

            return Ok(response);
        }
    }
}
