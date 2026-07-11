using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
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
        private static readonly HashSet<string> Reserved = new(StringComparer.OrdinalIgnoreCase)
        {
            "admin", "administrator", "shoofha", "support", "official", "root", "system",
            "help", "staff", "moderator", "mod", "team", "security", "api", "me", "account"
        };

        private readonly ApplicationDbContext _db;
        private readonly ILogger<AccountBackfillService> _logger;

        public AccountBackfillService(ApplicationDbContext db, ILogger<AccountBackfillService> logger)
        {
            _db = db;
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
                await _db.Accounts.Select(a => a.Username).ToListAsync(),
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

                var baseHandle = DeriveHandle(user.Email, user.Name, user.Phone);
                var username = MakeUnique(baseHandle, taken);

                var account = new Account
                {
                    Username = username,
                    DisplayName = string.IsNullOrWhiteSpace(user.Name) ? username : user.Name,
                    AvatarUrl = user.AvatarUrl,
                    AccountType = "personal",
                    Status = "active",
                    IsVerified = user.IsVerified
                };
                _db.Accounts.Add(account);
                _db.AccountMembers.Add(new AccountMember
                {
                    AccountId = account.Id,
                    UserId = user.Id,
                    MembershipRole = "owner",
                    Status = "active"
                });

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
                var baseHandle = DeriveHandle(null, store.Name, null,
                    fallback: !string.IsNullOrWhiteSpace(store.Slug) ? store.Slug : null);
                var username = MakeUnique(baseHandle, taken);

                var account = new Account
                {
                    Username = username,
                    DisplayName = store.Name,
                    AvatarUrl = store.LogoUrl,
                    AccountType = "business",
                    Status = "active",
                    IsVerified = store.VerificationStatus == "approved"
                };
                _db.Accounts.Add(account);

                // Owner membership for the store's existing owner.
                _db.AccountMembers.Add(new AccountMember
                {
                    AccountId = account.Id,
                    UserId = store.OwnerId,
                    MembershipRole = "owner",
                    Status = "active"
                });

                store.AccountId = account.Id;
                created++;
            }

            if (created > 0) await _db.SaveChangesAsync();
            return created;
        }

        // ---- helpers ----

        private static string DeriveHandle(string? email, string? name, string? phone, string? fallback = null)
        {
            string? candidate = null;
            if (!string.IsNullOrWhiteSpace(email) && email.Contains('@'))
                candidate = email.Split('@')[0];
            if (string.IsNullOrWhiteSpace(candidate) && !string.IsNullOrWhiteSpace(fallback))
                candidate = fallback;
            if (string.IsNullOrWhiteSpace(candidate) && !string.IsNullOrWhiteSpace(name))
                candidate = name;

            var slug = Slugify(candidate ?? "");
            if (slug.Length < 3) slug = "user";
            return slug;
        }

        /// <summary>Lowercase, ASCII alphanumerics + underscore, 3–20 chars. Arabic/other
        /// non-ASCII collapses away → "user" base which is then uniquified.</summary>
        private static string Slugify(string input)
        {
            var lowered = input.Trim().ToLowerInvariant();
            var sb = new StringBuilder();
            foreach (var ch in lowered)
            {
                if (ch >= 'a' && ch <= 'z') sb.Append(ch);
                else if (ch >= '0' && ch <= '9') sb.Append(ch);
                else if (ch == '.' || ch == '_' || ch == '-' || ch == ' ') sb.Append('_');
            }
            var s = Regex.Replace(sb.ToString(), "_+", "_").Trim('_');
            if (s.Length > 20) s = s.Substring(0, 20);
            return s;
        }

        private static string MakeUnique(string baseHandle, HashSet<string> taken)
        {
            var b = baseHandle;
            if (b.Length < 3) b = "user";
            if (Reserved.Contains(b)) b = b + "_1";

            if (!taken.Contains(b))
            {
                taken.Add(b);
                return b;
            }
            for (int i = 1; ; i++)
            {
                var candidate = $"{b}{i}";
                if (!Reserved.Contains(candidate) && !taken.Contains(candidate))
                {
                    taken.Add(candidate);
                    return candidate;
                }
            }
        }
    }
}
