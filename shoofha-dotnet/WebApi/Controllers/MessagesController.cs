using System;
using System.Collections.Generic;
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
    [Authorize]
    [ApiController]
    [Route("api/v1/messages")]
    public class MessagesController : ControllerBase
    {
        private readonly ApplicationDbContext _db;

        public MessagesController(ApplicationDbContext db)
        {
            _db = db;
        }

        [HttpGet("conversations")]
        public async Task<IActionResult> ListConversations()
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return Unauthorized();

            // Find conversations where user is customer or user is owner of the store
            var conversations = await _db.Conversations
                .AsNoTracking()
                .Where(c => c.UserId == userId || _db.Stores.Any(s => s.Id == c.StoreId && s.OwnerId == userId))
                .OrderByDescending(c => c.UpdatedAt)
                .ToListAsync();

            return Ok(conversations);
        }

        [HttpGet("{convId}")]
        public async Task<IActionResult> ListMessages(string convId, [FromQuery] int page = 1, [FromQuery] int perPage = 20)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            var conversation = await _db.Conversations.AsNoTracking().FirstOrDefaultAsync(c => c.Id == convId);

            if (conversation == null)
            {
                return NotFound(new { detail = "المحادثة غير موجودة" });
            }

            // Check if user is participant
            var isMerchant = await _db.Stores.AnyAsync(s => s.Id == conversation.StoreId && s.OwnerId == userId);
            if (conversation.UserId != userId && !isMerchant)
            {
                return Forbid();
            }

            var query = _db.Messages
                .AsNoTracking()
                .Where(m => m.ConversationId == convId);

            var total = await query.CountAsync();

            var messages = await query
                .OrderByDescending(m => m.CreatedAt)
                .Skip((page - 1) * perPage)
                .Take(perPage)
                .ToListAsync();

            // Format response matching client expectations
            var messageDtos = messages.Select(m => new
            {
                id = m.Id,
                conversation_id = m.ConversationId,
                sender_id = m.SenderId,
                text = m.Text,
                is_me = m.SenderId == userId,
                is_read = m.IsRead,
                created_at = m.CreatedAt
            }).ToList();

            return Ok(new
            {
                messages = messageDtos,
                total = total,
                page = page,
                per_page = perPage
            });
        }

        [HttpPost("conversations")]
        public async Task<IActionResult> CreateConversation([FromBody] CreateConvDto req)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return Unauthorized();

            var store = await _db.Stores.FindAsync(req.StoreId);
            if (store == null)
            {
                return BadRequest(new { detail = "المتجر المحدد غير موجود" });
            }

            var user = await _db.Users.FindAsync(userId);
            if (user == null) return Unauthorized();

            // Check if conversation already exists
            var existing = await _db.Conversations
                .FirstOrDefaultAsync(c => c.UserId == userId && c.StoreId == req.StoreId);

            if (existing != null)
            {
                return Ok(existing);
            }

            var conv = new Conversation
            {
                UserId = userId,
                StoreId = req.StoreId,
                CustomerName = user.Name,
                StoreName = store.Name,
                LastMessage = "",
                UpdatedAt = DateTime.UtcNow
            };

            _db.Conversations.Add(conv);
            await _db.SaveChangesAsync();

            return StatusCode(201, conv);
        }

        public class CreateConvDto
        {
            public string StoreId { get; set; } = null!;
        }
    }
}
