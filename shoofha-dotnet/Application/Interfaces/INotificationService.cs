using System.Threading.Tasks;

namespace Shoofha.Application.Interfaces
{
    public interface INotificationService
    {
        Task SendPushNotificationAsync(string fcmToken, string title, string body, string? payload = null);
    }
}
