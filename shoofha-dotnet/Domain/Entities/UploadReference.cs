using System;

namespace Shoofha.Domain.Entities
{
    /// <summary>
    /// A record of an object this deployment actually stored, and of what it was
    /// authorized to be.
    ///
    /// WHY THIS EXISTS. `Review.VideoUrl` was whatever string the client sent. The
    /// upload endpoint was hardened — a review video now requires a delivered,
    /// caller-owned order — but nothing connected that check to the field it was
    /// protecting. A caller could skip the upload endpoint entirely and post
    /// `video_url: "https://anywhere/whatever.mp4"`, or replay a URL that belonged
    /// to another account's upload. The authorization was real and unreachable: it
    /// guarded the door while the wall was open.
    ///
    /// A URL cannot answer "who uploaded this, for what purpose, and against which
    /// order" on its own. Parsing the object key out of it would be worse than
    /// useless — the key is attacker-supplied at that point, so any answer derived
    /// from it is attacker-supplied too. The server has to have written down what it
    /// authorized, at the moment it authorized it. That is this row.
    ///
    /// It stores only what the authorization decision needs. No file contents, no
    /// client filename, no content beyond the identifiers already present elsewhere.
    /// </summary>
    public class UploadReference
    {
        /// <summary>
        /// The server-generated object key, `{purpose}/{accountId}/{guid}.{ext}`.
        /// Primary key: one row per stored object, and a duplicate cannot exist.
        /// </summary>
        public string ObjectKey { get; set; } = null!;

        /// <summary>The public URL handed back to the client. Indexed, because the
        /// review path is given a URL and must resolve it back to this row.</summary>
        public string Url { get; set; } = null!;

        /// <summary>The account that uploaded it. The ownership test.</summary>
        public string AccountId { get; set; } = null!;

        /// <summary>The purpose the upload was authorized under (`review_video`,
        /// `product_image`, …). A product image must not become a review video by
        /// being pasted into a different field.</summary>
        public string Purpose { get; set; } = null!;

        /// <summary>The server-detected content type — never the client's claim.</summary>
        public string ContentType { get; set; } = null!;

        public long SizeBytes { get; set; }

        /// <summary>The delivered order this upload was scoped to, where the purpose
        /// required one. Null for purposes that are not order-scoped.</summary>
        public string? OrderId { get; set; }

        /// <summary>The store the upload was scoped to, resolved from the ORDER, not
        /// from what the client asserted.</summary>
        public string? StoreId { get; set; }

        /// <summary>The product the upload was scoped to, verified as a line item on
        /// the order. Null when the caller scoped the upload to the whole order.</summary>
        public string? ProductId { get; set; }

        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

        /// <summary>Set when the reference has been attached to the entity it was
        /// uploaded for. Kept for operational visibility of orphaned objects; it is
        /// not a one-shot lock, because a caller may legitimately re-attach the same
        /// video when editing their own review.</summary>
        public DateTime? ConsumedAt { get; set; }
    }
}
