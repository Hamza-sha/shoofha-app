using System.Threading.Tasks;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Logging.Abstractions;
using Shoofha.Application.DTOs;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Controllers;
using Xunit;

namespace Shoofha.Tests
{
    public class AuthControllerTests
    {
        private static AuthController Build(ApplicationDbContext db, FakeRedisCache cache, CapturingOtpSender otp)
        {
            var jwt = new JwtTokenGenerator(TestConfig.Jwt());
            return new AuthController(db, jwt, cache, otp, new NullExternalVerifier(),
                NullLogger<AuthController>.Instance);
        }

        private static int StatusOf(IActionResult r) => (r as ObjectResult)?.StatusCode ?? (r as StatusCodeResult)?.StatusCode ?? 200;

        [Fact]
        public async Task Signup_returns_tokens_without_password_hash()
        {
            using var db = TestDb.New();
            var cache = new FakeRedisCache();
            var ctrl = Build(db, cache, new CapturingOtpSender());

            var res = await ctrl.Signup(new SignupRequestDto
            { Name = "A", Email = "a@x.com", Password = "secret123" });

            var obj = Assert.IsType<ObjectResult>(res);
            Assert.Equal(201, obj.StatusCode);
            var token = Assert.IsType<TokenResponseDto>(obj.Value);
            Assert.False(string.IsNullOrEmpty(token.AccessToken));
            Assert.Equal("user", token.Role);
            // Sanity: TokenResponseDto has no PasswordHash member to leak.
            Assert.Null(typeof(TokenResponseDto).GetProperty("PasswordHash"));
        }

        [Fact]
        public async Task SendOtp_response_never_contains_the_code()
        {
            using var db = TestDb.New();
            var cache = new FakeRedisCache();
            var otp = new CapturingOtpSender();
            var ctrl = Build(db, cache, otp);

            var res = await ctrl.SendOtp(new SendOtpRequestDto { Email = "a@x.com" });
            var obj = Assert.IsType<OkObjectResult>(res);

            var json = System.Text.Json.JsonSerializer.Serialize(obj.Value);
            Assert.DoesNotContain("\"code\"", json);
            Assert.Contains("sent_via", json);
            // Code was generated and handed to the sender, not the caller.
            Assert.False(string.IsNullOrEmpty(otp.LastCode));
        }

        [Fact]
        public async Task VerifyOtp_locks_out_after_max_attempts()
        {
            using var db = TestDb.New();
            var cache = new FakeRedisCache();
            var ctrl = Build(db, cache, new CapturingOtpSender());
            cache.Store["otp:a@x.com"] = "111111";

            for (int i = 0; i < 5; i++)
            {
                var wrong = await ctrl.VerifyOtp(new VerifyOtpRequestDto { Email = "a@x.com", Code = "000000" });
                Assert.Equal(400, StatusOf(wrong));
            }

            var locked = await ctrl.VerifyOtp(new VerifyOtpRequestDto { Email = "a@x.com", Code = "111111" });
            Assert.Equal(429, StatusOf(locked));
        }

        [Fact]
        public async Task VerifyOtp_success_consumes_code_and_marks_verified()
        {
            using var db = TestDb.New();
            var user = new User { Name = "A", Email = "a@x.com", PasswordHash = "x", IsVerified = false };
            db.Users.Add(user);
            await db.SaveChangesAsync();

            var cache = new FakeRedisCache();
            var ctrl = Build(db, cache, new CapturingOtpSender());
            cache.Store["otp:a@x.com"] = "222222";

            var res = await ctrl.VerifyOtp(new VerifyOtpRequestDto { Email = "a@x.com", Code = "222222" });
            Assert.Equal(200, StatusOf(res));
            Assert.False(cache.Store.ContainsKey("otp:a@x.com"));
            Assert.True((await db.Users.FindAsync(user.Id))!.IsVerified);
        }

        [Fact]
        public async Task SendOtp_enforces_resend_cooldown()
        {
            using var db = TestDb.New();
            var cache = new FakeRedisCache();
            var ctrl = Build(db, cache, new CapturingOtpSender());

            var first = await ctrl.SendOtp(new SendOtpRequestDto { Email = "a@x.com" });
            Assert.Equal(200, StatusOf(first));

            var second = await ctrl.SendOtp(new SendOtpRequestDto { Email = "a@x.com" });
            Assert.Equal(429, StatusOf(second));
        }
    }
}
