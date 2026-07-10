using System.Threading.Tasks;

namespace Shoofha.Application.Interfaces
{
    /// <summary>
    /// Delivers an OTP code to a recipient identifier (email or phone) and
    /// returns the channel actually used ("email" | "sms" | "dev_log").
    /// The production build MUST register a real email/SMS sender; the only
    /// implementation in this repo is <c>DevLogOtpSender</c>, which logs the
    /// code to the server console in the Development environment only.
    /// </summary>
    public interface IOtpSender
    {
        Task<string> SendAsync(string identifier, string code);
    }
}
