using System.Threading;
using System.Threading.Tasks;

namespace Shoofha.Application.Interfaces
{
    public enum AppCheckFailure
    {
        None,
        Missing,
        Malformed,
        InvalidSignature,
        Expired,
        WrongAudience,
        WrongIssuer,
        Replayed,
        NotConfigured
    }

    /// <summary>
    /// Outcome of verifying a Firebase App Check token.
    ///
    /// `AppId` is the attested application (the token's `sub`). It is returned for
    /// logging and metrics only — it is NOT an identity and must never be used for
    /// authorization. App Check answers "did this request come from a genuine build
    /// of our app?", not "who is the user?".
    /// </summary>
    public sealed record AppCheckResult(bool Ok, AppCheckFailure Failure, string? AppId)
    {
        public static AppCheckResult Success(string? appId) =>
            new(true, AppCheckFailure.None, appId);

        public static AppCheckResult Fail(AppCheckFailure failure) =>
            new(false, failure, null);
    }

    public interface IAppCheckTokenVerifier
    {
        Task<AppCheckResult> VerifyAsync(string? token, CancellationToken cancellationToken = default);
    }
}
