using System;
using System.Linq;
using System.Security.Claims;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.SignalR;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Application.Interfaces;
using Shoofha.Infrastructure.Services;

namespace Shoofha.WebApi.Hubs
{
    /// <summary>
    /// Account-scoped realtime chat. The connection authenticates the User (JWT via
    /// access_token query param) AND binds to a single active Account (account_id query param),
    /// validated live on connect. The connection's account is immutable — switching accounts
    /// means reconnecting. Membership is re-validated on every sensitive method so
    /// revocation/suspension blocks the next action.
    /// </summary>
    [Authorize]
    public class ChatHub : Hub
    {
        private const string AccountKey = "AccountId";

        private readonly ApplicationDbContext _db;
        private readonly IPresenceService _presence;
        private readonly HubAccountValidator _validator;

        public ChatHub(ApplicationDbContext db, IPresenceService presence, HubAccountValidator validator)
        {
            _db = db;
            _presence = presence;
            _validator = validator;
        }

        private string? UserId => Context.User?.FindFirst(ClaimTypes.NameIdentifier)?.Value;

        public override async Task OnConnectedAsync()
        {
            var accountId = Context.GetHttpContext()?.Request.Query["account_id"].ToString();
            var ctx = await _validator.ValidateAsync(UserId, accountId);
            if (ctx == null)
            {
                // Not an active member of a valid active account → refuse the connection.
                Context.Abort();
                return;
            }

            Context.Items[AccountKey] = ctx.AccountId;

            // Join ONLY server-authorized groups: the account group + the account's
            // active conversation groups. Never a group by raw client request.
            await Groups.AddToGroupAsync(Context.ConnectionId, $"account:{ctx.AccountId}");
            foreach (var convId in await _validator.ActiveConversationIdsAsync(ctx.AccountId))
                await Groups.AddToGroupAsync(Context.ConnectionId, $"conversation:{convId}");

            if (!string.IsNullOrEmpty(UserId)) await _presence.SetUserOnlineAsync(UserId);
            await base.OnConnectedAsync();
        }

        public override async Task OnDisconnectedAsync(Exception? exception)
        {
            if (!string.IsNullOrEmpty(UserId)) await _presence.SetUserOfflineAsync(UserId);
            await base.OnDisconnectedAsync(exception);
        }

        /// <summary>Send a message in a conversation the connection's account participates in.
        /// Re-validates membership + participation live (immediate revocation).</summary>
        public async Task SendMessage(string conversationId, string text)
        {
            var accountId = Context.Items[AccountKey] as string;
            var ctx = await _validator.ValidateAsync(UserId, accountId); // live re-check
            if (ctx == null) throw new HubException("ACCOUNT_ACCESS_DENIED");
            if (string.IsNullOrWhiteSpace(text)) return;
            if (!await _validator.IsParticipantAsync(ctx.AccountId, conversationId))
                throw new HubException("ACCOUNT_ACCESS_DENIED");

            var msg = new Message
            {
                ConversationId = conversationId,
                SenderAccountId = ctx.AccountId, // server-set
                SenderId = UserId!,              // audit
                Text = text.Trim(),
                Status = "sent"
            };
            _db.Messages.Add(msg);
            var conv = await _db.Conversations.FindAsync(conversationId);
            if (conv != null) { conv.LastMessage = msg.Text; conv.LastMessageAt = msg.CreatedAt; conv.UpdatedAt = msg.CreatedAt; }
            await _db.SaveChangesAsync();

            // Broadcast a SAFE DTO to the conversation group only.
            await Clients.Group($"conversation:{conversationId}").SendAsync(RealtimeEvents.MessageCreated, new
            {
                id = msg.Id,
                conversation_id = conversationId,
                sender_account_id = ctx.AccountId,
                message_type = msg.MessageType,
                text = msg.Text,
                created_at = msg.CreatedAt
            });
        }

        /// <summary>Explicitly (re-)join a conversation group — only if authorized.</summary>
        public async Task JoinConversation(string conversationId)
        {
            var accountId = Context.Items[AccountKey] as string;
            var ctx = await _validator.ValidateAsync(UserId, accountId);
            if (ctx == null) throw new HubException("ACCOUNT_ACCESS_DENIED");
            if (!await _validator.IsParticipantAsync(ctx.AccountId, conversationId))
                throw new HubException("ACCOUNT_ACCESS_DENIED");
            await Groups.AddToGroupAsync(Context.ConnectionId, $"conversation:{conversationId}");
        }

        public async Task SendTyping(string conversationId, bool isTyping)
        {
            var accountId = Context.Items[AccountKey] as string;
            var ctx = await _validator.ValidateAsync(UserId, accountId);
            if (ctx == null) return;
            if (!await _validator.IsParticipantAsync(ctx.AccountId, conversationId)) return;
            await Clients.OthersInGroup($"conversation:{conversationId}")
                .SendAsync("UserTyping", new { conversation_id = conversationId, account_id = ctx.AccountId, is_typing = isTyping });
        }
    }
}
