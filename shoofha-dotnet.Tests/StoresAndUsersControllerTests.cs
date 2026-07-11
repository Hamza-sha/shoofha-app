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
    public class StoresAndUsersControllerTests
    {
        private static readonly AccountPermissionResolver Perms = new();

        private static void SetUser(ControllerBase c, string? userId, string role = "user")
        {
            var claims = new List<Claim>();
            if (userId != null)
            {
                claims.Add(new Claim(ClaimTypes.NameIdentifier, userId));
                claims.Add(new Claim(ClaimTypes.Role, role));
            }
            var identity = userId != null ? new ClaimsIdentity(claims, "test") : new ClaimsIdentity();
            c.ControllerContext = new ControllerContext
            {
                HttpContext = new DefaultHttpContext { User = new ClaimsPrincipal(identity) }
            };
        }

        private static AccountContext Ctx(string userId, string accountId, string type, string role)
        {
            var ctx = new AccountContext();
            ctx.Populate(userId, accountId, type, role, "active", Perms.ForRole(role));
            return ctx;
        }

        private static StoresController BuildStores(ApplicationDbContext db, IAccountContext ctx) =>
            new(db, new FakeRedisCache(), new FakeStorage(), ctx);

        private static int StatusOf(IActionResult r) =>
            (r as ObjectResult)?.StatusCode ?? (r as StatusCodeResult)?.StatusCode ?? 200;

        // Seed a user + a business account they own.
        private static async Task<(User u, Account biz)> SeedBusinessOwner(ApplicationDbContext db)
        {
            var u = new User { Name = "M", Email = "m@x.com", PasswordHash = "x", Role = "user" };
            db.Users.Add(u);
            var biz = new Account { Username = "shop", NormalizedUsername = "shop", DisplayName = "Shop", AccountType = "business", Status = "active" };
            db.Accounts.Add(biz);
            db.AccountMembers.Add(new AccountMember { AccountId = biz.Id, UserId = u.Id, MembershipRole = "owner", Status = "active" });
            await db.SaveChangesAsync();
            return (u, biz);
        }

        [Fact]
        public async Task CreateStore_under_business_account_sets_AccountId_and_promotes_role()
        {
            using var db = TestDb.New();
            var (u, biz) = await SeedBusinessOwner(db);
            var ctrl = BuildStores(db, Ctx(u.Id, biz.Id, "business", "owner"));

            var res = await ctrl.CreateStore(new StoreCreateDto { Name = "Cool Shop", Category = "fashion" });
            var dto = Assert.IsType<StoreResponseDto>(Assert.IsType<ObjectResult>(res).Value);

            var store = await db.Stores.FirstAsync(s => s.Id == dto.Id);
            Assert.Equal(biz.Id, store.AccountId);
            Assert.Equal(u.Id, store.OwnerId); // compat field
            Assert.Equal("merchant", (await db.Users.FindAsync(u.Id))!.Role);
        }

        [Fact]
        public async Task Personal_account_cannot_create_store()
        {
            using var db = TestDb.New();
            var (u, _) = await SeedBusinessOwner(db);
            var ctrl = BuildStores(db, Ctx(u.Id, "acc_personal", "personal", "owner"));

            var res = await ctrl.CreateStore(new StoreCreateDto { Name = "X", Category = "fashion" });
            Assert.Equal(403, StatusOf(res));
            Assert.Contains("BUSINESS_ACCOUNT_REQUIRED",
                System.Text.Json.JsonSerializer.Serialize(((ObjectResult)res).Value));
        }

        [Fact]
        public async Task CreateStore_second_time_for_same_business_rejected()
        {
            using var db = TestDb.New();
            var (u, biz) = await SeedBusinessOwner(db);
            db.Stores.Add(new Store { AccountId = biz.Id, OwnerId = u.Id, Name = "Existing", Slug = "existing", Category = "fashion" });
            await db.SaveChangesAsync();

            var ctrl = BuildStores(db, Ctx(u.Id, biz.Id, "business", "owner"));
            var res = await ctrl.CreateStore(new StoreCreateDto { Name = "Another", Category = "food" });
            Assert.Equal(400, StatusOf(res));
        }

        [Fact]
        public async Task CreateStore_arabic_name_gets_usable_slug()
        {
            using var db = TestDb.New();
            var (u, biz) = await SeedBusinessOwner(db);
            var ctrl = BuildStores(db, Ctx(u.Id, biz.Id, "business", "owner"));

            var res = await ctrl.CreateStore(new StoreCreateDto { Name = "متجر الأناقة", Category = "fashion" });
            var dto = Assert.IsType<StoreResponseDto>(((ObjectResult)res).Value);
            Assert.False(string.IsNullOrWhiteSpace(dto.Slug));
        }

        [Fact]
        public async Task UpdateStore_from_foreign_account_denied()
        {
            using var db = TestDb.New();
            db.Stores.Add(new Store { Id = "s1", AccountId = "accA", OwnerId = "ownerA", Name = "S", Slug = "s", Category = "fashion" });
            await db.SaveChangesAsync();

            // Acting under a DIFFERENT business account.
            var ctrl = BuildStores(db, Ctx("intruder", "accB", "business", "owner"));
            var res = await ctrl.UpdateStore("s1", new StoreUpdateDto { Description = "hacked" });
            Assert.Equal(403, StatusOf(res));
        }

        [Fact]
        public async Task Viewer_cannot_edit_store()
        {
            using var db = TestDb.New();
            var (u, biz) = await SeedBusinessOwner(db);
            db.Stores.Add(new Store { Id = "s1", AccountId = biz.Id, OwnerId = u.Id, Name = "S", Slug = "s", Category = "fashion" });
            await db.SaveChangesAsync();

            var ctrl = BuildStores(db, Ctx(u.Id, biz.Id, "business", "viewer"));
            var res = await ctrl.UpdateStore("s1", new StoreUpdateDto { Description = "x" });
            Assert.Equal(403, StatusOf(res));
            Assert.Contains("ACCOUNT_PERMISSION_DENIED",
                System.Text.Json.JsonSerializer.Serialize(((ObjectResult)res).Value));
        }

        [Fact]
        public async Task Manager_can_edit_store()
        {
            using var db = TestDb.New();
            var (u, biz) = await SeedBusinessOwner(db);
            db.Stores.Add(new Store { Id = "s1", AccountId = biz.Id, OwnerId = u.Id, Name = "S", Slug = "s", Category = "fashion" });
            await db.SaveChangesAsync();

            var ctrl = BuildStores(db, Ctx(u.Id, biz.Id, "business", "manager"));
            var res = await ctrl.UpdateStore("s1", new StoreUpdateDto { Description = "updated" });
            Assert.Equal(200, StatusOf(res));
        }

        [Fact]
        public async Task GetMyStore_business_without_store_is_404()
        {
            using var db = TestDb.New();
            var (u, biz) = await SeedBusinessOwner(db);
            var ctrl = BuildStores(db, Ctx(u.Id, biz.Id, "business", "owner"));
            var res = await ctrl.GetMyStore();
            Assert.Equal(404, StatusOf(res));
        }

        [Fact]
        public async Task GetMyStore_personal_account_is_403()
        {
            using var db = TestDb.New();
            var (u, _) = await SeedBusinessOwner(db);
            var ctrl = BuildStores(db, Ctx(u.Id, "acc_personal", "personal", "owner"));
            var res = await ctrl.GetMyStore();
            Assert.Equal(403, StatusOf(res));
        }

        // ---------- Users controller (unchanged) ----------
        [Fact]
        public async Task UsersMe_requires_authentication()
        {
            using var db = TestDb.New();
            var ctrl = new UsersController(db);
            SetUser(ctrl, null);
            Assert.IsType<UnauthorizedResult>(await ctrl.Me());
        }

        [Fact]
        public async Task UsersMe_returns_role_and_no_password_hash()
        {
            using var db = TestDb.New();
            var user = new User { Name = "M", Email = "m@x.com", PasswordHash = "SUPERSECRET", Role = "merchant", IsVerified = true };
            db.Users.Add(user);
            await db.SaveChangesAsync();

            var ctrl = new UsersController(db);
            SetUser(ctrl, user.Id, "merchant");
            var dto = Assert.IsType<UserResponseDto>(Assert.IsType<OkObjectResult>(await ctrl.Me()).Value);
            Assert.Equal("merchant", dto.Role);
            var json = System.Text.Json.JsonSerializer.Serialize(dto);
            Assert.DoesNotContain("SUPERSECRET", json);
            Assert.DoesNotContain("password", json.ToLower());
        }

        [Fact]
        public async Task UpdateInterests_persists_json()
        {
            using var db = TestDb.New();
            var user = new User { Name = "M", Email = "m@x.com", PasswordHash = "x" };
            db.Users.Add(user);
            await db.SaveChangesAsync();

            var ctrl = new UsersController(db);
            SetUser(ctrl, user.Id);
            var res = await ctrl.UpdateInterests(new UpdateInterestsRequestDto
            { Interests = new List<string> { "food", "fashion" } });
            Assert.Equal(200, StatusOf(res));
            Assert.Contains("fashion", (await db.Users.FindAsync(user.Id))!.Interests);
        }
    }
}
