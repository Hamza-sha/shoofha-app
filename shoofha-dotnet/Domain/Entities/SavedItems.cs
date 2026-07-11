using System;

namespace Shoofha.Domain.Entities
{
    /// <summary>An Account's saved (wishlisted) product. Account-scoped.</summary>
    public class AccountSavedProduct
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string AccountId { get; set; } = null!;
        public string ProductId { get; set; } = null!;
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

        public Product Product { get; set; } = null!;
    }

    /// <summary>An Account's saved content (typed: reel, store, …). Account-scoped.
    /// Typed ContentType instead of an untyped blob.</summary>
    public class AccountSavedContent
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string AccountId { get; set; } = null!;
        public string ContentType { get; set; } = null!; // "reel" | "store" | ...
        public string ContentId { get; set; } = null!;
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    }
}
