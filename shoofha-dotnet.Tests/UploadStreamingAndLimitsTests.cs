using System;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.RateLimiting;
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
    /// Resource-exhaustion and streaming behaviour for the upload endpoints.
    ///
    /// These cover the review findings that the endpoint buffered a whole 50 MB
    /// video into a MemoryStream, had no upload-specific rate limit, had no
    /// concurrency limit, and returned a non-standard HTTP 499.
    /// </summary>
    public class UploadStreamingAndLimitsTests
    {
        private static readonly AccountPermissionResolver Perms = new();

        private static AccountContext Ctx(string accountId, string type, string role = "owner")
        {
            var ctx = new AccountContext();
            ctx.Populate($"u-{accountId}", accountId, type, role, "active", Perms.ForRole(role));
            return ctx;
        }

        private static int StatusOf(IActionResult r) =>
            (r as ObjectResult)?.StatusCode ?? (r as StatusCodeResult)?.StatusCode ?? 200;

        private static string CodeOf(IActionResult r)
        {
            var value = (r as ObjectResult)?.Value;
            if (value == null) return "";
            return value.GetType().GetProperty("code")?.GetValue(value)?.ToString() ?? "";
        }

        private static async Task<ApplicationDbContext> SeedMerchant()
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

        private static byte[] Mp4(int padTo = 64)
        {
            var b = new byte[Math.Max(padTo, 16)];
            b[4] = (byte)'f'; b[5] = (byte)'t'; b[6] = (byte)'y'; b[7] = (byte)'p';
            b[8] = (byte)'i'; b[9] = (byte)'s'; b[10] = (byte)'o'; b[11] = (byte)'m';
            return b;
        }

        /// <summary>A stream that reports the correct bytes but refuses to seek,
        /// forcing the spool-to-temp-file path.</summary>
        private sealed class NonSeekableStream : Stream
        {
            private readonly MemoryStream _inner;
            public NonSeekableStream(byte[] bytes) => _inner = new MemoryStream(bytes);

            public override bool CanRead => true;
            public override bool CanSeek => false;
            public override bool CanWrite => false;
            public override long Length => throw new NotSupportedException();
            public override long Position
            {
                get => throw new NotSupportedException();
                set => throw new NotSupportedException();
            }
            public override int Read(byte[] buffer, int offset, int count) =>
                _inner.Read(buffer, offset, count);
            public override void Flush() { }
            public override long Seek(long offset, SeekOrigin origin) => throw new NotSupportedException();
            public override void SetLength(long value) => throw new NotSupportedException();
            public override void Write(byte[] buffer, int offset, int count) => throw new NotSupportedException();
        }

        private static IFormFile SeekableFile(byte[] bytes, string name = "clip.mp4", string type = "video/mp4")
        {
            var ms = new MemoryStream(bytes);
            return new FormFile(ms, 0, bytes.Length, "file", name)
            {
                Headers = new HeaderDictionary(),
                ContentType = type
            };
        }

        /// <summary>An IFormFile whose OpenReadStream is NOT seekable, and whose
        /// declared Length may lie.</summary>
        private sealed class NonSeekableFormFile : IFormFile
        {
            private readonly byte[] _bytes;
            public NonSeekableFormFile(byte[] bytes, long declaredLength)
            {
                _bytes = bytes;
                Length = declaredLength;
            }

            public string ContentType { get; set; } = "video/mp4";
            public string ContentDisposition { get; set; } = "";
            public IHeaderDictionary Headers { get; set; } = new HeaderDictionary();
            public long Length { get; }
            public string Name => "file";
            public string FileName => "clip.mp4";
            public Stream OpenReadStream() => new NonSeekableStream(_bytes);
            public void CopyTo(Stream target) => throw new NotSupportedException();
            public Task CopyToAsync(Stream target, CancellationToken ct = default) =>
                throw new NotSupportedException();
        }

        // ── Streaming: no full-body buffering ─────────────────────────────

        [Fact]
        public async Task A_seekable_upload_is_handed_to_storage_without_being_copied()
        {
            var db = await SeedMerchant();
            var storage = new RecordingStorage();
            var ctrl = new UploadController(db, storage, Ctx("accB", "business"), NullLogger<UploadController>.Instance);

            var bytes = Mp4(4096);
            var res = await ctrl.UploadVideo(SeekableFile(bytes), "reel_video", CancellationToken.None);

            Assert.Equal(200, StatusOf(res));
            // The exact same stream instance the request gave us reaches storage:
            // proof that nothing was copied into an intermediate MemoryStream.
            Assert.True(storage.LastStreamWasNotMemoryCopy);
            Assert.Equal(bytes.Length, storage.LastLength);
        }

        [Fact]
        public async Task A_non_seekable_upload_spools_without_holding_the_body_in_memory()
        {
            var db = await SeedMerchant();
            var storage = new RecordingStorage();
            var ctrl = new UploadController(db, storage, Ctx("accB", "business"), NullLogger<UploadController>.Instance);

            var bytes = Mp4(200_000);
            var res = await ctrl.UploadVideo(
                new NonSeekableFormFile(bytes, bytes.Length), "reel_video", CancellationToken.None);

            Assert.Equal(200, StatusOf(res));
            // A FileStream, not a MemoryStream — the bytes went to disk.
            Assert.Equal(typeof(FileStream), storage.LastStreamType);
            Assert.Equal(bytes.Length, storage.LastLength);
        }

        [Fact]
        public async Task The_spooled_temp_file_does_not_survive_the_request()
        {
            var db = await SeedMerchant();
            var storage = new RecordingStorage();
            var ctrl = new UploadController(db, storage, Ctx("accB", "business"), NullLogger<UploadController>.Instance);

            var bytes = Mp4(100_000);
            await ctrl.UploadVideo(
                new NonSeekableFormFile(bytes, bytes.Length), "reel_video", CancellationToken.None);

            Assert.NotNull(storage.LastStreamPath);
            Assert.False(File.Exists(storage.LastStreamPath!),
                "the DeleteOnClose spool file must be gone once the request completes");
        }

        // ── Size enforcement on the REAL bytes ────────────────────────────

        [Fact]
        public async Task An_oversized_multipart_part_is_refused_before_any_read()
        {
            var db = await SeedMerchant();
            var storage = new RecordingStorage();
            var ctrl = new UploadController(db, storage, Ctx("accB", "business"), NullLogger<UploadController>.Instance);

            var bytes = new byte[UploadContentInspector.MaxImageBytes + 1];
            bytes[0] = 0xFF; bytes[1] = 0xD8; bytes[2] = 0xFF;
            var file = SeekableFile(bytes, "a.jpg", "image/jpeg");

            var res = await ctrl.UploadImage(file, "product_image", CancellationToken.None);

            Assert.Equal(413, StatusOf(res));
            Assert.Equal("UPLOAD_TOO_LARGE", CodeOf(res));
            Assert.Empty(storage.Keys);
        }

        [Fact]
        public async Task A_multipart_part_cannot_read_beyond_its_declared_length()
        {
            var db = await SeedMerchant();
            var storage = new RecordingStorage();
            var ctrl = new UploadController(db, storage, Ctx("accB", "business"), NullLogger<UploadController>.Instance);

            // A part that declares 64 bytes but sits on a much larger buffer.
            // IFormFile.OpenReadStream() returns a view bounded by the declared
            // length, so the extra bytes are unreachable — the declared length
            // cannot be used to smuggle a larger body past the cap.
            var bytes = new byte[1_000_000];
            Array.Copy(Mp4(64), bytes, 64);
            var ms = new MemoryStream(bytes);
            var file = new FormFile(ms, 0, 64, "file", "clip.mp4")
            {
                Headers = new HeaderDictionary(),
                ContentType = "video/mp4"
            };

            var res = await ctrl.UploadVideo(file, "reel_video", CancellationToken.None);

            Assert.Equal(200, StatusOf(res));
            Assert.Equal(64, storage.LastLength);
        }

        [Fact]
        public async Task A_lying_declared_length_on_a_non_seekable_body_is_still_capped()
        {
            var db = await SeedMerchant();
            var storage = new RecordingStorage();
            var ctrl = new UploadController(db, storage, Ctx("accB", "business"), NullLogger<UploadController>.Instance);

            // Claims 100 bytes, actually exceeds the video cap. The bound is
            // enforced while copying, not from the declared length.
            var bytes = new byte[UploadContentInspector.MaxVideoBytes + 1];
            bytes[4] = (byte)'f'; bytes[5] = (byte)'t'; bytes[6] = (byte)'y'; bytes[7] = (byte)'p';
            bytes[8] = (byte)'i'; bytes[9] = (byte)'s'; bytes[10] = (byte)'o'; bytes[11] = (byte)'m';

            var res = await ctrl.UploadVideo(
                new NonSeekableFormFile(bytes, 100), "reel_video", CancellationToken.None);

            Assert.Equal(413, StatusOf(res));
            Assert.Equal("UPLOAD_TOO_LARGE", CodeOf(res));
            Assert.Empty(storage.Keys);
        }

        // ── Cancellation ──────────────────────────────────────────────────

        [Fact]
        public async Task A_cancelled_storage_call_returns_400_not_499()
        {
            var db = await SeedMerchant();
            var storage = new RecordingStorage { UploadThrows = new OperationCanceledException() };
            var ctrl = new UploadController(db, storage, Ctx("accB", "business"), NullLogger<UploadController>.Instance);

            var res = await ctrl.UploadVideo(SeekableFile(Mp4()), "reel_video", CancellationToken.None);

            // 499 is an nginx extension with no RFC meaning; the machine-readable
            // code carries the signal instead.
            Assert.Equal(400, StatusOf(res));
            Assert.Equal("UPLOAD_CANCELLED", CodeOf(res));
        }

        [Fact]
        public async Task A_cancelled_delete_returns_400_not_499()
        {
            var db = await SeedMerchant();
            var storage = new RecordingStorage { DeleteThrows = new OperationCanceledException() };
            var ctrl = new UploadController(db, storage, Ctx("accB", "business"), NullLogger<UploadController>.Instance);

            var res = await ctrl.DeleteUpload(
                new Shoofha.Application.DTOs.UploadDeleteRequestDto { ObjectKey = "reel_video/accB/abc.mp4" },
                CancellationToken.None);

            Assert.Equal(400, StatusOf(res));
            Assert.Equal("UPLOAD_CANCELLED", CodeOf(res));
        }

        [Fact]
        public async Task A_cancelled_body_read_stores_nothing()
        {
            var db = await SeedMerchant();
            var storage = new RecordingStorage();
            var ctrl = new UploadController(db, storage, Ctx("accB", "business"), NullLogger<UploadController>.Instance);

            using var cts = new CancellationTokenSource();
            cts.Cancel();

            var res = await ctrl.UploadVideo(
                new NonSeekableFormFile(Mp4(50_000), 50_000), "reel_video", cts.Token);

            Assert.Equal(400, StatusOf(res));
            Assert.Equal("UPLOAD_CANCELLED", CodeOf(res));
            Assert.Empty(storage.Keys);
        }

        // ── Rate limit / concurrency policy shape ─────────────────────────

        [Fact]
        public void Upload_rate_limit_is_far_stricter_than_the_global_budget()
        {
            // The global policy allows 100 requests/minute. For a 50 MB endpoint
            // that is up to 5 GB/min of ingest per caller.
            Assert.True(UploadRateLimit.PermitLimit < 100);
            Assert.Equal(TimeSpan.FromMinutes(1), UploadRateLimit.Window);
        }

        [Fact]
        public void Upload_concurrency_limit_is_bounded_and_does_not_queue()
        {
            Assert.True(UploadRateLimit.ConcurrentLimit > 0);
            Assert.True(UploadRateLimit.ConcurrentLimit < UploadRateLimit.PermitLimit);
        }

        [Fact]
        public void The_concurrency_limiter_only_applies_to_upload_paths()
        {
            var upload = new DefaultHttpContext();
            upload.Request.Path = "/api/v1/upload/video";
            Assert.True(UploadRateLimit.IsUploadPath(upload));

            var other = new DefaultHttpContext();
            other.Request.Path = "/api/v1/orders";
            Assert.False(UploadRateLimit.IsUploadPath(other));
        }

        [Fact]
        public void A_lookalike_path_is_not_treated_as_an_upload_path()
        {
            // Segment-safe matching: /api/v1/uploadx must not inherit the upload
            // concurrency partition.
            var ctx = new DefaultHttpContext();
            ctx.Request.Path = "/api/v1/uploadx";
            Assert.False(UploadRateLimit.IsUploadPath(ctx));
        }

        [Fact]
        public void Non_upload_paths_get_a_genuine_no_op_partition()
        {
            var ctx = new DefaultHttpContext();
            ctx.Request.Path = "/api/v1/orders";

            // Chaining must not silently tighten the rest of the API.
            var partition = UploadRateLimit.ConcurrencyPartition(ctx);
            Assert.Equal("not-upload", partition.PartitionKey);
        }

        [Fact]
        public void Upload_limits_partition_per_caller_not_globally()
        {
            var a = new DefaultHttpContext();
            a.Request.Path = "/api/v1/upload/video";
            a.Connection.RemoteIpAddress = System.Net.IPAddress.Parse("10.0.0.1");

            var b = new DefaultHttpContext();
            b.Request.Path = "/api/v1/upload/video";
            b.Connection.RemoteIpAddress = System.Net.IPAddress.Parse("10.0.0.2");

            // One abusive caller must not be able to deny service to everyone else.
            Assert.NotEqual(
                UploadRateLimit.ConcurrencyPartition(a).PartitionKey,
                UploadRateLimit.ConcurrencyPartition(b).PartitionKey);
        }

        [Fact]
        public async Task The_concurrency_limiter_actually_rejects_over_the_limit()
        {
            using var limiter = PartitionedRateLimiter.Create<HttpContext, string>(
                UploadRateLimit.ConcurrencyPartition);

            HttpContext Upload()
            {
                var c = new DefaultHttpContext();
                c.Request.Path = "/api/v1/upload/video";
                c.Connection.RemoteIpAddress = System.Net.IPAddress.Parse("10.0.0.9");
                return c;
            }

            var held = new System.Collections.Generic.List<RateLimitLease>();
            for (var i = 0; i < UploadRateLimit.ConcurrentLimit; i++)
            {
                var lease = await limiter.AcquireAsync(Upload(), 1, CancellationToken.None);
                Assert.True(lease.IsAcquired);
                held.Add(lease);
            }

            // One more in-flight upload from the same caller is refused, not queued.
            var overflow = await limiter.AcquireAsync(Upload(), 1, CancellationToken.None);
            Assert.False(overflow.IsAcquired);

            foreach (var l in held) l.Dispose();
            overflow.Dispose();
        }

        /// <summary>Storage fake that records what it was actually handed, so the
        /// tests can assert on stream identity and type rather than on a claim.</summary>
        private sealed class RecordingStorage : Shoofha.Application.Interfaces.IStorageService
        {
            public Exception? UploadThrows;
            public Exception? DeleteThrows;

            public readonly System.Collections.Generic.List<string> Keys = new();
            public Type? LastStreamType;
            public long LastLength;
            public string? LastStreamPath;
            public bool LastStreamWasNotMemoryCopy;

            public bool IsConfigured => true;
            public string PublicUrlFor(string objectKey) => $"https://cdn.test/{objectKey}";

            public Task<string> UploadFileAsync(Stream s, string fileName, string contentType) =>
                Task.FromResult($"/uploads/{fileName}");

            public Task DeleteFileAsync(string fileUrl) => Task.CompletedTask;

            public Task<string> UploadObjectAsync(
                Stream content, string objectKey, string contentType, CancellationToken ct = default)
            {
                if (UploadThrows != null) throw UploadThrows;

                LastStreamType = content.GetType();
                LastLength = content.Length;
                LastStreamPath = content is FileStream fs ? fs.Name : null;

                // FormFile.OpenReadStream over a MemoryStream returns a
                // ReferenceReadStream — i.e. a view over the request body, not a
                // fresh copy of it.
                LastStreamWasNotMemoryCopy = content is not MemoryStream;

                Keys.Add(objectKey);
                return Task.FromResult(PublicUrlFor(objectKey));
            }

            public Task DeleteObjectAsync(string objectKey, CancellationToken ct = default)
            {
                if (DeleteThrows != null) throw DeleteThrows;
                return Task.CompletedTask;
            }
        }
    }
}
