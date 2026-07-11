using System.Collections.Generic;
using System.Linq;
using Shoofha.Application.Interfaces;
using static Shoofha.Application.Interfaces.Permissions;

namespace Shoofha.Infrastructure.Services
{
    /// <summary>
    /// Central role→permission mapping. Owner is a strict superset; Admin has all
    /// operational permissions but NOT ownership transfer or account deletion;
    /// Manager runs store/product/order/message/analytics ops with no membership
    /// administration; Staff is limited operational; Viewer is read-only.
    /// </summary>
    public class AccountPermissionResolver : IAccountPermissionResolver
    {
        // Viewer = read-only across the domain (analytics.view included by default policy).
        private static readonly string[] ReadOnly =
        {
            AccountView, MembersView, StoreView, ProductsView, ReelsView,
            OrdersView, MessagesView, AnalyticsView
        };

        private static readonly string[] StaffSet = ReadOnly.Concat(new[]
        {
            ProductsCreate, ProductsEdit, ReelsCreate, OrdersManage, MessagesSend
        }).Distinct().ToArray();

        private static readonly string[] ManagerSet = StaffSet.Concat(new[]
        {
            StoreEdit, ProductsDelete, ReelsEdit, ReelsDelete, VerificationSubmit
        }).Distinct().ToArray();

        // Admin: all operational incl. store.create + member admin; NOT store.delete
        // (owner-only by default policy), NOT ownership transfer/account delete.
        private static readonly string[] AdminSet = ManagerSet.Concat(new[]
        {
            StoreCreate, AccountEdit, MembersInvite, MembersEdit, MembersRemove, CapabilitiesManage
        }).Distinct().ToArray();

        // Owner = Admin set + destructive/ownership-only powers.
        private static readonly string[] OwnerSet = AdminSet.Concat(new[]
        {
            StoreDelete, AccountDelete, AccountTransferOwnership
        }).Distinct().ToArray();

        private static readonly IReadOnlySet<string> OwnerPerms = new HashSet<string>(OwnerSet);
        private static readonly IReadOnlySet<string> AdminPerms = new HashSet<string>(AdminSet);
        private static readonly IReadOnlySet<string> ManagerPerms = new HashSet<string>(ManagerSet);
        private static readonly IReadOnlySet<string> StaffPerms = new HashSet<string>(StaffSet);
        private static readonly IReadOnlySet<string> ViewerPerms = new HashSet<string>(ReadOnly);
        private static readonly IReadOnlySet<string> None = new HashSet<string>();

        public IReadOnlySet<string> ForRole(string membershipRole) => membershipRole switch
        {
            "owner" => OwnerPerms,
            "admin" => AdminPerms,
            "manager" => ManagerPerms,
            "staff" => StaffPerms,
            "viewer" => ViewerPerms,
            _ => None
        };

        public bool RoleHas(string membershipRole, string permission) => ForRole(membershipRole).Contains(permission);
    }
}
