using System;
using System.Collections.Generic;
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
    /// Cursor pagination only — see docs/discovery/FEED_API_CONTRACT.md and
    /// docs/discovery/CURSOR_SEMANTICS.md.
    /// </summary>
    [Authorize]
    [ApiController]
    [Route("api/v1/feed")]
    [RequireAccountContext]
    public class FeedController : ControllerBase
    {
        /// <summary>Canonical surfaces (SD2A). Legacy aliases map below.</summary>
        private static readonly string[] AllowedSurfaces =
            { "home_for_you", "home_following", "explore", "nearby", "products", "stores" };

        private static readonly Dictionary<string, string> SurfaceAliases = new()
        {
            ["home"] = "home_for_you",  // SD1 name
            ["reels"] = "home_for_you"  // SD1 name
        };

        private readonly FeedAssemblyService _assembly;
        private readonly IAccountContext _account;

        public FeedController(FeedAssemblyService assembly, IAccountContext account)
        {
            _assembly = assembly;
            _account = account;
        }

        [HttpGet]
        public async Task<IActionResult> GetFeed(
            [FromQuery] string surface = "home_for_you",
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
            if (SurfaceAliases.TryGetValue(surface, out var canonical)) surface = canonical;
            if (!AllowedSurfaces.Contains(surface))
                return Envelope(400, "FEED_SURFACE_INVALID", "السطح المطلوب غير معروف");

            if (lat is < -90 or > 90 || lng is < -180 or > 180)
                return Envelope(400, "FEED_LOCATION_INVALID", "إحداثيات الموقع غير صالحة");

            var types = (contentTypes ?? "")
                .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
                .Select(t => t.ToLowerInvariant())
                .Where(t => FeedItemTypes.All.Contains(t))
                .ToHashSet();

            // Item-type surfaces are typed by definition.
            switch (surface)
            {
                case "products":
                    types = new HashSet<string> { FeedItemTypes.Product };
                    break;
                case "stores":
                    types = new HashSet<string> { FeedItemTypes.Store };
                    break;
            }

            var result = await _assembly.GetPageAsync(new FeedPageRequest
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

            _ = locale; // reserved for localized ranking; not used yet

            return result.ErrorCode switch
            {
                null => Ok(result.Page),
                FeedPageResult.CursorExpired =>
                    Envelope(410, FeedPageResult.CursorExpired, "انتهت صلاحية جلسة التصفح — يرجى التحديث"),
                _ => Envelope(400, FeedPageResult.CursorInvalid, "مؤشر التصفح غير صالح")
            };
        }

        private ObjectResult Envelope(int status, string code, string message) =>
            StatusCode(status, new { code, message, detail = message, errors = new { } });
    }
}
