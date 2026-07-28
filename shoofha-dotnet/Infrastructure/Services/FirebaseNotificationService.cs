using System;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;
using Shoofha.Application.Interfaces;

namespace Shoofha.Infrastructure.Services
{
    /// <summary>
    /// FCM v1 push sender.
    ///
    /// ═══ CURRENT STATUS: NOT IMPLEMENTED — no credential, no caller ═══
    ///
    /// This type cannot deliver a push today and does not pretend it can. It
    /// exists so the seam is honest and typed, not so the feature can be described
    /// as present.
    ///
    /// HISTORY (P1-PUSH-HONESTY). This was originally a MOCK that reported success:
    /// it set a literal `"mock_fcm_access_token_via_oauth"` bearer token and then
    /// either logged `[PUSH SUCCESS] Mock sent notification` without making any
    /// request, or made a real request with that literal token, received a 401, and
    /// swallowed it as a warning. Either way it returned normally.
    ///
    /// The first remediation pass removed the fake success LOGGING but left the
    /// method returning `Task`, so every failure path still returned normally and a
    /// caller still could not distinguish "sent" from "not sent". That is why the
    /// signature now returns <see cref="PushResult"/>: the fix for a silent failure
    /// is not a better log line, it is making the failure visible in the type.
    ///
    /// ═══ WHY THERE IS NO CREDENTIAL — and what the right one is ═══
    ///
    /// FCM v1 requires an OAuth2 access token with the
    /// `https://www.googleapis.com/auth/firebase.messaging` scope. Access tokens
    /// are SHORT-LIVED (about an hour), so a token cannot be a configuration value:
    /// a `Firebase:MessagingAccessToken` setting is stale within the hour, and the
    /// only way to keep it working is to paste a fresh one repeatedly. The previous
    /// version of this file read exactly such a setting. That static-token path has
    /// been REMOVED rather than left in place, because a config key that looks
    /// usable invites someone to paste a long-lived credential into it.
    ///
    /// The correct strategy, in preference order:
    ///
    ///   1. WORKLOAD IDENTITY (preferred). Run on infrastructure with an attached
    ///      Google service-account identity and let the metadata server mint tokens.
    ///      No key material exists anywhere, so none can leak or need rotating.
    ///
    ///   2. Service-account key mounted as a runtime SECRET (not a file in the
    ///      repo, not an env var holding the JSON), used to mint short-lived access
    ///      tokens locally via the Google Auth library. Rotatable.
    ///
    /// Neither is wired up here. The Firebase service-account key for this project
    /// is pending rotation (docs/runbooks/FIREBASE_SERVICE_ACCOUNT_ROTATION.md)
    /// because it was previously distributed in the project folder, so introducing
    /// a dependency on it now would mean building on a credential that must be
    /// revoked. No credential was created, requested, or stored while writing this.
    ///
    /// ═══ THERE ARE STILL NO CALLERS ═══
    ///
    /// Nothing in the API calls this. Push notification remains UNIMPLEMENTED and
    /// UNCONNECTED, and is recorded that way in the release gates. The typed result
    /// is what makes a future caller unable to assume delivery.
    /// </summary>
    public class FirebaseNotificationService : INotificationService
    {
        private readonly ILogger<FirebaseNotificationService> _logger;
        private readonly HttpClient _httpClient;
        private readonly IFcmAccessTokenProvider _tokenProvider;
        private readonly string _projectId;

        public FirebaseNotificationService(
            ILogger<FirebaseNotificationService> logger,
            IConfiguration config,
            IHttpClientFactory httpClientFactory,
            IFcmAccessTokenProvider tokenProvider)
        {
            _logger = logger;
            _httpClient = httpClientFactory.CreateClient();
            _tokenProvider = tokenProvider;
            _projectId = config["Firebase:ProjectId"] ?? "";
        }

        public async Task<PushResult> SendPushNotificationAsync(
            string fcmToken,
            string title,
            string body,
            string? payload = null,
            CancellationToken cancellationToken = default)
        {
            // Never log the FCM token, not even a prefix: it is a per-device
            // credential that can be used to push to that device.
            _logger.LogInformation("[PUSH] Send requested (title length {TitleLength}).", title?.Length ?? 0);

            if (string.IsNullOrWhiteSpace(fcmToken))
                return PushResult.Failed(PushStatus.InvalidRequest, "no device token");

            if (string.IsNullOrWhiteSpace(_projectId))
            {
                _logger.LogError("[PUSH] NOT SENT: Firebase:ProjectId is not configured.");
                return PushResult.Failed(PushStatus.NotConfigured, "project id missing");
            }

            string accessToken;
            try
            {
                var token = await _tokenProvider.GetAccessTokenAsync(cancellationToken);
                if (string.IsNullOrWhiteSpace(token))
                {
                    // The expected outcome today: no provider is wired up.
                    _logger.LogError(
                        "[PUSH] NOT SENT: no FCM credential is available. " +
                        "Push notifications are not operational on the .NET service.");
                    return PushResult.Failed(PushStatus.NotConfigured, "no access token available");
                }
                accessToken = token;
            }
            catch (OperationCanceledException)
            {
                throw;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "[PUSH] NOT SENT: access token acquisition failed.");
                return PushResult.Failed(PushStatus.TokenAcquisitionFailed, ex.GetType().Name);
            }

            try
            {
                var url = $"https://fcm.googleapis.com/v1/projects/{_projectId}/messages:send";

                var message = new
                {
                    message = new
                    {
                        token = fcmToken,
                        notification = new { title, body },
                        data = new { payload = payload ?? "" }
                    }
                };

                var json = JsonSerializer.Serialize(message);
                var content = new StringContent(json, Encoding.UTF8, "application/json");

                using var request = new HttpRequestMessage(HttpMethod.Post, url) { Content = content };

                // Set per-request rather than on DefaultRequestHeaders: the client
                // comes from IHttpClientFactory and may be reused, so mutating its
                // default headers leaks this credential onto unrelated requests.
                request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);

                var response = await _httpClient.SendAsync(request, cancellationToken);

                if (!response.IsSuccessStatusCode)
                {
                    // Status only. An FCM error body can echo the device token back.
                    _logger.LogError(
                        "[PUSH] NOT SENT: FCM returned {StatusCode}.", (int)response.StatusCode);

                    return PushResult.Failed(
                        PushStatus.Rejected, $"fcm status {(int)response.StatusCode}");
                }

                _logger.LogInformation("[PUSH] Delivered to FCM.");
                return PushResult.Delivered();
            }
            catch (OperationCanceledException)
            {
                throw;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "[PUSH] NOT SENT: FCM request failed.");
                return PushResult.Failed(PushStatus.TransportFailed, ex.GetType().Name);
            }
        }
    }

    /// <summary>
    /// Supplies a short-lived FCM access token.
    ///
    /// Abstracted so the credential strategy (workload identity vs. a mounted
    /// service-account key) is a deployment decision rather than a code change, and
    /// so tests can exercise every failure path without any real credential.
    /// </summary>
    public interface IFcmAccessTokenProvider
    {
        /// <summary>Returns a token, or null when none can be obtained.</summary>
        Task<string?> GetAccessTokenAsync(CancellationToken cancellationToken = default);
    }

    /// <summary>
    /// The registered provider: returns null, always.
    ///
    /// This is the honest representation of the current state — no credential is
    /// configured, so no token can be minted, so no push can be sent. It is a
    /// deliberate placeholder for the ABSENCE of an implementation, not a stub that
    /// pretends to be one, and it is why <see cref="FirebaseNotificationService"/>
    /// returns <see cref="PushStatus.NotConfigured"/> rather than appearing to work.
    ///
    /// Replacing this type with a real provider (workload identity or a mounted
    /// key) is the single change that makes push operational; nothing else in the
    /// service needs to move.
    /// </summary>
    public sealed class UnconfiguredFcmAccessTokenProvider : IFcmAccessTokenProvider
    {
        public Task<string?> GetAccessTokenAsync(CancellationToken cancellationToken = default) =>
            Task.FromResult<string?>(null);
    }
}
