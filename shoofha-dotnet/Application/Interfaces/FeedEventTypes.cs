using System.Collections.Generic;

namespace Shoofha.Application.Interfaces
{
    /// <summary>
    /// EVENT_TAXONOMY_V1 — the closed set of accepted client event types.
    /// Anything not listed is rejected at ingest (never stored raw). See
    /// docs/discovery/EVENT_TAXONOMY_V1.md for the semantics of each event.
    /// </summary>
    public static class FeedEventTypes
    {
        public const string FeedRequested = "feed_requested";
        public const string FeedPageLoaded = "feed_page_loaded";
        public const string ItemImpression = "item_impression";
        public const string ItemVisible2s = "item_visible_2s";
        public const string ItemOpened = "item_opened";
        public const string VideoStarted = "video_started";
        public const string VideoProgress = "video_progress";
        public const string VideoCompleted = "video_completed";
        public const string VideoReplayed = "video_replayed";
        public const string ProductOpened = "product_opened";
        public const string StoreOpened = "store_opened";
        public const string ProductSaved = "product_saved";
        public const string ProductUnsaved = "product_unsaved";
        public const string AddToCart = "add_to_cart";
        public const string RemoveFromCart = "remove_from_cart";
        public const string CheckoutStarted = "checkout_started";
        public const string OrderCreated = "order_created";
        public const string FollowCreated = "follow_created";
        public const string FollowRemoved = "follow_removed";
        public const string ShareClicked = "share_clicked";
        public const string CommentsOpened = "comments_opened";
        public const string ContentHidden = "content_hidden";
        public const string ContentReported = "content_reported";
        public const string NotInterested = "not_interested";
        public const string NotificationReceived = "notification_received";
        public const string NotificationOpened = "notification_opened";
        /// <summary>Client performance sample (metric_name + metric_value).</summary>
        public const string PerfMetric = "perf_metric";

        public static readonly IReadOnlySet<string> All = new HashSet<string>
        {
            FeedRequested, FeedPageLoaded, ItemImpression, ItemVisible2s, ItemOpened,
            VideoStarted, VideoProgress, VideoCompleted, VideoReplayed,
            ProductOpened, StoreOpened, ProductSaved, ProductUnsaved,
            AddToCart, RemoveFromCart, CheckoutStarted, OrderCreated,
            FollowCreated, FollowRemoved, ShareClicked, CommentsOpened,
            ContentHidden, ContentReported, NotInterested,
            NotificationReceived, NotificationOpened, PerfMetric
        };

        /// <summary>Event types that also write an AccountContentFeedback row.</summary>
        public static readonly IReadOnlyDictionary<string, string> FeedbackTypeByEvent =
            new Dictionary<string, string>
            {
                [ContentHidden] = "hidden",
                [ContentReported] = "reported",
                [NotInterested] = "not_interested"
            };
    }
}
