using System;
using System.Collections.Generic;

namespace Shoofha.Application.DTOs
{
    /// <summary>
    /// Safe projection of a User for GET /users/me. Deliberately excludes
    /// PasswordHash and FcmToken. `Role` and `IsVerified` are the fields the
    /// Flutter client relies on to sync merchant promotion + verification
    /// state after onboarding.
    /// </summary>
    public class UserResponseDto
    {
        public string Id { get; set; } = null!;
        public string? Phone { get; set; }
        public string Name { get; set; } = null!;
        public string? Email { get; set; }
        public string Role { get; set; } = "user";
        public string? AvatarUrl { get; set; }
        public string? Bio { get; set; }
        public List<string> Interests { get; set; } = new();
        public bool IsVerified { get; set; }
        public bool HasStore { get; set; }
        public DateTime CreatedAt { get; set; }
    }

    public class UpdateInterestsRequestDto
    {
        public List<string> Interests { get; set; } = new();
    }
}
