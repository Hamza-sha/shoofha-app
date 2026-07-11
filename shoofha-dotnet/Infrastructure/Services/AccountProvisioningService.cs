using System;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;

namespace Shoofha.Infrastructure.Services
{
    /// <summary>
    /// Shared account-creation helper used by BOTH signup and backfill so username
    /// rules and the Account+Owner-member shape never diverge. Adds entities to the
    /// DbContext; the CALLER owns the transaction/SaveChanges.
    /// </summary>
    public class AccountProvisioningService
    {
        private readonly ApplicationDbContext _db;

        public AccountProvisioningService(ApplicationDbContext db)
        {
            _db = db;
        }

        /// <summary>Build an Account + an Owner AccountMember for the given user and add
        /// them to the context (no save). Username must already be resolved-unique.</summary>
        public Account BuildAccountWithOwner(
            string ownerUserId, string accountType, string displayName,
            string? avatarUrl, bool verified, string username)
        {
            var normalized = UsernameGenerator.Normalize(username);
            var account = new Account
            {
                Username = normalized,
                NormalizedUsername = normalized,
                DisplayName = string.IsNullOrWhiteSpace(displayName) ? normalized : displayName,
                AvatarUrl = avatarUrl,
                AccountType = accountType,
                Status = "active",
                IsVerified = verified
            };
            _db.Accounts.Add(account);
            _db.AccountMembers.Add(new AccountMember
            {
                AccountId = account.Id,
                UserId = ownerUserId,
                MembershipRole = "owner",
                Status = "active"
            });
            return account;
        }

        /// <summary>DB-checked unique username for single creates (signup / account API).</summary>
        public async Task<string> GenerateUniqueUsernameAsync(string seed, string typePrefix = "user")
        {
            var baseHandle = UsernameGenerator.Normalize(seed);
            if (baseHandle.Length < 3) baseHandle = typePrefix;
            if (UsernameGenerator.IsReserved(baseHandle)) baseHandle = $"{baseHandle}_1";

            if (!await ExistsAsync(baseHandle)) return baseHandle;
            for (int i = 2; i <= 9999; i++)
            {
                var candidate = $"{baseHandle}_{i}";
                if (!UsernameGenerator.IsReserved(candidate) && !await ExistsAsync(candidate)) return candidate;
            }
            for (int attempt = 0; attempt < 20; attempt++)
            {
                var candidate = $"{typePrefix}_{Guid.NewGuid().ToString("N").Substring(0, 8)}";
                if (!await ExistsAsync(candidate)) return candidate;
            }
            return $"{typePrefix}_{Guid.NewGuid().ToString("N").Substring(0, 12)}";
        }

        /// <summary>Create a Personal Account (+ Owner member) for a freshly-created user
        /// and set their active account. Adds to context; caller saves in a transaction.</summary>
        public async Task<Account> ProvisionPersonalForSignupAsync(User user)
        {
            var seed = UsernameGenerator.DeriveSeed(user.Email, user.Name,
                fallback: !string.IsNullOrWhiteSpace(user.Name) ? user.Name : null);
            var username = await GenerateUniqueUsernameAsync(seed, "user");

            var account = BuildAccountWithOwner(
                ownerUserId: user.Id,
                accountType: "personal",
                displayName: string.IsNullOrWhiteSpace(user.Name) ? username : user.Name,
                avatarUrl: user.AvatarUrl,
                verified: user.IsVerified,
                username: username);

            user.LastActiveAccountId = account.Id;
            return account;
        }

        private Task<bool> ExistsAsync(string normalized) =>
            _db.Accounts.AnyAsync(a => a.NormalizedUsername == normalized);
    }
}
