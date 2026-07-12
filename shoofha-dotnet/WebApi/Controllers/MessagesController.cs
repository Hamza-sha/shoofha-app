using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.WebApi.Filters;

namespace Shoofha.WebApi.Controllers
{
    /// <summary>
    /// Account-scoped messaging. The active Account is the public messaging identity; a User
    /// participates only through an Account. Access = active-account participation; SenderAccountId
    /// is server-set. Public User fields are never returned. buyer_store policy: one persistent
    /// conversation per (buyer account, store business account).
    /// </summary>
    [Authorize]
    [RequireAccountContext]
    [ApiController]
    [Route("api/v1")]
    public class MessagesController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IAccountContext _ctx;

        public MessagesController(ApplicationDbContext db, IAccountContext ctx)
        {
            _db = db;
            _ctx = ctx;
        }

        [HttpGet("conversations")]
        public async Task<IActionResult> ListConversations()
        {
            if (!_ctx.HasPermission(Permissions.MessagesView)) return Denied();

            var myParts = await _db.ConversationParticipants.AsNoTracking()
                .Where(p => p.AccountId == _ctx.AccountId && p.Status == "active")
                .ToListAsync();
            var convIds = myParts.Select(p => p.ConversationId).ToList();

            var convs = await _db.Conversations.AsNoTracking()
                .Where(c => convIds.Contains(c.Id))
                .OrderByDescending(c => c.LastMessageAt ?? c.UpdatedAt)
                .ToListAsync();

            var result = new List<ConversationDto>();
            foreach (var c in convs)
            {
                var myPart = myParts.First(p => p.ConversationId == c.Id);
                result.Add(new ConversationDto
                {
                    Id = c.Id,
                    Type = c.ConversationType,
                    Status = c.Status,
                    Counterpart = await CounterpartAsync(c.Id, _ctx.AccountId),
                    LastMessage = c.LastMessage,
                    LastMessageAt = c.LastMessageAt,
                    Muted = myPart.IsMuted,
                    UnreadCount = await UnreadAsync(c.Id, _ctx.AccountId, myPart.LastReadAt)
                });
            }
            return Ok(new { items = result, total = result.Count });
        }

        [HttpPost("conversations")]
        public async Task<IActionResult> CreateConversation([FromBody] CreateConversationRequestDto req)
        {
            if (!_ctx.HasPermission(Permissions.MessagesSend)) return Denied();

            var store = await _db.Stores.FindAsync(req.StoreId);
            if (store == null) return Error(404, "STORE_NOT_FOUND", "المتجر غير موجود");
            if (string.IsNullOrEmpty(store.AccountId))
                return Error(409, "STORE_NOT_LINKED", "المتجر غير مرتبط بحساب تجاري");
            if (store.AccountId == _ctx.AccountId)
                return Error(400, "CANNOT_MESSAGE_SELF", "لا يمكنك مراسلة متجرك");

            // One persistent buyer_store conversation per (buyer account, store).
            var existing = await _db.Conversations
                .FirstOrDefaultAsync(c => c.StoreId == req.StoreId && c.ConversationType == "buyer_store"
                    && _db.ConversationParticipants.Any(p => p.ConversationId == c.Id && p.AccountId == _ctx.AccountId));
            if (existing != null)
                return Ok(new { id = existing.Id });

            var buyerAccount = await _db.Accounts.FindAsync(_ctx.AccountId);
            var conv = new Conversation
            {
                ConversationType = "buyer_store",
                StoreId = req.StoreId,
                UserId = _ctx.UserId,               // legacy compat
                StoreName = store.Name,
                CustomerName = buyerAccount?.DisplayName ?? "عميل",
                Status = "active",
                LastMessageAt = null
            };
            _db.Conversations.Add(conv);
            _db.ConversationParticipants.Add(new ConversationParticipant { ConversationId = conv.Id, AccountId = _ctx.AccountId, ParticipantRole = "buyer" });
            _db.ConversationParticipants.Add(new ConversationParticipant { ConversationId = conv.Id, AccountId = store.AccountId, ParticipantRole = "seller" });
            await _db.SaveChangesAsync();
            return StatusCode(201, new { id = conv.Id });
        }

        [HttpGet("conversations/{id}")]
        public async Task<IActionResult> GetConversation(string id)
        {
            if (!await IsParticipantAsync(id)) return Forbidden();
            var c = await _db.Conversations.AsNoTracking().FirstOrDefaultAsync(x => x.Id == id);
            if (c == null) return Error(404, "CONVERSATION_NOT_FOUND", "المحادثة غير موجودة");
            var myPart = await MyPartAsync(id);
            return Ok(new ConversationDto
            {
                Id = c.Id, Type = c.ConversationType, Status = c.Status,
                Counterpart = await CounterpartAsync(c.Id, _ctx.AccountId),
                LastMessage = c.LastMessage, LastMessageAt = c.LastMessageAt,
                Muted = myPart?.IsMuted ?? false,
                UnreadCount = await UnreadAsync(c.Id, _ctx.AccountId, myPart?.LastReadAt)
            });
        }

        [HttpGet("conversations/{id}/messages")]
        public async Task<IActionResult> ListMessages(string id, [FromQuery] int page = 1, [FromQuery(Name = "per_page")] int perPage = 30)
        {
            if (!await IsParticipantAsync(id)) return Forbidden();
            perPage = Math.Clamp(perPage, 1, 100);

            var query = _db.Messages.AsNoTracking().Where(m => m.ConversationId == id && m.Status != "deleted");
            var total = await query.CountAsync();
            var msgs = await query.OrderByDescending(m => m.CreatedAt)
                .Skip((page - 1) * perPage).Take(perPage).ToListAsync();

            var accountIds = msgs.Where(m => m.SenderAccountId != null).Select(m => m.SenderAccountId!).Distinct().ToList();
            var accounts = await _db.Accounts.AsNoTracking().Where(a => accountIds.Contains(a.Id)).ToDictionaryAsync(a => a.Id, a => a);

            var items = msgs.Select(m => new MessageDto
            {
                Id = m.Id, ConversationId = m.ConversationId,
                SenderAccountId = m.SenderAccountId,
                Sender = m.SenderAccountId != null && accounts.TryGetValue(m.SenderAccountId, out var a) ? Safe(a) : null,
                MessageType = m.MessageType, Text = m.Text, ReplyToMessageId = m.ReplyToMessageId,
                Status = m.Status, IsMine = m.SenderAccountId == _ctx.AccountId, CreatedAt = m.CreatedAt
            }).ToList();

            return Ok(new { messages = items, total, page, per_page = perPage });
        }

        [HttpPost("conversations/{id}/messages")]
        public async Task<IActionResult> SendMessage(string id, [FromBody] SendMessageRequestDto req)
        {
            if (!_ctx.HasPermission(Permissions.MessagesSend)) return Denied();
            if (!await IsParticipantAsync(id)) return Forbidden();
            if (string.IsNullOrWhiteSpace(req.Text)) return Error(400, "EMPTY_MESSAGE", "لا يمكن إرسال رسالة فارغة");

            var conv = await _db.Conversations.FirstAsync(c => c.Id == id);
            var msg = new Message
            {
                ConversationId = id,
                SenderAccountId = _ctx.AccountId,  // server-set, never from client
                SenderId = _ctx.UserId,            // audit
                MessageType = req.MessageType ?? "text",
                Text = req.Text.Trim(),
                ReplyToMessageId = req.ReplyToMessageId,
                Status = "sent"
            };
            _db.Messages.Add(msg);
            conv.LastMessage = msg.Text.Length > 120 ? msg.Text.Substring(0, 120) : msg.Text;
            conv.LastMessageAt = msg.CreatedAt;
            conv.UpdatedAt = msg.CreatedAt;

            // Notify the OTHER participant account(s) — no message text in the payload.
            var others = await _db.ConversationParticipants
                .Where(p => p.ConversationId == id && p.AccountId != _ctx.AccountId && p.Status == "active")
                .ToListAsync();
            var senderAccount = await _db.Accounts.FindAsync(_ctx.AccountId);
            foreach (var other in others)
            {
                _db.Notifications.Add(new Notification
                {
                    RecipientAccountId = other.AccountId,
                    TriggeringAccountId = _ctx.AccountId,
                    UserId = _ctx.UserId, // legacy compat
                    Type = "message",
                    Title = senderAccount?.DisplayName ?? "رسالة جديدة",
                    Body = "لديك رسالة جديدة",
                    EntityType = "conversation",
                    EntityId = id,
                    DeepLinkRoute = $"/chat/{id}"
                });
            }
            await _db.SaveChangesAsync();

            return StatusCode(201, new MessageDto
            {
                Id = msg.Id, ConversationId = id, SenderAccountId = _ctx.AccountId,
                Sender = senderAccount != null ? Safe(senderAccount) : null,
                MessageType = msg.MessageType, Text = msg.Text, ReplyToMessageId = msg.ReplyToMessageId,
                Status = msg.Status, IsMine = true, CreatedAt = msg.CreatedAt
            });
        }

        [HttpPut("conversations/{id}/read")]
        public async Task<IActionResult> MarkRead(string id)
        {
            var part = await MyPartAsync(id);
            if (part == null) return Forbidden();
            var last = await _db.Messages.Where(m => m.ConversationId == id).OrderByDescending(m => m.CreatedAt).FirstOrDefaultAsync();
            part.LastReadMessageId = last?.Id;
            part.LastReadAt = DateTime.UtcNow;
            await _db.SaveChangesAsync();
            return Ok(new { status = "success" });
        }

        [HttpDelete("messages/{id}")]
        public async Task<IActionResult> DeleteMessage(string id)
        {
            if (!_ctx.HasPermission(Permissions.MessagesDeleteOwn)) return Denied();
            var msg = await _db.Messages.FirstOrDefaultAsync(m => m.Id == id);
            if (msg == null) return Error(404, "MESSAGE_NOT_FOUND", "الرسالة غير موجودة");
            if (msg.SenderAccountId != _ctx.AccountId) return Forbidden();

            msg.Status = "deleted";
            msg.DeletedAt = DateTime.UtcNow;
            msg.Text = ""; // scrub content
            await _db.SaveChangesAsync();
            return NoContent();
        }

        // ---- helpers ----
        private Task<bool> IsParticipantAsync(string convId) =>
            _db.ConversationParticipants.AnyAsync(p => p.ConversationId == convId && p.AccountId == _ctx.AccountId && p.Status == "active");

        private Task<ConversationParticipant?> MyPartAsync(string convId) =>
            _db.ConversationParticipants.FirstOrDefaultAsync(p => p.ConversationId == convId && p.AccountId == _ctx.AccountId && p.Status == "active");

        private async Task<SafeAccountIdentityDto?> CounterpartAsync(string convId, string myAccountId)
        {
            var other = await _db.ConversationParticipants.AsNoTracking()
                .FirstOrDefaultAsync(p => p.ConversationId == convId && p.AccountId != myAccountId);
            if (other == null) return null;
            var acc = await _db.Accounts.AsNoTracking().FirstOrDefaultAsync(a => a.Id == other.AccountId);
            return acc == null ? null : Safe(acc);
        }

        private Task<int> UnreadAsync(string convId, string accountId, DateTime? lastReadAt)
        {
            var q = _db.Messages.Where(m => m.ConversationId == convId && m.SenderAccountId != accountId && m.Status != "deleted");
            if (lastReadAt.HasValue) q = q.Where(m => m.CreatedAt > lastReadAt.Value);
            return q.CountAsync();
        }

        private static SafeAccountIdentityDto Safe(Account a) => new()
        {
            AccountId = a.Id, Username = a.Username, DisplayName = a.DisplayName,
            AvatarUrl = a.AvatarUrl, AccountType = a.AccountType, IsVerified = a.IsVerified
        };

        private IActionResult Denied() => Error(403, "ACCOUNT_PERMISSION_DENIED", "لا تملك الصلاحية المطلوبة");
        private IActionResult Forbidden() => Error(403, "ACCOUNT_ACCESS_DENIED", "لست طرفاً في هذه المحادثة");
        private IActionResult Error(int status, string code, string message) =>
            StatusCode(status, new { code, message, detail = message, errors = new { } });
    }
}
