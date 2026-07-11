using System.Collections.Generic;
using System.Security.Claims;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Controllers;
using Xunit;

namespace Shoofha.Tests
{
    public class AccountContextTests
    {
        private static readonly AccountPermissionResolver Perms = new();

        // ---------- Permission model ----------
        [Fact]
        public void Owner_has_all_permissions_including_ownership_and_delete()
        {
            var p = Perms.ForRole("owner");
            Assert.Contains(Permissions.AccountDelete, p);
            Assert.Contains(Permissions.AccountTransferOwnership, p);
            Assert.Contains(Permissions.MembersRemove, p);
        }

        [Fact]
        public void Admin_cannot_transfer_ownership_or_delete_account()
        {
            var p = Perms.ForRole("admin");
            Assert.DoesNotContain(Permissions.AccountTransferOwnership, p);
            Assert.DoesNotContain(Permissions.AccountDelete, p);
            Assert.Contains(Permissions.MembersInvite, p);   // but has operational admin
        }

        [Fact]
        public void Manager_has_no_member_administration()
        {
            var p = Perms.ForRole("manager");
            Assert.DoesNotContain(Permissions.MembersInvite, p);
            Assert.DoesNotContain(Permissions.MembersRemove, p);
            Assert.Contains(Permissions.ProductsEdit, p);
            Assert.Contains(Permissions.OrdersManage, p);
        }

        [Fact]
        public void Staff_cannot_delete_products_but_can_manage_orders()
        {
            var p = Perms.ForRole("staff");
            Assert.DoesNotContain(Permissions.ProductsDelete, p);
            Assert.Contains(Permissions.OrdersManage, p);
        }

        [Fact]
        public void Viewer_is_read_only()
        {
            var p = Perms.ForRole("viewer");
            Assert.Contains(Permissions.ProductsView, p);
            Assert.DoesNotContain(Permissions.ProductsEdit, p);
            Assert.DoesNotContain(Permissions.OrdersManage, p);
        }

        // ---------- Username rules ----------
        [Theory]
        [InlineData("Hamza", "hamza")]
        [InlineData("  hamza  ", "hamza")]
        [InlineData("Ali.Omar", "ali_omar")]
        public void Normalize_trims_and_lowercases(string input, string expected)
            => Assert.Equal(expected, UsernameGenerator.Normalize(input));

        [Fact]
        public void Reserved_and_invalid_usernames_rejected()
        {
            Assert.False(UsernameGenerator.IsValid("admin"));
            Assert.False(UsernameGenerator.IsValid("shoofha"));
            Assert.False(UsernameGenerator.IsValid("ab"));       // too short
            Assert.False(UsernameGenerator.IsValid("!!!"));      // no valid chars
            Assert.True(UsernameGenerator.IsValid("hamza_cars"));
        }

        [Fact]
        public void MakeUnique_produces_numbered_then_fallback()
        {
            var taken = new HashSet<string> { "hamza", "hamza_2" };
            var u = UsernameGenerator.MakeUnique("Hamza", n => taken.Contains(n));
            Assert.Equal("hamza_3", u);
        }

        [Fact]
        public void Arabic_display_name_yields_safe_fallback_username()
        {
            var seed = UsernameGenerator.DeriveSeed(null, "علي محمد", fallback: "علي محمد");
            Assert.Equal("user", seed); // collapses to base; uniquified by caller
        }

        // ---------- Context resolution / isolation ----------
        private static (ApplicationDbContext db, string userId, string personalId, string businessId)
            SeedUserWithAccounts()
        {
            var db = TestDb.New();
            var user = new User { Id = "u1", Name = "Owner", Email = "o@x.com", PasswordHash = "x" };
            db.Users.Add(user);
            var personal = new Account { Id = "acc_p", Username = "owner", NormalizedUsername = "owner", DisplayName = "Owner", AccountType = "personal", Status = "active" };
            var business = new Account { Id = "acc_b", Username = "shop", NormalizedUsername = "shop", DisplayName = "Shop", AccountType = "business", Status = "active" };
            db.Accounts.AddRange(personal, business);
            db.AccountMembers.Add(new AccountMember { AccountId = "acc_p", UserId = "u1", MembershipRole = "owner", Status = "active" });
            db.AccountMembers.Add(new AccountMember { AccountId = "acc_b", UserId = "u1", MembershipRole = "owner", Status = "active" });
            user.LastActiveAccountId = "acc_p";
            db.SaveChanges();
            return (db, "u1", "acc_p", "acc_b");
        }

        private static AccountContextResolver Resolver(ApplicationDbContext db, out AccountContext ctx)
        {
            ctx = new AccountContext();
            return new AccountContextResolver(db, Perms, ctx);
        }

        private static DefaultHttpContext Http(string? userId, string? accountHeader = null)
        {
            var http = new DefaultHttpContext();
            if (userId != null)
                http.User = new ClaimsPrincipal(new ClaimsIdentity(
                    new[] { new Claim(ClaimTypes.NameIdentifier, userId) }, "test"));
            if (accountHeader != null)
                http.Request.Headers["X-Shoofha-Account-Id"] = accountHeader;
            return http;
        }

        [Fact]
        public async Task Resolves_from_header_when_member()
        {
            var (db, uid, _, bizId) = SeedUserWithAccounts();
            using (db)
            {
                var r = Resolver(db, out var ctx);
                var res = await r.ResolveAsync(Http(uid, bizId));
                Assert.True(res.Ok);
                Assert.Equal(bizId, ctx.AccountId);
                Assert.Equal("business", ctx.AccountType);
                Assert.True(ctx.IsOwner);
            }
        }

        [Fact]
        public async Task Falls_back_to_last_active_when_no_header()
        {
            var (db, uid, personalId, _) = SeedUserWithAccounts();
            using (db)
            {
                var r = Resolver(db, out var ctx);
                var res = await r.ResolveAsync(Http(uid, accountHeader: null));
                Assert.True(res.Ok);
                Assert.Equal(personalId, ctx.AccountId);
            }
        }

        [Fact]
        public async Task Foreign_account_header_is_denied_403()
        {
            var (db, _, _, _) = SeedUserWithAccounts();
            using (db)
            {
                // A different user with their own account.
                db.Users.Add(new User { Id = "intruder", Name = "X", Email = "i@x.com", PasswordHash = "x" });
                db.Accounts.Add(new Account { Id = "acc_other", Username = "other", NormalizedUsername = "other", DisplayName = "Other", AccountType = "personal", Status = "active" });
                db.AccountMembers.Add(new AccountMember { AccountId = "acc_other", UserId = "intruder", MembershipRole = "owner", Status = "active" });
                await db.SaveChangesAsync();

                var r = Resolver(db, out _);
                var res = await r.ResolveAsync(Http("u1", "acc_other")); // u1 is NOT a member
                Assert.False(res.Ok);
                Assert.Equal(403, res.StatusCode);
                Assert.Equal("ACCOUNT_ACCESS_DENIED", res.Code);
            }
        }

        [Fact]
        public async Task Malformed_header_is_400()
        {
            var (db, uid, _, _) = SeedUserWithAccounts();
            using (db)
            {
                var r = Resolver(db, out _);
                var res = await r.ResolveAsync(Http(uid, "bad id with spaces"));
                Assert.False(res.Ok);
                Assert.Equal(400, res.StatusCode);
                Assert.Equal("ACCOUNT_HEADER_INVALID", res.Code);
            }
        }

        [Fact]
        public async Task Revoked_membership_fails_next_request()
        {
            var (db, uid, _, bizId) = SeedUserWithAccounts();
            using (db)
            {
                var m = await db.AccountMembers.FirstAsync(x => x.AccountId == bizId && x.UserId == uid);
                m.Status = "revoked";
                await db.SaveChangesAsync();

                var r = Resolver(db, out _);
                var res = await r.ResolveAsync(Http(uid, bizId));
                Assert.False(res.Ok);
                Assert.Equal(403, res.StatusCode);
                Assert.Equal("ACCOUNT_MEMBERSHIP_INACTIVE", res.Code);
            }
        }

        [Fact]
        public async Task Suspended_account_is_rejected()
        {
            var (db, uid, _, bizId) = SeedUserWithAccounts();
            using (db)
            {
                var a = await db.Accounts.FirstAsync(x => x.Id == bizId);
                a.Status = "suspended";
                await db.SaveChangesAsync();

                var r = Resolver(db, out _);
                var res = await r.ResolveAsync(Http(uid, bizId));
                Assert.False(res.Ok);
                Assert.Equal(403, res.StatusCode);
                Assert.Equal("ACCOUNT_SUSPENDED", res.Code);
            }
        }

        [Fact]
        public async Task Deleted_account_is_410()
        {
            var (db, uid, _, bizId) = SeedUserWithAccounts();
            using (db)
            {
                var a = await db.Accounts.FirstAsync(x => x.Id == bizId);
                a.Status = "deleted";
                await db.SaveChangesAsync();

                var r = Resolver(db, out _);
                var res = await r.ResolveAsync(Http(uid, bizId));
                Assert.False(res.Ok);
                Assert.Equal(410, res.StatusCode);
                Assert.Equal("ACCOUNT_DELETED", res.Code);
            }
        }

        [Fact]
        public async Task Invalid_last_active_falls_back_to_personal()
        {
            var (db, uid, personalId, _) = SeedUserWithAccounts();
            using (db)
            {
                var user = await db.Users.FirstAsync(u => u.Id == uid);
                user.LastActiveAccountId = "does_not_exist";
                await db.SaveChangesAsync();

                var r = Resolver(db, out var ctx);
                var res = await r.ResolveAsync(Http(uid, accountHeader: null));
                Assert.True(res.Ok);
                Assert.Equal(personalId, ctx.AccountId); // safe recovery, not arbitrary
            }
        }

        // ---------- AccountsController ----------
        private static void SetUser(ControllerBase c, string userId)
        {
            c.ControllerContext = new ControllerContext
            {
                HttpContext = new DefaultHttpContext
                {
                    User = new ClaimsPrincipal(new ClaimsIdentity(
                        new[] { new Claim(ClaimTypes.NameIdentifier, userId) }, "test"))
                }
            };
        }

        private static AccountsController AccountsCtrl(ApplicationDbContext db, IAccountContext ctx)
            => new(db, Perms, ctx, new AccountProvisioningService(db),
                new Microsoft.Extensions.Configuration.ConfigurationBuilder().Build(),
                Microsoft.Extensions.Logging.Abstractions.NullLogger<AccountsController>.Instance);

        [Fact]
        public async Task SetActive_updates_last_active_without_new_tokens()
        {
            var (db, uid, personalId, bizId) = SeedUserWithAccounts();
            using (db)
            {
                var ctrl = AccountsCtrl(db, new AccountContext());
                SetUser(ctrl, uid);

                var res = await ctrl.SetActive(new SetActiveAccountRequestDto { AccountId = bizId });
                var dto = Assert.IsType<AccountContextDto>(Assert.IsType<OkObjectResult>(res).Value);
                Assert.Equal(bizId, dto.AccountId);
                Assert.Equal(bizId, (await db.Users.FindAsync(uid))!.LastActiveAccountId);
            }
        }

        [Fact]
        public async Task SetActive_to_foreign_account_denied()
        {
            var (db, _, _, _) = SeedUserWithAccounts();
            using (db)
            {
                db.Users.Add(new User { Id = "intruder", Name = "X", Email = "i@x.com", PasswordHash = "x" });
                db.Accounts.Add(new Account { Id = "acc_other", Username = "other", NormalizedUsername = "other", DisplayName = "O", AccountType = "personal", Status = "active" });
                db.AccountMembers.Add(new AccountMember { AccountId = "acc_other", UserId = "intruder", MembershipRole = "owner", Status = "active" });
                await db.SaveChangesAsync();

                var ctrl = AccountsCtrl(db, new AccountContext());
                SetUser(ctrl, "u1");
                var res = await ctrl.SetActive(new SetActiveAccountRequestDto { AccountId = "acc_other" });
                Assert.Equal(403, (res as ObjectResult)?.StatusCode);
            }
        }

        [Fact]
        public async Task CreateAccount_creates_one_owner_membership()
        {
            var (db, uid, _, _) = SeedUserWithAccounts();
            using (db)
            {
                var ctrl = AccountsCtrl(db, new AccountContext());
                SetUser(ctrl, uid);

                var res = await ctrl.CreateAccount(new CreateAccountRequestDto
                { AccountType = "creator", DisplayName = "My Creator" });
                var dto = Assert.IsType<AccountContextDto>(Assert.IsType<ObjectResult>(res).Value);
                Assert.Equal("creator", dto.AccountType);
                Assert.True(await db.AccountMembers.CountAsync(m => m.AccountId == dto.AccountId && m.MembershipRole == "owner") == 1);
            }
        }

        [Fact]
        public async Task CreateAccount_rejects_invalid_type()
        {
            var (db, uid, _, _) = SeedUserWithAccounts();
            using (db)
            {
                var ctrl = AccountsCtrl(db, new AccountContext());
                SetUser(ctrl, uid);
                var res = await ctrl.CreateAccount(new CreateAccountRequestDto { AccountType = "hacker" });
                Assert.Equal(400, (res as ObjectResult)?.StatusCode);
            }
        }

        [Fact]
        public async Task ListAccounts_returns_no_sensitive_user_fields()
        {
            var (db, uid, _, _) = SeedUserWithAccounts();
            using (db)
            {
                var ctrl = AccountsCtrl(db, new AccountContext());
                SetUser(ctrl, uid);
                var res = await ctrl.ListAccounts();
                var json = System.Text.Json.JsonSerializer.Serialize(Assert.IsType<OkObjectResult>(res).Value);
                Assert.DoesNotContain("passwordhash", json.ToLower());
                Assert.DoesNotContain("password", json.ToLower());
                Assert.Contains("membership_role".Replace("_", ""), json.ToLower().Replace("_", "")); // role present
            }
        }
    }
}
