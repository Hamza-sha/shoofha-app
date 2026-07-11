using System.Collections.Generic;

namespace Shoofha.Application.Interfaces
{
    /// <summary>
    /// Canonical permission identifiers. Authorization must go through this central
    /// map — never ad-hoc role string comparisons scattered across controllers.
    /// </summary>
    public static class Permissions
    {
        public const string AccountView = "account.view";
        public const string AccountEdit = "account.edit";
        public const string AccountDelete = "account.delete";
        public const string AccountTransferOwnership = "account.transfer_ownership";
        public const string MembersView = "members.view";
        public const string MembersInvite = "members.invite";
        public const string MembersEdit = "members.edit";
        public const string MembersRemove = "members.remove";
        public const string StoreCreate = "store.create";
        public const string StoreView = "store.view";
        public const string StoreEdit = "store.edit";
        public const string StoreDelete = "store.delete";
        public const string ProductsView = "products.view";
        public const string ProductsCreate = "products.create";
        public const string ProductsEdit = "products.edit";
        public const string ProductsDelete = "products.delete";
        public const string ReelsView = "reels.view";
        public const string ReelsCreate = "reels.create";
        public const string ReelsEdit = "reels.edit";
        public const string ReelsDelete = "reels.delete";
        public const string OrdersView = "orders.view";
        public const string OrdersManage = "orders.manage";
        public const string MessagesView = "messages.view";
        public const string MessagesSend = "messages.send";
        public const string AnalyticsView = "analytics.view";
        public const string VerificationSubmit = "verification.submit";
        public const string CapabilitiesManage = "capabilities.manage";
    }

    /// <summary>Membership role → effective permission set. Single mapping used
    /// everywhere; responses echo the effective set so the client can hide
    /// unavailable actions while the backend stays authoritative.</summary>
    public interface IAccountPermissionResolver
    {
        IReadOnlySet<string> ForRole(string membershipRole);
        bool RoleHas(string membershipRole, string permission);
    }
}
