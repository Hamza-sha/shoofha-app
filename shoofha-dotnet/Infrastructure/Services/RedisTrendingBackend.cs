using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using StackExchange.Redis;
using Shoofha.Application.Interfaces;

namespace Shoofha.Infrastructure.Services
{
    /// <summary>
    /// Redis backing for trending velocity: HINCRBYFLOAT actor counters,
    /// ZINCRBY bucket scores, ZUNIONSTORE for window queries (materialized into
    /// a 30-second query-cache key to keep hot paths cheap). Every op fails
    /// soft — the service treats errors as "no data".
    /// </summary>
    public class RedisTrendingBackend : ITrendingBackend
    {
        private readonly IConnectionMultiplexer _redis;

        public RedisTrendingBackend(IConnectionMultiplexer redis) => _redis = redis;

        public bool IsAvailable => _redis.IsConnected;

        public async Task<double> IncrementActorAsync(string hashKey, string field, double delta, TimeSpan ttl)
        {
            var db = _redis.GetDatabase();
            var total = await db.HashIncrementAsync(hashKey, field, delta);
            await db.KeyExpireAsync(hashKey, ttl, when: ExpireWhen.HasNoExpiry);
            return total;
        }

        public async Task IncrementScoreAsync(string sortedSetKey, string member, double delta, TimeSpan ttl)
        {
            var db = _redis.GetDatabase();
            await db.SortedSetIncrementAsync(sortedSetKey, member, delta);
            await db.KeyExpireAsync(sortedSetKey, ttl, when: ExpireWhen.HasNoExpiry);
        }

        public async Task<IReadOnlyList<TrendingScore>> TopUnionAsync(
            IReadOnlyList<string> sortedSetKeys, int take)
        {
            var db = _redis.GetDatabase();

            // Materialize the union briefly; repeated feed assemblies within
            // 30s reuse it instead of re-unioning dozens of buckets.
            var unionKey = $"trend:u:{Hash(sortedSetKeys)}";
            if (!await db.KeyExistsAsync(unionKey))
            {
                await db.SortedSetCombineAndStoreAsync(SetOperation.Union, unionKey,
                    sortedSetKeys.Select(k => (RedisKey)k).ToArray());
                await db.KeyExpireAsync(unionKey, TimeSpan.FromSeconds(30));
            }

            var entries = await db.SortedSetRangeByRankWithScoresAsync(
                unionKey, 0, take - 1, Order.Descending);
            return entries.Select(e => new TrendingScore(e.Element.ToString(), e.Score)).ToList();
        }

        private static string Hash(IReadOnlyList<string> keys)
        {
            unchecked
            {
                ulong h = 1469598103934665603UL;
                foreach (var key in keys)
                foreach (var c in key)
                {
                    h ^= c;
                    h *= 1099511628211UL;
                }
                return h.ToString("x16");
            }
        }
    }
}
