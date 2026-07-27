using Microsoft.EntityFrameworkCore;
using Shoofha.Domain.Entities;

namespace Shoofha.Infrastructure.Data
{
    public class ApplicationDbContext : DbContext
    {
        public ApplicationDbContext(DbContextOptions<ApplicationDbContext> options)
            : base(options)
        {
        }

        public DbSet<User> Users { get; set; } = null!;
        public DbSet<Account> Accounts { get; set; } = null!;
        public DbSet<AccountMember> AccountMembers { get; set; } = null!;
        public DbSet<Store> Stores { get; set; } = null!;
        public DbSet<StoreFollow> StoreFollows { get; set; } = null!;
        public DbSet<Product> Products { get; set; } = null!;
        public DbSet<CartItem> CartItems { get; set; } = null!;
        public DbSet<Order> Orders { get; set; } = null!;
        public DbSet<OrderItem> OrderItems { get; set; } = null!;
        public DbSet<Notification> Notifications { get; set; } = null!;
        public DbSet<Reel> Reels { get; set; } = null!;
        public DbSet<ReelLike> ReelLikes { get; set; } = null!;
        public DbSet<Conversation> Conversations { get; set; } = null!;
        public DbSet<ConversationParticipant> ConversationParticipants { get; set; } = null!;
        public DbSet<Message> Messages { get; set; } = null!;
        public DbSet<Category> Categories { get; set; } = null!;
        public DbSet<Review> Reviews { get; set; } = null!;
        public DbSet<LiveStream> LiveStreams { get; set; } = null!;
        public DbSet<Auction> Auctions { get; set; } = null!;
        public DbSet<AuctionBid> AuctionBids { get; set; } = null!;
        public DbSet<AnalyticsEvent> AnalyticsEvents { get; set; } = null!;
        public DbSet<Coupon> Coupons { get; set; } = null!;
        public DbSet<Campaign> Campaigns { get; set; } = null!;
        public DbSet<Referral> Referrals { get; set; } = null!;
        public DbSet<AffiliateLink> AffiliateLinks { get; set; } = null!;
        public DbSet<UserStyleDna> UserStyleDnas { get; set; } = null!;
        public DbSet<AccountSavedProduct> AccountSavedProducts { get; set; } = null!;
        public DbSet<AccountSavedContent> AccountSavedContents { get; set; } = null!;
        public DbSet<CheckoutSession> CheckoutSessions { get; set; } = null!;
        public DbSet<FeedInteractionEvent> FeedInteractionEvents { get; set; } = null!;
        public DbSet<AccountContentFeedback> AccountContentFeedbacks { get; set; } = null!;
        public DbSet<ExperimentAssignment> ExperimentAssignments { get; set; } = null!;
        public DbSet<FeedRequestLog> FeedRequestLogs { get; set; } = null!;

        /// <summary>Stripe events this deployment has claimed. The unique primary
        /// key IS the deduplication guarantee — see ProcessedWebhookEvent.</summary>
        public DbSet<ProcessedWebhookEvent> ProcessedWebhookEvents { get; set; } = null!;

        /// <summary>Persisted results for `Idempotency-Key` requests.</summary>
        public DbSet<IdempotencyRecord> IdempotencyRecords { get; set; } = null!;

        /// <summary>Objects this deployment stored, and what each was authorized to
        /// be. A client-supplied media URL is only accepted if it resolves here.</summary>
        public DbSet<UploadReference> UploadReferences { get; set; } = null!;

        protected override void OnModelCreating(ModelBuilder modelBuilder)
        {
            base.OnModelCreating(modelBuilder);

            // ── Payment integrity ─────────────────────────────────────────

            modelBuilder.Entity<ProcessedWebhookEvent>(entity =>
            {
                // The Stripe event id is the key. A duplicate delivery cannot
                // insert a second row, whatever the application does or how many
                // instances race — that is the property Redis could not provide.
                entity.HasKey(e => e.Id);
                entity.Property(e => e.Id).HasMaxLength(255);
                entity.Property(e => e.EventType).HasMaxLength(100);

                // Reacquiring an abandoned claim is a conditional UPDATE guarded by
                // this token, so two instances that both judge a claim stale cannot
                // both process the event.
                entity.Property(e => e.ClaimToken).HasMaxLength(64).IsConcurrencyToken();

                entity.HasIndex(e => e.ClaimedAt);

                // Stale-claim sweeps and retention both filter on completion.
                entity.HasIndex(e => e.CompletedAt);
            });

            modelBuilder.Entity<IdempotencyRecord>(entity =>
            {
                entity.HasKey(e => e.Id);
                entity.Property(e => e.AccountId).HasMaxLength(64);
                entity.Property(e => e.Key).HasMaxLength(255);
                entity.Property(e => e.Endpoint).HasMaxLength(200);
                entity.Property(e => e.RequestHash).HasMaxLength(64);
                entity.Property(e => e.Status).HasMaxLength(20);

                // The concurrency token is what makes reacquiring a stale claim a
                // single conditional UPDATE: EF puts the ORIGINAL value in the WHERE
                // clause, so two instances that both judge a claim stale cannot both
                // succeed — the loser gets zero rows affected and stands down.
                entity.Property(e => e.ClaimToken).HasMaxLength(64).IsConcurrencyToken();

                // Scoped per account: two accounts may use the same key string
                // without colliding, and one account cannot reach another's stored
                // response by guessing a key.
                //
                // This unique index is ALSO the concurrency guarantee. The claim row
                // is inserted BEFORE the action runs, so two simultaneous requests
                // carrying the same key both attempt the insert and the database
                // admits exactly one. That is a storage property, not an application
                // timing assumption, so it holds across instances and restarts.
                entity.HasIndex(e => new { e.AccountId, e.Key, e.Endpoint }).IsUnique();
                entity.HasIndex(e => e.CreatedAt);

                // Retention and stale-claim sweeps both scan on these.
                entity.HasIndex(e => e.ClaimedAt);
                entity.HasIndex(e => new { e.Status, e.ClaimedAt });
            });

            modelBuilder.Entity<UploadReference>(entity =>
            {
                entity.HasKey(u => u.ObjectKey);
                entity.Property(u => u.ObjectKey).HasMaxLength(512);
                entity.Property(u => u.Url).HasMaxLength(1024);
                entity.Property(u => u.AccountId).HasMaxLength(64);
                entity.Property(u => u.Purpose).HasMaxLength(64);
                entity.Property(u => u.ContentType).HasMaxLength(128);

                // The review path is handed a URL and has to resolve it back to the
                // authorization that produced it. Without this index that lookup is
                // a sequential scan on every review write.
                entity.HasIndex(u => u.Url);

                entity.HasIndex(u => new { u.AccountId, u.Purpose });
                entity.HasIndex(u => u.CreatedAt);
            });

            modelBuilder.Entity<Order>(entity =>
            {
                // Refund reconciliation is by intent id; without an index every
                // refund webhook is a sequential scan of the orders table.
                entity.HasIndex(o => o.StripePaymentIntentId);
            });

            // User Configurations
            modelBuilder.Entity<User>(entity =>
            {
                entity.HasIndex(u => u.Phone).IsUnique();
                entity.HasIndex(u => u.Email).IsUnique();
            });

            // Account Configurations
            modelBuilder.Entity<Account>(entity =>
            {
                entity.HasIndex(a => a.Username).IsUnique();
                // Case-insensitive uniqueness key: "Hamza" and "hamza" cannot coexist.
                entity.HasIndex(a => a.NormalizedUsername).IsUnique();
                entity.HasIndex(a => a.AccountType);
            });

            // AccountMember Configurations
            modelBuilder.Entity<AccountMember>(entity =>
            {
                // One membership row per (account,user).
                entity.HasIndex(am => new { am.AccountId, am.UserId }).IsUnique();
                entity.HasIndex(am => new { am.UserId, am.Status });   // "list my accounts"
                entity.HasIndex(am => new { am.AccountId, am.Status }); // "list members"

                entity.HasOne(am => am.Account)
                    .WithMany(a => a.Members)
                    .HasForeignKey(am => am.AccountId)
                    .OnDelete(DeleteBehavior.Cascade);

                entity.HasOne(am => am.User)
                    .WithMany()
                    .HasForeignKey(am => am.UserId)
                    .OnDelete(DeleteBehavior.Cascade);
            });

            // Store Configurations
            modelBuilder.Entity<Store>(entity =>
            {
                entity.HasIndex(s => s.Slug).IsUnique();
                // OwnerId is now a non-unique compatibility/audit field: a User may own
                // Stores across multiple Business Accounts, so one-store-per-user no longer holds.
                entity.HasIndex(s => s.OwnerId);
                entity.HasIndex(s => s.AccountId); // owning Business Account (authoritative)
                entity.HasIndex(s => s.Category);

                // FK Store.AccountId → Account.Id, Restrict: deleting/suspending an Account
                // must never cascade-delete its Store.
                entity.HasOne<Account>()
                    .WithMany()
                    .HasForeignKey(s => s.AccountId)
                    .OnDelete(DeleteBehavior.Restrict);
                
                // One-to-many (a User may own several Stores across Business Accounts).
                // This relaxes the previously-implied unique index on OwnerId.
                entity.HasOne(s => s.Owner)
                    .WithMany()
                    .HasForeignKey(s => s.OwnerId)
                    .OnDelete(DeleteBehavior.Cascade);
            });

            // StoreFollow Configurations
            modelBuilder.Entity<StoreFollow>(entity =>
            {
                // Account-scoped follow: unique per (FollowerAccount, Store). Legacy
                // (UserId, StoreId) becomes a non-unique lookup.
                entity.HasIndex(sf => new { sf.FollowerAccountId, sf.StoreId }).IsUnique();
                entity.HasIndex(sf => new { sf.UserId, sf.StoreId });

                entity.HasOne(sf => sf.Store)
                    .WithMany(s => s.Followers)
                    .HasForeignKey(sf => sf.StoreId)
                    .OnDelete(DeleteBehavior.Cascade);
            });

            // Product Configurations
            modelBuilder.Entity<Product>(entity =>
            {
                entity.HasIndex(p => p.StoreId);
                entity.HasIndex(p => p.Category);
                entity.HasIndex(p => new { p.StoreId, p.Category, p.IsActive });
                entity.HasIndex(p => p.CreatedAt); // feed fresh-candidate scan

                entity.HasOne(p => p.Store)
                    .WithMany(s => s.Products)
                    .HasForeignKey(p => p.StoreId)
                    .OnDelete(DeleteBehavior.Cascade);
            });

            // CartItem Configurations
            modelBuilder.Entity<CartItem>(entity =>
            {
                // Account-scoped cart: one row per (Account, Product). Legacy (UserId,ProductId)
                // is now a non-unique lookup (a user may hold the same product in carts of
                // different accounts).
                entity.HasIndex(ci => new { ci.AccountId, ci.ProductId }).IsUnique();
                entity.HasIndex(ci => new { ci.UserId, ci.ProductId });
                entity.HasIndex(ci => ci.AccountId);

                entity.HasOne(ci => ci.User)
                    .WithMany(u => u.CartItems)
                    .HasForeignKey(ci => ci.UserId)
                    .OnDelete(DeleteBehavior.Cascade);

                entity.HasOne(ci => ci.Product)
                    .WithMany()
                    .HasForeignKey(ci => ci.ProductId)
                    .OnDelete(DeleteBehavior.Cascade);
            });

            // Saved items (Account-scoped)
            modelBuilder.Entity<AccountSavedProduct>(entity =>
            {
                entity.HasIndex(sp => new { sp.AccountId, sp.ProductId }).IsUnique();
                entity.HasIndex(sp => sp.AccountId);
                entity.HasOne(sp => sp.Product)
                    .WithMany()
                    .HasForeignKey(sp => sp.ProductId)
                    .OnDelete(DeleteBehavior.Cascade);
            });
            modelBuilder.Entity<AccountSavedContent>(entity =>
            {
                entity.HasIndex(sc => new { sc.AccountId, sc.ContentType, sc.ContentId }).IsUnique();
                entity.HasIndex(sc => sc.AccountId);
                // A3: DB-level whitelist of content types (defence beyond controller validation).
                // New types are added by editing this constraint in a new migration.
                entity.ToTable(t => t.HasCheckConstraint("CK_SavedContent_Type", "\"ContentType\" IN ('reel','store')"));
            });

            modelBuilder.Entity<CheckoutSession>(entity =>
            {
                entity.HasIndex(cs => cs.AccountId);
                // Idempotency key unique per account (dedupes double-completion).
                entity.HasIndex(cs => new { cs.AccountId, cs.IdempotencyKey }).IsUnique();
            });

            // Order Configurations
            modelBuilder.Entity<Order>(entity =>
            {
                entity.HasIndex(o => o.UserId);
                entity.HasIndex(o => new { o.StoreId, o.CreatedAt });
                entity.HasIndex(o => new { o.UserId, o.CreatedAt });
                entity.HasIndex(o => new { o.BuyerAccountId, o.CreatedAt }); // buyer order history

                entity.HasOne(o => o.User)
                    .WithMany(u => u.Orders)
                    .HasForeignKey(o => o.UserId)
                    .OnDelete(DeleteBehavior.Restrict);

                entity.HasOne(o => o.Store)
                    .WithMany()
                    .HasForeignKey(o => o.StoreId)
                    .OnDelete(DeleteBehavior.Restrict);
            });

            // OrderItem Configurations
            modelBuilder.Entity<OrderItem>(entity =>
            {
                entity.HasOne(oi => oi.Order)
                    .WithMany(o => o.Items)
                    .HasForeignKey(oi => oi.OrderId)
                    .OnDelete(DeleteBehavior.Cascade);

                entity.HasOne(oi => oi.Product)
                    .WithMany()
                    .HasForeignKey(oi => oi.ProductId)
                    .OnDelete(DeleteBehavior.Restrict);
            });

            // Reel Configurations
            modelBuilder.Entity<Reel>(entity =>
            {
                entity.HasIndex(r => r.StoreId);
                entity.HasIndex(r => new { r.StoreId, r.CreatedAt });
                entity.HasIndex(r => r.CreatedAt); // feed fresh/trending window scan

                entity.HasOne(r => r.Store)
                    .WithMany(s => s.Reels)
                    .HasForeignKey(r => r.StoreId)
                    .OnDelete(DeleteBehavior.Cascade);
            });

            // Message & Conversation Configurations
            modelBuilder.Entity<Conversation>(entity =>
            {
                entity.HasIndex(c => new { c.UserId, c.StoreId }).IsUnique();
            });

            modelBuilder.Entity<Message>(entity =>
            {
                entity.HasIndex(m => m.ConversationId);
                entity.HasIndex(m => new { m.ConversationId, m.CreatedAt });
                entity.HasIndex(m => m.SenderAccountId);

                entity.HasOne(m => m.Conversation)
                    .WithMany(c => c.Messages)
                    .HasForeignKey(m => m.ConversationId)
                    .OnDelete(DeleteBehavior.Cascade);
            });

            modelBuilder.Entity<ConversationParticipant>(entity =>
            {
                entity.HasIndex(cp => new { cp.ConversationId, cp.AccountId }).IsUnique();
                entity.HasIndex(cp => new { cp.AccountId, cp.Status }); // "my inbox"

                entity.HasOne(cp => cp.Conversation)
                    .WithMany(c => c.Participants)
                    .HasForeignKey(cp => cp.ConversationId)
                    .OnDelete(DeleteBehavior.Cascade);
            });

            modelBuilder.Entity<Notification>(entity =>
            {
                entity.HasIndex(n => new { n.RecipientAccountId, n.IsRead });
                entity.HasIndex(n => new { n.RecipientAccountId, n.CreatedAt });
            });

            // Review Configurations
            modelBuilder.Entity<Review>(entity =>
            {
                entity.HasIndex(re => new { re.ProductId, re.CreatedAt });
                entity.HasIndex(re => re.AuthorAccountId);
                
                entity.HasOne(re => re.User)
                    .WithMany()
                    .HasForeignKey(re => re.UserId)
                    .OnDelete(DeleteBehavior.Cascade);

                entity.HasOne(re => re.Store)
                    .WithMany()
                    .HasForeignKey(re => re.StoreId)
                    .OnDelete(DeleteBehavior.Cascade);
            });

            // LiveStream Configurations
            modelBuilder.Entity<LiveStream>(entity =>
            {
                entity.HasIndex(ls => ls.StoreId);
                entity.HasIndex(ls => ls.Status);

                entity.HasOne(ls => ls.Store)
                    .WithMany()
                    .HasForeignKey(ls => ls.StoreId)
                    .OnDelete(DeleteBehavior.Cascade);
            });

            // Auction Configurations
            modelBuilder.Entity<Auction>(entity =>
            {
                entity.HasIndex(a => a.LiveStreamId);
                entity.HasIndex(a => a.ProductId);

                entity.HasOne(a => a.LiveStream)
                    .WithMany(ls => ls.Auctions)
                    .HasForeignKey(a => a.LiveStreamId)
                    .OnDelete(DeleteBehavior.Cascade);

                entity.HasOne(a => a.Product)
                    .WithMany()
                    .HasForeignKey(a => a.ProductId)
                    .OnDelete(DeleteBehavior.Cascade);

                entity.HasOne(a => a.HighestBidder)
                    .WithMany()
                    .HasForeignKey(a => a.HighestBidderId)
                    .OnDelete(DeleteBehavior.SetNull);
            });

            // AuctionBid Configurations
            modelBuilder.Entity<AuctionBid>(entity =>
            {
                entity.HasIndex(ab => ab.AuctionId);

                entity.HasOne(ab => ab.Auction)
                    .WithMany(a => a.Bids)
                    .HasForeignKey(ab => ab.AuctionId)
                    .OnDelete(DeleteBehavior.Cascade);

                entity.HasOne(ab => ab.User)
                    .WithMany()
                    .HasForeignKey(ab => ab.UserId)
                    .OnDelete(DeleteBehavior.Cascade);
            });

            // AnalyticsEvent Configurations
            modelBuilder.Entity<AnalyticsEvent>(entity =>
            {
                entity.HasIndex(ae => ae.EventType);
                entity.HasIndex(ae => ae.UserId);
                entity.HasIndex(ae => ae.StoreId);

                entity.HasOne(ae => ae.User)
                    .WithMany()
                    .HasForeignKey(ae => ae.UserId)
                    .OnDelete(DeleteBehavior.SetNull);

                entity.HasOne(ae => ae.Store)
                    .WithMany()
                    .HasForeignKey(ae => ae.StoreId)
                    .OnDelete(DeleteBehavior.SetNull);

                entity.HasOne(ae => ae.Product)
                    .WithMany()
                    .HasForeignKey(ae => ae.ProductId)
                    .OnDelete(DeleteBehavior.SetNull);
            });

            // Coupon Configurations
            modelBuilder.Entity<Coupon>(entity =>
            {
                entity.HasIndex(c => c.Code).IsUnique();
            });

            // Referral Configurations
            modelBuilder.Entity<Referral>(entity =>
            {
                entity.HasOne(r => r.Referrer)
                    .WithMany()
                    .HasForeignKey(r => r.ReferrerId)
                    .OnDelete(DeleteBehavior.Cascade);

                entity.HasOne(r => r.Referred)
                    .WithMany()
                    .HasForeignKey(r => r.ReferredId)
                    .OnDelete(DeleteBehavior.Cascade);
            });

            // AffiliateLink Configurations
            modelBuilder.Entity<AffiliateLink>(entity =>
            {
                entity.HasIndex(al => al.Code).IsUnique();

                entity.HasOne(al => al.Influencer)
                    .WithMany()
                    .HasForeignKey(al => al.InfluencerId)
                    .OnDelete(DeleteBehavior.Cascade);

                entity.HasOne(al => al.Product)
                    .WithMany()
                    .HasForeignKey(al => al.ProductId)
                    .OnDelete(DeleteBehavior.Cascade);
            });

            // UserStyleDna Configurations
            modelBuilder.Entity<UserStyleDna>(entity =>
            {
                entity.HasIndex(usd => usd.UserId).IsUnique();

                entity.HasOne(usd => usd.User)
                    .WithMany()
                    .HasForeignKey(usd => usd.UserId)
                    .OnDelete(DeleteBehavior.Cascade);
            });

            // ---- Social discovery (SD1) — additive tables only ----

            // FeedInteractionEvent: telemetry ingest (EVENT_TAXONOMY_V1).
            modelBuilder.Entity<FeedInteractionEvent>(entity =>
            {
                // Idempotent ingest: one row per (account, client event id).
                entity.HasIndex(e => new { e.AccountId, e.EventId }).IsUnique();
                entity.HasIndex(e => new { e.AccountId, e.EventType, e.ServerReceivedAt });
                entity.HasIndex(e => new { e.ItemType, e.ItemId });
                entity.HasIndex(e => e.FeedRequestId);
            });

            // AccountContentFeedback: hidden/reported/not_interested per account.
            modelBuilder.Entity<AccountContentFeedback>(entity =>
            {
                entity.HasIndex(f => new { f.AccountId, f.ItemType, f.ItemId, f.FeedbackType }).IsUnique();
                entity.HasIndex(f => new { f.AccountId, f.FeedbackType }); // eligibility gate read
            });

            // ExperimentAssignment: one exposure record per (account, experiment).
            modelBuilder.Entity<ExperimentAssignment>(entity =>
            {
                entity.HasIndex(a => new { a.AccountId, a.ExperimentKey }).IsUnique();
            });

            // FeedRequestLog: per-page measurement backbone.
            modelBuilder.Entity<FeedRequestLog>(entity =>
            {
                entity.HasIndex(l => new { l.AccountId, l.CreatedAt });
                entity.HasIndex(l => new { l.Surface, l.CreatedAt });
            });
        }
    }
}
