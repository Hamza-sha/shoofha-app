using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;

namespace Shoofha.Infrastructure.Services
{
    /// <summary>
    /// Idempotent multi-account backfill (Checkpoint B1):
    ///   • every User gets a Personal Account with an Owner AccountMember,
    ///   • every Store gets a Business Account (owner = Store.OwnerId) and Store.AccountId set.
    /// Re-running is a no-op: it only acts on Users/Stores that still lack their account.
    /// Never duplicates stores or accounts. Usernames are globally unique, lowercase,
    /// URL-safe, and never a reserved handle.
    /// </summary>
    public class AccountBackfillService
    {
        private readonly ApplicationDbContext _db;
        private readonly AccountProvisioningService _provisioning;
        private readonly ILogger<AccountBackfillService> _logger;

        public AccountBackfillService(
            ApplicationDbContext db,
            AccountProvisioningService provisioning,
            ILogger<AccountBackfillService> logger)
        {
            _db = db;
            _provisioning = provisioning;
            _logger = logger;
        }

        /// <summary>Cheap check so startup can skip the backfill once complete.</summary>
        public async Task<bool> IsBackfillNeededAsync()
        {
            var usersWithoutAccount = await _db.Users
                .Where(u => !_db.AccountMembers.Any(m => m.UserId == u.Id && m.MembershipRole == "owner"
                            && _db.Accounts.Any(a => a.Id == m.AccountId && a.AccountType == "personal")))
                .AnyAsync();
            if (usersWithoutAccount) return true;

            if (await _db.Stores.AnyAsync(s => s.AccountId == null)) return true;

            // Buyer-scope backfill pending?
            if (await _db.CartItems.AnyAsync(ci => ci.AccountId == null)) return true;
            if (await _db.StoreFollows.AnyAsync(sf => sf.FollowerAccountId == null)) return true;
            if (await _db.Orders.AnyAsync(o => o.BuyerAccountId == null)) return true;
            if (await _db.Reviews.AnyAsync(r => r.AuthorAccountId == null)) return true;
            if (await _db.Notifications.AnyAsync(n => n.RecipientAccountId == null)) return true;
            if (await _db.Messages.AnyAsync(m => m.SenderAccountId == null)) return true;
            if (await _db.Conversations.AnyAsync(c => !_db.ConversationParticipants.Any(p => p.ConversationId == c.Id))) return true;
            return false;
        }

        public async Task<(int personalCreated, int businessCreated)> RunAsync()
        {
            var takenUsernames = new HashSet<string>(
                await _db.Accounts.Select(a => a.NormalizedUsername).ToListAsync(),
                StringComparer.OrdinalIgnoreCase);

            var personalCreated = await BackfillPersonalAccountsAsync(takenUsernames);
            var businessCreated = await BackfillBusinessAccountsAsync(takenUsernames);

            _logger.LogInformation(
                "Account backfill complete: {Personal} personal, {Business} business accounts created.",
                personalCreated, businessCreated);

            await BackfillBuyerScopesAsync();
            await BackfillMessagingScopesAsync();
            return (personalCreated, businessCreated);
        }

        /// <summary>
        /// Idempotently maps legacy conversations/messages/notifications to accounts.
        /// Conversation → buyer participant (customer User's personal account) + seller
        /// participant (Store.AccountId). Message.SenderAccountId → sender's personal account
        /// (buyer) or the store account (seller). Notification.RecipientAccountId → recipient
        /// User's personal account. Ambiguous rows are counted and LEFT for manual review
        /// (never guessed or deleted).
        /// </summary>
        private async Task BackfillMessagingScopesAsync()
        {
            var personalByUser = await (
                from m in _db.AccountMembers
                join a in _db.Accounts on m.AccountId equals a.Id
                where m.MembershipRole == "owner" && a.AccountType == "personal" && m.Status == "active"
                select new { m.UserId, a.Id }).ToDictionaryAsync(x => x.UserId, x => x.Id);
            string? PersonalOf(string uid) => personalByUser.TryGetValue(uid, out var id) ? id : null;

            var storeAccountById = await _db.Stores.Where(s => s.AccountId != null)
                .ToDictionaryAsync(s => s.Id, s => s.AccountId!);
            var storeOwnerById = await _db.Stores.ToDictionaryAsync(s => s.Id, s => s.OwnerId);

            int participants = 0, messages = 0, notifications = 0, ambiguous = 0;

            // Conversations → participants.
            var convs = await _db.Conversations
                .Where(c => !_db.ConversationParticipants.Any(p => p.ConversationId == c.Id)).ToListAsync();
            foreach (var c in convs)
            {
                c.ConversationType = string.IsNullOrEmpty(c.ConversationType) ? "buyer_store" : c.ConversationType;
                var buyerAcc = PersonalOf(c.UserId);
                storeAccountById.TryGetValue(c.StoreId, out var sellerAcc);
                if (buyerAcc != null)
                {
                    _db.ConversationParticipants.Add(new ConversationParticipant { ConversationId = c.Id, AccountId = buyerAcc, ParticipantRole = "buyer" });
                    participants++;
                }
                else ambiguous++;
                if (sellerAcc != null)
                {
                    _db.ConversationParticipants.Add(new ConversationParticipant { ConversationId = c.Id, AccountId = sellerAcc, ParticipantRole = "seller" });
                    participants++;
                }
                else ambiguous++;
            }

            // Messages → SenderAccountId.
            var msgs = await _db.Messages.Include(m => m.Conversation).Where(m => m.SenderAccountId == null).ToListAsync();
            foreach (var m in msgs)
            {
                var conv = m.Conversation;
                if (conv == null) { ambiguous++; continue; }

                if (m.SenderId == conv.UserId)
                {
                    // Buyer-side message → buyer's personal account.
                    m.SenderAccountId = PersonalOf(m.SenderId);
                }
                else if (storeOwnerById.TryGetValue(conv.StoreId, out var ownerId) && m.SenderId == ownerId
                         && storeAccountById.TryGetValue(conv.StoreId, out var storeAcc))
                {
                    // Store-side message → the store's business account.
                    m.SenderAccountId = storeAcc;
                }

                if (m.SenderAccountId != null) messages++; else ambiguous++;
            }

            // Notifications → RecipientAccountId (default: recipient's personal account).
            var notifs = await _db.Notifications.Where(n => n.RecipientAccountId == null).ToListAsync();
            foreach (var n in notifs)
            {
                var acc = PersonalOf(n.UserId);
                if (acc != null) { n.RecipientAccountId = acc; notifications++; }
                else ambiguous++;
            }

            if (participants + messages + notifications > 0)
                await _db.SaveChangesAsync();
            if (participants + messages + notifications + ambiguous > 0)
                _logger.LogInformation(
                    "Messaging backfill: {P} participants, {M} messages, {N} notifications linked; {A} ambiguous rows left for review.",
                    participants, messages, notifications, ambiguous);
        }

        /// <summary>
        /// Idempotently attaches legacy User-scoped buyer state to each user's PERSONAL
        /// account (never their business account): cart items, follows, orders, reviews.
        /// Only touches rows whose account field is still null. Preserves all data; never
        /// merges or deletes. Saved items are new tables with no legacy rows.
        /// </summary>
        private async Task BackfillBuyerScopesAsync()
        {
            // Map each user → their personal account id (authoritative buyer identity).
            var personalByUser = await (
                from m in _db.AccountMembers
                join a in _db.Accounts on m.AccountId equals a.Id
                where m.MembershipRole == "owner" && a.AccountType == "personal" && m.Status == "active"
                select new { m.UserId, a.Id })
                .ToDictionaryAsync(x => x.UserId, x => x.Id);

            string? PersonalOf(string userId) =>
                personalByUser.TryGetValue(userId, out var id) ? id : null;

            int cart = 0, follows = 0, orders = 0, reviews = 0;

            foreach (var ci in await _db.CartItems.Where(ci => ci.AccountId == null).ToListAsync())
            {
                var acc = PersonalOf(ci.UserId);
                if (acc != null) { ci.AccountId = acc; cart++; }
            }
            foreach (var sf in await _db.StoreFollows.Where(sf => sf.FollowerAccountId == null).ToListAsync())
            {
                var acc = PersonalOf(sf.UserId);
                if (acc != null) { sf.FollowerAccountId = acc; follows++; }
            }
            foreach (var o in await _db.Orders.Include(o => o.Store).Include(o => o.Items).ThenInclude(i => i.Product)
                         .Where(o => o.BuyerAccountId == null).ToListAsync())
            {
                var acc = PersonalOf(o.UserId);
                if (acc != null)
                {
                    o.BuyerAccountId = acc;
                    o.BuyerDisplayName ??= (await _db.Users.FindAsync(o.UserId))?.Name;
                    o.StoreName ??= o.Store?.Name;
                    foreach (var it in o.Items) it.ProductName ??= it.Product?.Name;
                    orders++;
                }
            }
            foreach (var r in await _db.Reviews.Where(r => r.AuthorAccountId == null).ToListAsync())
            {
                var acc = PersonalOf(r.UserId);
                if (acc != null) { r.AuthorAccountId = acc; reviews++; }
            }

            if (cart + follows + orders + reviews > 0)
            {
                await _db.SaveChangesAsync();
                _logger.LogInformation(
                    "Buyer-scope backfill: {Cart} cart items, {Follows} follows, {Orders} orders, {Reviews} reviews linked to personal accounts.",
                    cart, follows, orders, reviews);
            }
        }

        private async Task<int> BackfillPersonalAccountsAsync(HashSet<string> taken)
        {
            // Users that already have a personal owner membership.
            var havePersonal = await (
                from m in _db.AccountMembers
                join a in _db.Accounts on m.AccountId equals a.Id
                where m.MembershipRole == "owner" && a.AccountType == "personal"
                select m.UserId).Distinct().ToListAsync();
            var havePersonalSet = new HashSet<string>(havePersonal);

            var users = await _db.Users.ToListAsync();
            int created = 0;

            foreach (var user in users)
            {
                if (havePersonalSet.Contains(user.Id)) continue;

                var seed = UsernameGenerator.DeriveSeed(user.Email, user.Name,
                    fallback: !string.IsNullOrWhiteSpace(user.Name) ? user.Name : null);
                var username = UsernameGenerator.MakeUnique(seed, n => taken.Contains(n), "user");
                taken.Add(username);

                var account = _provisioning.BuildAccountWithOwner(
                    ownerUserId: user.Id, accountType: "personal",
                    displayName: string.IsNullOrWhiteSpace(user.Name) ? username : user.Name,
                    avatarUrl: user.AvatarUrl, verified: user.IsVerified, username: username);

                // Default active account = personal, unless already set.
                if (string.IsNullOrEmpty(user.LastActiveAccountId))
                    user.LastActiveAccountId = account.Id;

                created++;
            }

            if (created > 0) await _db.SaveChangesAsync();
            return created;
        }

        private async Task<int> BackfillBusinessAccountsAsync(HashSet<string> taken)
        {
            var stores = await _db.Stores.Where(s => s.AccountId == null).ToListAsync();
            int created = 0;

            foreach (var store in stores)
            {
                var seed = UsernameGenerator.DeriveSeed(null, store.Name,
                    fallback: !string.IsNullOrWhiteSpace(store.Slug) ? store.Slug : store.Name);
                var username = UsernameGenerator.MakeUnique(seed, n => taken.Contains(n), "business");
                taken.Add(username);

                var account = _provisioning.BuildAccountWithOwner(
                    ownerUserId: store.OwnerId, accountType: "business",
                    displayName: store.Name, avatarUrl: store.LogoUrl,
                    verified: store.VerificationStatus == "approved", username: username);

                store.AccountId = account.Id;
                created++;
            }

            if (created > 0) await _db.SaveChangesAsync();
            return created;
        }
    }
}
