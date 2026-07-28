using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Shoofha.Application.Interfaces;
using Shoofha.Infrastructure.Services;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>
    /// Push delivery truthfulness.
    ///
    /// The review finding: SendPushNotificationAsync returned a bare Task and
    /// logged its failures, so a caller could not tell "delivered" from "nothing
    /// was sent". A logged failure the calling code cannot observe is a silent
    /// failure with extra steps.
    ///
    /// Every test below asserts on the RETURNED RESULT, because that is the thing a
    /// caller can act on. NO REAL CREDENTIAL IS USED OR NEEDED — the token provider
    /// and the HTTP handler are both substituted.
    /// </summary>
    public class PushDeliveryTests
    {
        private sealed class StubTokenProvider : IFcmAccessTokenProvider
        {
            public string? Token;
            public Exception? Throws;

            public Task<string?> GetAccessTokenAsync(CancellationToken ct = default)
            {
                if (Throws != null) throw Throws;
                return Task.FromResult(Token);
            }
        }

        private sealed class StubHandler : HttpMessageHandler
        {
            public HttpStatusCode Status = HttpStatusCode.OK;
            public Exception? Throws;
            public int Calls;
            public HttpRequestMessage? LastRequest;

            protected override Task<HttpResponseMessage> SendAsync(
                HttpRequestMessage request, CancellationToken cancellationToken)
            {
                Calls++;
                LastRequest = request;
                if (Throws != null) throw Throws;
                return Task.FromResult(new HttpResponseMessage(Status)
                {
                    Content = new StringContent("{}")
                });
            }
        }

        private sealed class StubHttpClientFactory : IHttpClientFactory
        {
            private readonly HttpMessageHandler _handler;
            public StubHttpClientFactory(HttpMessageHandler handler) => _handler = handler;
            public HttpClient CreateClient(string name) => new(_handler, disposeHandler: false);
        }

        private static FirebaseNotificationService Build(
            IFcmAccessTokenProvider provider,
            HttpMessageHandler handler,
            string? projectId = "shoofha-test")
        {
            var config = new ConfigurationBuilder()
                .AddInMemoryCollection(new Dictionary<string, string?>
                {
                    ["Firebase:ProjectId"] = projectId
                })
                .Build();

            return new FirebaseNotificationService(
                NullLogger<FirebaseNotificationService>.Instance,
                config,
                new StubHttpClientFactory(handler),
                provider);
        }

        // ── Missing configuration ─────────────────────────────────────────

        [Fact]
        public async Task With_no_credential_the_result_says_not_configured()
        {
            var handler = new StubHandler();
            var svc = Build(new StubTokenProvider { Token = null }, handler);

            var result = await svc.SendPushNotificationAsync("device-token", "t", "b");

            // The current, real state of the service.
            Assert.False(result.IsDelivered);
            Assert.Equal(PushStatus.NotConfigured, result.Status);

            // And crucially: no request was attempted, so nothing could have been
            // half-sent.
            Assert.Equal(0, handler.Calls);
        }

        [Fact]
        public async Task With_no_project_id_the_result_says_not_configured()
        {
            var handler = new StubHandler();
            var svc = Build(new StubTokenProvider { Token = "valid" }, handler, projectId: null);

            var result = await svc.SendPushNotificationAsync("device-token", "t", "b");

            Assert.False(result.IsDelivered);
            Assert.Equal(PushStatus.NotConfigured, result.Status);
            Assert.Equal(0, handler.Calls);
        }

        [Fact]
        public async Task The_registered_provider_is_the_unconfigured_one()
        {
            // Pins the honest default: the service as wired in Program.cs cannot
            // send. If someone registers a real provider, this test should be
            // updated deliberately, not drift.
            var provider = new UnconfiguredFcmAccessTokenProvider();
            Assert.Null(await provider.GetAccessTokenAsync());
        }

        // ── Token acquisition failure ─────────────────────────────────────

        [Fact]
        public async Task A_failing_token_provider_is_reported_not_swallowed()
        {
            var handler = new StubHandler();
            var svc = Build(
                new StubTokenProvider { Throws = new InvalidOperationException("metadata server unreachable") },
                handler);

            var result = await svc.SendPushNotificationAsync("device-token", "t", "b");

            Assert.False(result.IsDelivered);
            Assert.Equal(PushStatus.TokenAcquisitionFailed, result.Status);
            Assert.Equal(0, handler.Calls);
        }

        // ── FCM rejection ─────────────────────────────────────────────────

        [Theory]
        [InlineData(HttpStatusCode.Unauthorized)]
        [InlineData(HttpStatusCode.Forbidden)]
        [InlineData(HttpStatusCode.NotFound)]        // unregistered device token
        [InlineData(HttpStatusCode.TooManyRequests)]
        [InlineData(HttpStatusCode.InternalServerError)]
        public async Task An_fcm_rejection_is_never_reported_as_delivered(HttpStatusCode status)
        {
            var handler = new StubHandler { Status = status };
            var svc = Build(new StubTokenProvider { Token = "valid" }, handler);

            var result = await svc.SendPushNotificationAsync("device-token", "t", "b");

            // The original defect: a 401 was swallowed as a warning and the method
            // returned normally, so the caller believed it had been delivered.
            Assert.False(result.IsDelivered);
            Assert.Equal(PushStatus.Rejected, result.Status);
        }

        [Fact]
        public async Task A_transport_failure_is_reported()
        {
            var handler = new StubHandler { Throws = new HttpRequestException("connection reset") };
            var svc = Build(new StubTokenProvider { Token = "valid" }, handler);

            var result = await svc.SendPushNotificationAsync("device-token", "t", "b");

            Assert.False(result.IsDelivered);
            Assert.Equal(PushStatus.TransportFailed, result.Status);
        }

        // ── Success ───────────────────────────────────────────────────────

        [Fact]
        public async Task A_successful_response_reports_delivered()
        {
            var handler = new StubHandler { Status = HttpStatusCode.OK };
            var svc = Build(new StubTokenProvider { Token = "valid" }, handler);

            var result = await svc.SendPushNotificationAsync("device-token", "t", "b");

            Assert.True(result.IsDelivered);
            Assert.Equal(PushStatus.Delivered, result.Status);
            Assert.Equal(1, handler.Calls);
        }

        [Fact]
        public async Task The_credential_is_attached_per_request_not_to_the_shared_client()
        {
            var handler = new StubHandler();
            var svc = Build(new StubTokenProvider { Token = "secret-token" }, handler);

            await svc.SendPushNotificationAsync("device-token", "t", "b");

            // On the request, not on DefaultRequestHeaders: the client comes from
            // IHttpClientFactory and may be reused, so a default header would leak
            // this credential onto unrelated requests.
            Assert.Equal("secret-token", handler.LastRequest!.Headers.Authorization!.Parameter);
        }

        // ── Bad input ─────────────────────────────────────────────────────

        [Theory]
        [InlineData("")]
        [InlineData("   ")]
        public async Task A_missing_device_token_is_reported_as_invalid(string deviceToken)
        {
            var handler = new StubHandler();
            var svc = Build(new StubTokenProvider { Token = "valid" }, handler);

            var result = await svc.SendPushNotificationAsync(deviceToken, "t", "b");

            Assert.False(result.IsDelivered);
            Assert.Equal(PushStatus.InvalidRequest, result.Status);
            Assert.Equal(0, handler.Calls);
        }

        // ── Cancellation ──────────────────────────────────────────────────

        [Fact]
        public async Task Cancellation_propagates_rather_than_looking_like_a_failure()
        {
            var handler = new StubHandler();
            var svc = Build(new StubTokenProvider { Token = "valid" }, handler);

            using var cts = new CancellationTokenSource();
            cts.Cancel();

            // A cancelled request is not a delivery failure to report on — it is the
            // caller going away. Collapsing it into TransportFailed would invent a
            // provider problem that did not happen.
            await Assert.ThrowsAnyAsync<OperationCanceledException>(() =>
                svc.SendPushNotificationAsync("device-token", "t", "b", null, cts.Token));
        }

        // ── The result type itself ────────────────────────────────────────

        [Fact]
        public void A_failure_cannot_be_constructed_as_delivered()
        {
            // Guards the one way this whole mechanism could be defeated: a caller
            // building a "failure" that reports success.
            Assert.Throws<ArgumentException>(() => PushResult.Failed(PushStatus.Delivered));
        }

        [Fact]
        public void Only_delivered_counts_as_delivered()
        {
            foreach (PushStatus status in Enum.GetValues<PushStatus>())
            {
                if (status == PushStatus.Delivered) continue;
                Assert.False(new PushResult(status).IsDelivered);
            }

            Assert.True(PushResult.Delivered().IsDelivered);
        }

        // ── The feature is still unimplemented ────────────────────────────

        [Fact]
        public void Push_has_no_callers_in_the_api()
        {
            // The interface is typed and honest, but nothing calls it. This test
            // documents that as a fact rather than leaving the reader to assume the
            // feature works because the plumbing exists. It is intentionally an
            // assertion about the CURRENT state; wiring a real caller should make
            // someone update it deliberately.
            var callers = System.Reflection.Assembly
                .GetAssembly(typeof(Shoofha.WebApi.Controllers.NotificationsController))!
                .GetTypes()
                .Where(t => t.GetConstructors()
                    .Any(c => c.GetParameters()
                        .Any(p => p.ParameterType == typeof(INotificationService))))
                .ToList();

            Assert.Empty(callers);
        }
    }
}
