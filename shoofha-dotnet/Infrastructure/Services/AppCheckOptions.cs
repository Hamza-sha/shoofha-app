using System;
using System.Collections.Generic;

namespace Shoofha.Infrastructure.Services
{
    /// <summary>
    /// Configuration for Firebase App Check verification, bound from the
    /// `AppCheck` configuration section.
    ///
    /// Defaults are chosen so that adding this code changes NO runtime behaviour
    /// until the owner explicitly turns it on: <see cref="Enforce"/> is false, so
    /// tokens are verified and observed but never used to reject a request. That
    /// staged rollout is deliberate — switching straight to rejection would lock
    /// out every already-installed client that does not yet send a token, and no
    /// released build sends one today (`AppCheckService.getToken()` has no callers
    /// in the Flutter app).
    /// </summary>
    public sealed class AppCheckOptions
    {
        public const string SectionName = "AppCheck";

        /// <summary>Master switch. When false the middleware is a no-op.</summary>
        public bool Enabled { get; set; } = false;

        /// <summary>
        /// When true, a protected route with a missing or invalid token is
        /// REJECTED (401). When false, the failure is logged and the request
        /// proceeds — "monitor mode", the correct first stage of a rollout.
        /// </summary>
        public bool Enforce { get; set; } = false;

        /// <summary>
        /// The Firebase project NUMBER (not the project id). App Check tokens carry
        /// `aud: ["projects/&lt;number&gt;"]` and
        /// `iss: https://firebaseappcheck.googleapis.com/&lt;number&gt;`.
        ///
        /// Owner-supplied. Verification cannot succeed without it, and this file
        /// deliberately contains no default — a guessed or placeholder value would
        /// make every token appear invalid, or worse, appear valid against the
        /// wrong project.
        /// </summary>
        public string ProjectNumber { get; set; } = "";

        public string JwksUri { get; set; } =
            "https://firebaseappcheck.googleapis.com/v1/jwks";

        /// <summary>Tolerance for clock drift between the device and the server.</summary>
        public int ClockSkewSeconds { get; set; } = 60;

        /// <summary>How long a fetched JWKS document is reused.</summary>
        public int JwksCacheMinutes { get; set; } = 60;

        /// <summary>
        /// Minimum gap between FORCED refreshes triggered by an unknown `kid`.
        ///
        /// An unknown kid is attacker-controllable — anyone can mint a JWT with
        /// `kid: "whatever"` — so this is a rate limit, not a tuning knob. Without
        /// it, a stream of junk tokens would turn this service into a request
        /// amplifier against Google's JWKS endpoint. 60 seconds picks up a real key
        /// rotation promptly (versus waiting up to an hour for the cache) while
        /// capping the outbound rate at one fetch per minute regardless of load.
        /// </summary>
        public int ForcedRefreshIntervalSeconds { get; set; } = 60;

        /// <summary>
        /// Reject a token that has already been seen. Approximate replay
        /// protection — see FirebaseAppCheckTokenVerifier for exactly what this
        /// does and does not guarantee.
        /// </summary>
        public bool RejectReplayedTokens { get; set; } = false;

        /// <summary>
        /// Paths exempt from enforcement. Health, metrics and the Hangfire
        /// dashboard are infrastructure endpoints not called by the mobile app;
        /// the auth routes are exempt because a client must be able to sign in and
        /// recover even if attestation is failing, otherwise an App Check outage
        /// becomes a total lockout with no way back.
        /// </summary>
        public List<string> ExemptPathPrefixes { get; set; } = new()
        {
            "/health",
            "/metrics",
            "/hangfire",
            "/swagger",
            "/api/v1/payments/webhook", // server-to-server; Stripe cannot attest
            "/api/v1/auth"
        };

        /// <summary>
        /// Only meaningful outside Production. Lets a development build proceed
        /// without a token so local work and integration tests are possible.
        ///
        /// The middleware refuses to honour this in Production regardless of value,
        /// so a leaked `true` in a production config cannot become a global bypass.
        /// </summary>
        public bool AllowMissingTokenInDevelopment { get; set; } = true;

        public TimeSpan ClockSkew => TimeSpan.FromSeconds(Math.Max(0, ClockSkewSeconds));
        public TimeSpan JwksCacheDuration => TimeSpan.FromMinutes(Math.Max(1, JwksCacheMinutes));

        /// <summary>Floored at 1 second: a configured 0 would disable the rate limit
        /// entirely, which is the one value that must not be reachable.</summary>
        public TimeSpan ForcedRefreshInterval =>
            TimeSpan.FromSeconds(Math.Max(1, ForcedRefreshIntervalSeconds));

        public string ExpectedAudience => $"projects/{ProjectNumber}";
        public string ExpectedIssuer => $"https://firebaseappcheck.googleapis.com/{ProjectNumber}";

        public bool IsConfigured => !string.IsNullOrWhiteSpace(ProjectNumber);
    }
}
