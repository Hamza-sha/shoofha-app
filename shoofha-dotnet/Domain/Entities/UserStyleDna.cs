using System;

namespace Shoofha.Domain.Entities
{
    public class UserStyleDna
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string UserId { get; set; } = null!;
        
        // Smart Sizing Engine
        public double? Height { get; set; }
        public double? Weight { get; set; }
        public int? Age { get; set; }
        public string? Gender { get; set; }
        public string? BodyShape { get; set; }

        // Fashion DNA Engine
        public string? StylePreferences { get; set; } // JSON list: ["casual", "classic"]
        public string? FavoriteColors { get; set; }     // JSON list: ["#FFFFFF", "#000000"]
        public string? FavoriteBrands { get; set; }     // JSON list: ["Zara", "Nike"]
        public string? DnaVector { get; set; }          // Cosine similarity reference vector
        
        public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        public User User { get; set; } = null!;
    }
}
