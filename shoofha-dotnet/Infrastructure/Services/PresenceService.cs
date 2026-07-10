using System;
using System.Threading.Tasks;
using StackExchange.Redis;
using Shoofha.Application.Interfaces;

namespace Shoofha.Infrastructure.Services
{
    public class PresenceService : IPresenceService
    {
        private readonly IDatabase _db;
        private static readonly TimeSpan PresenceExpiry = TimeSpan.FromMinutes(2); // 2 minutes heartbeat fallback

        public PresenceService(IConnectionMultiplexer redis)
        {
            _db = redis.GetDatabase();
        }

        public async Task SetUserOnlineAsync(string userId)
        {
            if (string.IsNullOrEmpty(userId)) return;
            await _db.StringSetAsync($"user:presence:{userId}", "online", PresenceExpiry);
        }

        public async Task SetUserOfflineAsync(string userId)
        {
            if (string.IsNullOrEmpty(userId)) return;
            await _db.KeyDeleteAsync($"user:presence:{userId}");
        }

        public async Task<bool> IsUserOnlineAsync(string userId)
        {
            if (string.IsNullOrEmpty(userId)) return false;
            var val = await _db.StringGetAsync($"user:presence:{userId}");
            return !val.IsNullOrEmpty && val == "online";
        }
    }
}
