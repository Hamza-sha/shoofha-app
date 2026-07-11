using System;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;

namespace Shoofha.WebApi.Controllers
{
    [ApiController]
    [Route("api/v1/auth")]
    [EnableRateLimiting("auth")]
    public class AuthController : ControllerBase
    {
        private const int OtpTtlMinutes = 5;
        private const int OtpResendCooldownSeconds = 60;
        private const int OtpMaxAttempts = 5;

        private readonly ApplicationDbContext _db;
        private readonly IJwtTokenGenerator _jwtGen;
        private readonly IRedisCacheService _cache;
        private readonly IOtpSender _otpSender;
        private readonly IExternalTokenVerifier _externalVerifier;
        private readonly Shoofha.Infrastructure.Services.AccountProvisioningService _provisioning;
        private readonly ILogger<AuthController> _logger;
        private readonly PasswordHasher<User> _hasher;

        public AuthController(
            ApplicationDbContext db,
            IJwtTokenGenerator jwtGen,
            IRedisCacheService cache,
            IOtpSender otpSender,
            IExternalTokenVerifier externalVerifier,
            Shoofha.Infrastructure.Services.AccountProvisioningService provisioning,
            ILogger<AuthController> logger)
        {
            _db = db;
            _jwtGen = jwtGen;
            _cache = cache;
            _otpSender = otpSender;
            _externalVerifier = externalVerifier;
            _provisioning = provisioning;
            _logger = logger;
            _hasher = new PasswordHasher<User>();
        }

        // ─────────────────────────────────────────────────────────────
        //  Signup / Login / Refresh
        // ─────────────────────────────────────────────────────────────

        [HttpPost("signup")]
        public async Task<IActionResult> Signup([FromBody] SignupRequestDto req)
        {
            if (string.IsNullOrEmpty(req.Email) && string.IsNullOrEmpty(req.Phone))
                return Error(400, "MISSING_IDENTIFIER", "يجب إدخال رقم الهاتف أو البريد الإلكتروني");

            if (!string.IsNullOrEmpty(req.Email) &&
                await _db.Users.AnyAsync(u => u.Email == req.Email))
                return Error(400, "EMAIL_ALREADY_EXISTS", "البريد الإلكتروني مسجل مسبقاً");

            if (!string.IsNullOrEmpty(req.Phone) &&
                await _db.Users.AnyAsync(u => u.Phone == req.Phone))
                return Error(400, "PHONE_ALREADY_EXISTS", "رقم الهاتف مسجل مسبقاً");

            // Atomic: User + Personal Account + Owner membership + active-account.
            // Tokens are issued ONLY after the transaction commits, so a failure
            // never leaves a User without an Account (or vice versa). Bounded retry
            // on the rare concurrent-username unique-violation (regenerate + retry).
            User? user = null;
            const int maxAttempts = 3;
            for (int attempt = 1; attempt <= maxAttempts; attempt++)
            {
                user = new User { Name = req.Name, Email = req.Email, Phone = req.Phone, Role = "user" };
                user.PasswordHash = _hasher.HashPassword(user, req.Password);

                await using var tx = await _db.Database.BeginTransactionAsync();
                try
                {
                    _db.Users.Add(user);
                    await _db.SaveChangesAsync(); // materialize user.Id

                    await _provisioning.ProvisionPersonalForSignupAsync(user);
                    await _db.SaveChangesAsync();

                    await tx.CommitAsync();
                    break; // success
                }
                catch (DbUpdateException ex) when (PgErrors.IsUsernameUniqueViolation(ex) && attempt < maxAttempts)
                {
                    await tx.RollbackAsync();
                    _db.ChangeTracker.Clear(); // discard tracked user/account; retry fresh
                }
                catch (Exception ex)
                {
                    await tx.RollbackAsync();
                    _logger.LogError(ex, "Signup transaction failed for a new user");
                    return Error(500, "SIGNUP_FAILED", "تعذّر إنشاء الحساب، حاول مرة أخرى");
                }
            }

            var tokens = await IssueTokensAsync(user!);
            return StatusCode(201, tokens);
        }

        [HttpPost("login")]
        public async Task<IActionResult> Login([FromBody] LoginRequestDto req)
        {
            User? user = null;
            var identifier = req.Phone;

            if (!string.IsNullOrEmpty(req.Email))
                user = await _db.Users.FirstOrDefaultAsync(u => u.Email == req.Email);
            else if (!string.IsNullOrEmpty(identifier))
                user = identifier.Contains('@')
                    ? await _db.Users.FirstOrDefaultAsync(u => u.Email == identifier)
                    : await _db.Users.FirstOrDefaultAsync(u => u.Phone == identifier);

            if (user == null)
                return Error(401, "INVALID_CREDENTIALS", "بيانات الاعتماد غير صحيحة");

            var result = _hasher.VerifyHashedPassword(user, user.PasswordHash, req.Password);
            if (result == PasswordVerificationResult.Failed)
                return Error(401, "INVALID_CREDENTIALS", "بيانات الاعتماد غير صحيحة");

            var tokens = await IssueTokensAsync(user);
            return Ok(tokens);
        }

        [HttpPost("refresh")]
        public async Task<IActionResult> Refresh([FromBody] RefreshRequestDto req)
        {
            try
            {
                var principal = _jwtGen.GetPrincipalFromExpiredToken(req.AccessToken);
                if (principal == null)
                    return Error(400, "INVALID_ACCESS_TOKEN", "توكن الوصول غير صالح");

                var userId = await _cache.GetAsync<string>($"refresh_token:{req.RefreshToken}");
                if (string.IsNullOrEmpty(userId))
                    return Error(401, "INVALID_REFRESH_TOKEN", "توكن التجديد غير صالح أو منتهي الصلاحية");

                var user = await _db.Users.FindAsync(userId);
                if (user == null)
                    return Error(401, "USER_NOT_FOUND", "المستخدم غير موجود");

                // Rotate: invalidate the used refresh token before issuing a new pair.
                await _cache.RemoveAsync($"refresh_token:{req.RefreshToken}");
                var tokens = await IssueTokensAsync(user);
                return Ok(tokens);
            }
            catch (Exception ex)
            {
                _logger.LogWarning(ex, "Token refresh failed");
                return Error(400, "REFRESH_FAILED", "حدث خطأ أثناء معالجة الطلب");
            }
        }

        [Authorize]
        [HttpPost("logout")]
        public async Task<IActionResult> Logout([FromBody] LogoutRequestDto req)
        {
            // Revoke the presented refresh token so a logged-out session can't be
            // resurrected for the remaining 30-day window.
            if (!string.IsNullOrEmpty(req.RefreshToken))
                await _cache.RemoveAsync($"refresh_token:{req.RefreshToken}");
            return Ok(new { status = "success" });
        }

        // ─────────────────────────────────────────────────────────────
        //  OTP (send / verify) — code is NEVER returned to the caller
        // ─────────────────────────────────────────────────────────────

        [HttpPost("send-otp")]
        public async Task<IActionResult> SendOtp([FromBody] SendOtpRequestDto req)
        {
            var id = req.Identifier.Trim();
            if (string.IsNullOrEmpty(id))
                return Error(400, "MISSING_IDENTIFIER", "يجب إدخال المعرف بشكل صحيح");

            // Resend cooldown.
            var onCooldown = await _cache.GetAsync<string>($"otp_cooldown:{id}");
            if (!string.IsNullOrEmpty(onCooldown))
                return Error(429, "OTP_COOLDOWN", "الرجاء الانتظار قبل طلب رمز جديد");

            var code = RandomNumberGenerator.GetInt32(100000, 999999).ToString();
            await _cache.SetAsync($"otp:{id}", code, TimeSpan.FromMinutes(OtpTtlMinutes));
            await _cache.RemoveAsync($"otp_attempts:{id}");
            await _cache.SetAsync($"otp_cooldown:{id}", "1", TimeSpan.FromSeconds(OtpResendCooldownSeconds));

            var channel = await _otpSender.SendAsync(id, code);

            // No `code` field. `sent_via` reflects the channel actually used.
            return Ok(new { status = "success", detail = "تم إرسال رمز التحقق", sent_via = channel });
        }

        [HttpPost("verify-otp")]
        public async Task<IActionResult> VerifyOtp([FromBody] VerifyOtpRequestDto req)
        {
            var id = req.Identifier.Trim();
            var (ok, error) = await ConsumeOtpAsync(id, req.Code);
            if (!ok) return error!;

            var user = await _db.Users.FirstOrDefaultAsync(u => u.Email == id || u.Phone == id);
            if (user != null)
            {
                user.IsVerified = true;
                await _db.SaveChangesAsync();
            }

            return Ok(new { status = "success", detail = "تم التحقق بنجاح" });
        }

        [HttpPost("reset-password")]
        public async Task<IActionResult> ResetPassword([FromBody] ResetPasswordRequestDto req)
        {
            var id = req.Identifier.Trim();
            if (string.IsNullOrWhiteSpace(req.NewPassword) || req.NewPassword.Length < 6)
                return Error(400, "WEAK_PASSWORD", "كلمة المرور يجب أن تكون 6 أحرف على الأقل");

            var (ok, error) = await ConsumeOtpAsync(id, req.Code);
            if (!ok) return error!;

            var user = await _db.Users.FirstOrDefaultAsync(u => u.Email == id || u.Phone == id);
            if (user == null)
                return Error(404, "USER_NOT_FOUND", "المستخدم غير موجود");

            user.PasswordHash = _hasher.HashPassword(user, req.NewPassword);
            user.UpdatedAt = DateTime.UtcNow;
            await _db.SaveChangesAsync();

            return Ok(new { status = "success", detail = "تم تغيير كلمة المرور بنجاح" });
        }

        // ─────────────────────────────────────────────────────────────
        //  FCM token
        // ─────────────────────────────────────────────────────────────

        [Authorize]
        [HttpPost("update-fcm-token")]
        public async Task<IActionResult> UpdateFcmToken([FromBody] UpdateFcmTokenRequestDto req)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return Unauthorized();

            var user = await _db.Users.FindAsync(userId);
            if (user == null) return Error(404, "USER_NOT_FOUND", "المستخدم غير موجود");

            user.FcmToken = req.FcmToken;
            user.UpdatedAt = DateTime.UtcNow;
            await _db.SaveChangesAsync();
            return Ok(new { status = "success" });
        }

        // ─────────────────────────────────────────────────────────────
        //  Google sign-in — verifies the Google ID token server-side
        // ─────────────────────────────────────────────────────────────

        [HttpPost("google")]
        public async Task<IActionResult> Google([FromBody] GoogleAuthRequestDto req)
        {
            if (string.IsNullOrEmpty(req.IdToken))
                return Error(400, "MISSING_TOKEN", "رمز جوجل مفقود");

            var identity = await _externalVerifier.VerifyGoogleAsync(req.IdToken);
            if (identity == null || string.IsNullOrEmpty(identity.Email))
                return Error(401, "INVALID_GOOGLE_TOKEN", "تعذّر التحقق من حساب جوجل");

            var email = identity.Email;
            var user = await _db.Users.FirstOrDefaultAsync(u => u.Email == email);
            if (user == null)
            {
                user = new User
                {
                    Name = identity.Name ?? req.Name ?? "Google User",
                    Email = email,
                    Role = "user",
                    IsVerified = true,
                    AvatarUrl = req.PhotoUrl
                };
                // Random unusable password — this account authenticates via Google.
                user.PasswordHash = _hasher.HashPassword(user, Guid.NewGuid().ToString());
                _db.Users.Add(user);
                await _db.SaveChangesAsync();
            }

            var tokens = await IssueTokensAsync(user);
            return Ok(tokens);
        }

        // ─────────────────────────────────────────────────────────────
        //  Firebase phone verification bridge — flips IsVerified
        // ─────────────────────────────────────────────────────────────

        [HttpPost("firebase-verify")]
        public async Task<IActionResult> FirebaseVerify([FromBody] FirebaseVerifyRequestDto req)
        {
            if (string.IsNullOrEmpty(req.IdToken))
                return Error(400, "MISSING_TOKEN", "رمز التحقق مفقود");

            var identity = await _externalVerifier.VerifyFirebaseAsync(req.IdToken);
            if (identity == null)
                return Error(401, "INVALID_FIREBASE_TOKEN", "تعذّر التحقق من الرمز");

            // Prefer the phone claim from the token; fall back to the client hint.
            var phone = identity.PhoneNumber ?? req.Phone;
            User? user = null;
            if (!string.IsNullOrEmpty(phone))
                user = await _db.Users.FirstOrDefaultAsync(u => u.Phone == phone);
            if (user == null && !string.IsNullOrEmpty(identity.Email))
                user = await _db.Users.FirstOrDefaultAsync(u => u.Email == identity.Email);

            if (user != null)
            {
                user.IsVerified = true;
                await _db.SaveChangesAsync();
            }

            return Ok(new { status = "success", detail = "تم التحقق بنجاح" });
        }

        // ─────────────────────────────────────────────────────────────
        //  Helpers
        // ─────────────────────────────────────────────────────────────

        private async Task<TokenResponseDto> IssueTokensAsync(User user)
        {
            var access = _jwtGen.GenerateAccessToken(user);
            var refresh = _jwtGen.GenerateRefreshToken();
            await _cache.SetAsync($"refresh_token:{refresh}", user.Id, TimeSpan.FromDays(30));
            return new TokenResponseDto
            {
                AccessToken = access,
                RefreshToken = refresh,
                Role = user.Role,
                UserId = user.Id,
                Name = user.Name
            };
        }

        /// <summary>
        /// Validates an OTP with attempt-limiting and consumes it on success.
        /// Returns (true, null) on success; (false, IActionResult) otherwise.
        /// </summary>
        private async Task<(bool ok, IActionResult? error)> ConsumeOtpAsync(string id, string code)
        {
            if (string.IsNullOrEmpty(id))
                return (false, Error(400, "MISSING_IDENTIFIER", "معرّف غير صالح"));

            var attempts = await _cache.GetAsync<int?>($"otp_attempts:{id}") ?? 0;
            if (attempts >= OtpMaxAttempts)
            {
                await _cache.RemoveAsync($"otp:{id}");
                return (false, Error(429, "OTP_TOO_MANY_ATTEMPTS",
                    "عدد محاولات كثيرة — اطلب رمزاً جديداً"));
            }

            var cached = await _cache.GetAsync<string>($"otp:{id}");
            if (string.IsNullOrEmpty(cached) || cached != code)
            {
                await _cache.SetAsync($"otp_attempts:{id}", attempts + 1,
                    TimeSpan.FromMinutes(OtpTtlMinutes));
                return (false, Error(400, "OTP_INVALID",
                    "رمز التحقق غير صحيح أو منتهي الصلاحية"));
            }

            // Success — burn the code and its counters.
            await _cache.RemoveAsync($"otp:{id}");
            await _cache.RemoveAsync($"otp_attempts:{id}");
            await _cache.RemoveAsync($"otp_cooldown:{id}");
            return (true, null);
        }

        private IActionResult Error(int status, string code, string message) =>
            StatusCode(status, new
            {
                code,
                message,
                detail = message, // back-compat with the existing Flutter error parser
                errors = new { }
            });
    }
}
