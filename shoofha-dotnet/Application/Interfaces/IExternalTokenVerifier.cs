using System.Threading.Tasks;

namespace Shoofha.Application.Interfaces
{
    public record ExternalIdentity(
        string Subject,
        string? Email,
        string? Name,
        string? PhoneNumber,
        bool EmailVerified);

    /// <summary>
    /// Verifies third-party OIDC ID tokens (Google sign-in, Firebase phone
    /// auth) server-side using each provider's public signing keys. No service
    /// account or secret is required — verification relies on published JWKS /
    /// x509 certificates. Returns null when a token is invalid/expired.
    /// </summary>
    public interface IExternalTokenVerifier
    {
        Task<ExternalIdentity?> VerifyGoogleAsync(string idToken);
        Task<ExternalIdentity?> VerifyFirebaseAsync(string idToken);
    }
}
