using System.Threading.Tasks;

namespace Shoofha.Application.Interfaces
{
    public interface IAnalyticsService
    {
        Task TrackEventAsync(string? userId, string? storeId, string? productId, string eventType, string? payload = null);
    }
}
