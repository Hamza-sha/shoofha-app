using System.Linq;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Services;
using Xunit;

namespace Shoofha.Tests
{
    public class AccountBackfillTests
    {
        private static AccountBackfillService Svc(Shoofha.Infrastructure.Data.ApplicationDbContext db)
            => new(db, new AccountProvisioningService(db), NullLogger<AccountBackfillService>.Instance);

        [Fact]
        public async Task Backfill_creates_one_personal_owner_account_per_user()
        {
            using var db = TestDb.New();
            db.Users.Add(new User { Id = "u1", Name = "Ali", Email = "ali@x.com", PasswordHash = "x" });
            db.Users.Add(new User { Id = "u2", Name = "Sara", Phone = "0790000000", PasswordHash = "x" });
            await db.SaveChangesAsync();

            var (personal, business) = await Svc(db).RunAsync();

            Assert.Equal(2, personal);
            Assert.Equal(0, business);
            Assert.Equal(2, await db.Accounts.CountAsync(a => a.AccountType == "personal"));
            foreach (var uid in new[] { "u1", "u2" })
            {
                var member = await db.AccountMembers.FirstOrDefaultAsync(m => m.UserId == uid && m.MembershipRole == "owner");
                Assert.NotNull(member);
                var user = await db.Users.FindAsync(uid);
                Assert.False(string.IsNullOrEmpty(user!.LastActiveAccountId));
            }
        }

        [Fact]
        public async Task Backfill_creates_business_account_per_store_and_sets_AccountId()
        {
            using var db = TestDb.New();
            db.Users.Add(new User { Id = "owner1", Name = "Merchant", Email = "m@x.com", PasswordHash = "x" });
            db.Stores.Add(new Store { Id = "s1", OwnerId = "owner1", Name = "Cool Shop", Slug = "cool-shop", Category = "fashion" });
            await db.SaveChangesAsync();

            await Svc(db).RunAsync();

            var store = await db.Stores.FindAsync("s1");
            Assert.False(string.IsNullOrEmpty(store!.AccountId));
            var biz = await db.Accounts.FirstOrDefaultAsync(a => a.Id == store.AccountId);
            Assert.NotNull(biz);
            Assert.Equal("business", biz!.AccountType);
            // Store owner is an owner-member of that business account.
            Assert.True(await db.AccountMembers.AnyAsync(m =>
                m.AccountId == store.AccountId && m.UserId == "owner1" && m.MembershipRole == "owner"));
        }

        [Fact]
        public async Task Backfill_is_idempotent()
        {
            using var db = TestDb.New();
            db.Users.Add(new User { Id = "u1", Name = "Ali", Email = "ali@x.com", PasswordHash = "x" });
            db.Stores.Add(new Store { Id = "s1", OwnerId = "u1", Name = "Shop", Slug = "shop", Category = "fashion" });
            await db.SaveChangesAsync();

            var first = await Svc(db).RunAsync();
            Assert.False(await Svc(db).IsBackfillNeededAsync());

            var second = await Svc(db).RunAsync(); // re-run must create nothing
            Assert.Equal(0, second.personalCreated);
            Assert.Equal(0, second.businessCreated);

            Assert.Equal(2, await db.Accounts.CountAsync());       // 1 personal + 1 business, not doubled
            Assert.Equal(2, await db.AccountMembers.CountAsync());
        }

        [Fact]
        public async Task Backfill_generates_globally_unique_usernames()
        {
            using var db = TestDb.New();
            // Two users whose handles collide (same email local-part).
            db.Users.Add(new User { Id = "u1", Name = "Ali", Email = "ali@a.com", PasswordHash = "x" });
            db.Users.Add(new User { Id = "u2", Name = "Ali", Email = "ali@b.com", PasswordHash = "x" });
            // A fully-Arabic name collapses to the "user" base.
            db.Users.Add(new User { Id = "u3", Name = "علي محمد", Phone = "0791111111", PasswordHash = "x" });
            db.Users.Add(new User { Id = "u4", Name = "خالد", Phone = "0792222222", PasswordHash = "x" });
            await db.SaveChangesAsync();

            await Svc(db).RunAsync();

            var usernames = await db.Accounts.Select(a => a.Username).ToListAsync();
            Assert.Equal(4, usernames.Count);
            Assert.Equal(usernames.Count, usernames.Distinct().Count()); // all unique
            Assert.All(usernames, u => Assert.DoesNotContain(u, new[] { "admin", "shoofha", "support" }));
        }

        [Fact]
        public async Task Backfill_does_not_recreate_existing_accounts()
        {
            using var db = TestDb.New();
            db.Users.Add(new User { Id = "u1", Name = "Ali", Email = "ali@x.com", PasswordHash = "x" });
            await db.SaveChangesAsync();
            await Svc(db).RunAsync(); // creates personal account

            // Add a second user; re-run should only create for the new one.
            db.Users.Add(new User { Id = "u2", Name = "Sara", Email = "sara@x.com", PasswordHash = "x" });
            await db.SaveChangesAsync();

            var result = await Svc(db).RunAsync();
            Assert.Equal(1, result.personalCreated); // only u2
            Assert.Equal(2, await db.Accounts.CountAsync());
        }
    }
}
