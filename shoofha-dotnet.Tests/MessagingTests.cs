using System.Threading.Tasks;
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
    public class MessagingTests
    {
        private static readonly AccountPermissionResolver Perms = new();

        private static AccountContext Ctx(string userId, string accountId, string type = "personal", string role = "owner")
        {
            var c = new AccountContext();
            c.Populate(userId, accountId, type, role, "active", Perms.ForRole(role));
            return c;
        }

        private static int StatusOf(IActionResult r) =>
            (r as ObjectResult)?.StatusCode ?? (r as StatusCodeResult)?.StatusCode ?? 200;

        private static MessagesController Msg(ApplicationDbContext db, IAccountContext ctx) => new(db, ctx);

        // One store owned by business account "accB"; buyer accounts P1/P2.
        private static async Task<ApplicationDbContext> Seed()
        {
            var db = TestDb.New();
            db.Accounts.Add(new Account { Id = "P1", Username = "p1", NormalizedUsername = "p1", DisplayName = "P One", AccountType = "personal", Status = "active" });
            db.Accounts.Add(new Account { Id = "P2", Username = "p2", NormalizedUsername = "p2", DisplayName = "P Two", AccountType = "personal", Status = "active" });
            db.Accounts.Add(new Account { Id = "accB", Username = "biz", NormalizedUsername = "biz", DisplayName = "Biz", AccountType = "business", Status = "active" });
            db.Stores.Add(new Store { Id = "s1", AccountId = "accB", OwnerId = "seller", Name = "Shop", Slug = "shop", Category = "fashion" });
            await db.SaveChangesAsync();
            return db;
        }

        [Fact]
        public async Task Conversation_created_by_P1_is_invisible_to_P2()
        {
            using var db = await Seed();
            var create = await Msg(db, Ctx("u1", "P1")).CreateConversation(new CreateConversationRequestDto { StoreId = "s1" });
            Assert.Equal(201, StatusOf(create));

            var p1List = Assert.IsType<OkObjectResult>(await Msg(db, Ctx("u1", "P1")).ListConversations());
            var p2List = Assert.IsType<OkObjectResult>(await Msg(db, Ctx("u1", "P2")).ListConversations());
            // P1 sees 1, P2 sees 0.
            Assert.Contains("\"total\":1", System.Text.Json.JsonSerializer.Serialize(p1List.Value));
            Assert.Contains("\"total\":0", System.Text.Json.JsonSerializer.Serialize(p2List.Value));
        }

        [Fact]
        public async Task Business_account_sees_store_conversation_but_personal_owner_does_not()
        {
            using var db = await Seed();
            // The store owner's OWN personal account.
            db.Accounts.Add(new Account { Id = "sellerP", Username = "sp", NormalizedUsername = "sp", DisplayName = "Seller", AccountType = "personal", Status = "active" });
            db.AccountMembers.Add(new AccountMember { AccountId = "accB", UserId = "seller", MembershipRole = "owner", Status = "active" });
            await db.SaveChangesAsync();

            var conv = await Msg(db, Ctx("u1", "P1")).CreateConversation(new CreateConversationRequestDto { StoreId = "s1" });
            var convId = System.Text.Json.JsonSerializer.Serialize(((ObjectResult)conv).Value);

            // Business B (seller) sees it.
            var bList = System.Text.Json.JsonSerializer.Serialize(Assert.IsType<OkObjectResult>(await Msg(db, Ctx("seller", "accB", "business", "owner")).ListConversations()).Value);
            Assert.Contains("\"total\":1", bList);
            // The store owner's PERSONAL account does NOT see the business inbox.
            var spList = System.Text.Json.JsonSerializer.Serialize(Assert.IsType<OkObjectResult>(await Msg(db, Ctx("seller", "sellerP")).ListConversations()).Value);
            Assert.Contains("\"total\":0", spList);
        }

        [Fact]
        public async Task Sender_account_id_is_server_set_and_foreign_conversation_denied()
        {
            using var db = await Seed();
            var conv = await Msg(db, Ctx("u1", "P1")).CreateConversation(new CreateConversationRequestDto { StoreId = "s1" });
            var convId = await db.Conversations.Select(c => c.Id).FirstAsync();

            // P1 (participant) can send; SenderAccountId set server-side to P1.
            var send = await Msg(db, Ctx("u1", "P1")).SendMessage(convId, new SendMessageRequestDto { Text = "hello there" });
            var dto = Assert.IsType<MessageDto>(Assert.IsType<ObjectResult>(send).Value);
            Assert.Equal("P1", dto.SenderAccountId);

            // P2 (not a participant) cannot send.
            var denied = await Msg(db, Ctx("u1", "P2")).SendMessage(convId, new SendMessageRequestDto { Text = "intrude" });
            Assert.Equal(403, StatusOf(denied));
        }

        [Fact]
        public async Task Read_state_and_unread_count_are_account_specific()
        {
            using var db = await Seed();
            await Msg(db, Ctx("u1", "P1")).CreateConversation(new CreateConversationRequestDto { StoreId = "s1" });
            var convId = await db.Conversations.Select(c => c.Id).FirstAsync();

            // Seller (accB) sends a message → P1 has 1 unread.
            db.AccountMembers.Add(new AccountMember { AccountId = "accB", UserId = "seller", MembershipRole = "owner", Status = "active" });
            await db.SaveChangesAsync();
            await Msg(db, Ctx("seller", "accB", "business", "owner")).SendMessage(convId, new SendMessageRequestDto { Text = "reply from store" });

            var before = Assert.IsType<OkObjectResult>(await Msg(db, Ctx("u1", "P1")).ListConversations());
            Assert.Contains("\"UnreadCount\":1", System.Text.Json.JsonSerializer.Serialize(before.Value));

            await Msg(db, Ctx("u1", "P1")).MarkRead(convId);
            var after = Assert.IsType<OkObjectResult>(await Msg(db, Ctx("u1", "P1")).ListConversations());
            Assert.Contains("\"UnreadCount\":0", System.Text.Json.JsonSerializer.Serialize(after.Value));
        }

        [Fact]
        public async Task Message_send_creates_notification_for_the_other_account_only()
        {
            using var db = await Seed();
            db.AccountMembers.Add(new AccountMember { AccountId = "accB", UserId = "seller", MembershipRole = "owner", Status = "active" });
            await db.SaveChangesAsync();
            await Msg(db, Ctx("u1", "P1")).CreateConversation(new CreateConversationRequestDto { StoreId = "s1" });
            var convId = await db.Conversations.Select(c => c.Id).FirstAsync();

            await Msg(db, Ctx("u1", "P1")).SendMessage(convId, new SendMessageRequestDto { Text = "question about product" });

            // Notification goes to the STORE account (accB), not to P1.
            Assert.Equal(1, await db.Notifications.CountAsync(n => n.RecipientAccountId == "accB" && n.Type == "message"));
            Assert.Equal(0, await db.Notifications.CountAsync(n => n.RecipientAccountId == "P1"));
            // No message text in the notification body/payload.
            var notif = await db.Notifications.FirstAsync(n => n.RecipientAccountId == "accB");
            Assert.DoesNotContain("question about product", System.Text.Json.JsonSerializer.Serialize(notif));
        }

        // ---- Notifications isolation ----
        private static NotificationsController Notif(ApplicationDbContext db, IAccountContext ctx) => new(db, ctx);

        [Fact]
        public async Task Notifications_are_isolated_and_read_state_is_account_specific()
        {
            using var db = await Seed();
            db.Notifications.Add(new Notification { RecipientAccountId = "P1", UserId = "u1", Type = "order", Title = "T", Body = "B" });
            db.Notifications.Add(new Notification { RecipientAccountId = "P1", UserId = "u1", Type = "order", Title = "T2", Body = "B2" });
            db.Notifications.Add(new Notification { RecipientAccountId = "P2", UserId = "u1", Type = "order", Title = "X", Body = "Y" });
            await db.SaveChangesAsync();

            var p1 = Assert.IsType<OkObjectResult>(await Notif(db, Ctx("u1", "P1")).List());
            Assert.Equal(2, ((NotificationListResponseDto)p1.Value!).Total);
            var p2 = Assert.IsType<OkObjectResult>(await Notif(db, Ctx("u1", "P2")).List());
            Assert.Equal(1, ((NotificationListResponseDto)p2.Value!).Total);

            await Notif(db, Ctx("u1", "P1")).MarkAllRead();
            Assert.Equal(0, await db.Notifications.CountAsync(n => n.RecipientAccountId == "P1" && !n.IsRead));
            Assert.Equal(1, await db.Notifications.CountAsync(n => n.RecipientAccountId == "P2" && !n.IsRead)); // untouched
        }

        [Fact]
        public async Task Cannot_mark_another_accounts_notification_read()
        {
            using var db = await Seed();
            db.Notifications.Add(new Notification { Id = "n1", RecipientAccountId = "P2", UserId = "u1", Type = "order", Title = "X", Body = "Y" });
            await db.SaveChangesAsync();
            var res = await Notif(db, Ctx("u1", "P1")).MarkRead("n1");
            Assert.Equal(403, StatusOf(res));
        }

        // ---- Hub validator ----
        [Fact]
        public async Task Hub_validator_rejects_foreign_and_suspended_accounts()
        {
            using var db = await Seed();
            db.AccountMembers.Add(new AccountMember { AccountId = "P1", UserId = "u1", MembershipRole = "owner", Status = "active" });
            db.Accounts.Add(new Account { Id = "susp", Username = "s", NormalizedUsername = "s", DisplayName = "S", AccountType = "personal", Status = "suspended" });
            db.AccountMembers.Add(new AccountMember { AccountId = "susp", UserId = "u1", MembershipRole = "owner", Status = "active" });
            await db.SaveChangesAsync();
            var v = new HubAccountValidator(db);

            Assert.NotNull(await v.ValidateAsync("u1", "P1"));      // valid
            Assert.Null(await v.ValidateAsync("u1", "accB"));       // not a member
            Assert.Null(await v.ValidateAsync("u1", "susp"));       // suspended account
            Assert.Null(await v.ValidateAsync("u1", "nope"));       // nonexistent
        }

        [Fact]
        public async Task Hub_validator_revoked_membership_fails()
        {
            using var db = await Seed();
            db.AccountMembers.Add(new AccountMember { AccountId = "P1", UserId = "u1", MembershipRole = "owner", Status = "revoked" });
            await db.SaveChangesAsync();
            var v = new HubAccountValidator(db);
            Assert.Null(await v.ValidateAsync("u1", "P1")); // revoked → denied
        }
    }
}
