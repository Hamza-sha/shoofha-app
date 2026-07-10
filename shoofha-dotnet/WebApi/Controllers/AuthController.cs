using System;
using System.Security.Cryptography;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;

namespace Shoofha.WebApi.Controllers
{
    [ApiController]
    [Route("api/v1/auth")]
    public class AuthController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IJwtTokenGenerator _jwtGen;
        private readonly IRedisCacheService _cache;
        private readonly PasswordHasher<User> _hasher;

        public AuthController(
            ApplicationDbContext db,
            IJwtTokenGenerator jwtGen,
            IRedisCacheService cache)
        {
            _db = db;
            _jwtGen = jwtGen;
            _cache = cache;
            _hasher = new PasswordHasher<User>();
        }

        [HttpPost("signup")]
        public async Task<IActionResult> Signup([FromBody] SignupRequestDto req)
        {
            if (string.IsNullOrEmpty(req.Email) && string.IsNullOrEmpty(req.Phone))
            {
                return BadRequest(new { detail = "يجب إدخال رقم الهاتف أو البريد الإلكتروني" });
            }

            if (!string.IsNullOrEmpty(req.Email))
            {
                var emailExists = await _db.Users.AnyAsync(u => u.Email == req.Email);
                if (emailExists)
                {
                    return BadRequest(new { detail = "البريد الإلكتروني مسجل مسبقاً" });
                }
            }

            if (!string.IsNullOrEmpty(req.Phone))
            {
                var phoneExists = await _db.Users.AnyAsync(u => u.Phone == req.Phone);
                if (phoneExists)
                {
                    return BadRequest(new { detail = "رقم الهاتف مسجل مسبقاً" });
                }
            }

            var user = new User
            {
                Name = req.Name,
                Email = req.Email,
                Phone = req.Phone,
                Role = "user"
            };

            user.PasswordHash = _hasher.HashPassword(user, req.Password);

            _db.Users.Add(user);
            await _db.SaveChangesAsync();

            var token = _jwtGen.GenerateAccessToken(user);
            var refresh = _jwtGen.GenerateRefreshToken();

            // Save refresh token to Redis (Expires in 30 days)
            await _cache.SetAsync($"refresh_token:{refresh}", user.Id, TimeSpan.FromDays(30));

            return StatusCode(201, new TokenResponseDto
            {
                AccessToken = token,
                RefreshToken = refresh,
                Role = user.Role,
                UserId = user.Id,
                Name = user.Name
            });
        }

        [HttpPost("login")]
        public async Task<IActionResult> Login([FromBody] LoginRequestDto req)
        {
            User? user = null;

            var identifier = req.Phone;
            if (!string.IsNullOrEmpty(req.Email))
            {
                user = await _db.Users.FirstOrDefaultAsync(u => u.Email == req.Email);
            }
            else if (!string.IsNullOrEmpty(identifier))
            {
                if (identifier.Contains("@"))
                {
                    user = await _db.Users.FirstOrDefaultAsync(u => u.Email == identifier);
                }
                else
                {
                    user = await _db.Users.FirstOrDefaultAsync(u => u.Phone == identifier);
                }
            }

            if (user == null)
            {
                return Unauthorized(new { detail = "بيانات الاعتماد غير صحيحة" });
            }

            var result = _hasher.VerifyHashedPassword(user, user.PasswordHash, req.Password);
            if (result == PasswordVerificationResult.Failed)
            {
                return Unauthorized(new { detail = "بيانات الاعتماد غير صحيحة" });
            }

            var token = _jwtGen.GenerateAccessToken(user);
            var refresh = _jwtGen.GenerateRefreshToken();

            // Save refresh token to Redis (Expires in 30 days)
            await _cache.SetAsync($"refresh_token:{refresh}", user.Id, TimeSpan.FromDays(30));

            return Ok(new TokenResponseDto
            {
                AccessToken = token,
                RefreshToken = refresh,
                Role = user.Role,
                UserId = user.Id,
                Name = user.Name
            });
        }

        [HttpPost("refresh")]
        public async Task<IActionResult> Refresh([FromBody] RefreshRequestDto req)
        {
            try
            {
                var principal = _jwtGen.GetPrincipalFromExpiredToken(req.AccessToken);
                if (principal == null)
                {
                    return BadRequest(new { detail = "توكن الوصول غير صالح" });
                }

                // Retrieve user ID from Redis using refresh token
                var userId = await _cache.GetAsync<string>($"refresh_token:{req.RefreshToken}");
                if (string.IsNullOrEmpty(userId))
                {
                    return Unauthorized(new { detail = "توكن التجديد غير صالح أو منتهي الصلاحية" });
                }

                var user = await _db.Users.FindAsync(userId);
                if (user == null)
                {
                    return Unauthorized(new { detail = "المستخدم غير موجود" });
                }

                // Generate new tokens
                var newAccessToken = _jwtGen.GenerateAccessToken(user);
                var newRefreshToken = _jwtGen.GenerateRefreshToken();

                // Rotate refresh tokens
                await _cache.RemoveAsync($"refresh_token:{req.RefreshToken}");
                await _cache.SetAsync($"refresh_token:{newRefreshToken}", user.Id, TimeSpan.FromDays(30));

                return Ok(new TokenResponseDto
                {
                    AccessToken = newAccessToken,
                    RefreshToken = newRefreshToken,
                    Role = user.Role,
                    UserId = user.Id,
                    Name = user.Name
                });
            }
            catch (Exception)
            {
                return BadRequest(new { detail = "حدث خطأ أثناء معالجة الطلب" });
            }
        }

        [HttpPost("send-otp")]
        public async Task<IActionResult> SendOtp([FromBody] SendOtpRequestDto req)
        {
            var cleanId = req.Identifier.Trim();
            if (string.IsNullOrEmpty(cleanId))
            {
                return BadRequest(new { detail = "يجب إدخال المعرف بشكل صحيح" });
            }

            // Generate 6 digit code
            var code = RandomNumberGenerator.GetInt32(100000, 999999).ToString();

            // Save in Redis with 5 minutes TTL
            await _cache.SetAsync($"otp:{cleanId}", code, TimeSpan.FromMinutes(5));

            // Log for local verification in development
            Console.WriteLine($"[DEV OTP] identifier={cleanId} otp={code}");

            // Return code directly in development for easy verification
            return Ok(new
            {
                status = "success",
                detail = "تم إرسال رمز التحقق بنجاح",
                code = code
            });
        }

        [HttpPost("verify-otp")]
        public async Task<IActionResult> VerifyOtp([FromBody] VerifyOtpRequestDto req)
        {
            var cleanId = req.Identifier.Trim();
            var cachedCode = await _cache.GetAsync<string>($"otp:{cleanId}");

            if (string.IsNullOrEmpty(cachedCode) || cachedCode != req.Code)
            {
                return BadRequest(new { detail = "رمز التحقق غير صحيح أو منتهي الصلاحية" });
            }

            // Clean code after verification
            await _cache.RemoveAsync($"otp:{cleanId}");

            // Update user status to verified
            var user = await _db.Users.FirstOrDefaultAsync(u => u.Email == cleanId || u.Phone == cleanId);
            if (user != null)
            {
                user.IsVerified = true;
                await _db.SaveChangesAsync();
            }

            return Ok(new { status = "success", detail = "تم التحقق بنجاح" });
        }
    }
}
