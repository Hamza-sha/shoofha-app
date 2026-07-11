using Shoofha.Application.Interfaces;

namespace Shoofha.WebApi.Filters
{
    /// <summary>
    /// Centralized merchant authorization checks so controllers don't repeat role/type
    /// string logic. Returns null when allowed, or a GuardError to translate into the
    /// standard error envelope. Requires an already-resolved IAccountContext
    /// (endpoint must carry [RequireAccountContext]).
    /// </summary>
    public static class AccountGuards
    {
        public record GuardError(int Status, string Code, string Message);

        /// <summary>Active account must be a business account AND hold the permission.</summary>
        public static GuardError? RequireBusiness(IAccountContext ctx, string permission)
        {
            if (!ctx.IsResolved)
                return new GuardError(403, "ACCOUNT_CONTEXT_REQUIRED", "سياق الحساب مطلوب");
            if (ctx.AccountType != "business")
                return new GuardError(403, "BUSINESS_ACCOUNT_REQUIRED", "هذه العملية تتطلب حساباً تجارياً");
            if (!ctx.HasPermission(permission))
                return new GuardError(403, "ACCOUNT_PERMISSION_DENIED", "لا تملك الصلاحية المطلوبة");
            return null;
        }
    }
}
