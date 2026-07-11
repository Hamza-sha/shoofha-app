using System.Collections.Generic;
using Shoofha.Application.Interfaces;

namespace Shoofha.Infrastructure.Services
{
    /// <summary>Request-scoped mutable holder populated by the resolver.</summary>
    public class AccountContext : IAccountContext
    {
        public bool IsResolved { get; private set; }
        public string UserId { get; private set; } = "";
        public string AccountId { get; private set; } = "";
        public string AccountType { get; private set; } = "";
        public string MembershipRole { get; private set; } = "";
        public string AccountStatus { get; private set; } = "";
        public bool IsOwner => MembershipRole == "owner";
        public IReadOnlySet<string> EffectivePermissions { get; private set; } = new HashSet<string>();

        public bool HasPermission(string permission) => EffectivePermissions.Contains(permission);

        public void Populate(string userId, string accountId, string accountType,
            string membershipRole, string accountStatus, IReadOnlySet<string> permissions)
        {
            UserId = userId;
            AccountId = accountId;
            AccountType = accountType;
            MembershipRole = membershipRole;
            AccountStatus = accountStatus;
            EffectivePermissions = permissions;
            IsResolved = true;
        }
    }
}
