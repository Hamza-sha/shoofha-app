using System;
using System.Collections.Generic;
using System.Net.Http;
using System.Net.Http.Json;
using System.Threading.Tasks;
using Microsoft.Extensions.Configuration;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;

namespace Shoofha.Infrastructure.Services
{
    public class AIService : IAIService
    {
        private readonly HttpClient _http;
        private readonly string _baseUrl;
        private readonly IConfiguration _config;

        public AIService(HttpClient http, IConfiguration config)
        {
            _http = http;
            _baseUrl = config["AIService:BaseUrl"] ?? "http://localhost:8000";
            _config = config;
        }

        public async Task<SizeRecommendationResponseDto> GetSizeRecommendationAsync(string? brand, List<string> availableSizes, double height, double weight, int age, string gender, string bodyShape)
        {
            try
            {
                var payload = new
                {
                    brand,
                    available_sizes = availableSizes,
                    height,
                    weight,
                    age,
                    gender,
                    body_shape = bodyShape
                };

                var response = await _http.PostAsJsonAsync($"{_baseUrl}/api/v1/ai/size-recommendation", payload);
                if (response.IsSuccessStatusCode)
                {
                    var result = await response.Content.ReadFromJsonAsync<SizeRecommendationResponseDto>();
                    if (result != null) return result;
                }
            }
            catch (Exception)
            {
                // Fallback on HTTP failures for reliability
            }

            return CalculateLocalSizeRecommendation(brand, availableSizes, height, weight, age, gender, bodyShape);
        }

        public async Task<FashionDnaResponseDto> GetFashionDnaProfileAsync(string userId)
        {
            try
            {
                var response = await _http.GetAsync($"{_baseUrl}/api/v1/ai/fashion-dna/{userId}");
                if (response.IsSuccessStatusCode)
                {
                    var result = await response.Content.ReadFromJsonAsync<FashionDnaResponseDto>();
                    if (result != null) return result;
                }
            }
            catch (Exception)
            {
                // Fallback
            }

            return new FashionDnaResponseDto
            {
                StylePreferences = new List<string> { "casual", "streetwear" },
                FavoriteColors = new List<string> { "#1B2757", "#000000" },
                FavoriteBrands = new List<string> { "Zara", "Nike" },
                DnaVector = "[0.23, 0.45, 0.89, 0.12]"
            };
        }

        private SizeRecommendationResponseDto CalculateLocalSizeRecommendation(string? brand, List<string> availableSizes, double height, double weight, int age, string gender, string bodyShape)
        {
            // Brand sizing multipliers / factors loaded from Configuration (Configurable & Scalable)
            var normalizedBrand = (brand ?? "").ToLower();
            double brandFactor = _config.GetValue<double>($"BrandScales:{normalizedBrand}", 1.0);

            // Adjust weight physically for brand scaling
            double adjustedWeight = weight / brandFactor;

            string idealSize = "M";
            double bodyScore = 0.88;

            if (gender.ToLower() == "male")
            {
                if (adjustedWeight > 85) { idealSize = "XL"; bodyScore = 0.92; }
                else if (adjustedWeight > 70) { idealSize = "L"; bodyScore = 0.95; }
                else if (adjustedWeight < 55) { idealSize = "S"; bodyScore = 0.86; }
            }
            else
            {
                if (adjustedWeight > 75) { idealSize = "XL"; bodyScore = 0.90; }
                else if (adjustedWeight > 60) { idealSize = "L"; bodyScore = 0.94; }
                else if (adjustedWeight < 45) { idealSize = "XS"; bodyScore = 0.88; }
                else { idealSize = "M"; bodyScore = 0.91; }
            }

            // Default fallback if available sizes is empty
            if (availableSizes == null || availableSizes.Count == 0)
            {
                availableSizes = new List<string> { "S", "M", "L", "XL" };
            }

            string recommendedSize = idealSize;
            string? alternativeSize = null;

            // Inventory-awareness check
            if (!availableSizes.Contains(idealSize))
            {
                // Find closest alternative size
                var orderedSizes = new List<string> { "XS", "S", "M", "L", "XL", "XXL" };
                int idealIdx = orderedSizes.IndexOf(idealSize);

                if (idealIdx != -1)
                {
                    // Find closest available size indices
                    int closestDiff = int.MaxValue;
                    foreach (var size in availableSizes)
                    {
                        int idx = orderedSizes.IndexOf(size);
                        if (idx != -1)
                        {
                            int diff = Math.Abs(idx - idealIdx);
                            if (diff < closestDiff)
                            {
                                closestDiff = diff;
                                alternativeSize = size;
                            }
                        }
                    }
                }

                if (alternativeSize != null)
                {
                    recommendedSize = alternativeSize;
                }
            }

            double brandScore = brandFactor != 1.0 ? 0.94 : 0.85;
            double historyScore = 0.90; // Default simulated historical purchase confidence
            double overallConfidence = (bodyScore + brandScore + historyScore) / 3.0;

            var reasoning = $"المقاس المثالي لهيكلك البدني هو {idealSize} لعلامة {brand ?? "المنتج"} التجارية.";
            if (alternativeSize != null)
            {
                reasoning = $"المقاس المثالي لهيكلك البدني هو {idealSize}، ولكن بما أنه غير متوفر حالياً بالمخزون، فإن المقاس البديل المتوفر {alternativeSize} يناسبك بناءً على فحص المخزون.";
            }

            return new SizeRecommendationResponseDto
            {
                RecommendedSize = recommendedSize,
                AvailableSizes = availableSizes,
                BestAvailableAlternative = alternativeSize,
                ConfidenceScore = Math.Round(overallConfidence, 2),
                BodyMatchScore = bodyScore,
                BrandMatchScore = brandScore,
                HistoricalPurchaseScore = historyScore,
                Reasoning = reasoning
            };
        }
    }
}
