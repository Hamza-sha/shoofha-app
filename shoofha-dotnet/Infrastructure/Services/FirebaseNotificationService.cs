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
        private readonly string _projectId;

        public FirebaseNotificationService(
            ILogger<FirebaseNotificationService> logger,
            IConfiguration config,
            IHttpClientFactory httpClientFactory)
        {
            _logger = logger;
            _httpClient = httpClientFactory.CreateClient();
            _projectId = config["Firebase:ProjectId"] ?? "shoofha-app";
        }

        public async Task SendPushNotificationAsync(string fcmToken, string title, string body, string? payload = null)
        {
            _logger.LogInformation($"[PUSH NOTIFICATION] Sending to token {fcmToken.Substring(0, Math.Min(10, fcmToken.Length))}... Title: {title}");

            try
            {
                // FCM v1 Endpoint
                var url = $"https://fcm.googleapis.com/v1/projects/{_projectId}/messages:send";

                var message = new
                {
                    message = new
                    {
                        token = fcmToken,
                        notification = new
                        {
                            title = title,
                            body = body
                        },
                        data = new
                        {
                            payload = payload ?? ""
                        }
                    }
                };

                var json = JsonSerializer.Serialize(message);
                var content = new StringContent(json, Encoding.UTF8, "application/json");

                // Note: In production, you authenticate using Google credential bearer token.
                // We simulate/log the HTTP request and handle exceptions gracefully.
                _httpClient.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", "mock_fcm_access_token_via_oauth");

                // Send request (simulated mock check)
                if (_projectId != "shoofha-app")
                {
                    var response = await _httpClient.PostAsync(url, content);
                    if (!response.IsSuccessStatusCode)
                    {
                        var error = await response.Content.ReadAsStringAsync();
                        _logger.LogWarning($"FCM request failed: {error}");
                    }
                }
                else
                {
                    _logger.LogInformation($"[PUSH SUCCESS] Mock sent notification: {title} - {body}");
                }
            }
            catch (Exception ex)
            {
                _logger.LogError($"Error sending push notification: {ex.Message}");
            }
        }
    }
}
