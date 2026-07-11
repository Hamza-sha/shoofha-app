using System.Collections.Generic;

namespace Shoofha.Application.Interfaces
{
    /// <summary>
    /// The validated active-account context for the CURRENT request. Populated by the
    /// account-context resolver (via [RequireAccountContext]) after checking live
    /// membership. Request-scoped — never a static/singleton.
    /// </summary>
    public interface IAccountContext
    {
        bool IsResolved { get; }
        string UserId { get; }
        string AccountId { get; }
        string AccountType { get; }
        string MembershipRole { get; }
        string AccountStatus { get; }
        bool IsOwner { get; }
        IReadOnlySet<string> EffectivePermissions { get; }
        bool HasPermission(string permission);
    }
}
