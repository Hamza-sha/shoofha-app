using System;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Logging.Abstractions;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Controllers;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>
    /// Authorization and content-validation tests for the .NET upload endpoint
    /// (P1-UPLOAD-PARITY).
    ///
    /// These replace a Python route that authenticated the caller and then checked
    /// nothing else: no ownership, no working MIME allowlist, extension taken from
    /// the client's own content_type, and the size check performed only after the
    /// whole file had been written to disk. Each test below pins one of those gaps
    /// shut.
    /// </summary>
    public class UploadSecurityTests
    {
        private static readonly AccountPermissionResolver Perms = new();

        private static AccountContext Ctx(string userId, string accountId, string type, string role)
        {
            var ctx = new AccountContext();
            ctx.Populate(userId, accountId, type, role, "active", Perms.ForRole(role));
            return ctx;
        }

        private static UploadController Build(
            ApplicationDbContext db, IAccountContext ctx, FakeStorage storage) =>
            new(db, storage, ctx, NullLogger<UploadController>.Instance);

        private static int StatusOf(IActionResult r) =>
            (r as ObjectResult)?.StatusCode ?? (r as StatusCodeResult)?.StatusCode ?? 200;

        private static string CodeOf(IActionResult r)
        {
            var value = (r as ObjectResult)?.Value;
            if (value == null) return "";
            var prop = value.GetType().GetProperty("code");
            return prop?.GetValue(value)?.ToString() ?? "";
        }

        /// <summary>Business account "accB" owns store "s1". "accNoStore" is a
        /// business account with no storefront.</summary>
        private static async Task<ApplicationDbContext> SeedStore()
        {
            var db = TestDb.New();
            db.Accounts.Add(new Account
            {
                Id = "accB", Username = "shop", NormalizedUsername = "shop",
                DisplayName = "Shop", AccountType = "business", Status = "active"
            });
            db.Stores.Add(new Store
            {
                Id = "s1", AccountId = "accB", OwnerId = "u1",
                Name = "Shop", Slug = "shop", Category = "fashion"
            });
            await db.SaveChangesAsync();
            return db;
        }

        // ── Byte fixtures — real file signatures ──────────────────────────

        private static byte[] Jpeg(int padTo = 64)
        {
            var b = new byte[Math.Max(padTo, 3)];
            b[0] = 0xFF; b[1] = 0xD8; b[2] = 0xFF;
            return b;
        }

        private static byte[] Png(int padTo = 64)
        {
            var b = new byte[Math.Max(padTo, 8)];
            byte[] sig = { 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A };
            sig.CopyTo(b, 0);
            return b;
        }

        private static byte[] Webp()
        {
            var b = new byte[64];
            Encoding.ASCII.GetBytes("RIFF").CopyTo(b, 0);
            Encoding.ASCII.GetBytes("WEBP").CopyTo(b, 8);
            return b;
        }

        private static byte[] Mp4(int padTo = 64)
        {
            var b = new byte[Math.Max(padTo, 16)];
            Encoding.ASCII.GetBytes("ftyp").CopyTo(b, 4);
            Encoding.ASCII.GetBytes("isom").CopyTo(b, 8);
            return b;
        }

        private static byte[] Bytes(string s) => Encoding.UTF8.GetBytes(s);

        /// <summary>Builds a multipart part. `declaredContentType` and `fileName`
        /// are what a client CLAIMS — the point of most of these tests is that
        /// neither is trusted.</summary>
        private static IFormFile File(
            byte[] content, string fileName = "photo.jpg", string declaredContentType = "image/jpeg")
        {
            var ms = new MemoryStream(content);
            return new FormFile(ms, 0, content.Length, "file", fileName)
            {
                Headers = new HeaderDictionary(),
                ContentType = declaredContentType
            };
        }

        /// <summary>A part whose declared Length lies about the real payload size,
        /// used to prove the copy loop enforces the cap independently.</summary>
        private static IFormFile OversizedFile(long declaredLength, byte[] content)
        {
            var ms = new MemoryStream(content);
            return new FormFile(ms, 0, declaredLength, "file", "big.jpg")
            {
                Headers = new HeaderDictionary(),
                ContentType = "image/jpeg"
            };
        }

        // ═════════════════════════════════════════════════════════════════
        //  Happy path
        // ═════════════════════════════════════════════════════════════════

        [Fact]
        public async Task Valid_product_image_upload_succeeds_and_key_is_account_scoped()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            var res = await ctrl.UploadImage(File(Jpeg()), "product_image", CancellationToken.None);

            Assert.Equal(200, StatusOf(res));
            var dto = Assert.IsType<UploadResponseDto>(Assert.IsType<OkObjectResult>(res).Value);

            // Key must be server-generated and carry the owning account id, which
            // is what makes the later delete/replace ownership check sound.
            Assert.StartsWith("product_image/accB/", dto.ObjectKey);
            Assert.EndsWith(".jpg", dto.ObjectKey);

            // The client's filename must not appear anywhere in the key.
            Assert.DoesNotContain("photo", dto.ObjectKey);

            Assert.Equal("image/jpeg", dto.ContentType);
            Assert.Single(storage.Uploaded);
        }

        [Fact]
        public async Task Detected_content_type_wins_over_the_declared_one()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            // Real PNG bytes, but the client insists it is a JPEG named .jpg.
            var res = await ctrl.UploadImage(
                File(Png(), "lie.jpg", "image/jpeg"), "product_image", CancellationToken.None);

            var dto = Assert.IsType<UploadResponseDto>(Assert.IsType<OkObjectResult>(res).Value);

            // Stored as what it actually is. The old Python route would have
            // written this with a .jpg extension because it trusted content_type.
            Assert.Equal("image/png", dto.ContentType);
            Assert.EndsWith(".png", dto.ObjectKey);
            Assert.Equal("image/png", storage.Uploaded.Single().ContentType);
        }

        [Fact]
        public async Task Webp_and_mp4_are_accepted_on_their_own_endpoints()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            var img = await ctrl.UploadImage(File(Webp()), "product_image", CancellationToken.None);
            Assert.Equal(200, StatusOf(img));

            var vid = await ctrl.UploadVideo(File(Mp4(), "clip.mp4", "video/mp4"), "reel_video", CancellationToken.None);
            Assert.Equal(200, StatusOf(vid));
            var dto = Assert.IsType<UploadResponseDto>(Assert.IsType<OkObjectResult>(vid).Value);
            Assert.Equal("video/mp4", dto.ContentType);
        }

        // ═════════════════════════════════════════════════════════════════
        //  Authorization
        // ═════════════════════════════════════════════════════════════════

        [Fact]
        public async Task Unresolved_account_context_is_denied()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            // An unpopulated AccountContext is what an unauthenticated / unscoped
            // caller looks like once [Authorize] is bypassed in a unit test.
            var ctrl = Build(db, new AccountContext(), storage);

            var res = await ctrl.UploadImage(File(Jpeg()), "product_image", CancellationToken.None);

            Assert.Equal(403, StatusOf(res));
            Assert.Empty(storage.Uploaded);
        }

        [Fact]
        public async Task Personal_account_cannot_upload_product_media()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u9", "accP", "personal", "owner"), storage);

            var res = await ctrl.UploadImage(File(Jpeg()), "product_image", CancellationToken.None);

            Assert.Equal(403, StatusOf(res));
            Assert.Equal("BUSINESS_ACCOUNT_REQUIRED", CodeOf(res));
            Assert.Empty(storage.Uploaded);
        }

        [Fact]
        public async Task Business_account_without_a_store_cannot_upload_store_media()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            // Has the permission, is a business account — but owns no storefront.
            var ctrl = Build(db, Ctx("u2", "accNoStore", "business", "owner"), storage);

            var res = await ctrl.UploadImage(File(Jpeg()), "product_image", CancellationToken.None);

            Assert.Equal(404, StatusOf(res));
            Assert.Equal("STORE_NOT_FOUND", CodeOf(res));
            Assert.Empty(storage.Uploaded);
        }

        [Fact]
        public async Task Viewer_role_lacks_permission_to_upload()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u3", "accB", "business", "viewer"), storage);

            var res = await ctrl.UploadImage(File(Jpeg()), "product_image", CancellationToken.None);

            Assert.Equal(403, StatusOf(res));
            Assert.Empty(storage.Uploaded);
        }

        // ═════════════════════════════════════════════════════════════════
        //  Content validation
        // ═════════════════════════════════════════════════════════════════

        [Fact]
        public async Task Svg_disguised_as_png_is_rejected()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            // The classic stored-XSS vector: active SVG markup served from a
            // trusted bucket domain, labelled as a PNG.
            var svg = Bytes("<svg xmlns=\"http://www.w3.org/2000/svg\"><script>alert(1)</script></svg>");
            var res = await ctrl.UploadImage(
                File(svg, "logo.png", "image/png"), "store_logo", CancellationToken.None);

            Assert.Equal(415, StatusOf(res));
            Assert.Equal("UPLOAD_SVG_REJECTED", CodeOf(res));
            Assert.Empty(storage.Uploaded);
        }

        [Fact]
        public async Task Svg_with_xml_declaration_or_bom_is_still_rejected()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            var declared = Bytes("<?xml version=\"1.0\"?><svg xmlns=\"http://www.w3.org/2000/svg\"/>");
            Assert.Equal(415, StatusOf(
                await ctrl.UploadImage(File(declared, "a.png", "image/png"), "store_logo", CancellationToken.None)));

            // UTF-8 BOM prefix — must be skipped at the byte level.
            var withBom = new byte[] { 0xEF, 0xBB, 0xBF }
                .Concat(Bytes("<svg xmlns=\"http://www.w3.org/2000/svg\"/>")).ToArray();
            Assert.Equal(415, StatusOf(
                await ctrl.UploadImage(File(withBom, "b.png", "image/png"), "store_logo", CancellationToken.None)));

            Assert.Empty(storage.Uploaded);
        }

        [Fact]
        public async Task Html_and_executables_are_rejected()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            var html = Bytes("<html><body><script>alert(1)</script></body></html>");
            Assert.Equal(415, StatusOf(
                await ctrl.UploadImage(File(html, "x.png", "image/png"), "product_image", CancellationToken.None)));

            // Windows PE header "MZ".
            var exe = new byte[64]; exe[0] = 0x4D; exe[1] = 0x5A;
            Assert.Equal(415, StatusOf(
                await ctrl.UploadImage(File(exe, "x.png", "image/png"), "product_image", CancellationToken.None)));

            // Zip family (also .apk/.jar).
            var zip = new byte[64];
            Encoding.ASCII.GetBytes("PK").CopyTo(zip, 0); zip[2] = 0x03; zip[3] = 0x04;
            Assert.Equal(415, StatusOf(
                await ctrl.UploadImage(File(zip, "x.png", "image/png"), "product_image", CancellationToken.None)));

            Assert.Empty(storage.Uploaded);
        }

        [Fact]
        public async Task Arbitrary_invalid_bytes_are_rejected_not_defaulted_to_jpg()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            // The Python route's `ext = "jpg"` fallback stored unrecognised content
            // as an image. There must be no such fallback here.
            var garbage = new byte[64];
            new Random(1234).NextBytes(garbage);
            garbage[0] = 0x00; garbage[1] = 0x01; garbage[2] = 0x02; garbage[3] = 0x03;

            var res = await ctrl.UploadImage(
                File(garbage, "x.jpg", "image/jpeg"), "product_image", CancellationToken.None);

            Assert.Equal(415, StatusOf(res));
            Assert.Equal("UPLOAD_TYPE_NOT_ALLOWED", CodeOf(res));
            Assert.Empty(storage.Uploaded);
        }

        [Fact]
        public async Task Video_bytes_are_rejected_on_the_image_endpoint()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            var res = await ctrl.UploadImage(
                File(Mp4(), "clip.jpg", "image/jpeg"), "product_image", CancellationToken.None);

            Assert.Equal(415, StatusOf(res));
            Assert.Equal("UPLOAD_EXPECTED_IMAGE", CodeOf(res));
            Assert.Empty(storage.Uploaded);
        }

        [Fact]
        public async Task Image_bytes_are_rejected_on_the_video_endpoint()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            var res = await ctrl.UploadVideo(
                File(Jpeg(), "still.mp4", "video/mp4"), "reel_video", CancellationToken.None);

            Assert.Equal(415, StatusOf(res));
            Assert.Equal("UPLOAD_EXPECTED_VIDEO", CodeOf(res));
        }

        [Fact]
        public async Task Empty_file_is_rejected()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            var res = await ctrl.UploadImage(File(Array.Empty<byte>()), "product_image", CancellationToken.None);

            Assert.Equal(400, StatusOf(res));
            Assert.Equal("UPLOAD_FILE_REQUIRED", CodeOf(res));
        }

        [Fact]
        public async Task Missing_file_is_rejected()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            var res = await ctrl.UploadImage(null, "product_image", CancellationToken.None);

            Assert.Equal(400, StatusOf(res));
        }

        // ═════════════════════════════════════════════════════════════════
        //  Size limits
        // ═════════════════════════════════════════════════════════════════

        [Fact]
        public async Task Oversized_image_is_rejected_before_any_upload()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            var res = await ctrl.UploadImage(
                OversizedFile(UploadContentInspector.MaxImageBytes + 1, Jpeg()),
                "product_image", CancellationToken.None);

            Assert.Equal(413, StatusOf(res));
            Assert.Equal("UPLOAD_TOO_LARGE", CodeOf(res));
            // The Python route wrote the whole file to disk first; nothing may be
            // written here.
            Assert.Empty(storage.Uploaded);
        }

        [Fact]
        public async Task Oversized_video_is_rejected()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            var big = new MemoryStream(Mp4());
            var part = new FormFile(big, 0, UploadContentInspector.MaxVideoBytes + 1, "file", "big.mp4")
            {
                Headers = new HeaderDictionary(),
                ContentType = "video/mp4"
            };

            var res = await ctrl.UploadVideo(part, "reel_video", CancellationToken.None);

            Assert.Equal(413, StatusOf(res));
            Assert.Empty(storage.Uploaded);
        }

        [Fact]
        public async Task Image_at_the_limit_is_accepted()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            // Exactly at the cap must pass — an off-by-one here would reject
            // legitimate uploads.
            var res = await ctrl.UploadImage(
                OversizedFile(UploadContentInspector.MaxImageBytes, Jpeg()),
                "product_image", CancellationToken.None);

            Assert.Equal(200, StatusOf(res));
        }

        // ═════════════════════════════════════════════════════════════════
        //  KYC containment
        // ═════════════════════════════════════════════════════════════════

        [Fact]
        public async Task Verification_document_upload_fails_closed()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            // store_verification_screen.dart uploads a commercial register and a
            // national ID. Until a PRIVATE destination exists, this must refuse
            // rather than publish identity documents to a public URL.
            var res = await ctrl.UploadImage(
                File(Jpeg(), "id.jpg", "image/jpeg"), "verification_document", CancellationToken.None);

            Assert.Equal(503, StatusOf(res));
            Assert.Equal("PRIVATE_STORAGE_NOT_CONFIGURED", CodeOf(res));
            Assert.Empty(storage.Uploaded);
        }

        // ═════════════════════════════════════════════════════════════════
        //  Purpose handling
        // ═════════════════════════════════════════════════════════════════

        [Fact]
        public async Task Unknown_purpose_is_rejected()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            var res = await ctrl.UploadImage(File(Jpeg()), "../../etc/passwd", CancellationToken.None);

            Assert.Equal(400, StatusOf(res));
            Assert.Equal("UPLOAD_PURPOSE_INVALID", CodeOf(res));
            Assert.Empty(storage.Uploaded);
        }

        [Fact]
        public async Task Video_purpose_on_image_endpoint_is_rejected()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            var res = await ctrl.UploadImage(File(Jpeg()), "reel_video", CancellationToken.None);

            Assert.Equal(400, StatusOf(res));
            Assert.Equal("UPLOAD_PURPOSE_MISMATCH", CodeOf(res));
        }

        // ═════════════════════════════════════════════════════════════════
        //  Storage failure — never fabricate success
        // ═════════════════════════════════════════════════════════════════

        [Fact]
        public async Task Unconfigured_storage_fails_closed_and_returns_no_url()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage { Configured = false };
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            var res = await ctrl.UploadImage(File(Jpeg()), "product_image", CancellationToken.None);

            Assert.Equal(503, StatusOf(res));
            Assert.Equal("STORAGE_NOT_CONFIGURED", CodeOf(res));
        }

        [Fact]
        public async Task Storage_exception_surfaces_as_failure_not_a_fake_url()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage { UploadThrows = new IOException("bucket unreachable") };
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            var res = await ctrl.UploadImage(File(Jpeg()), "product_image", CancellationToken.None);

            Assert.Equal(502, StatusOf(res));
            Assert.Equal("UPLOAD_FAILED", CodeOf(res));

            // No UploadResponseDto, so no URL the client could persist.
            Assert.IsNotType<UploadResponseDto>((res as ObjectResult)?.Value);

            // And the internal exception text must not reach the client.
            Assert.DoesNotContain("bucket unreachable",
                System.Text.Json.JsonSerializer.Serialize((res as ObjectResult)?.Value));
        }

        // ═════════════════════════════════════════════════════════════════
        //  Delete authorization
        // ═════════════════════════════════════════════════════════════════

        [Fact]
        public async Task Owner_can_delete_their_own_object()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            var res = await ctrl.DeleteUpload(
                new UploadDeleteRequestDto { ObjectKey = "product_image/accB/abc123.jpg" },
                CancellationToken.None);

            Assert.Equal(200, StatusOf(res));
            Assert.Equal("product_image/accB/abc123.jpg", storage.Deleted.Single());
        }

        [Fact]
        public async Task Cannot_delete_another_accounts_object()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            var res = await ctrl.DeleteUpload(
                new UploadDeleteRequestDto { ObjectKey = "product_image/accVICTIM/abc123.jpg" },
                CancellationToken.None);

            Assert.Equal(403, StatusOf(res));
            Assert.Equal("ACCOUNT_ACCESS_DENIED", CodeOf(res));
            Assert.Empty(storage.Deleted);
        }

        [Theory]
        [InlineData("product_image/accB/../../secret.jpg")]
        [InlineData("../../../etc/passwd")]
        [InlineData("/absolute/accB/x.jpg")]
        [InlineData("product_image\\accB\\x.jpg")]
        [InlineData("product_image/accB%2f../x.jpg")]
        [InlineData("product_image/accB")]
        [InlineData("unknown_purpose/accB/x.jpg")]
        [InlineData("product_image/accB/")]
        public async Task Traversal_and_malformed_keys_are_rejected(string key)
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            var res = await ctrl.DeleteUpload(
                new UploadDeleteRequestDto { ObjectKey = key }, CancellationToken.None);

            Assert.True(StatusOf(res) >= 400, $"key '{key}' should have been rejected");
            Assert.Empty(storage.Deleted);
        }

        [Fact]
        public async Task Delete_requires_a_key()
        {
            using var db = await SeedStore();
            var storage = new FakeStorage();
            var ctrl = Build(db, Ctx("u1", "accB", "business", "owner"), storage);

            Assert.Equal(400, StatusOf(await ctrl.DeleteUpload(
                new UploadDeleteRequestDto { ObjectKey = "" }, CancellationToken.None)));
            Assert.Equal(400, StatusOf(await ctrl.DeleteUpload(null!, CancellationToken.None)));
        }
    }

    /// <summary>
    /// Direct tests for the signature inspector. Kept separate from the controller
    /// tests so a format-detection regression points straight at the detector.
    /// </summary>
    public class UploadContentInspectorTests
    {
        private static byte[] Pad(byte[] prefix, int size = 64)
        {
            var b = new byte[size];
            prefix.CopyTo(b, 0);
            return b;
        }

        [Fact]
        public void Recognises_the_three_allowed_image_formats()
        {
            var jpeg = UploadContentInspector.Inspect(Pad(new byte[] { 0xFF, 0xD8, 0xFF }), UploadKind.Image);
            Assert.True(jpeg.Ok);
            Assert.Equal("image/jpeg", jpeg.Media!.ContentType);

            var png = UploadContentInspector.Inspect(
                Pad(new byte[] { 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A }), UploadKind.Image);
            Assert.True(png.Ok);
            Assert.Equal("image/png", png.Media!.ContentType);

            var webpBytes = new byte[64];
            Encoding.ASCII.GetBytes("RIFF").CopyTo(webpBytes, 0);
            Encoding.ASCII.GetBytes("WEBP").CopyTo(webpBytes, 8);
            var webp = UploadContentInspector.Inspect(webpBytes, UploadKind.Image);
            Assert.True(webp.Ok);
            Assert.Equal("image/webp", webp.Media!.ContentType);
        }

        [Fact]
        public void Gif_is_not_in_the_allowlist()
        {
            // The Python route allowed gif; the supported set here is jpeg/png/webp.
            var gif = UploadContentInspector.Inspect(
                Pad(Encoding.ASCII.GetBytes("GIF89a")), UploadKind.Image);

            Assert.False(gif.Ok);
            Assert.Equal("UPLOAD_TYPE_NOT_ALLOWED", gif.Code);
        }

        [Fact]
        public void Riff_that_is_not_webp_is_rejected()
        {
            // A WAV file is also RIFF — must not pass as an image.
            var wav = new byte[64];
            Encoding.ASCII.GetBytes("RIFF").CopyTo(wav, 0);
            Encoding.ASCII.GetBytes("WAVE").CopyTo(wav, 8);

            Assert.False(UploadContentInspector.Inspect(wav, UploadKind.Image).Ok);
        }

        [Fact]
        public void Iso_container_with_unknown_brand_is_rejected()
        {
            var weird = new byte[64];
            Encoding.ASCII.GetBytes("ftyp").CopyTo(weird, 4);
            Encoding.ASCII.GetBytes("XXXX").CopyTo(weird, 8);

            var res = UploadContentInspector.Inspect(weird, UploadKind.Video);
            Assert.False(res.Ok);
        }

        [Fact]
        public void Quicktime_brand_maps_to_mov()
        {
            var mov = new byte[64];
            Encoding.ASCII.GetBytes("ftyp").CopyTo(mov, 4);
            Encoding.ASCII.GetBytes("qt  ").CopyTo(mov, 8);

            var res = UploadContentInspector.Inspect(mov, UploadKind.Video);
            Assert.True(res.Ok);
            Assert.Equal("video/quicktime", res.Media!.ContentType);
            Assert.Equal("mov", res.Media.Extension);
        }

        [Fact]
        public void Webm_is_recognised()
        {
            var webm = Pad(new byte[] { 0x1A, 0x45, 0xDF, 0xA3 });
            var res = UploadContentInspector.Inspect(webm, UploadKind.Video);
            Assert.True(res.Ok);
            Assert.Equal("video/webm", res.Media!.ContentType);
        }

        [Fact]
        public void Truncated_input_is_rejected()
        {
            Assert.False(UploadContentInspector.Inspect(new byte[] { 0xFF, 0xD8 }, UploadKind.Image).Ok);
            Assert.False(UploadContentInspector.Inspect(Array.Empty<byte>(), UploadKind.Image).Ok);
        }

        /// <summary>
        /// The allowlist must describe what the detector ACTUALLY returns.
        ///
        /// The previous version of this test asserted only on the contents of the
        /// `AllowedImageTypes` set. That set was dead — `DetectFormat` returned
        /// hand-written literals and never consulted it — so the test passed while
        /// proving nothing about what the endpoint accepts. It would have kept
        /// passing if the detector had started returning `image/gif`. These
        /// assertions run the detector.
        /// </summary>
        [Fact]
        public void Every_type_the_detector_returns_is_on_the_allowlist()
        {
            var images = new[]
            {
                Pad(new byte[] { 0xFF, 0xD8, 0xFF }),
                Pad(new byte[] { 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A }),
                Riff("WEBP"),
            };

            foreach (var bytes in images)
            {
                var res = UploadContentInspector.Inspect(bytes, UploadKind.Image);
                Assert.True(res.Ok);
                Assert.Contains(res.Media!.ContentType, UploadContentInspector.AllowedImageTypes);
                Assert.Equal(UploadKind.Image, res.Media.Kind);
            }

            var videos = new[] { Iso("isom"), Iso("qt  "), Pad(new byte[] { 0x1A, 0x45, 0xDF, 0xA3 }) };

            foreach (var bytes in videos)
            {
                var res = UploadContentInspector.Inspect(bytes, UploadKind.Video);
                Assert.True(res.Ok);
                Assert.Contains(res.Media!.ContentType, UploadContentInspector.AllowedVideoTypes);
                Assert.Equal(UploadKind.Video, res.Media.Kind);
            }
        }

        [Fact]
        public void The_advertised_image_allowlist_is_exactly_what_the_detector_produces()
        {
            var produced = new[]
            {
                UploadContentInspector.Inspect(Pad(new byte[] { 0xFF, 0xD8, 0xFF }), UploadKind.Image).Media!.ContentType,
                UploadContentInspector.Inspect(Pad(new byte[] { 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A }), UploadKind.Image).Media!.ContentType,
                UploadContentInspector.Inspect(Riff("WEBP"), UploadKind.Image).Media!.ContentType,
            };

            // No advertised type is unreachable, and no reachable type is
            // unadvertised — the two can no longer drift apart.
            Assert.Equal(
                UploadContentInspector.AllowedImageTypes.OrderBy(x => x).ToArray(),
                produced.Distinct().OrderBy(x => x).ToArray());
        }

        [Fact]
        public void The_advertised_video_allowlist_is_exactly_what_the_detector_produces()
        {
            var produced = new[]
            {
                UploadContentInspector.Inspect(Iso("isom"), UploadKind.Video).Media!.ContentType,
                UploadContentInspector.Inspect(Iso("qt  "), UploadKind.Video).Media!.ContentType,
                UploadContentInspector.Inspect(Pad(new byte[] { 0x1A, 0x45, 0xDF, 0xA3 }), UploadKind.Video).Media!.ContentType,
            };

            Assert.Equal(
                UploadContentInspector.AllowedVideoTypes.OrderBy(x => x).ToArray(),
                produced.Distinct().OrderBy(x => x).ToArray());
        }

        [Fact]
        public void Svg_and_gif_bytes_are_rejected_by_the_detector_itself()
        {
            // Behavioural, not declarative: real SVG bytes and real GIF bytes are
            // refused, whatever the allowlist happens to say.
            var svg = Pad(Encoding.UTF8.GetBytes("<svg xmlns=\"http://www.w3.org/2000/svg\"><script/></svg>"), 96);
            Assert.False(UploadContentInspector.Inspect(svg, UploadKind.Image).Ok);

            Assert.False(UploadContentInspector.Inspect(
                Pad(Encoding.ASCII.GetBytes("GIF89a")), UploadKind.Image).Ok);

            Assert.DoesNotContain("image/svg+xml", UploadContentInspector.AllowedImageTypes);
            Assert.DoesNotContain("image/gif", UploadContentInspector.AllowedImageTypes);
        }

        private static byte[] Riff(string form)
        {
            var b = new byte[64];
            Encoding.ASCII.GetBytes("RIFF").CopyTo(b, 0);
            Encoding.ASCII.GetBytes(form).CopyTo(b, 8);
            return b;
        }

        private static byte[] Iso(string brand)
        {
            var b = new byte[64];
            Encoding.ASCII.GetBytes("ftyp").CopyTo(b, 4);
            Encoding.ASCII.GetBytes(brand).CopyTo(b, 8);
            return b;
        }

        [Fact]
        public void Size_message_matches_the_enforced_limit()
        {
            Assert.Contains("8", UploadContentInspector.TooLargeMessage(UploadKind.Image));
            Assert.Contains("50", UploadContentInspector.TooLargeMessage(UploadKind.Video));
        }
    }
}
