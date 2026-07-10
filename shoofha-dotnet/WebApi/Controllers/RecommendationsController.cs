using System.Security.Claims;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Shoofha.Application.Interfaces;

namespace Shoofha.WebApi.Controllers
{
    [Authorize]
    [ApiController]
    [Route("api/v1/recommendations")]
    public class RecommendationsController : ControllerBase
    {
        private readonly IRecommendationService _recommendations;

        public RecommendationsController(IRecommendationService recommendations)
        {
            _recommendations = recommendations;
        }

        [HttpGet("products")]
        public async Task<IActionResult> GetRecommendedProducts([FromQuery] int count = 10)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return Unauthorized();

            var products = await _recommendations.GetRecommendedProductsAsync(userId, count);
            return Ok(products);
        }

        [HttpGet("stores")]
        public async Task<IActionResult> GetSuggestedStores([FromQuery] int count = 5)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return Unauthorized();

            var stores = await _recommendations.GetSuggestedStoresAsync(userId, count);
            return Ok(stores);
        }
    }
}
