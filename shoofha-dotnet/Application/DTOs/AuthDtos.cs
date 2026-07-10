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

    /// <summary>
    /// Password reset via OTP. Flutter (forgot → reset flow) sends the OTP it
    /// received plus the new password; there is no separate verify-otp call
    /// on this path, so the reset endpoint validates and consumes the code.
    /// </summary>
    public class ResetPasswordRequestDto
    {
        public string? Email { get; set; }
        public string? Phone { get; set; }
        public string Code { get; set; } = null!;
        public string NewPassword { get; set; } = null!;
        public string Identifier => (!string.IsNullOrEmpty(Email) ? Email : Phone) ?? "";
    }

    public class LogoutRequestDto
    {
        public string RefreshToken { get; set; } = null!;
    }

    public class UpdateFcmTokenRequestDto
    {
        public string FcmToken { get; set; } = null!;
    }

    public class GoogleAuthRequestDto
    {
        public string IdToken { get; set; } = null!;
        public string? Email { get; set; }
        public string? Name { get; set; }
        public string? PhotoUrl { get; set; }
    }

    public class FirebaseVerifyRequestDto
    {
        public string IdToken { get; set; } = null!;
        public string? Phone { get; set; }
    }
}
