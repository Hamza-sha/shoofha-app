using System;
using System.Buffers;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Routing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Filters;

namespace Shoofha.WebApi.Middleware
{
    /// <summary>
    /// Request-level idempotency for state-changing endpoints.
    ///
    /// WHY THIS IS MIDDLEWARE AND NOT AN ACTION FILTER. The previous
    /// implementation was an <c>IAsyncActionFilter</c> that called
    /// <c>Request.EnableBuffering()</c> and then read the body. An action filter
    /// runs after MVC model binding, and model binding has already consumed the
    /// body stream to its end. <c>EnableBuffering</c> only records what is read
    /// after the wrapper is installed, so by the time the filter read the stream
    /// there was nothing left: on a real HTTP request the "request hash" was the
    /// hash of an EMPTY body. Every request to that endpoint therefore hashed
    /// identically, which turns "same key, different payload" — the case that must
    /// produce a 409 — into "same key, same payload", i.e. a replay of somebody
    /// else's order response.
    ///
    /// The unit tests did not catch it because they built a
    /// <c>DefaultHttpContext</c> and handed the filter a fresh, unread
    /// <c>MemoryStream</c>. Nothing in that setup consumes the body, so the filter
    /// found the bytes it expected. The defect only exists in the real pipeline,
    /// which is why the replacement is covered by TestServer tests that post an
    /// actual JSON body over HTTP and assert the controller still model-binds it.
    ///
    /// Running before <c>MapControllers</c> — but after <c>UseRouting</c>, so
    /// endpoint metadata is available — means the body is read while it is still
    /// unread, and the stream is rewound so MVC binds exactly the same bytes.
    ///
    /// WHAT THE KEY IS BOUND TO. The stored key is namespaced by the authenticated
    /// account and bound to a hash of the request:
    ///
    ///  * bound to the ACCOUNT, so two accounts using the same key string do not
    ///    collide and one cannot read another's stored response by guessing a key;
    ///  * bound to the METHOD and NORMALIZED ROUTE, so the same key on a different
    ///    operation is not mistaken for a replay;
    ///  * bound to the PATH, QUERY STRING and exact BODY, so a client that reuses a
    ///    key for a DIFFERENT order is told (409) rather than silently handed the
    ///    earlier order's response — which would look like success while the second
    ///    order never existed.
    ///
    /// The header is OPTIONAL. Making it mandatory would break every already
    /// released client, and this is a safety net, not a new contract requirement.
    ///
    /// NOTHING SENSITIVE IS LOGGED. The key value, the hash material and the body
    /// never reach a log line — only the endpoint and the outcome do.
    /// </summary>
    public sealed class IdempotencyMiddleware
    {
        public const string HeaderName = "Idempotency-Key";

        /// <summary>Keys longer than this are refused rather than truncated:
        /// truncation would silently merge two distinct keys into one.</summary>
        public const int MaxKeyLength = 255;

        /// <summary>
        /// Ceiling on how much of a response is retained for replay.
        ///
        /// The idempotent endpoints return small JSON documents. The cap exists so
        /// that an unexpectedly large response cannot be copied into memory and
        /// then into a database column; a response over the cap is recorded as
        /// having happened, but is NOT replayed as if it were the original — see
        /// <c>ResponseTruncated</c> handling in the replay path.
        /// </summary>
        public const int MaxResponseBytes = 256 * 1024;

        private readonly RequestDelegate _next;

        public IdempotencyMiddleware(RequestDelegate next) => _next = next;

        public async Task InvokeAsync(HttpContext http)
        {
            if (!IsIdempotentEndpoint(http))
            {
                await _next(http);
                return;
            }

            if (!http.Request.Headers.TryGetValue(HeaderName, out var headerValues))
            {
                await _next(http);
                return;
            }

            var key = headerValues.FirstOrDefault();
            if (string.IsNullOrWhiteSpace(key))
            {
                await _next(http);
                return;
            }

            if (key.Length > MaxKeyLength)
            {
                await WriteErrorAsync(http, StatusCodes.Status400BadRequest,
                    "IDEMPOTENCY_KEY_INVALID", "مفتاح العملية غير صالح");
                return;
            }

            var logger = http.RequestServices
                .GetRequiredService<ILogger<IdempotencyMiddleware>>();

            var accountId = await ResolveAccountIdAsync(http);

            // An unresolved account cannot own a key. Let the endpoint's own
            // authorization produce the refusal rather than inventing one here.
            if (string.IsNullOrEmpty(accountId))
            {
                await _next(http);
                return;
            }

            var endpoint = DescribeEndpoint(http);

            // THE ORDERING THAT MATTERS: the body is read here, before the endpoint
            // delegate runs, and rewound before it is handed on.
            var requestHash = await ComputeRequestHashAsync(http, accountId, endpoint);

            var db = http.RequestServices.GetRequiredService<ApplicationDbContext>();

            var existing = await db.IdempotencyRecords
                .AsNoTracking()
                .FirstOrDefaultAsync(r =>
                    r.AccountId == accountId &&
                    r.Key == key &&
                    r.Endpoint == endpoint,
                    http.RequestAborted);

            if (existing != null)
            {
                await ReplayOrRejectAsync(http, logger, existing, requestHash, endpoint);
                return;
            }

            var captured = await ExecuteAndCaptureAsync(http);

            // Only SUCCESSFUL results are recorded. Storing a failure would pin the
            // caller to it: a retry after a transient 500 would replay the 500
            // forever instead of being allowed to succeed.
            if (captured.StatusCode is < 200 or >= 300) return;

            await RecordAsync(db, logger, accountId, key!, endpoint, requestHash, captured);
        }

        // ─────────────────────────────────────────────────────────────
        //  Replay
        // ─────────────────────────────────────────────────────────────

        private static async Task ReplayOrRejectAsync(
            HttpContext http,
            ILogger logger,
            IdempotencyRecord existing,
            string requestHash,
            string endpoint)
        {
            if (!string.Equals(existing.RequestHash, requestHash, StringComparison.Ordinal))
            {
                // Same key, different request. Replaying the stored response here
                // would report success for an order that was never created — a
                // fake success, which is worse than a clear error.
                logger.LogWarning(
                    "[IDEMPOTENCY] Key reused with a different payload on {Endpoint}.", endpoint);

                await WriteErrorAsync(http, StatusCodes.Status409Conflict,
                    "IDEMPOTENCY_KEY_REUSED", "تم استخدام مفتاح العملية لطلب مختلف");
                return;
            }

            if (existing.ResponseTruncated || existing.ResponseBody == null)
            {
                // The operation happened; its response was too large to retain. We
                // must not re-execute it (that is the whole point), and we must not
                // invent a response body either. Say exactly that.
                logger.LogWarning(
                    "[IDEMPOTENCY] Original response for {Endpoint} was not retained; cannot replay.",
                    endpoint);

                await WriteErrorAsync(http, StatusCodes.Status409Conflict,
                    "IDEMPOTENCY_RESPONSE_UNAVAILABLE",
                    "تمت العملية سابقاً ولا يمكن إعادة عرض نتيجتها");
                return;
            }

            // Same key, same request: replay the original response verbatim so a
            // retry is indistinguishable from the first call.
            logger.LogInformation("[IDEMPOTENCY] Replaying stored response for {Endpoint}.", endpoint);

            if (http.Response.HasStarted) return;

            http.Response.StatusCode = existing.StatusCode ?? StatusCodes.Status200OK;
            http.Response.ContentType = "application/json; charset=utf-8";
            http.Response.Headers["Idempotent-Replay"] = "true";
            await http.Response.WriteAsync(existing.ResponseBody, Encoding.UTF8, http.RequestAborted);
        }

        private static async Task RecordAsync(
            ApplicationDbContext db,
            ILogger logger,
            string accountId,
            string key,
            string endpoint,
            string requestHash,
            CapturedResponse captured)
        {
            try
            {
                db.IdempotencyRecords.Add(new IdempotencyRecord
                {
                    AccountId = accountId,
                    Key = key,
                    Endpoint = endpoint,
                    RequestHash = requestHash,
                    Status = IdempotencyStatus.Completed,
                    StatusCode = captured.StatusCode,
                    ResponseBody = captured.Truncated ? null : captured.Body,
                    ResponseTruncated = captured.Truncated,
                    CompletedAt = DateTime.UtcNow
                });

                await db.SaveChangesAsync(CancellationToken.None);
            }
            catch (Exception ex) when (ex is DbUpdateException or InvalidOperationException)
            {
                // Lost a race with a concurrent identical request. The unique index
                // on (AccountId, Key, Endpoint) rejected the second row — the work
                // is already done and recorded, so this is not an error.
                Detach(db);
                logger.LogInformation(
                    "[IDEMPOTENCY] Record for {Endpoint} already existed; not overwritten.", endpoint);
            }
        }

        internal static void Detach(ApplicationDbContext db)
        {
            foreach (var entry in db.ChangeTracker.Entries<IdempotencyRecord>().ToList())
                entry.State = EntityState.Detached;
        }

        // ─────────────────────────────────────────────────────────────
        //  Pipeline plumbing
        // ─────────────────────────────────────────────────────────────

        /// <summary>True when the matched endpoint carries <see cref="IdempotentAttribute"/>.</summary>
        internal static bool IsIdempotentEndpoint(HttpContext http) =>
            http.GetEndpoint()?.Metadata.GetMetadata<IdempotentAttribute>() != null;

        /// <summary>
        /// The stable identity of the operation: method plus the NORMALIZED route
        /// template, not the concrete path.
        ///
        /// Using the template rather than the path keeps the stored value bounded —
        /// a path-parameterised route would otherwise produce one distinct
        /// <c>Endpoint</c> string per resource id. The concrete path is still part
        /// of the request hash, so two different resources under the same template
        /// are never conflated.
        /// </summary>
        internal static string DescribeEndpoint(HttpContext http)
        {
            var route = (http.GetEndpoint() as RouteEndpoint)?.RoutePattern.RawText;
            return $"{http.Request.Method} {route ?? http.Request.Path.Value ?? ""}";
        }

        /// <summary>
        /// Resolves the active account without duplicating the endpoint's own
        /// authorization.
        ///
        /// <c>[RequireAccountContext]</c> is an action filter and therefore has not
        /// run yet; the request-scoped <see cref="IAccountContext"/> is still empty
        /// at middleware time. The same resolver is used here so that the account a
        /// key is namespaced under is exactly the account the action will operate
        /// as. The resolver short-circuits when the context is already populated, so
        /// the filter's later call costs nothing.
        ///
        /// A failure is swallowed on purpose: producing an authorization error from
        /// here would change the response an unauthorized caller sees on an endpoint
        /// that merely happens to be idempotent.
        /// </summary>
        private static async Task<string?> ResolveAccountIdAsync(HttpContext http)
        {
            var ctx = http.RequestServices.GetService<IAccountContext>();
            if (ctx is { IsResolved: true } && !string.IsNullOrEmpty(ctx.AccountId))
                return ctx.AccountId;

            var resolver = http.RequestServices.GetService<AccountContextResolver>();
            if (resolver == null) return null;

            try
            {
                var result = await resolver.ResolveAsync(http);
                if (!result.Ok) return null;
            }
            catch (OperationCanceledException)
            {
                throw;
            }
            catch
            {
                return null;
            }

            return string.IsNullOrEmpty(ctx?.AccountId) ? null : ctx.AccountId;
        }

        /// <summary>
        /// Hashes the request identity: account, method, normalized route, concrete
        /// path, query string and the exact raw body.
        ///
        /// The BODY IS NOT STORED, only its SHA-256, and it is never materialised as
        /// a string — it is streamed through an incremental hash. The body carries
        /// delivery addresses and order contents; keeping it would make this table a
        /// second, longer-lived copy of that personal data, and buffering it would
        /// make a large body a memory cost. A hash answers the only question asked
        /// of it — "is this the same request?" — without retaining what the request
        /// said.
        /// </summary>
        internal static async Task<string> ComputeRequestHashAsync(
            HttpContext http, string accountId, string endpoint)
        {
            using var hash = IncrementalHash.CreateHash(HashAlgorithmName.SHA256);

            var prefix =
                $"v2\n{accountId}\n{endpoint}\n{http.Request.Path.Value}\n{http.Request.QueryString.Value}\n";
            hash.AppendData(Encoding.UTF8.GetBytes(prefix));

            // Rewindable. Enabled HERE, while the body is still unread — the
            // ordering the previous action-filter implementation could not achieve.
            http.Request.EnableBuffering();

            var body = http.Request.Body;
            if (body.CanSeek) body.Position = 0;

            var buffer = ArrayPool<byte>.Shared.Rent(8192);
            try
            {
                while (true)
                {
                    var read = await body.ReadAsync(buffer, http.RequestAborted);
                    if (read == 0) break;
                    hash.AppendData(buffer, 0, read);
                }
            }
            finally
            {
                ArrayPool<byte>.Shared.Return(buffer);
            }

            // Rewind so MVC model binding sees the identical bytes. Without this the
            // controller would receive an empty body — the mirror image of the bug
            // being fixed.
            if (body.CanSeek) body.Position = 0;

            return Convert.ToHexString(hash.GetHashAndReset());
        }

        // ─────────────────────────────────────────────────────────────
        //  Response capture
        // ─────────────────────────────────────────────────────────────

        internal readonly record struct CapturedResponse(int StatusCode, string? Body, bool Truncated);

        /// <summary>
        /// Runs the rest of the pipeline while teeing the response into a bounded
        /// buffer.
        ///
        /// A TEE, not a buffer-then-forward: the bytes still go straight to the
        /// client as they are written, so nothing about latency or streaming
        /// changes. Only the copy is bounded.
        /// </summary>
        private async Task<CapturedResponse> ExecuteAndCaptureAsync(HttpContext http)
        {
            var original = http.Response.Body;
            await using var capture = new CapturingStream(original, MaxResponseBytes);
            http.Response.Body = capture;

            try
            {
                await _next(http);
            }
            finally
            {
                http.Response.Body = original;
            }

            return new CapturedResponse(
                http.Response.StatusCode,
                capture.Truncated ? null : capture.GetText(),
                capture.Truncated);
        }

        /// <summary>Forwards every write and keeps a bounded copy.</summary>
        private sealed class CapturingStream : Stream
        {
            private readonly Stream _inner;
            private readonly MemoryStream _copy = new();
            private readonly int _max;

            public CapturingStream(Stream inner, int max)
            {
                _inner = inner;
                _max = max;
            }

            public bool Truncated { get; private set; }

            public string GetText() => Encoding.UTF8.GetString(_copy.ToArray());

            private void Copy(ReadOnlySpan<byte> data)
            {
                if (Truncated) return;
                if (_copy.Length + data.Length > _max)
                {
                    Truncated = true;
                    _copy.SetLength(0);
                    return;
                }
                _copy.Write(data);
            }

            public override void Write(byte[] buffer, int offset, int count)
            {
                Copy(new ReadOnlySpan<byte>(buffer, offset, count));
                _inner.Write(buffer, offset, count);
            }

            public override void Write(ReadOnlySpan<byte> buffer)
            {
                Copy(buffer);
                _inner.Write(buffer);
            }

            public override async ValueTask WriteAsync(
                ReadOnlyMemory<byte> buffer, CancellationToken cancellationToken = default)
            {
                Copy(buffer.Span);
                await _inner.WriteAsync(buffer, cancellationToken);
            }

            public override Task WriteAsync(
                byte[] buffer, int offset, int count, CancellationToken cancellationToken) =>
                WriteAsync(new ReadOnlyMemory<byte>(buffer, offset, count), cancellationToken).AsTask();

            public override void Flush() => _inner.Flush();
            public override Task FlushAsync(CancellationToken cancellationToken) =>
                _inner.FlushAsync(cancellationToken);

            public override bool CanRead => false;
            public override bool CanSeek => false;
            public override bool CanWrite => true;
            public override long Length => _inner.Length;

            public override long Position
            {
                get => _inner.Position;
                set => throw new NotSupportedException();
            }

            public override int Read(byte[] buffer, int offset, int count) =>
                throw new NotSupportedException();
            public override long Seek(long offset, SeekOrigin origin) =>
                throw new NotSupportedException();
            public override void SetLength(long value) => throw new NotSupportedException();

            protected override void Dispose(bool disposing)
            {
                if (disposing) _copy.Dispose();
                base.Dispose(disposing);
            }
        }

        // ─────────────────────────────────────────────────────────────
        //  Error envelope
        // ─────────────────────────────────────────────────────────────

        /// <summary>Must match the API's wire format, or a middleware-produced error
        /// would use different field names from every controller-produced one.</summary>
        internal static readonly JsonSerializerOptions JsonOptions = new()
        {
            PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower,
            DictionaryKeyPolicy = JsonNamingPolicy.SnakeCaseLower
        };

        internal static async Task WriteErrorAsync(
            HttpContext http, int status, string code, string message,
            bool retryable = false, int? retryAfterSeconds = null)
        {
            if (http.Response.HasStarted) return;

            http.Response.Clear();
            http.Response.StatusCode = status;
            http.Response.ContentType = "application/json; charset=utf-8";

            if (retryAfterSeconds is int seconds)
                http.Response.Headers["Retry-After"] = seconds.ToString(CultureInfo.InvariantCulture);

            var payload = JsonSerializer.Serialize(
                new { code, message, detail = message, errors = new { }, retryable }, JsonOptions);

            await http.Response.WriteAsync(payload, Encoding.UTF8, http.RequestAborted);
        }
    }
}
