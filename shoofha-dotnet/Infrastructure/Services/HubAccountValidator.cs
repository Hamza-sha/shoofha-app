using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Shoofha.Infrastructure.Data;

namespace Shoofha.Infrastructure.Services
{
    public record HubAccountContext(string AccountId, string AccountType, string MembershipRole);

    /// <summary>
    /// Live account-context validation for SignalR. Mirrors the REST AccountContextResolver
    /// rules: the connection's account must be an active account the user is an active member
    /// of. Re-checked on sensitive hub methods so revocation/suspension takes effect immediately
    /// on long-lived connections.
    /// </summary>
    public class HubAccountValidator
    {
        private readonly ApplicationDbContext _db;
        public HubAccountValidator(ApplicationDbContext db) => _db = db;

        public async Task<HubAccountContext?> ValidateAsync(string? userId, string? accountId)
        {
            if (string.IsNullOrEmpty(userId) || string.IsNullOrEmpty(accountId)) return null;

            var account = await _db.Accounts.AsNoTracking().FirstOrDefaultAsync(a => a.Id == accountId);
            if (account == null || account.Status != "active") return null;

            var membership = await _db.AccountMembers.AsNoTracking()
                .FirstOrDefaultAsync(m => m.AccountId == accountId && m.UserId == userId);
            if (membership == null || membership.Status != "active") return null;

            return new HubAccountContext(account.Id, account.AccountType, membership.MembershipRole);
        }

        public async Task<List<string>> ActiveConversationIdsAsync(string accountId) =>
            await _db.ConversationParticipants.AsNoTracking()
                .Where(p => p.AccountId == accountId && p.Status == "active")
                .Select(p => p.ConversationId).ToListAsync();

        public Task<bool> IsParticipantAsync(string accountId, string conversationId) =>
            _db.ConversationParticipants.AsNoTracking()
                .AnyAsync(p => p.AccountId == accountId && p.ConversationId == conversationId && p.Status == "active");
    }

    /// <summary>Canonical realtime event names (used by hub + clients).</summary>
    public static class RealtimeEvents
    {
        public const string MessageCreated = "message.created";
        public const string MessageUpdated = "message.updated";
        public const string MessageDeleted = "message.deleted";
        public const string ConversationRead = "conversation.read";
        public const string NotificationCreated = "notification.created";
        public const string NotificationRead = "notification.read";
        public const string UnreadCountsUpdated = "unread_counts.updated";
    }
}
