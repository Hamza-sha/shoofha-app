using System.Threading;
using System.Threading.Tasks;

namespace Shoofha.Application.Interfaces
{
    /// <summary>Why a push was not delivered. `Delivered` is the ONLY success.</summary>
    public enum PushStatus
    {
        /// <summary>Accepted by FCM. Note this means accepted for delivery, not
        /// confirmed shown on the device — no push provider can promise that.</summary>
        Delivered,

        /// <summary>No usable credential is configured, so no request was made.
        /// This is the CURRENT state of the .NET service.</summary>
        NotConfigured,

        /// <summary>A credential exists but an access token could not be minted.</summary>
        TokenAcquisitionFailed,

        /// <summary>FCM rejected the message (bad or expired device token, quota,
        /// permission).</summary>
        Rejected,

        /// <summary>The request could not be completed (network, timeout).</summary>
        TransportFailed,

        /// <summary>The caller supplied no device token.</summary>
        InvalidRequest
    }

    /// <summary>
    /// The outcome of a push attempt.
    ///
    /// WHY THIS TYPE EXISTS: the interface used to return a bare <c>Task</c>. Every
    /// failure path — no credential, token rejected, FCM 4xx, network error —
    /// logged and then returned NORMALLY. To a caller, "the notification was
    /// delivered" and "nothing was sent at all" were the same observable outcome,
    /// so no caller could retry, fall back, or tell a user their alert had not
    /// gone out. A logged failure that the calling code cannot see is a silent
    /// failure with extra steps.
    ///
    /// Returning a value rather than throwing is deliberate: non-delivery of a push
    /// is an expected outcome (device tokens expire constantly), not an exceptional
    /// one, and it should not abort the business operation that triggered it.
    /// Callers must still CHECK it — see <see cref="IsDelivered"/>.
    /// </summary>
    public sealed record PushResult(PushStatus Status, string? Detail = null)
    {
        public bool IsDelivered => Status == PushStatus.Delivered;

        public static PushResult Delivered() => new(PushStatus.Delivered);

        public static PushResult Failed(PushStatus status, string? detail = null)
        {
            // Guard against a caller constructing a "failure" that reports success.
            if (status == PushStatus.Delivered)
                throw new System.ArgumentException(
                    "Delivered is not a failure status.", nameof(status));

            return new PushResult(status, detail);
        }
    }

    public interface INotificationService
    {
        /// <summary>
        /// Attempts to send a push notification.
        ///
        /// NEVER returns a delivered result without a successful provider response.
        /// Callers MUST inspect <see cref="PushResult.IsDelivered"/> — a returned
        /// result is not evidence of delivery, it is a report about it.
        /// </summary>
        Task<PushResult> SendPushNotificationAsync(
            string fcmToken,
            string title,
            string body,
            string? payload = null,
            CancellationToken cancellationToken = default);
    }
}
