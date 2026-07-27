using System;
using System.Collections.Generic;
using System.IO;
using System.IdentityModel.Tokens.Jwt;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Security.Claims;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.IdentityModel.Tokens;
using Shoofha.Application.Interfaces;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Controllers;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>
    /// HTTP-level tests for the upload endpoints' authentication boundary.
    ///
    /// The review asked for a REAL integration test proving an unauthenticated
    /// request is refused — not a reflection check that `[Authorize]` is present,
    /// which proves the attribute exists but nothing about whether the pipeline
    /// honours it.
    ///
    /// WHY NOT WebApplicationFactory&lt;Program&gt;: booting the real Program.cs
    /// requires PostgreSQL (Hangfire's storage is initialised at startup) and Redis.
    /// Neither exists in this environment — that is precisely why
    /// SignalREndToEndTests fails here. A test that cannot run proves nothing.
    ///
    /// So the host below is minimal but the parts under test are REAL: real
    /// routing, the real JWT bearer handler configured exactly as Program.cs
    /// configures it, real authentication middleware, real authorization
    /// middleware, and the real UploadController. Requests go over an actual HTTP
    /// pipeline through TestServer. What is substituted is only the storage
    /// backend and the database provider.
    /// </summary>
    public class UploadEndpointIntegrationTests : IAsyncLifetime
    {
        private const string Issuer = "Shoofha";
        private const string Audience = "ShoofhaUsers";
        private const string SecretKey = "test-only-signing-key-that-is-long-enough-for-hmac-sha256";

        private IHost _host = null!;
        private HttpClient _client = null!;

        public async Task InitializeAsync()
        {
            _host = await new HostBuilder()
                .ConfigureWebHost(web =>
                {
                    web.UseTestServer();

                    web.ConfigureServices(services =>
                    {
                        services.AddDbContext<ApplicationDbContext>(o => o
                            .UseInMemoryDatabase(Guid.NewGuid().ToString())
                            .ConfigureWarnings(w => w.Ignore(
                                Microsoft.EntityFrameworkCore.Diagnostics.InMemoryEventId.TransactionIgnoredWarning)));

                        services.AddSingleton<IStorageService, FakeStorage>();
                        services.AddScoped<IAccountContext, AccountContext>();
                        services.AddScoped<AccountContext>();
                        services.AddSingleton<AccountPermissionResolver>();

                        // Same scheme and validation parameters as Program.cs.
                        services.AddAuthentication(options =>
                        {
                            options.DefaultAuthenticateScheme = JwtBearerDefaults.AuthenticationScheme;
                            options.DefaultChallengeScheme = JwtBearerDefaults.AuthenticationScheme;
                        })
                        .AddJwtBearer(options =>
                        {
                            options.TokenValidationParameters = new TokenValidationParameters
                            {
                                ValidateIssuer = true,
                                ValidateAudience = true,
                                ValidateLifetime = true,
                                ValidateIssuerSigningKey = true,
                                ValidIssuer = Issuer,
                                ValidAudience = Audience,
                                IssuerSigningKey = new SymmetricSecurityKey(
                                    Encoding.ASCII.GetBytes(SecretKey))
                            };
                        });

                        services.AddAuthorization();

                        services.AddControllers()
                            .AddApplicationPart(typeof(UploadController).Assembly);
                    });

                    web.Configure(app =>
                    {
                        app.UseRouting();
                        app.UseAuthentication();
                        app.UseAuthorization();
                        app.UseEndpoints(e => e.MapControllers());
                    });
                })
                .StartAsync();

            _client = _host.GetTestClient();
        }

        public async Task DisposeAsync()
        {
            _client.Dispose();
            await _host.StopAsync();
            _host.Dispose();
        }

        private static MultipartFormDataContent Multipart()
        {
            var bytes = new byte[64];
            bytes[0] = 0xFF; bytes[1] = 0xD8; bytes[2] = 0xFF;   // JPEG

            var content = new MultipartFormDataContent();
            var file = new ByteArrayContent(bytes);
            file.Headers.ContentType = new MediaTypeHeaderValue("image/jpeg");
            content.Add(file, "file", "photo.jpg");
            return content;
        }

        private static string ExpiredToken()
        {
            var handler = new JwtSecurityTokenHandler();
            var descriptor = new SecurityTokenDescriptor
            {
                Issuer = Issuer,
                Audience = Audience,
                Expires = DateTime.UtcNow.AddMinutes(-10),
                NotBefore = DateTime.UtcNow.AddMinutes(-20),
                Subject = new ClaimsIdentity(new[] { new Claim("sub", "u1") }),
                SigningCredentials = new SigningCredentials(
                    new SymmetricSecurityKey(Encoding.ASCII.GetBytes(SecretKey)),
                    SecurityAlgorithms.HmacSha256)
            };
            return handler.WriteToken(handler.CreateToken(descriptor));
        }

        private static string ForeignlySignedToken()
        {
            var handler = new JwtSecurityTokenHandler();
            var descriptor = new SecurityTokenDescriptor
            {
                Issuer = Issuer,
                Audience = Audience,
                Expires = DateTime.UtcNow.AddMinutes(30),
                Subject = new ClaimsIdentity(new[] { new Claim("sub", "u1") }),
                SigningCredentials = new SigningCredentials(
                    new SymmetricSecurityKey(Encoding.ASCII.GetBytes(
                        "a-completely-different-key-that-is-also-long-enough-here")),
                    SecurityAlgorithms.HmacSha256)
            };
            return handler.WriteToken(handler.CreateToken(descriptor));
        }

        // ── The core assertion the review asked for ───────────────────────

        [Theory]
        [InlineData("/api/v1/upload/image")]
        [InlineData("/api/v1/upload/video")]
        public async Task An_unauthenticated_upload_is_refused_with_401(string path)
        {
            var response = await _client.PostAsync(path, Multipart());

            Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
        }

        [Fact]
        public async Task An_unauthenticated_delete_is_refused_with_401()
        {
            var request = new HttpRequestMessage(HttpMethod.Delete, "/api/v1/upload")
            {
                Content = new StringContent(
                    """{"object_key":"product_image/acc1/abc.jpg"}""",
                    Encoding.UTF8, "application/json")
            };

            var response = await _client.SendAsync(request);

            Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
        }

        [Fact]
        public async Task An_unauthenticated_upload_never_reaches_storage()
        {
            await _client.PostAsync("/api/v1/upload/image", Multipart());

            var storage = (FakeStorage)_host.Services.GetRequiredService<IStorageService>();
            Assert.Empty(storage.Uploaded);
        }

        // ── Bad credentials are also 401, not 500 or 200 ──────────────────

        [Fact]
        public async Task A_garbage_bearer_token_is_refused_with_401()
        {
            var request = new HttpRequestMessage(HttpMethod.Post, "/api/v1/upload/image")
            {
                Content = Multipart()
            };
            request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", "not-a-jwt");

            var response = await _client.SendAsync(request);

            Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
        }

        [Fact]
        public async Task An_expired_token_is_refused_with_401()
        {
            var request = new HttpRequestMessage(HttpMethod.Post, "/api/v1/upload/image")
            {
                Content = Multipart()
            };
            request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", ExpiredToken());

            var response = await _client.SendAsync(request);

            Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
        }

        [Fact]
        public async Task A_token_signed_with_another_key_is_refused_with_401()
        {
            // Correct issuer, correct audience, unexpired — but not signed by us.
            var request = new HttpRequestMessage(HttpMethod.Post, "/api/v1/upload/image")
            {
                Content = Multipart()
            };
            request.Headers.Authorization =
                new AuthenticationHeaderValue("Bearer", ForeignlySignedToken());

            var response = await _client.SendAsync(request);

            Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
        }

        [Fact]
        public async Task An_empty_bearer_value_is_refused_with_401()
        {
            var request = new HttpRequestMessage(HttpMethod.Post, "/api/v1/upload/image")
            {
                Content = Multipart()
            };
            request.Headers.TryAddWithoutValidation("Authorization", "Bearer ");

            var response = await _client.SendAsync(request);

            Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
        }

        // ── The route exists (so the 401s above are real refusals) ────────

        [Fact]
        public async Task The_upload_routes_are_actually_mapped()
        {
            // Without this, every assertion above could be passing because the
            // route does not exist — a 404 would be a very different result, and
            // "no route" is exactly the P1-UPLOAD-PARITY bug this endpoint fixed.
            var response = await _client.GetAsync("/api/v1/upload/image");

            // Mapped, but GET is not allowed on it.
            Assert.Equal(HttpStatusCode.MethodNotAllowed, response.StatusCode);
        }
    }
}
