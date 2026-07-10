using System;
using System.Threading.Tasks;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;

namespace Shoofha.Infrastructure.Services
{
    public class AnalyticsService : IAnalyticsService
    {
        private readonly ApplicationDbContext _db;

        public AnalyticsService(ApplicationDbContext db)
        {
            _db = db;
        }

        public async Task TrackEventAsync(string? userId, string? storeId, string? productId, string eventType, string? payload = null)
        {
            try
            {
                var ev = new AnalyticsEvent
                {
                    UserId = string.IsNullOrEmpty(userId) ? null : userId,
                    StoreId = string.IsNullOrEmpty(storeId) ? null : storeId,
                    ProductId = string.IsNullOrEmpty(productId) ? null : productId,
                    EventType = eventType,
                    Payload = payload
                };

                _db.AnalyticsEvents.Add(ev);
                await _db.SaveChangesAsync();
            }
            catch (Exception)
            {
                // Gracefully log/ignore in analytics to avoid breaking transaction
            }
        }
    }
}
