using System;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Shoofha.Application.DTOs;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Controllers;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>
    /// What may end up in `Review.VideoUrl`.
    ///
    /// THE GAP THESE CLOSE. The upload endpoint was hardened so that a
    /// `review_video` requires a delivered, caller-owned order — and nothing
    /// connected that check to the field it protected. `Review.VideoUrl` was stored
    /// verbatim from the request body, so a caller could skip the upload endpoint
    /// entirely and post `video_url: "https://anywhere/whatever.mp4"`, which then
    /// rendered inside a "verified purchase" review: arbitrary third-party content
    /// under Shoofha's badge, and a tracking surface for everyone who viewed it.
    /// They could equally replay a URL belonging to another account's upload.
    ///
    /// The UPDATE path mattered as much as create: hardening create alone would
    /// have left "create a clean review, then PUT whatever you like into it".
    /// </summary>
    public class ReviewVideoBindingTests
    {
        private static readonly AccountPermissionResolver Perms = new();

        private static AccountContext Ctx(string accountId) =>
            Populate(new AccountContext(), accountId);

        private static AccountContext Populate(AccountContext ctx, string accountId)
        {
            ctx.Populate($"u-{accountId}", accountId, "consumer", "owner", "active", Perms.ForRole("owner"));
            return ctx;
        }

        private static IConfiguration Config() =>
            new ConfigurationBuilder()
                .AddInMemoryCollection(new System.Collections.Generic.Dictionary<string, string?>
                {
                    // The settle window is a separate rule; disable it so these tests
                    // are about the video and nothing else.
                    ["Reviews:MinHoursAfterDelivery"] = "0"
                })
                .Build();

        private static ReviewsController Reviews(ApplicationDbContext db, AccountContext ctx) =>
            new(db, new FakeRedisCache(), ctx, Config());

        private static UploadController Uploads(
            ApplicationDbContext db, AccountContext ctx, FakeStorage storage) =>
            new(db, storage, ctx, NullLogger<UploadController>.Instance);

        private static int StatusOf(IActionResult r) =>
            (r as ObjectResult)?.StatusCode ?? (r as StatusCodeResult)?.StatusCode ?? 200;

        private static string CodeOf(IActionResult r)
        {
            var value = (r as ObjectResult)?.Value;
            return value?.GetType().GetProperty("code")?.GetValue(value)?.ToString() ?? "";
        }

        private static byte[] Mp4()
        {
            var b = new byte[64];
            b[4] = (byte)'f'; b[5] = (byte)'t'; b[6] = (byte)'y'; b[7] = (byte)'p';
            b[8] = (byte)'i'; b[9] = (byte)'s'; b[10] = (byte)'o'; b[11] = (byte)'m';
            return b;
        }

        private static IFormFile Clip()
        {
            var bytes = Mp4();
            return new FormFile(new MemoryStream(bytes), 0, bytes.Length, "file", "clip.mp4")
            {
                Headers = new HeaderDictionary(),
                ContentType = "video/mp4"
            };
        }

        /// <summary>
        /// buyer1 placed delivered order o1 from store s1 containing p1.
        /// buyer2 placed delivered order o2 from the same store containing p1.
        /// </summary>
        private static async Task<ApplicationDbContext> Seed()
        {
            var db = TestDb.New();

            db.Accounts.AddRange(
                new Account { Id = "buyer1", Username = "b1", NormalizedUsername = "b1", DisplayName = "B1", AccountType = "consumer", Status = "active" },
                new Account { Id = "buyer2", Username = "b2", NormalizedUsername = "b2", DisplayName = "B2", AccountType = "consumer", Status = "active" });

            db.Stores.AddRange(
                new Store { Id = "s1", AccountId = "seller1", OwnerId = "us1", Name = "S1", Slug = "s1", Category = "fashion" },
                new Store { Id = "sOther", AccountId = "seller2", OwnerId = "us2", Name = "S2", Slug = "s2", Category = "fashion" });

            db.Products.AddRange(
                new Product { Id = "p1", StoreId = "s1", Name = "P1", Category = "fashion", Price = 10 },
                new Product { Id = "p2", StoreId = "s1", Name = "P2", Category = "fashion", Price = 10 });

            db.Orders.AddRange(
                new Order
                {
                    Id = "o1", UserId = "u-buyer1", BuyerAccountId = "buyer1", StoreId = "s1",
                    Status = "delivered", Currency = "JOD", Total = 10.0,
                    CreatedAt = DateTime.UtcNow.AddDays(-2)
                },
                new Order
                {
                    Id = "o2", UserId = "u-buyer2", BuyerAccountId = "buyer2", StoreId = "s1",
                    Status = "delivered", Currency = "JOD", Total = 10.0,
                    CreatedAt = DateTime.UtcNow.AddDays(-2)
                });

            db.OrderItems.AddRange(
                new OrderItem { Id = "oi1", OrderId = "o1", ProductId = "p1", Quantity = 1, Price = 10, LineTotal = 10 },
                new OrderItem { Id = "oi2", OrderId = "o1", ProductId = "p2", Quantity = 1, Price = 10, LineTotal = 10 },
                new OrderItem { Id = "oi3", OrderId = "o2", ProductId = "p1", Quantity = 1, Price = 10, LineTotal = 10 });

            await db.SaveChangesAsync();
            return db;
        }

        /// <summary>Runs a genuine upload and returns the URL the server handed back,
        /// so the review tests use a reference the server actually created rather
        /// than a hand-written row.</summary>
        private static async Task<string> UploadVideoAsync(
            ApplicationDbContext db, string accountId, string orderId, string? productId)
        {
            var result = await Uploads(db, Ctx(accountId), new FakeStorage())
                .UploadVideo(Clip(), "review_video", CancellationToken.None, orderId, null, productId);

            Assert.True(StatusOf(result) == 200,
                $"the upload the test depends on was refused: {StatusOf(result)} {CodeOf(result)}");

            var dto = Assert.IsType<UploadResponseDto>((result as ObjectResult)!.Value);
            return dto.Url;
        }

        private static ReviewCreateDto Create(string? videoUrl, string? productId = "p1") => new()
        {
            OrderId = "o1",
            StoreId = "s1",
            ProductId = productId,
            Rating = 5,
            Comment = "منتج ممتاز جداً وسريع",
            VideoUrl = videoUrl
        };

        // ── The upload now leaves a record ────────────────────────────────

        [Fact]
        public async Task A_successful_upload_records_what_it_was_authorized_to_be()
        {
            var db = await Seed();
            var url = await UploadVideoAsync(db, "buyer1", "o1", "p1");

            var reference = await db.UploadReferences.AsNoTracking().SingleAsync();

            Assert.Equal(url, reference.Url);
            Assert.Equal("buyer1", reference.AccountId);
            Assert.Equal("review_video", reference.Purpose);
            Assert.Equal("o1", reference.OrderId);
            Assert.Equal("p1", reference.ProductId);

            // Resolved from the ORDER, not from anything the caller asserted.
            Assert.Equal("s1", reference.StoreId);
        }

        // ── Create ────────────────────────────────────────────────────────

        [Fact]
        public async Task A_verified_upload_may_be_attached_to_a_review()
        {
            var db = await Seed();
            var url = await UploadVideoAsync(db, "buyer1", "o1", "p1");

            var result = await Reviews(db, Ctx("buyer1")).CreateReview(Create(url));

            Assert.Equal(201, StatusOf(result));

            var review = await db.Reviews.AsNoTracking().SingleAsync();
            Assert.Equal(url, review.VideoUrl);
        }

        [Fact]
        public async Task An_arbitrary_external_url_is_refused()
        {
            // THE REGRESSION TEST. This used to be stored verbatim and rendered
            // inside a verified-purchase review.
            var db = await Seed();

            var result = await Reviews(db, Ctx("buyer1"))
                .CreateReview(Create("https://evil.example/tracker.mp4"));

            Assert.Equal(400, StatusOf(result));
            Assert.Equal("REVIEW_VIDEO_NOT_RECOGNISED", CodeOf(result));
            Assert.Equal(0, await db.Reviews.CountAsync());
        }

        [Theory]
        [InlineData("https://cdn.test/review_video/buyer1/deadbeef.mp4")]  // looks like ours
        [InlineData("/review_video/buyer1/deadbeef.mp4")]
        [InlineData("review_video/buyer1/deadbeef.mp4")]
        public async Task A_url_that_merely_looks_like_ours_is_still_refused(string url)
        {
            // Nothing is inferred from the shape of the string: an object key parsed
            // out of an attacker-supplied URL is attacker-supplied too. Only a row
            // the server wrote counts.
            var db = await Seed();

            var result = await Reviews(db, Ctx("buyer1")).CreateReview(Create(url));

            Assert.Equal(400, StatusOf(result));
            Assert.Equal("REVIEW_VIDEO_NOT_RECOGNISED", CodeOf(result));
        }

        [Fact]
        public async Task Another_accounts_upload_cannot_be_replayed()
        {
            var db = await Seed();

            // buyer2 legitimately uploads a video against their own order.
            var stolen = await UploadVideoAsync(db, "buyer2", "o2", "p1");

            // buyer1 tries to attach it to their own review.
            var result = await Reviews(db, Ctx("buyer1")).CreateReview(Create(stolen));

            Assert.Equal(403, StatusOf(result));
            Assert.Equal("ACCOUNT_ACCESS_DENIED", CodeOf(result));
            Assert.Equal(0, await db.Reviews.CountAsync());
        }

        [Fact]
        public async Task An_upload_made_for_another_purpose_is_refused()
        {
            var db = await Seed();

            // A real, server-written reference — but for a product image, not a
            // review video. Pasting it into video_url must not launder the purpose.
            db.UploadReferences.Add(new UploadReference
            {
                ObjectKey = "product_image/buyer1/abc.jpg",
                Url = "https://cdn.test/product_image/buyer1/abc.jpg",
                AccountId = "buyer1",
                Purpose = "product_image",
                ContentType = "image/jpeg",
                SizeBytes = 100,
                StoreId = "s1",
                ProductId = "p1"
            });
            await db.SaveChangesAsync();

            var result = await Reviews(db, Ctx("buyer1"))
                .CreateReview(Create("https://cdn.test/product_image/buyer1/abc.jpg"));

            Assert.Equal(400, StatusOf(result));
            Assert.Equal("REVIEW_VIDEO_PURPOSE_INVALID", CodeOf(result));
        }

        [Fact]
        public async Task A_video_uploaded_for_a_different_product_cannot_be_moved()
        {
            var db = await Seed();

            // Uploaded against p2 on the same order.
            var url = await UploadVideoAsync(db, "buyer1", "o1", "p2");

            // Attached to a review of p1.
            var result = await Reviews(db, Ctx("buyer1")).CreateReview(Create(url, productId: "p1"));

            Assert.Equal(403, StatusOf(result));
            Assert.Equal("REVIEW_SCOPE_MISMATCH", CodeOf(result));
        }

        [Fact]
        public async Task A_video_uploaded_for_the_whole_order_backs_any_product_on_it()
        {
            var db = await Seed();

            // No product asserted at upload time, so the reference is order-wide.
            var url = await UploadVideoAsync(db, "buyer1", "o1", productId: null);

            var result = await Reviews(db, Ctx("buyer1")).CreateReview(Create(url, productId: "p1"));

            Assert.Equal(201, StatusOf(result));
        }

        [Fact]
        public async Task A_review_without_a_video_is_unaffected()
        {
            var db = await Seed();

            var result = await Reviews(db, Ctx("buyer1")).CreateReview(Create(videoUrl: null));

            Assert.Equal(201, StatusOf(result));
            Assert.Null((await db.Reviews.AsNoTracking().SingleAsync()).VideoUrl);
        }

        // ── Update ────────────────────────────────────────────────────────

        private static async Task<string> SeedReviewAsync(ApplicationDbContext db, string? videoUrl = null)
        {
            var review = new Review
            {
                AuthorAccountId = "buyer1",
                UserId = "u-buyer1",
                StoreId = "s1",
                ProductId = "p1",
                Rating = 4,
                Comment = "تقييم أولي للمنتج",
                VideoUrl = videoUrl
            };
            db.Reviews.Add(review);
            await db.SaveChangesAsync();
            return review.Id;
        }

        [Fact]
        public async Task Update_refuses_an_arbitrary_external_url()
        {
            // THE OTHER HALF OF THE HOLE. Hardening create alone would leave
            // "create a clean review, then PUT whatever you like into it".
            var db = await Seed();
            var reviewId = await SeedReviewAsync(db);

            var result = await Reviews(db, Ctx("buyer1")).UpdateReview(reviewId, new ReviewUpdateDto
            {
                Rating = 5,
                Comment = "تحديث نص التقييم",
                VideoUrl = "https://evil.example/tracker.mp4"
            });

            Assert.Equal(400, StatusOf(result));
            Assert.Equal("REVIEW_VIDEO_NOT_RECOGNISED", CodeOf(result));

            Assert.Null((await db.Reviews.AsNoTracking().SingleAsync()).VideoUrl);
        }

        [Fact]
        public async Task Update_refuses_another_accounts_upload()
        {
            var db = await Seed();
            var reviewId = await SeedReviewAsync(db);
            var stolen = await UploadVideoAsync(db, "buyer2", "o2", "p1");

            var result = await Reviews(db, Ctx("buyer1")).UpdateReview(reviewId, new ReviewUpdateDto
            {
                Rating = 5,
                Comment = "تحديث نص التقييم",
                VideoUrl = stolen
            });

            Assert.Equal(403, StatusOf(result));
            Assert.Equal("ACCOUNT_ACCESS_DENIED", CodeOf(result));
        }

        [Fact]
        public async Task Update_accepts_the_callers_own_verified_upload()
        {
            var db = await Seed();

            // Uploaded BEFORE the review exists. That ordering is not incidental —
            // see Uploading_a_replacement_video_is_blocked_by_the_duplicate_gate.
            var url = await UploadVideoAsync(db, "buyer1", "o1", "p1");
            var reviewId = await SeedReviewAsync(db);

            var result = await Reviews(db, Ctx("buyer1")).UpdateReview(reviewId, new ReviewUpdateDto
            {
                Rating = 5,
                Comment = "تحديث نص التقييم",
                VideoUrl = url
            });

            Assert.Equal(200, StatusOf(result));
            Assert.Equal(url, (await db.Reviews.AsNoTracking().SingleAsync()).VideoUrl);
        }

        [Fact]
        public async Task Uploading_a_replacement_video_is_blocked_by_the_duplicate_gate()
        {
            // A CONSEQUENCE, RECORDED RATHER THAN PAPERED OVER. The upload endpoint
            // refuses `review_video` once a review already exists for that
            // store+product (it was added so an upload that could never be attached
            // is not accepted at all). Now that the update path only accepts
            // server-recorded references, that gate also means a buyer cannot upload
            // a NEW video for a review they already wrote — they can only re-attach
            // one uploaded beforehand.
            //
            // Loosening the gate here would reopen the storage-abuse vector the
            // previous pass closed, so it is left as-is and carried as a release
            // gate instead. This test exists so the behaviour is a decision on the
            // record rather than a surprise in production.
            var db = await Seed();
            await SeedReviewAsync(db);

            var result = await Uploads(db, Ctx("buyer1"), new FakeStorage())
                .UploadVideo(Clip(), "review_video", CancellationToken.None, "o1", null, "p1");

            Assert.Equal(409, StatusOf(result));
            Assert.Equal("REVIEW_DUPLICATE", CodeOf(result));
        }

        [Fact]
        public async Task Update_refuses_a_video_scoped_to_a_different_product()
        {
            var db = await Seed();
            var reviewId = await SeedReviewAsync(db);       // review is about p1
            var url = await UploadVideoAsync(db, "buyer1", "o1", "p2");

            var result = await Reviews(db, Ctx("buyer1")).UpdateReview(reviewId, new ReviewUpdateDto
            {
                Rating = 5,
                Comment = "تحديث نص التقييم",
                VideoUrl = url
            });

            Assert.Equal(403, StatusOf(result));
            Assert.Equal("REVIEW_SCOPE_MISMATCH", CodeOf(result));
        }

        [Fact]
        public async Task Update_without_a_video_leaves_the_existing_one_alone()
        {
            var db = await Seed();
            var url = await UploadVideoAsync(db, "buyer1", "o1", "p1");
            var reviewId = await SeedReviewAsync(db, videoUrl: url);

            var result = await Reviews(db, Ctx("buyer1")).UpdateReview(reviewId, new ReviewUpdateDto
            {
                Rating = 3,
                Comment = "تحديث النص فقط دون فيديو"
            });

            Assert.Equal(200, StatusOf(result));

            var review = await db.Reviews.AsNoTracking().SingleAsync();
            Assert.Equal(url, review.VideoUrl);
            Assert.Equal(3, review.Rating);
        }
    }
}
