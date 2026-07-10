using System.Collections.Generic;
using System.Threading.Tasks;
using Shoofha.Application.DTOs;

namespace Shoofha.Application.Interfaces
{
    public interface IRecommendationService
    {
        Task<List<ProductResponseDto>> GetRecommendedProductsAsync(string userId, int count = 10);
        Task<List<StoreResponseDto>> GetSuggestedStoresAsync(string userId, int count = 5);
    }
}
