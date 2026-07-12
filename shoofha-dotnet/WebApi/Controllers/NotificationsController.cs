using System;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Infrastructure.Data;
using Shoofha.WebApi.Filters;

namespace Shoofha.WebApi.Controllers
{
    /// <summary>
    /// Account-scoped notifications. One record per Account event; delivery to devices is a
    /// separate fan-out (device tokens stay User-scoped). Only the active account's records
    /// are visible; another account of the same user sees none.
    /// </summary>
    [Authorize]
    [RequireAccountContext]
    [ApiController]
    [Route("api/v1/notifications")]
    public class NotificationsController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IAccountContext _ctx;

        public NotificationsController(ApplicationDbContext db, IAccountContext ctx)
        {
            _db = db;
            _ctx = ctx;
        }

        [HttpGet]
        public async Task<IActionResult> List([FromQuery] int page = 1, [FromQuery(Name = "per_page")] int perPage = 20)
        {
            if (!_ctx.HasPermission(Permissions.NotificationsView)) return Denied();
            perPage = Math.Clamp(perPage, 1, 100);

            var query = _db.Notifications.AsNoTracking().Where(n => n.RecipientAccountId == _ctx.AccountId);
            var total = await query.CountAsync();
            var unread = await query.CountAsync(n => !n.IsRead);
            var rows = await query.OrderByDescending(n => n.CreatedAt)
                .Skip((page - 1) * perPage).Take(perPage).ToListAsync();

            return Ok(new NotificationListResponseDto
            {
                Items = rows.Select(Map).ToList(),
                Total = total, UnreadCount = unread, Page = page, PerPage = perPage
            });
        }

        [HttpGet("unread-count")]
        public async Task<IActionResult> UnreadCount()
        {
            if (!_ctx.HasPermission(Permissions.NotificationsView)) return Denied();
            var count = await _db.Notifications.CountAsync(n => n.RecipientAccountId == _ctx.AccountId && !n.IsRead);
            return Ok(new { unread_count = count });
        }

        [HttpPut("{id}/read")]
        public async Task<IActionResult> MarkRead(string id)
        {
            var n = await _db.Notifications.FirstOrDefaultAsync(x => x.Id == id);
            if (n == null) return Error(404, "NOTIFICATION_NOT_FOUND", "الإشعار غير موجود");
            // Isolation: only the owning account can mark it read.
            if (n.RecipientAccountId != _ctx.AccountId) return Error(403, "ACCOUNT_ACCESS_DENIED", "لا تملك صلاحية الوصول");
            if (!n.IsRead) { n.IsRead = true; n.ReadAt = DateTime.UtcNow; await _db.SaveChangesAsync(); }
            return Ok(new { status = "success" });
        }

        [HttpPut("read-all")]
        public async Task<IActionResult> MarkAllRead()
        {
            var unread = await _db.Notifications
                .Where(n => n.RecipientAccountId == _ctx.AccountId && !n.IsRead).ToListAsync();
            foreach (var n in unread) { n.IsRead = true; n.ReadAt = DateTime.UtcNow; }
            if (unread.Count > 0) await _db.SaveChangesAsync();
            return Ok(new { status = "success", marked = unread.Count });
        }

        private static NotificationDto Map(Domain.Entities.Notification n) => new()
        {
            Id = n.Id, Type = n.Type, Title = n.Title, Body = n.Body,
            EntityType = n.EntityType, EntityId = n.EntityId, DeepLinkRoute = n.DeepLinkRoute,
            Priority = n.Priority, IsRead = n.IsRead, CreatedAt = n.CreatedAt, ReadAt = n.ReadAt
        };

        private IActionResult Denied() => Error(403, "ACCOUNT_PERMISSION_DENIED", "لا تملك الصلاحية المطلوبة");
        private IActionResult Error(int status, string code, string message) =>
            StatusCode(status, new { code, message, detail = message, errors = new { } });
    }
}
