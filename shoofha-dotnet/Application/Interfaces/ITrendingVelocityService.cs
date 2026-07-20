using System;
using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;

namespace Shoofha.Application.Interfaces
{
    /// <summary>One accepted interaction contributing to trending velocity.</summary>
    public sealed record TrendingSignal(
        string ItemType, string ItemId, string ActorAccountId, string EventType, long? WatchTimeMs);

    public sealed record TrendingScore(string ItemId, double Score);

    /// <summary>
    /// Time-windowed engagement velocity (TRENDING_VELOCITY_V1). Rule-based
    /// weighted counters over rolling windows — explicitly NOT machine
    /// learning. Implementations must fail soft: recording errors are
    /// swallowed and TopAsync returns empty so the feed falls back to safe
    /// DB ordering.
    /// </summary>
    public interface ITrendingVelocityService
    {
        Task RecordAsync(TrendingSignal signal, CancellationToken ct = default);

        /// <summary>window: "5m" | "1h" | "24h". Empty result ⇒ caller falls back.</summary>
        Task<IReadOnlyList<TrendingScore>> TopAsync(
            string itemType, string window, int take, CancellationToken ct = default);
    }

    /// <summary>
    /// Minimal storage ops the velocity service needs, so the weighting/cap
    /// logic is one testable implementation over Redis or an in-memory double.
    /// </summary>
    public interface ITrendingBackend
    {
        bool IsAvailable { get; }

        /// <summary>HINCRBYFLOAT-style: bump an actor's contribution counter and
        /// return the NEW total (used for per-actor caps).</summary>
        Task<double> IncrementActorAsync(string hashKey, string field, double delta, TimeSpan ttl);

        /// <summary>ZINCRBY-style score bump on a windowed bucket.</summary>
        Task IncrementScoreAsync(string sortedSetKey, string member, double delta, TimeSpan ttl);

        /// <summary>Union the buckets and return the top members by summed score.</summary>
        Task<IReadOnlyList<TrendingScore>> TopUnionAsync(IReadOnlyList<string> sortedSetKeys, int take);
    }
}
