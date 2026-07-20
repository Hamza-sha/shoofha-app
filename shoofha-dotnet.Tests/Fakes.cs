using System;
using System.Collections.Concurrent;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Microsoft.Extensions.Configuration;
using Shoofha.Application.Interfaces;
using Shoofha.Infrastructure.Data;

namespace Shoofha.Tests
{
    /// <summary>In-memory stand-in for Redis. No expiry enforcement — fine for
    /// logic tests (OTP attempt counting, refresh-token presence/absence).</summary>
    public class FakeRedisCache : IRedisCacheService
    {
        public readonly ConcurrentDictionary<string, object?> Store = new();

        public Task<T?> GetAsync<T>(string key)
        {
            if (Store.TryGetValue(key, out var v) && v is T t) return Task.FromResult<T?>(t);
            return Task.FromResult<T?>(default);
        }

        public Task SetAsync<T>(string key, T value, TimeSpan? expiration = null)
        {
            Store[key] = value;
            return Task.CompletedTask;
        }

        public Task RemoveAsync(string key)
        {
            Store.TryRemove(key, out _);
            return Task.CompletedTask;
        }
    }

    public class CapturingOtpSender : IOtpSender
    {
        public string? LastIdentifier;
        public string? LastCode;
        public Task<string> SendAsync(string identifier, string code)
        {
            LastIdentifier = identifier;
            LastCode = code;
            return Task.FromResult("dev_log");
        }
    }

    public class NullExternalVerifier : IExternalTokenVerifier
    {
        public ExternalIdentity? Google;
        public ExternalIdentity? Firebase;
        public Task<ExternalIdentity?> VerifyGoogleAsync(string idToken) => Task.FromResult(Google);
        public Task<ExternalIdentity?> VerifyFirebaseAsync(string idToken) => Task.FromResult(Firebase);
    }

    public class FakeStorage : IStorageService
    {
        public Task<string> UploadFileAsync(Stream fileStream, string fileName, string contentType)
            => Task.FromResult($"/uploads/{fileName}");
        public Task DeleteFileAsync(string fileUrl) => Task.CompletedTask;
    }

    public static class TestDb
    {
        public static ApplicationDbContext New()
        {
            var options = new DbContextOptionsBuilder<ApplicationDbContext>()
                .UseInMemoryDatabase(databaseName: Guid.NewGuid().ToString())
                // The in-memory provider has no real transactions; signup/create-account
                // call BeginTransaction. Ignore that warning so logic tests can run
                // (transaction becomes a no-op — atomicity is verified against real
                // Postgres in the runtime checks).
                .ConfigureWarnings(w => w.Ignore(InMemoryEventId.TransactionIgnoredWarning))
                .Options;
            return new ApplicationDbContext(options);
        }
    }

    /// <summary>In-memory ITrendingBackend: exercises the REAL weighting/cap
    /// logic in TrendingVelocityService without Redis.</summary>
    public class InMemoryTrendingBackend : ITrendingBackend
    {
        public bool Available = true;
        public bool IsAvailable => Available;

        public readonly ConcurrentDictionary<string, ConcurrentDictionary<string, double>> Hashes = new();
        public readonly ConcurrentDictionary<string, ConcurrentDictionary<string, double>> SortedSets = new();

        public Task<double> IncrementActorAsync(string hashKey, string field, double delta, TimeSpan ttl)
        {
            var hash = Hashes.GetOrAdd(hashKey, _ => new ConcurrentDictionary<string, double>());
            return Task.FromResult(hash.AddOrUpdate(field, delta, (_, v) => v + delta));
        }

        public Task IncrementScoreAsync(string sortedSetKey, string member, double delta, TimeSpan ttl)
        {
            var set = SortedSets.GetOrAdd(sortedSetKey, _ => new ConcurrentDictionary<string, double>());
            set.AddOrUpdate(member, delta, (_, v) => v + delta);
            return Task.CompletedTask;
        }

        public Task<System.Collections.Generic.IReadOnlyList<TrendingScore>> TopUnionAsync(
            System.Collections.Generic.IReadOnlyList<string> sortedSetKeys, int take)
        {
            var merged = new System.Collections.Generic.Dictionary<string, double>();
            foreach (var key in sortedSetKeys)
            {
                if (!SortedSets.TryGetValue(key, out var set)) continue;
                foreach (var kv in set)
                    merged[kv.Key] = merged.GetValueOrDefault(kv.Key) + kv.Value;
            }
            System.Collections.Generic.IReadOnlyList<TrendingScore> top = merged
                .OrderByDescending(kv => kv.Value)
                .ThenBy(kv => kv.Key, StringComparer.Ordinal)
                .Take(take)
                .Select(kv => new TrendingScore(kv.Key, kv.Value))
                .ToList();
            return Task.FromResult(top);
        }
    }

    public static class TestConfig
    {
        public static IConfiguration Jwt() => new ConfigurationBuilder()
            .AddInMemoryCollection(new System.Collections.Generic.Dictionary<string, string?>
            {
                ["JWT:SecretKey"] = "test_secret_key_at_least_32_characters_long_xyz",
                ["JWT:Issuer"] = "Shoofha",
                ["JWT:Audience"] = "ShoofhaUsers",
                ["JWT:AccessExpiryMinutes"] = "60"
            })
            .Build();
    }
}
