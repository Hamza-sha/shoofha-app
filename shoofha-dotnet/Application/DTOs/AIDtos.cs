using System.Collections.Generic;

namespace Shoofha.Application.DTOs
{
    public class SizeRecommendationRequestDto
    {
        public string? ProductId { get; set; }
        public double Height { get; set; }
        public double Weight { get; set; }
        public int Age { get; set; }
        public string Gender { get; set; } = null!;
        public string BodyShape { get; set; } = null!;
    }

    public class SizeRecommendationResponseDto
    {
        public string RecommendedSize { get; set; } = null!;
        public List<string> AvailableSizes { get; set; } = new();
        public string? BestAvailableAlternative { get; set; }
        public double ConfidenceScore { get; set; }
        public double BodyMatchScore { get; set; }
        public double BrandMatchScore { get; set; }
        public double HistoricalPurchaseScore { get; set; }
        public string Reasoning { get; set; } = null!;
    }

    public class FashionDnaRequestDto
    {
        public List<string> StylePreferences { get; set; } = new();
        public List<string> FavoriteColors { get; set; } = new();
        public List<string> FavoriteBrands { get; set; } = new();
    }

    public class FashionDnaResponseDto
    {
        public List<string> StylePreferences { get; set; } = new();
        public List<string> FavoriteColors { get; set; } = new();
        public List<string> FavoriteBrands { get; set; } = new();
        public string? DnaVector { get; set; }
    }

    public class ProductDnaMatchDto
    {
        public int DnaMatchScore { get; set; }
        public List<string> MatchedColors { get; set; } = new();
        public List<string> MatchedStyles { get; set; } = new();
        public List<string> MatchedBrands { get; set; } = new();
        public List<string> MatchReasons { get; set; } = new();
    }

    public class StoreDnaMatchDto
    {
        public int DnaMatchScore { get; set; }
        public List<string> MatchReasons { get; set; } = new();
    }
}
