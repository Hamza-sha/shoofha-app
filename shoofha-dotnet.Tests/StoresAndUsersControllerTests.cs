using System.Collections.Generic;
using System.Security.Claims;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Shoofha.Application.DTOs;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.WebApi.Controllers;
using Xunit;

namespace Shoofha.Tests
{
    public class StoresAndUsersControllerTests
    {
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

        private static StoresController BuildStores(ApplicationDbContext db) =>
            new(db, new FakeRedisCache(), new FakeStorage());

        private static int StatusOf(IActionResult r) =>
            (r as ObjectResult)?.StatusCode ?? (r as StatusCodeResult)?.StatusCode ?? 200;

        [Fact]
        public async Task CreateStore_promotes_role_and_returns_safe_dto()
        {
            using var db = TestDb.New();
            var user = new User { Name = "M", Email = "m@x.com", PasswordHash = "x", Role = "user" };
            db.Users.Add(user);
            await db.SaveChangesAsync();

            var ctrl = BuildStores(db);
            SetUser(ctrl, user.Id);

            var res = await ctrl.CreateStore(new StoreCreateDto { Name = "Cool Shop", Category = "fashion" });

            var obj = Assert.IsType<ObjectResult>(res);
            Assert.Equal(201, obj.StatusCode);
            Assert.IsType<StoreResponseDto>(obj.Value); // never a raw Store entity
            Assert.Equal("merchant", (await db.Users.FindAsync(user.Id))!.Role);
        }

        [Fact]
        public async Task CreateStore_second_time_is_rejected()
        {
            using var db = TestDb.New();
            var user = new User { Name = "M", Email = "m@x.com", PasswordHash = "x", Role = "merchant" };
            db.Users.Add(user);
            db.Stores.Add(new Store { OwnerId = user.Id, Name = "Existing", Slug = "existing", Category = "fashion" });
            await db.SaveChangesAsync();

            var ctrl = BuildStores(db);
            SetUser(ctrl, user.Id);

            var res = await ctrl.CreateStore(new StoreCreateDto { Name = "Another", Category = "food" });
            Assert.Equal(400, StatusOf(res));
        }

        [Fact]
        public async Task CreateStore_arabic_name_gets_usable_slug()
        {
            using var db = TestDb.New();
            var user = new User { Name = "M", Email = "m@x.com", PasswordHash = "x", Role = "user" };
            db.Users.Add(user);
            await db.SaveChangesAsync();

            var ctrl = BuildStores(db);
            SetUser(ctrl, user.Id);

            var res = await ctrl.CreateStore(new StoreCreateDto { Name = "متجر الأناقة", Category = "fashion" });
            var dto = Assert.IsType<StoreResponseDto>(((ObjectResult)res).Value);
            Assert.False(string.IsNullOrWhiteSpace(dto.Slug));
        }

        [Fact]
        public async Task UpdateStore_by_non_owner_is_forbidden()
        {
            using var db = TestDb.New();
            db.Stores.Add(new Store { Id = "s1", OwnerId = "ownerA", Name = "S", Slug = "s", Category = "fashion" });
            await db.SaveChangesAsync();

            var ctrl = BuildStores(db);
            SetUser(ctrl, "intruderB");

            var res = await ctrl.UpdateStore("s1", new StoreUpdateDto { Description = "hacked" });
            Assert.IsType<ForbidResult>(res);
        }

        [Fact]
        public async Task GetMyStore_returns_404_when_none()
        {
            using var db = TestDb.New();
            var ctrl = BuildStores(db);
            SetUser(ctrl, "lonelyUser");

            var res = await ctrl.GetMyStore();
            Assert.Equal(404, StatusOf(res));
        }

        [Fact]
        public async Task UsersMe_requires_authentication()
        {
            using var db = TestDb.New();
            var ctrl = new UsersController(db);
            SetUser(ctrl, null);

            var res = await ctrl.Me();
            Assert.IsType<UnauthorizedResult>(res);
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

            var res = await ctrl.Me();
            var dto = Assert.IsType<UserResponseDto>(Assert.IsType<OkObjectResult>(res).Value);
            Assert.Equal("merchant", dto.Role);
            Assert.True(dto.IsVerified);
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
