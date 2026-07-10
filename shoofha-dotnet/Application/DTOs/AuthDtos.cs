using System.ComponentModel.DataAnnotations;

namespace Shoofha.Application.DTOs
{
    public class SignupRequestDto
    {
        public string Name { get; set; } = null!;
        public string? Email { get; set; }
        public string? Phone { get; set; }
        public string Password { get; set; } = null!;
    }

    public class LoginRequestDto
    {
        public string? Email { get; set; }
        public string? Phone { get; set; }
        public string Password { get; set; } = null!;
    }

    public class TokenResponseDto
    {
        public string AccessToken { get; set; } = null!;
        public string RefreshToken { get; set; } = null!;
        public string Role { get; set; } = "user";
        public string UserId { get; set; } = null!;
        public string Name { get; set; } = null!;
    }

    public class RefreshRequestDto
    {
        public string AccessToken { get; set; } = null!;
        public string RefreshToken { get; set; } = null!;
    }

    public class SendOtpRequestDto
    {
        public string? Email { get; set; }
        public string? Phone { get; set; }
        public string Identifier => (!string.IsNullOrEmpty(Email) ? Email : Phone) ?? "";
    }

    public class VerifyOtpRequestDto
    {
        public string? Email { get; set; }
        public string? Phone { get; set; }
        public string Code { get; set; } = null!;
        public string Identifier => (!string.IsNullOrEmpty(Email) ? Email : Phone) ?? "";
    }
}
