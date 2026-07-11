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

            return await _db.Stores.AnyAsync(s => s.AccountId == null);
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
            return (personalCreated, businessCreated);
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
