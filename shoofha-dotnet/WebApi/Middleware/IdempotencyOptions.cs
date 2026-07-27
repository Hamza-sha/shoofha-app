using System;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;

namespace Shoofha.WebApi.Middleware
{
    /// <summary>
    /// Timing policy for the idempotency claim protocol.
    ///
    /// Every value here is a BOUND on how long something may block or stay claimed.
    /// They are configurable because the right numbers depend on how long the
    /// protected actions actually take on the deployment target, and because the
    /// tests need a lease measured in milliseconds to exercise stale-claim recovery
    /// without waiting a minute.
    /// </summary>
    public sealed record IdempotencyOptions(
        TimeSpan ClaimLease,
        TimeSpan WaitTimeout,
        TimeSpan PollInterval,
        int RetryAfterSeconds)
    {
        public const string SectionName = "Idempotency";

        /// <summary>
        /// How long a claim is honoured before it is treated as abandoned.
        ///
        /// Too short and a genuinely slow action gets executed twice; too long and a
        /// process that died mid-request blocks that key until it expires. 60s is
        /// comfortably longer than any protected action (order creation is a single
        /// short transaction) and short enough that a crash is recoverable within
        /// one client retry cycle.
        /// </summary>
        public static readonly TimeSpan DefaultClaimLease = TimeSpan.FromSeconds(60);

        /// <summary>How long a losing request waits for the winner before being told
        /// to retry. Bounded so a caller cannot hold a request thread open by
        /// claiming a key and never finishing.</summary>
        public static readonly TimeSpan DefaultWaitTimeout = TimeSpan.FromSeconds(5);

        public static readonly TimeSpan DefaultPollInterval = TimeSpan.FromMilliseconds(100);

        public static IdempotencyOptions Default => new(
            DefaultClaimLease, DefaultWaitTimeout, DefaultPollInterval, RetryAfterSeconds: 2);

        public static IdempotencyOptions From(IServiceProvider services)
        {
            var config = services.GetService<IConfiguration>();
            if (config == null) return Default;

            var section = config.GetSection(SectionName);

            return new IdempotencyOptions(
                ClaimLease: Seconds(section["ClaimLeaseSeconds"], DefaultClaimLease),
                WaitTimeout: Seconds(section["WaitTimeoutSeconds"], DefaultWaitTimeout),
                PollInterval: Milliseconds(section["PollIntervalMilliseconds"], DefaultPollInterval),
                RetryAfterSeconds: Int(section["RetryAfterSeconds"], 2));
        }

        private static TimeSpan Seconds(string? raw, TimeSpan fallback) =>
            double.TryParse(raw, out var value) && value > 0
                ? TimeSpan.FromSeconds(value)
                : fallback;

        private static TimeSpan Milliseconds(string? raw, TimeSpan fallback) =>
            double.TryParse(raw, out var value) && value > 0
                ? TimeSpan.FromMilliseconds(value)
                : fallback;

        private static int Int(string? raw, int fallback) =>
            int.TryParse(raw, out var value) && value > 0 ? value : fallback;
    }
}
