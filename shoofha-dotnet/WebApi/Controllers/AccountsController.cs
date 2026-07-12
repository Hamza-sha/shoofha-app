using System;
using System.Collections.Generic;
using System.Linq;
using System.Security.Claims;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Filters;

namespace Shoofha.WebApi.Controllers
{
    [Authorize]
    [ApiController]
    [Route("api/v1/accounts")]
    public class AccountsController : ControllerBase
    {
        private static readonly HashSet<string> ValidTypes = new() { "personal", "business", "creator" };

        private readonly ApplicationDbContext _db;
        private readonly IAccountPermissionResolver _perms;
        private readonly IAccountContext _accountContext;
        private readonly AccountProvisioningService _provisioning;
        private readonly IConfiguration _config;
        private readonly ILogger<AccountsController> _logger;

        public AccountsController(
            ApplicationDbContext db,
            IAccountPermissionResolver perms,
            IAccountContext accountContext,
            AccountProvisioningService provisioning,
            IConfiguration config,
            ILogger<AccountsController> logger)
        {
            _db = db;
            _perms = perms;
            _accountContext = accountContext;
            _provisioning = provisioning;
            _config = config;
            _logger = logger;
        }

        /// <summary>Every active account the authenticated user may access.</summary>
        [HttpGet]
        public async Task<IActionResult> ListAccounts()
        {
            var userId = CurrentUserId();
            if (userId == null) return Unauthorized();

            var user = await _db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == userId);
            var activeId = user?.LastActiveAccountId;

            var rows = await (
                from m in _db.AccountMembers.AsNoTracking()
                join a in _db.Accounts.AsNoTracking() on m.AccountId equals a.Id
                where m.UserId == userId && m.Status == "active" && a.Status != "deleted"
                orderby a.CreatedAt
                select new { a, m.MembershipRole }).ToListAsync();

            var items = new List<AccountListItemDto>();
            foreach (var r in rows)
            {
                items.Add(new AccountListItemDto
                {
                    Id = r.a.Id,
                    Username = r.a.Username,
                    DisplayName = r.a.DisplayName,
                    AvatarUrl = r.a.AvatarUrl,
                    AccountType = r.a.AccountType,
                    Status = r.a.Status,
                    IsVerified = r.a.IsVerified,
                    MembershipRole = r.MembershipRole,
                    Permissions = _perms.ForRole(r.MembershipRole).ToList(),
                    IsActive = r.a.Id == activeId,
                    // Truthful per-account counts (B2B3).
                    UnreadNotificationsCount = await _db.Notifications
                        .CountAsync(n => n.RecipientAccountId == r.a.Id && !n.IsRead),
                    UnreadMessagesCount = await UnreadMessagesForAccountAsync(r.a.Id)
                });
            }

            return Ok(new { items, total = items.Count });
        }

        /// <summary>The validated active-account context (resolves header / last-active / fallback).</summary>
        [HttpGet("active")]
        [RequireAccountContext]
        public async Task<IActionResult> GetActive()
        {
            var account = await _db.Accounts.AsNoTracking().FirstAsync(a => a.Id == _accountContext.AccountId);
            return Ok(ToContextDto(account, _accountContext.MembershipRole));
        }

        /// <summary>Switch the persisted active account. No new tokens; no logout.</summary>
        [HttpPut("active")]
        public async Task<IActionResult> SetActive([FromBody] SetActiveAccountRequestDto req)
        {
            var userId = CurrentUserId();
            if (userId == null) return Unauthorized();
            if (string.IsNullOrWhiteSpace(req.AccountId))
                return Error(400, "ACCOUNT_HEADER_INVALID", "معرّف الحساب غير صالح");

            var account = await _db.Accounts.FirstOrDefaultAsync(a => a.Id == req.AccountId);
            if (account == null) return Error(404, "ACCOUNT_NOT_FOUND", "الحساب غير موجود");
            if (account.Status == "deleted") return Error(410, "ACCOUNT_DELETED", "هذا الحساب محذوف");
            if (account.Status == "suspended") return Error(403, "ACCOUNT_SUSPENDED", "هذا الحساب موقوف");

            var membership = await _db.AccountMembers
                .FirstOrDefaultAsync(m => m.AccountId == req.AccountId && m.UserId == userId);
            if (membership == null) return Error(403, "ACCOUNT_ACCESS_DENIED", "لا تملك صلاحية الوصول إلى هذا الحساب");
            if (membership.Status != "active") return Error(403, "ACCOUNT_MEMBERSHIP_INACTIVE", "عضويتك في هذا الحساب غير مفعّلة");

            var user = await _db.Users.FirstAsync(u => u.Id == userId);
            user.LastActiveAccountId = account.Id;
            user.UpdatedAt = DateTime.UtcNow;
            await _db.SaveChangesAsync();

            return Ok(ToContextDto(account, membership.MembershipRole));
        }

        /// <summary>Create a personal/business/creator account (owner membership). No Store is created.</summary>
        [HttpPost]
        [EnableRateLimiting("auth")]
        public async Task<IActionResult> CreateAccount([FromBody] CreateAccountRequestDto req)
        {
            var userId = CurrentUserId();
            if (userId == null) return Unauthorized();

            var type = (req.AccountType ?? "").Trim().ToLowerInvariant();
            if (!ValidTypes.Contains(type))
                return Error(400, "ACCOUNT_TYPE_INVALID", "نوع الحساب غير صالح");

            // Per-user account cap (configurable; generous default).
            var maxPerUser = _config.GetValue<int?>("Accounts:MaxPerUser") ?? 20;
            var ownedCount = await _db.AccountMembers.CountAsync(m => m.UserId == userId && m.Status == "active");
            if (ownedCount >= maxPerUser)
                return Error(403, "ACCOUNT_LIMIT_REACHED", "لقد وصلت للحد الأقصى لعدد الحسابات");

            // Explicit username is validated up front; otherwise auto-generated per attempt.
            bool explicitUsername = !string.IsNullOrWhiteSpace(req.Username);
            if (explicitUsername)
            {
                if (!UsernameGenerator.IsValid(req.Username))
                    return Error(400, "ACCOUNT_USERNAME_INVALID", "اسم المستخدم غير صالح");
                var normalized = UsernameGenerator.Normalize(req.Username);
                if (await _db.Accounts.AnyAsync(a => a.NormalizedUsername == normalized))
                    return Error(409, "ACCOUNT_USERNAME_TAKEN", "اسم المستخدم محجوز");
            }

            var displayName = string.IsNullOrWhiteSpace(req.DisplayName) ? null : req.DisplayName.Trim();
            var prefix = type == "business" ? "business" : "user";

            const int maxAttempts = 3;
            for (int attempt = 1; attempt <= maxAttempts; attempt++)
            {
                var username = explicitUsername
                    ? UsernameGenerator.Normalize(req.Username)
                    : await _provisioning.GenerateUniqueUsernameAsync(
                        UsernameGenerator.DeriveSeed(null, displayName, fallback: prefix), prefix);

                await using var tx = await _db.Database.BeginTransactionAsync();
                try
                {
                    var account = _provisioning.BuildAccountWithOwner(
                        ownerUserId: userId, accountType: type,
                        displayName: displayName ?? username,
                        avatarUrl: req.AvatarUrl, verified: false, username: username);
                    account.Bio = req.Bio;

                    if (req.SetActive)
                    {
                        var user = await _db.Users.FirstAsync(u => u.Id == userId);
                        user.LastActiveAccountId = account.Id;
                        user.UpdatedAt = DateTime.UtcNow;
                    }

                    await _db.SaveChangesAsync();
                    await tx.CommitAsync();

                    _logger.LogInformation("Account created: type={Type} by user (id redacted)", type);
                    return StatusCode(201, ToContextDto(account, "owner"));
                }
                catch (DbUpdateException ex) when (PgErrors.IsUsernameUniqueViolation(ex))
                {
                    await tx.RollbackAsync();
                    _db.ChangeTracker.Clear();
                    // Explicit username can't be regenerated → fail; auto can retry.
                    if (explicitUsername || attempt == maxAttempts)
                        return Error(409, "ACCOUNT_USERNAME_TAKEN", "اسم المستخدم محجوز");
                }
            }
            return Error(409, "ACCOUNT_USERNAME_TAKEN", "اسم المستخدم محجوز");
        }

        /// <summary>Safe single-account view. Membership required. No member list.</summary>
        [HttpGet("{accountId}")]
        public async Task<IActionResult> GetAccount(string accountId)
        {
            var userId = CurrentUserId();
            if (userId == null) return Unauthorized();

            var isMember = await _db.AccountMembers.AsNoTracking()
                .AnyAsync(m => m.AccountId == accountId && m.UserId == userId && m.Status == "active");
            if (!isMember)
                return Error(403, "ACCOUNT_ACCESS_DENIED", "لا تملك صلاحية الوصول إلى هذا الحساب");

            var account = await _db.Accounts.AsNoTracking().FirstOrDefaultAsync(a => a.Id == accountId);
            if (account == null || account.Status == "deleted")
                return Error(404, "ACCOUNT_NOT_FOUND", "الحساب غير موجود");

            return Ok(new AccountDto
            {
                Id = account.Id,
                Username = account.Username,
                DisplayName = account.DisplayName,
                AvatarUrl = account.AvatarUrl,
                Bio = account.Bio,
                AccountType = account.AccountType,
                Status = account.Status,
                IsVerified = account.IsVerified,
                CreatedAt = account.CreatedAt
            });
        }

        // ---- helpers ----
        private AccountContextDto ToContextDto(Account a, string role) => new()
        {
            AccountId = a.Id,
            Username = a.Username,
            DisplayName = a.DisplayName,
            AvatarUrl = a.AvatarUrl,
            AccountType = a.AccountType,
            Status = a.Status,
            IsVerified = a.IsVerified,
            MembershipRole = role,
            IsOwner = role == "owner",
            Permissions = _perms.ForRole(role).ToList()
        };

        /// <summary>Total unread messages across the account's active conversations
        /// (messages after the participant's last-read time, not sent by this account).</summary>
        private async Task<int> UnreadMessagesForAccountAsync(string accountId)
        {
            var parts = await _db.ConversationParticipants.AsNoTracking()
                .Where(p => p.AccountId == accountId && p.Status == "active").ToListAsync();
            int total = 0;
            foreach (var p in parts)
            {
                var q = _db.Messages.Where(m => m.ConversationId == p.ConversationId
                    && m.SenderAccountId != accountId && m.Status != "deleted");
                if (p.LastReadAt.HasValue) q = q.Where(m => m.CreatedAt > p.LastReadAt.Value);
                total += await q.CountAsync();
            }
            return total;
        }

        private string? CurrentUserId() => User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
        private IActionResult Error(int status, string code, string message) =>
            StatusCode(status, new { code, message, detail = message, errors = new { } });
    }
}
