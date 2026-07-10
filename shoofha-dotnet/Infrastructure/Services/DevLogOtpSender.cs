using System.Threading.Tasks;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Shoofha.Application.Interfaces;

namespace Shoofha.Infrastructure.Services
{
    /// <summary>
    /// Development-only OTP "sender": writes the code to the server log so a
    /// developer can complete the flow locally. It NEVER returns the code to
    /// the API caller. In non-Development environments it logs a warning and
    /// reports channel "none" — a real sender must be registered for staging
    /// / production (see docs/migration/SECURITY_BLOCKERS.md).
    /// </summary>
    public class DevLogOtpSender : IOtpSender
    {
        private readonly IHostEnvironment _env;
        private readonly ILogger<DevLogOtpSender> _logger;

        public DevLogOtpSender(IHostEnvironment env, ILogger<DevLogOtpSender> logger)
        {
            _env = env;
            _logger = logger;
        }

        public Task<string> SendAsync(string identifier, string code)
        {
            if (_env.IsDevelopment())
            {
                // The one and only place the code is ever surfaced.
                _logger.LogInformation("[DEV OTP] identifier={Identifier} otp={Code}", identifier, code);
                return Task.FromResult("dev_log");
            }

            _logger.LogWarning(
                "OTP requested for {Identifier} but no production OTP sender is configured; code not delivered.",
                identifier);
            return Task.FromResult("none");
        }
    }
}
