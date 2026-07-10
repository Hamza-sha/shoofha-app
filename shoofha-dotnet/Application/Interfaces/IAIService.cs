using System.Threading.Tasks;
using Shoofha.Application.DTOs;

namespace Shoofha.Application.Interfaces
{
    public interface IAIService
    {
        Task<SizeRecommendationResponseDto> GetSizeRecommendationAsync(string? brand, List<string> availableSizes, double height, double weight, int age, string gender, string bodyShape);
        Task<FashionDnaResponseDto> GetFashionDnaProfileAsync(string userId);
    }
}
