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

            var options = IdempotencyOptions.From(http.RequestServices);

            // A SEPARATE scope, and therefore a separate DbContext and connection.
            //
            // Three things require it. The claim must COMMIT BEFORE the action runs,
            // or a concurrent request cannot see it — sharing the controller's
            // context would put the claim inside the controller's own transaction,
            // invisible until that transaction commits and gone if it rolls back.
            // The bookkeeping must not flush the controller's half-built entity
            // graph. And the completion write must still work after the action has
            // left the controller's change tracker in an unknown state.
            using var scope = http.RequestServices
                .GetRequiredService<IServiceScopeFactory>().CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<ApplicationDbContext>();

            var claim = await AcquireAsync(
                http, db, logger, options, accountId, key!, endpoint, requestHash);

            switch (claim.Kind)
            {
                case ClaimKind.Rejected:
                    return;                     // the refusal is already written

                case ClaimKind.Replay:
                    await ReplayAsync(http, logger, claim.Record!, endpoint);
                    return;
            }

            // We hold the claim. Exactly one caller reaches this line for a given
            // (account, key, endpoint) — the unique index decided that, not timing.
            CapturedResponse captured;
            try
            {
                captured = await ExecuteAndCaptureAsync(http);
            }
            catch
            {
                // RETRY POLICY, part 1: an action that threw leaves no completed
                // result, so the claim is released and a retry is allowed to try
                // again. Holding it would convert one transient failure into a
                // permanent refusal for that key.
                await ReleaseAsync(db, logger, claim.Record!, endpoint);
                throw;
            }

            // RETRY POLICY, part 2: only SUCCESSFUL results are pinned. Storing a
            // failure would tie the caller to it — a retry after a transient 500
            // would replay the 500 forever instead of being allowed to succeed.
            if (captured.StatusCode is < 200 or >= 300)
            {
                await ReleaseAsync(db, logger, claim.Record!, endpoint);
                return;
            }

            await CompleteAsync(db, logger, claim.Record!, endpoint, captured);
        }

        // ─────────────────────────────────────────────────────────────
        //  Claim protocol
        // ─────────────────────────────────────────────────────────────

        private enum ClaimKind
        {
            /// <summary>This request owns the claim and must execute the action.</summary>
            Owned,

            /// <summary>A completed record exists; replay it.</summary>
            Replay,

            /// <summary>A refusal has already been written to the response.</summary>
            Rejected
        }

        private readonly record struct ClaimOutcome(ClaimKind Kind, IdempotencyRecord? Record);

        /// <summary>
        /// Establishes who executes the action, BEFORE anyone does.
        ///
        /// WHAT WAS WRONG. The previous design ran the action first and recorded the
        /// result afterwards. Two requests carrying the same key that arrived while
        /// neither had finished both found "no record", both executed, and both
        /// created an order and decremented stock. The record then deduplicated
        /// nothing that mattered — it only helped the retry that arrived after the
        /// first had completed, which is the easy case.
        ///
        /// The claim row closes that window. It is INSERTED before the action runs,
        /// under the unique index on (AccountId, Key, Endpoint), so the database —
        /// not application timing — admits exactly one writer. The loser never
        /// reaches the action, so it cannot create a second order, a second stock
        /// decrement or a second PaymentIntent.
        ///
        /// The loser's options are deliberately ordered:
        ///
        ///  * DIFFERENT PAYLOAD → 409 immediately. It must never wait for, or reuse,
        ///    a response produced for a different request.
        ///  * COMPLETED → replay the stored response.
        ///  * ACTIVE CLAIM → wait a bounded time for the winner to finish, then
        ///    replay; if it does not finish in time, a typed retryable 409 with
        ///    Retry-After, never a guess.
        ///  * STALE CLAIM (the claiming process died) → reacquire atomically. The
        ///    claim token is a concurrency token, so of two instances that both judge
        ///    a claim stale, exactly one UPDATE matches and the other stands down.
        /// </summary>
        private static async Task<ClaimOutcome> AcquireAsync(
            HttpContext http,
            ApplicationDbContext db,
            ILogger logger,
            IdempotencyOptions options,
            string accountId,
            string key,
            string endpoint,
            string requestHash)
        {
            // Bounded: every iteration is caused by another instance winning a race,
            // so the loop cannot spin without someone making progress.
            for (var attempt = 0; attempt < 5; attempt++)
            {
                var existing = await db.IdempotencyRecords
                    .FirstOrDefaultAsync(r =>
                        r.AccountId == accountId &&
                        r.Key == key &&
                        r.Endpoint == endpoint,
                        http.RequestAborted);

                if (existing == null)
                {
                    var claimed = await TryInsertClaimAsync(
                        db, accountId, key, endpoint, requestHash, http.RequestAborted);

                    if (claimed != null) return new ClaimOutcome(ClaimKind.Owned, claimed);

                    continue;   // lost the insert race — re-read and re-decide
                }

                if (!string.Equals(existing.RequestHash, requestHash, StringComparison.Ordinal))
                {
                    // Checked FIRST, before completion and before waiting. Replaying
                    // a stored response here would report success for an order that
                    // was never created, and waiting would block on work that has
                    // nothing to do with this request.
                    logger.LogWarning(
                        "[IDEMPOTENCY] Key reused with a different payload on {Endpoint}.", endpoint);

                    await WriteErrorAsync(http, StatusCodes.Status409Conflict,
                        "IDEMPOTENCY_KEY_REUSED", "تم استخدام مفتاح العملية لطلب مختلف");

                    return new ClaimOutcome(ClaimKind.Rejected, null);
                }

                if (existing.Status == IdempotencyStatus.Completed)
                    return new ClaimOutcome(ClaimKind.Replay, existing);

                var age = DateTime.UtcNow - existing.ClaimedAt;

                if (age < options.ClaimLease)
                {
                    var settled = await WaitForCompletionAsync(
                        http, db, options, accountId, key, endpoint);

                    if (settled != null)
                        return new ClaimOutcome(ClaimKind.Replay, settled);

                    // Either the claim was released (the winner failed) or it is
                    // still running. Re-read once: a released claim means this
                    // request may now take it.
                    var recheck = await db.IdempotencyRecords.AsNoTracking()
                        .FirstOrDefaultAsync(r =>
                            r.AccountId == accountId && r.Key == key && r.Endpoint == endpoint,
                            http.RequestAborted);

                    if (recheck == null)
                    {
                        db.ChangeTracker.Clear();
                        continue;
                    }

                    logger.LogInformation(
                        "[IDEMPOTENCY] Concurrent request still in progress on {Endpoint}.", endpoint);

                    await WriteErrorAsync(http, StatusCodes.Status409Conflict,
                        "IDEMPOTENCY_REQUEST_IN_PROGRESS",
                        "العملية قيد التنفيذ حالياً، يرجى إعادة المحاولة",
                        retryable: true,
                        retryAfterSeconds: options.RetryAfterSeconds);

                    return new ClaimOutcome(ClaimKind.Rejected, null);
                }

                // Stale: the process that claimed it did not finish and its lease has
                // expired. Take it over under the concurrency token.
                var reacquired = await TryReacquireAsync(db, existing, requestHash, http.RequestAborted);
                if (reacquired != null)
                {
                    logger.LogWarning(
                        "[IDEMPOTENCY] Reacquired an abandoned claim on {Endpoint}.", endpoint);
                    return new ClaimOutcome(ClaimKind.Owned, reacquired);
                }

                db.ChangeTracker.Clear();
            }

            // Five consecutive lost races. Refusing is the honest answer: executing
            // anyway would be exactly the double-submit this exists to prevent.
            logger.LogWarning(
                "[IDEMPOTENCY] Could not settle the claim for {Endpoint}.", endpoint);

            await WriteErrorAsync(http, StatusCodes.Status409Conflict,
                "IDEMPOTENCY_REQUEST_IN_PROGRESS",
                "العملية قيد التنفيذ حالياً، يرجى إعادة المحاولة",
                retryable: true,
                retryAfterSeconds: options.RetryAfterSeconds);

            return new ClaimOutcome(ClaimKind.Rejected, null);
        }

        /// <summary>Inserts the claim, or returns null if another writer won.</summary>
        private static async Task<IdempotencyRecord?> TryInsertClaimAsync(
            ApplicationDbContext db,
            string accountId,
            string key,
            string endpoint,
            string requestHash,
            CancellationToken cancellationToken)
        {
            var record = new IdempotencyRecord
            {
                AccountId = accountId,
                Key = key,
                Endpoint = endpoint,
                RequestHash = requestHash,
                Status = IdempotencyStatus.InProgress,
                ClaimedAt = DateTime.UtcNow
            };

            db.IdempotencyRecords.Add(record);

            try
            {
                await db.SaveChangesAsync(cancellationToken);
                return record;
            }
            catch (Exception ex) when (ex is DbUpdateException or InvalidOperationException)
            {
                // The unique index rejected the second row. That rejection IS the
                // guarantee — it holds across instances and restarts, which no
                // in-process lock could promise.
                db.ChangeTracker.Clear();
                return null;
            }
        }

        /// <summary>
        /// Reacquires an expired claim with a single conditional UPDATE.
        ///
        /// <c>ClaimToken</c> is configured as a concurrency token, so EF puts the
        /// value that was read into the WHERE clause. Two instances that both decide
        /// the claim is stale therefore issue the same UPDATE against the same old
        /// token and exactly one affects a row; the other gets
        /// <c>DbUpdateConcurrencyException</c> and stands down.
        /// </summary>
        private static async Task<IdempotencyRecord?> TryReacquireAsync(
            ApplicationDbContext db,
            IdempotencyRecord existing,
            string requestHash,
            CancellationToken cancellationToken)
        {
            existing.ClaimToken = Guid.NewGuid().ToString("N");
            existing.ClaimedAt = DateTime.UtcNow;
            existing.Status = IdempotencyStatus.InProgress;
            existing.RequestHash = requestHash;
            existing.StatusCode = null;
            existing.ResponseBody = null;
            existing.ResponseTruncated = false;
            existing.CompletedAt = null;

            try
            {
                await db.SaveChangesAsync(cancellationToken);
                return existing;
            }
            catch (Exception ex) when (ex is DbUpdateConcurrencyException or DbUpdateException)
            {
                return null;
            }
        }

        /// <summary>
        /// Waits, for a bounded time, for the winner to finish — and returns the
        /// completed record if it does.
        ///
        /// Bounded on purpose. An unbounded wait would hand any caller a way to hold
        /// a request thread open indefinitely by claiming a key and never finishing.
        /// On timeout the caller gets a typed retryable refusal instead of a guess.
        /// </summary>
        private static async Task<IdempotencyRecord?> WaitForCompletionAsync(
            HttpContext http,
            ApplicationDbContext db,
            IdempotencyOptions options,
            string accountId,
            string key,
            string endpoint)
        {
            var deadline = DateTime.UtcNow + options.WaitTimeout;

            while (DateTime.UtcNow < deadline)
            {
                await Task.Delay(options.PollInterval, http.RequestAborted);

                var current = await db.IdempotencyRecords
                    .AsNoTracking()
                    .FirstOrDefaultAsync(r =>
                        r.AccountId == accountId && r.Key == key && r.Endpoint == endpoint,
                        http.RequestAborted);

                if (current == null) return null;                       // released
                if (current.Status == IdempotencyStatus.Completed) return current;
            }

            return null;
        }

        /// <summary>Pins the successful result to the key.</summary>
        private static async Task CompleteAsync(
            ApplicationDbContext db,
            ILogger logger,
            IdempotencyRecord record,
            string endpoint,
            CapturedResponse captured)
        {
            try
            {
                record.Status = IdempotencyStatus.Completed;
                record.StatusCode = captured.StatusCode;
                record.ResponseBody = captured.Truncated ? null : captured.Body;
                record.ResponseTruncated = captured.Truncated;
                record.CompletedAt = DateTime.UtcNow;
                record.ClaimToken = Guid.NewGuid().ToString("N");

                await db.SaveChangesAsync(CancellationToken.None);
            }
            catch (Exception ex)
            {
                // The action SUCCEEDED and the client already has the response. The
                // claim row is left as-is rather than deleted: leaving it means a
                // retry is refused as in-progress and later reacquired, which risks
                // one repeat; deleting it would guarantee one. Recorded loudly
                // because it needs to be visible, not silently absorbed.
                logger.LogError(ex,
                    "[IDEMPOTENCY] Could not record the completed result for {Endpoint}.", endpoint);
            }
        }

        /// <summary>Drops the claim so a retry may execute.</summary>
        private static async Task ReleaseAsync(
            ApplicationDbContext db,
            ILogger logger,
            IdempotencyRecord record,
            string endpoint)
        {
            try
            {
                db.IdempotencyRecords.Remove(record);
                await db.SaveChangesAsync(CancellationToken.None);
            }
            catch (Exception ex)
            {
                // Not fatal: the lease makes an unreleased claim recoverable rather
                // than permanent. Logged so it is visible rather than hidden.
                logger.LogWarning(ex,
                    "[IDEMPOTENCY] Could not release the claim for {Endpoint}; the lease will expire it.",
                    endpoint);
            }
        }

        // ─────────────────────────────────────────────────────────────
        //  Replay
        // ─────────────────────────────────────────────────────────────

        private static async Task ReplayAsync(
            HttpContext http,
            ILogger logger,
            IdempotencyRecord existing,
            string endpoint)
        {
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
