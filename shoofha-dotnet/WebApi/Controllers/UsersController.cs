using System;
using System.Collections.Generic;
using System.Security.Claims;
using System.Text.Json;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.DTOs;
using Shoofha.Infrastructure.Data;

namespace Shoofha.WebApi.Controllers
{
    [Authorize]
    [ApiController]
    [Route("api/v1/users")]
    public class UsersController : ControllerBase
    {
        private readonly ApplicationDbContext _db;

        public UsersController(ApplicationDbContext db)
        {
            _db = db;
        }

        /// <summary>
        /// Authoritative current-user record. The Flutter client polls this
        /// after onboarding to pick up a server-side role change (user →
        /// merchant) and verification state. Returns only safe fields.
        /// </summary>
        [HttpGet("me")]
        public async Task<IActionResult> Me()
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return Unauthorized();

            var user = await _db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == userId);
            if (user == null)
                return NotFound(new { code = "USER_NOT_FOUND", message = "المستخدم غير موجود", detail = "المستخدم غير موجود" });

            var hasStore = await _db.Stores.AnyAsync(s => s.OwnerId == userId);

            return Ok(new UserResponseDto
            {
                Id = user.Id,
                Phone = user.Phone,
                Name = user.Name,
                Email = user.Email,
                Role = user.Role,
                AvatarUrl = user.AvatarUrl,
                Bio = user.Bio,
                Interests = ParseInterests(user.Interests),
                IsVerified = user.IsVerified,
                HasStore = hasStore,
                CreatedAt = user.CreatedAt
            });
        }

        [HttpPut("me/interests")]
        public async Task<IActionResult> UpdateInterests([FromBody] UpdateInterestsRequestDto req)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return Unauthorized();

            var user = await _db.Users.FirstOrDefaultAsync(u => u.Id == userId);
            if (user == null)
                return NotFound(new { code = "USER_NOT_FOUND", message = "المستخدم غير موجود", detail = "المستخدم غير موجود" });

            user.Interests = JsonSerializer.Serialize(req.Interests ?? new List<string>());
            user.UpdatedAt = DateTime.UtcNow;
            await _db.SaveChangesAsync();

            return Ok(new { status = "success", interests = req.Interests ?? new List<string>() });
        }

        private static List<string> ParseInterests(string? raw)
        {
            if (string.IsNullOrWhiteSpace(raw)) return new List<string>();
            try
            {
                return JsonSerializer.Deserialize<List<string>>(raw) ?? new List<string>();
            }
            catch
            {
                return new List<string>();
            }
        }
    }
}
