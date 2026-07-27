using System.Security.Claims;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Http;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.Interfaces;
using Shoofha.Infrastructure.Data;

namespace Shoofha.Infrastructure.Services
{
    /// <summary>Outcome of resolving the active account for a request.</summary>
    public record AccountResolveResult(bool Ok, int StatusCode = 200, string? Code = null, string? Message = null);

    /// <summary>
    /// Resolves + validates the active account. Order:
    ///   1. X-Shoofha-Account-Id header (validated, request-only — never persists).
    ///   2. User.LastActiveAccountId when no header.
    ///   3. The user's active Personal account as a safe recovery fallback.
    /// Membership is always loaded live from the DB (no long-lived cache), so a
    /// revoked/suspended/deleted state fails on the very next request.
    /// </summary>
    public class AccountContextResolver
    {
        public const string HeaderName = "X-Shoofha-Account-Id";

        private readonly ApplicationDbContext _db;
        private readonly IAccountPermissionResolver _perms;
        private readonly AccountContext _context;

        public AccountContextResolver(ApplicationDbContext db, IAccountPermissionResolver perms, IAccountContext context)
        {
            _db = db;
            _perms = perms;
            _context = (AccountContext)context;
        }

        public async Task<AccountResolveResult> ResolveAsync(HttpContext http)
        {
            // Already resolved earlier in THIS request (the idempotency middleware
            // resolves before the endpoint runs, so a key can be namespaced under
            // the same account the action will operate as). The context is
            // request-scoped and is populated from this request's own claims and
            // header, so re-running the queries would re-derive the same answer at
            // the cost of four more round trips.
            if (_context.IsResolved) return new AccountResolveResult(true);

            var userId = http.User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId))
                return new AccountResolveResult(false, StatusCodes.Status401Unauthorized, "UNAUTHORIZED", "غير مصرح");

            var headerValues = http.Request.Headers[HeaderName];
            string? targetAccountId = null;
            var fromHeader = false;

            if (headerValues.Count > 0)
            {
                var raw = headerValues[0]?.Trim();
                if (string.IsNullOrEmpty(raw) || raw.Length > 64 || raw.Contains(' '))
                    return new AccountResolveResult(false, StatusCodes.Status400BadRequest,
                        "ACCOUNT_HEADER_INVALID", "معرّف الحساب غير صالح");
                targetAccountId = raw;
                fromHeader = true;
            }

            // No header → persisted last-active, else safe personal fallback.
            if (targetAccountId == null)
            {
                var user = await _db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == userId);
                targetAccountId = user?.LastActiveAccountId;

                if (string.IsNullOrEmpty(targetAccountId) || !await IsValidActiveMembershipAsync(userId, targetAccountId))
                {
                    // Recovery: the user's active Personal account (never an arbitrary first membership).
                    targetAccountId = await (
                        from m in _db.AccountMembers.AsNoTracking()
                        join a in _db.Accounts.AsNoTracking() on m.AccountId equals a.Id
                        where m.UserId == userId && m.Status == "active"
                              && a.AccountType == "personal" && a.Status == "active"
                        orderby a.CreatedAt
                        select a.Id).FirstOrDefaultAsync();

                    if (string.IsNullOrEmpty(targetAccountId))
                        return new AccountResolveResult(false, StatusCodes.Status404NotFound,
                            "ACCOUNT_NOT_FOUND", "لا يوجد حساب نشط");
                }
            }

            // Live validation of the target account + membership.
            var account = await _db.Accounts.AsNoTracking().FirstOrDefaultAsync(a => a.Id == targetAccountId);
            if (account == null)
                return new AccountResolveResult(false, StatusCodes.Status404NotFound,
                    "ACCOUNT_NOT_FOUND", "الحساب غير موجود");
            if (account.Status == "deleted")
                return new AccountResolveResult(false, StatusCodes.Status410Gone,
                    "ACCOUNT_DELETED", "هذا الحساب محذوف");
            if (account.Status == "suspended")
                return new AccountResolveResult(false, StatusCodes.Status403Forbidden,
                    "ACCOUNT_SUSPENDED", "هذا الحساب موقوف");

            var membership = await _db.AccountMembers.AsNoTracking()
                .FirstOrDefaultAsync(m => m.AccountId == targetAccountId && m.UserId == userId);
            if (membership == null)
                return new AccountResolveResult(false, StatusCodes.Status403Forbidden,
                    "ACCOUNT_ACCESS_DENIED", "لا تملك صلاحية الوصول إلى هذا الحساب");
            if (membership.Status != "active")
                return new AccountResolveResult(false, StatusCodes.Status403Forbidden,
                    "ACCOUNT_MEMBERSHIP_INACTIVE", "عضويتك في هذا الحساب غير مفعّلة");

            _context.Populate(userId, account.Id, account.AccountType, membership.MembershipRole,
                account.Status, _perms.ForRole(membership.MembershipRole));

            // The header selects context for THIS request only; it never persists.
            _ = fromHeader;
            return new AccountResolveResult(true);
        }

        private async Task<bool> IsValidActiveMembershipAsync(string userId, string accountId)
        {
            var account = await _db.Accounts.AsNoTracking().FirstOrDefaultAsync(a => a.Id == accountId);
            if (account == null || account.Status != "active") return false;
            return await _db.AccountMembers.AsNoTracking()
                .AnyAsync(m => m.AccountId == accountId && m.UserId == userId && m.Status == "active");
        }
    }
}
