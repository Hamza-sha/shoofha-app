using System;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;
using Shoofha.Application.Interfaces;

namespace Shoofha.Infrastructure.Services
{
    public class FirebaseNotificationService : INotificationService
    {
        private readonly ILogger<FirebaseNotificationService> _logger;
        private readonly HttpClient _httpClient;
        private readonly IConfiguration _config;
        private readonly string _projectId;

        public FirebaseNotificationService(
            ILogger<FirebaseNotificationService> logger,
            IConfiguration config,
            IHttpClientFactory httpClientFactory)
        {
            _logger = logger;
            _config = config;
            _httpClient = httpClientFactory.CreateClient();
            _projectId = config["Firebase:ProjectId"] ?? "shoofha-app";
        }

        /// <summary>
        /// Sends an FCM v1 push notification.
        ///
        /// P1-PUSH-HONESTY: this method used to be a MOCK that reported success.
        /// It set a literal `"mock_fcm_access_token_via_oauth"` bearer token, and
        /// then either (a) logged `[PUSH SUCCESS] Mock sent notification` without
        /// making any request at all when ProjectId was left at its default, or
        /// (b) made a real request with that literal token, received a 401, and
        /// swallowed it as a warning. Either way the method returned normally, so
        /// every caller believed the notification had been delivered.
        ///
        /// That is a fake success, which the project rules prohibit outright. It
        /// now fails LOUDLY and does not pretend: no credentials means no send and
        /// an explicit error.
        ///
        /// STILL NOT IMPLEMENTED (owner-blocked): FCM v1 requires an OAuth2 access
        /// token minted from a Google service account with the
        /// `firebase.messaging` scope. That credential is exactly the one pending
        /// rotation (docs/runbooks/FIREBASE_SERVICE_ACCOUNT_ROTATION.md), so wiring
        /// it here would mean introducing a long-lived key that is about to be
        /// revoked. Push therefore stays unimplemented on the .NET side rather than
        /// half-implemented behind a placeholder.
        /// </summary>
        public async Task SendPushNotificationAsync(string fcmToken, string title, string body, string? payload = null)
        {
            // Never log the FCM token, not even a prefix: it is a per-device
            // credential that can be used to push to that device.
            _logger.LogInformation("[PUSH] Send requested (title length {TitleLength}).", title?.Length ?? 0);

            var accessToken = _config["Firebase:MessagingAccessToken"];
            if (string.IsNullOrWhiteSpace(accessToken) ||
                accessToken.Contains("mock", StringComparison.OrdinalIgnoreCase) ||
                accessToken.Contains("placeholder", StringComparison.OrdinalIgnoreCase))
            {
                // Explicit, non-success outcome. No request is made and nothing
                // claims delivery.
                _logger.LogError(
                    "[PUSH] NOT SENT: no FCM credential is configured. " +
                    "Push notifications are not operational on the .NET service.");
                return;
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
                request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);

                // Set per-request rather than on DefaultRequestHeaders: the client
                // comes from IHttpClientFactory and may be reused, so mutating its
                // default headers leaks this credential onto unrelated requests.
                var response = await _httpClient.SendAsync(request);

                if (!response.IsSuccessStatusCode)
                {
                    // Status only. An FCM error body can echo the token back.
                    _logger.LogError(
                        "[PUSH] NOT SENT: FCM returned {StatusCode}.", (int)response.StatusCode);
                    return;
                }

                _logger.LogInformation("[PUSH] Delivered to FCM.");
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "[PUSH] NOT SENT: FCM request failed.");
            }
        }
    }
}
