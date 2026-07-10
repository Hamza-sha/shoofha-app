using System.Collections.Generic;
using System.Threading.Tasks;
using Shoofha.Application.DTOs;

namespace Shoofha.Application.Interfaces
{
    public interface IFashionDnaService
    {
        Task<ProductDnaMatchDto> CalculateProductMatchAsync(string userId, string productId);
        Task<StoreDnaMatchDto> CalculateStoreMatchAsync(string userId, string storeId);
        Task<List<ProductResponseDto>> RankProductsByDnaAsync(string userId, List<ProductResponseDto> products);
        Task<List<StoreResponseDto>> RankStoresByDnaAsync(string userId, List<StoreResponseDto> stores);
        Task InvalidateUserFeedCacheAsync(string userId);
    }
}
