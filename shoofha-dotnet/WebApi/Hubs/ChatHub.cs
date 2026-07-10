using System;
using System.Linq;
using System.Security.Claims;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Application.Interfaces;

namespace Shoofha.WebApi.Hubs
{
    [Authorize]
    public class ChatHub : Hub
    {
        private readonly ApplicationDbContext _db;
        private readonly IPresenceService _presence;

        public ChatHub(ApplicationDbContext db, IPresenceService presence)
        {
            _db = db;
            _presence = presence;
        }

        public override async Task OnConnectedAsync()
        {
            var userId = Context.User?.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (!string.IsNullOrEmpty(userId))
            {
                await _presence.SetUserOnlineAsync(userId);
            }
            await base.OnConnectedAsync();
        }

        public override async Task OnDisconnectedAsync(Exception? exception)
        {
            var userId = Context.User?.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (!string.IsNullOrEmpty(userId))
            {
                await _presence.SetUserOfflineAsync(userId);
            }
            await base.OnDisconnectedAsync(exception);
        }

        public async Task SendMessage(string conversationId, string text)
        {
            var senderId = Context.User?.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(senderId)) return;

            var conversation = await _db.Conversations.FindAsync(conversationId);
            if (conversation == null) return;

            // Determine recipient (either the store owner or the customer)
            string recipientId;
            if (senderId == conversation.UserId)
            {
                // Customer is sender, merchant is recipient
                var store = await _db.Stores.FindAsync(conversation.StoreId);
                recipientId = store?.OwnerId ?? "";
            }
            else
            {
                // Merchant is sender, customer is recipient
                recipientId = conversation.UserId;
            }

            var message = new Message
            {
                ConversationId = conversationId,
                SenderId = senderId,
                Text = text,
                IsRead = false
            };

            conversation.LastMessage = text;
            conversation.UpdatedAt = DateTime.UtcNow;

            _db.Messages.Add(message);
            await _db.SaveChangesAsync();

            // Broadcast to the sender and recipient connections
            await Clients.User(senderId).SendAsync("ReceiveMessage", message);
            if (!string.IsNullOrEmpty(recipientId))
            {
                await Clients.User(recipientId).SendAsync("ReceiveMessage", message);
            }
        }

        public async Task SendTypingStatus(string conversationId, bool isTyping)
        {
            var senderId = Context.User?.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(senderId)) return;

            var conversation = await _db.Conversations.FindAsync(conversationId);
            if (conversation == null) return;

            string recipientId = (senderId == conversation.UserId) 
                ? (await _db.Stores.FindAsync(conversation.StoreId))?.OwnerId ?? ""
                : conversation.UserId;

            if (!string.IsNullOrEmpty(recipientId))
            {
                await Clients.User(recipientId).SendAsync("UserTyping", new { conversationId, isTyping });
            }
        }

        public async Task MarkAsRead(string conversationId)
        {
            var userId = Context.User?.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return;

            var conversation = await _db.Conversations.FindAsync(conversationId);
            if (conversation == null) return;

            // Mark all messages sent by the other user as read
            var unreadMessages = await _db.Messages
                .Where(m => m.ConversationId == conversationId && m.SenderId != userId && !m.IsRead)
                .ToListAsync();

            foreach (var msg in unreadMessages)
            {
                msg.IsRead = true;
            }

            if (unreadMessages.Count > 0)
            {
                await _db.SaveChangesAsync();
            }

            // Notify the other participant that messages are read
            string otherUserId = (userId == conversation.UserId) 
                ? (await _db.Stores.FindAsync(conversation.StoreId))?.OwnerId ?? ""
                : conversation.UserId;

            if (!string.IsNullOrEmpty(otherUserId))
            {
                await Clients.User(otherUserId).SendAsync("MessagesRead", new { conversationId });
            }
        }
    }
}
