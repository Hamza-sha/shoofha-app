using System;
using System.Text.Json;
using System.Threading.Tasks;
using StackExchange.Redis;
using Shoofha.Application.Interfaces;

namespace Shoofha.Infrastructure.Services
{
    public class RedisCacheService : IRedisCacheService
    {
        private readonly IConnectionMultiplexer _redis;
        private readonly IDatabase _database;

        public RedisCacheService(IConnectionMultiplexer redis)
        {
            _redis = redis;
            _database = redis.GetDatabase();
        }

        public async Task<T?> GetAsync<T>(string key)
        {
            // Fast-path when Redis is down: a cache read must degrade to a miss
            // immediately, not block callers on connection retries/timeouts
            // (measured ~12s/request on the feed path during a Redis outage).
            if (!_redis.IsConnected) return default;

            var value = await _database.StringGetAsync(key);
            if (value.IsNullOrEmpty)
            {
                return default;
            }

            return JsonSerializer.Deserialize<T>(value!);
        }

        public async Task SetAsync<T>(string key, T value, TimeSpan? expiration = null)
        {
            if (!_redis.IsConnected) return; // best-effort cache — skip, don't block

            var stringValue = JsonSerializer.Serialize(value);
            await _database.StringSetAsync(key, stringValue, expiration);
        }

        public async Task RemoveAsync(string key)
        {
            if (!_redis.IsConnected) return;
            await _database.KeyDeleteAsync(key);
        }
    }
}
