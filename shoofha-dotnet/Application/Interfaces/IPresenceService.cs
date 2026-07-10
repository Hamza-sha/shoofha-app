using System.Threading.Tasks;

namespace Shoofha.Application.Interfaces
{
    public interface IPresenceService
    {
        Task SetUserOnlineAsync(string userId);
        Task SetUserOfflineAsync(string userId);
        Task<bool> IsUserOnlineAsync(string userId);
    }
}
