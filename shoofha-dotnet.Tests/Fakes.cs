using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading;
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

    /// <summary>
    /// In-memory stand-in for object storage. Records what was written so upload
    /// tests can assert on the generated object key and the SERVER-DETECTED
    /// content type without touching a real bucket.
    /// </summary>
    public class FakeStorage : IStorageService
    {
        /// <summary>Flip to false to exercise the fail-closed
        /// STORAGE_NOT_CONFIGURED path.</summary>
        public bool Configured = true;

        /// <summary>Set to throw from UploadObjectAsync, to exercise rollback and
        /// the "never fabricate a URL on failure" behaviour.</summary>
        public Exception? UploadThrows;

        public readonly List<(string Key, string ContentType, long Length)> Uploaded = new();
        public readonly List<string> Deleted = new();

        public bool IsConfigured => Configured;

        public string PublicUrlFor(string objectKey) => $"https://cdn.test/{objectKey}";

        public Task<string> UploadFileAsync(Stream fileStream, string fileName, string contentType)
            => Task.FromResult($"/uploads/{fileName}");

        public Task DeleteFileAsync(string fileUrl) => Task.CompletedTask;

        public Task<string> UploadObjectAsync(
            Stream content, string objectKey, string contentType, CancellationToken cancellationToken = default)
        {
            if (UploadThrows != null) throw UploadThrows;
            Uploaded.Add((objectKey, contentType, content.Length));
            return Task.FromResult(PublicUrlFor(objectKey));
        }

        public Task DeleteObjectAsync(string objectKey, CancellationToken cancellationToken = default)
        {
            Deleted.Add(objectKey);
            return Task.CompletedTask;
        }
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
