using System;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Logging.Abstractions;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Controllers;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>
    /// Authorization tests for the `review_video` upload purpose.
    ///
    /// WHAT THESE PIN SHUT: `review_video` is the only purpose a plain consumer
    /// account may use. It previously required neither business nor store
    /// ownership AND was not tied to any order, so "may upload a review video"
    /// collapsed into "is signed in and holds reviews.create" — a permission every
    /// consumer account holds by default. That let any user push 50 MB videos into
    /// the bucket without limit, and attach them to stores and products they had
    /// never purchased from.
    ///
    /// Every assertion below therefore checks that a FACT FROM THE DATABASE, not a
    /// claim in the request, decided the outcome.
    /// </summary>
    public class ReviewVideoAuthorizationTests
    {
        private static readonly AccountPermissionResolver Perms = new();

        private static AccountContext Ctx(string accountId, string type = "consumer", string role = "owner")
        {
            var ctx = new AccountContext();
            ctx.Populate($"u-{accountId}", accountId, type, role, "active", Perms.ForRole(role));
            return ctx;
        }

        private static UploadController Build(ApplicationDbContext db, AccountContext ctx) =>
            new(db, new FakeStorage(), ctx, NullLogger<UploadController>.Instance);

        private static int StatusOf(IActionResult r) =>
            (r as ObjectResult)?.StatusCode ?? (r as StatusCodeResult)?.StatusCode ?? 200;

        private static string CodeOf(IActionResult r)
        {
            var value = (r as ObjectResult)?.Value;
            if (value == null) return "";
            return value.GetType().GetProperty("code")?.GetValue(value)?.ToString() ?? "";
        }

        private static byte[] Mp4(int padTo = 64)
        {
            var b = new byte[Math.Max(padTo, 16)];
            b[4] = (byte)'f'; b[5] = (byte)'t'; b[6] = (byte)'y'; b[7] = (byte)'p';
            b[8] = (byte)'i'; b[9] = (byte)'s'; b[10] = (byte)'o'; b[11] = (byte)'m';
            return b;
        }

        private static IFormFile File(byte[] bytes, string name = "clip.mp4", string type = "video/mp4")
        {
            var ms = new MemoryStream(bytes);
            return new FormFile(ms, 0, bytes.Length, "file", name)
            {
                Headers = new HeaderDictionary(),
                ContentType = type
            };
        }

        /// <summary>
        /// Buyer "buyer1" placed delivered order "o1" from store "s1" containing
        /// product "p1". "buyer2" is an unrelated consumer. Store "sOther" and
        /// product "pOther" were never purchased by anyone.
        /// </summary>
        private static async Task<ApplicationDbContext> Seed(string orderStatus = "delivered")
        {
            var db = TestDb.New();

            db.Accounts.AddRange(
                new Account { Id = "buyer1", Username = "b1", NormalizedUsername = "b1", DisplayName = "B1", AccountType = "consumer", Status = "active" },
                new Account { Id = "buyer2", Username = "b2", NormalizedUsername = "b2", DisplayName = "B2", AccountType = "consumer", Status = "active" });

            db.Stores.AddRange(
                new Store { Id = "s1", AccountId = "seller1", OwnerId = "us1", Name = "S1", Slug = "s1", Category = "fashion" },
                new Store { Id = "sOther", AccountId = "seller2", OwnerId = "us2", Name = "S2", Slug = "s2", Category = "fashion" });

            db.Orders.Add(new Order
            {
                Id = "o1",
                UserId = "u-buyer1",
                BuyerAccountId = "buyer1",
                StoreId = "s1",
                Status = orderStatus,
                Currency = "JOD",
                Total = 10.0
            });

            db.OrderItems.Add(new OrderItem
            {
                Id = "oi1", OrderId = "o1", ProductId = "p1",
                Quantity = 1, Price = 10.0, LineTotal = 10.0
            });

            await db.SaveChangesAsync();
            return db;
        }

        private static Task<IActionResult> Upload(
            UploadController ctrl,
            string? orderId = "o1",
            string? storeId = null,
            string? productId = null,
            CancellationToken ct = default) =>
            ctrl.UploadVideo(File(Mp4()), "review_video", ct, orderId, storeId, productId);

        // ── The happy path ────────────────────────────────────────────────

        [Fact]
        public async Task Owner_of_delivered_order_may_upload_a_review_video()
        {
            var db = await Seed();
            var res = await Upload(Build(db, Ctx("buyer1")), orderId: "o1", productId: "p1");

            Assert.Equal(200, StatusOf(res));
        }

        [Fact]
        public async Task Accepted_upload_key_is_scoped_to_the_server_resolved_account()
        {
            var db = await Seed();
            var storage = new FakeStorage();
            var ctrl = new UploadController(db, storage, Ctx("buyer1"), NullLogger<UploadController>.Instance);

            await ctrl.UploadVideo(File(Mp4()), "review_video", CancellationToken.None, "o1", null, "p1");

            // The account segment comes from the resolved context, never the request.
            Assert.Single(storage.Uploaded);
            Assert.StartsWith("review_video/buyer1/", storage.Uploaded[0].Key);
        }

        // ── Missing / unknown order ───────────────────────────────────────

        [Fact]
        public async Task Review_video_without_an_order_id_is_refused()
        {
            var db = await Seed();
            var res = await Upload(Build(db, Ctx("buyer1")), orderId: null);

            Assert.Equal(400, StatusOf(res));
            Assert.Equal("UPLOAD_ORDER_REQUIRED", CodeOf(res));
        }

        [Fact]
        public async Task Review_video_with_a_blank_order_id_is_refused()
        {
            var db = await Seed();
            var res = await Upload(Build(db, Ctx("buyer1")), orderId: "   ");

            Assert.Equal(400, StatusOf(res));
            Assert.Equal("UPLOAD_ORDER_REQUIRED", CodeOf(res));
        }

        [Fact]
        public async Task Review_video_for_a_nonexistent_order_is_refused()
        {
            var db = await Seed();
            var res = await Upload(Build(db, Ctx("buyer1")), orderId: "no-such-order");

            Assert.Equal(404, StatusOf(res));
            Assert.Equal("ORDER_NOT_FOUND", CodeOf(res));
        }

        // ── Another user's order ──────────────────────────────────────────

        [Fact]
        public async Task Review_video_for_another_accounts_order_is_refused()
        {
            var db = await Seed();
            // buyer2 supplies a real, delivered order id that belongs to buyer1.
            var res = await Upload(Build(db, Ctx("buyer2")), orderId: "o1", productId: "p1");

            Assert.Equal(403, StatusOf(res));
            Assert.Equal("ACCOUNT_ACCESS_DENIED", CodeOf(res));
        }

        [Fact]
        public async Task Another_accounts_order_upload_never_reaches_storage()
        {
            var db = await Seed();
            var storage = new FakeStorage();
            var ctrl = new UploadController(db, storage, Ctx("buyer2"), NullLogger<UploadController>.Instance);

            await ctrl.UploadVideo(File(Mp4()), "review_video", CancellationToken.None, "o1", null, "p1");

            // The refusal happens BEFORE any byte is read or written — that is the
            // difference between an authorization check and an audit log.
            Assert.Empty(storage.Uploaded);
        }

        // ── Order not delivered ───────────────────────────────────────────

        [Theory]
        [InlineData("pending")]
        [InlineData("processing")]
        [InlineData("shipped")]
        [InlineData("cancelled")]
        [InlineData("payment_failed")]
        [InlineData("refunded")]
        public async Task Review_video_for_an_undelivered_order_is_refused(string status)
        {
            var db = await Seed(orderStatus: status);
            var res = await Upload(Build(db, Ctx("buyer1")), orderId: "o1", productId: "p1");

            Assert.Equal(400, StatusOf(res));
            Assert.Equal("ORDER_NOT_DELIVERED", CodeOf(res));
        }

        [Fact]
        public async Task Delivered_status_match_is_case_insensitive()
        {
            var db = await Seed(orderStatus: "Delivered");
            var res = await Upload(Build(db, Ctx("buyer1")), orderId: "o1", productId: "p1");

            Assert.Equal(200, StatusOf(res));
        }

        // ── Wrong store / product ─────────────────────────────────────────

        [Fact]
        public async Task Review_video_for_a_store_outside_the_order_is_refused()
        {
            var db = await Seed();
            var res = await Upload(Build(db, Ctx("buyer1")), orderId: "o1", storeId: "sOther");

            Assert.Equal(403, StatusOf(res));
            Assert.Equal("REVIEW_SCOPE_MISMATCH", CodeOf(res));
        }

        [Fact]
        public async Task Review_video_for_a_product_outside_the_order_is_refused()
        {
            var db = await Seed();
            var res = await Upload(Build(db, Ctx("buyer1")), orderId: "o1", productId: "pOther");

            Assert.Equal(403, StatusOf(res));
            Assert.Equal("REVIEW_SCOPE_MISMATCH", CodeOf(res));
        }

        [Fact]
        public async Task A_correctly_asserted_store_is_accepted()
        {
            var db = await Seed();
            var res = await Upload(Build(db, Ctx("buyer1")), orderId: "o1", storeId: "s1", productId: "p1");

            Assert.Equal(200, StatusOf(res));
        }

        // ── Duplicate review ──────────────────────────────────────────────

        [Fact]
        public async Task Second_review_video_after_the_review_exists_is_refused()
        {
            var db = await Seed();
            db.Reviews.Add(new Review
            {
                Id = "r1", AuthorAccountId = "buyer1", UserId = "u-buyer1",
                StoreId = "s1", ProductId = "p1", Rating = 5, Comment = "good enough"
            });
            await db.SaveChangesAsync();

            var res = await Upload(Build(db, Ctx("buyer1")), orderId: "o1", productId: "p1");

            Assert.Equal(409, StatusOf(res));
            Assert.Equal("REVIEW_DUPLICATE", CodeOf(res));
        }

        [Fact]
        public async Task Another_buyers_existing_review_does_not_block_this_buyer()
        {
            var db = await Seed();
            db.Orders.Add(new Order
            {
                Id = "o2", UserId = "u-buyer2", BuyerAccountId = "buyer2",
                StoreId = "s1", Status = "delivered", Currency = "JOD", Total = 10.0
            });
            db.OrderItems.Add(new OrderItem
            {
                Id = "oi2", OrderId = "o2", ProductId = "p1",
                Quantity = 1, Price = 10.0, LineTotal = 10.0
            });
            db.Reviews.Add(new Review
            {
                Id = "r1", AuthorAccountId = "buyer1", UserId = "u-buyer1",
                StoreId = "s1", ProductId = "p1", Rating = 5, Comment = "good enough"
            });
            await db.SaveChangesAsync();

            var res = await Upload(Build(db, Ctx("buyer2")), orderId: "o2", productId: "p1");

            Assert.Equal(200, StatusOf(res));
        }

        // ── Cancellation ──────────────────────────────────────────────────

        [Fact]
        public async Task A_cancelled_request_does_not_upload()
        {
            var db = await Seed();
            var storage = new FakeStorage();
            var ctrl = new UploadController(db, storage, Ctx("buyer1"), NullLogger<UploadController>.Instance);

            using var cts = new CancellationTokenSource();
            cts.Cancel();

            // The token is honoured somewhere in the pipeline (ownership query,
            // header read, or storage call). What matters for the security property
            // is the outcome: nothing is stored.
            try
            {
                await ctrl.UploadVideo(File(Mp4()), "review_video", cts.Token, "o1", null, "p1");
            }
            catch (OperationCanceledException)
            {
                // Acceptable: the EF in-memory provider may surface cancellation as
                // an exception rather than letting the controller convert it.
            }

            Assert.Empty(storage.Uploaded);
        }

        // ── The purpose model itself ──────────────────────────────────────

        [Fact]
        public async Task Reel_video_still_requires_a_business_account_and_a_store()
        {
            var db = await Seed();
            // A consumer account may not use the merchant-side purpose, order or no
            // order. This guards against the order gate being mistaken for a
            // replacement of the business/store gate.
            var res = await Build(db, Ctx("buyer1"))
                .UploadVideo(File(Mp4()), "reel_video", CancellationToken.None, "o1", null, null);

            Assert.True(StatusOf(res) is 403 or 404);
            Assert.NotEqual(200, StatusOf(res));
        }

        [Fact]
        public async Task Order_scope_is_ignored_for_purposes_that_do_not_require_it()
        {
            var db = await Seed();
            db.Accounts.Add(new Account
            {
                Id = "accB", Username = "shop", NormalizedUsername = "shop",
                DisplayName = "Shop", AccountType = "business", Status = "active"
            });
            db.Stores.Add(new Store
            {
                Id = "sB", AccountId = "accB", OwnerId = "uB",
                Name = "Shop", Slug = "shop-b", Category = "fashion"
            });
            await db.SaveChangesAsync();

            // A merchant uploading a reel supplies no order and must not be asked
            // for one.
            var res = await Build(db, Ctx("accB", type: "business"))
                .UploadVideo(File(Mp4()), "reel_video", CancellationToken.None, null, null, null);

            Assert.Equal(200, StatusOf(res));
        }
    }
}
