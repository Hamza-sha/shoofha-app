using System;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;

namespace Shoofha.WebApi.Filters
{
    /// <summary>
    /// Request-level idempotency for state-changing endpoints.
    ///
    /// WHY THE PREVIOUS MECHANISM WAS NOT IDEMPOTENCY. The order path passed
    /// <c>IdempotencyKey = $"order_intent_{order.Id}"</c> to Stripe. That key is
    /// derived from a row created EARLIER IN THE SAME REQUEST, so the case
    /// idempotency exists for — the client retries because it never saw a response
    /// — produces a second Order with a second id, and therefore a second, DIFFERENT
    /// key. Stripe dutifully creates a second PaymentIntent. The mechanism
    /// deduplicated our own internal retries against one order and did nothing
    /// about the client-visible double-submit.
    ///
    /// Real idempotency has three properties that key lacked:
    ///
    ///  1. The key is chosen by the CLIENT and can be repeated across attempts.
    ///  2. It is checked BEFORE any state is created, not after.
    ///  3. It is PERSISTED, so it survives a restart and works across instances.
    ///
    /// The key is bound to BOTH the authenticated account and a hash of the request
    /// payload:
    ///
    ///  * bound to the account, so two accounts using the same key string do not
    ///    collide and one cannot read another's stored response by guessing a key;
    ///  * bound to the payload, so a client that reuses a key for a DIFFERENT order
    ///    is told (409) rather than silently handed the earlier order's response —
    ///    which would look like a success while the second order never existed.
    ///
    /// The header is OPTIONAL. Making it mandatory would break every already-
    /// released client, and this is a safety net, not a new contract requirement.
    /// </summary>
    public sealed class IdempotencyFilter : IAsyncActionFilter
    {
        public const string HeaderName = "Idempotency-Key";

        /// <summary>Keys longer than this are refused rather than truncated:
        /// truncation would silently merge two distinct keys into one.</summary>
        private const int MaxKeyLength = 255;

        private readonly ApplicationDbContext _db;
        private readonly IAccountContext _ctx;
        private readonly ILogger<IdempotencyFilter> _logger;

        public IdempotencyFilter(
            ApplicationDbContext db, IAccountContext ctx, ILogger<IdempotencyFilter> logger)
        {
            _db = db;
            _ctx = ctx;
            _logger = logger;
        }

        public async Task OnActionExecutionAsync(
            ActionExecutingContext context, ActionExecutionDelegate next)
        {
            var http = context.HttpContext;

            if (!http.Request.Headers.TryGetValue(HeaderName, out var headerValues))
            {
                await next();
                return;
            }

            var key = headerValues.FirstOrDefault();
            if (string.IsNullOrWhiteSpace(key))
            {
                await next();
                return;
            }

            if (key.Length > MaxKeyLength)
            {
                context.Result = Error(400, "IDEMPOTENCY_KEY_INVALID", "مفتاح العملية غير صالح");
                return;
            }

            // An unresolved account cannot own a key. Let the endpoint's own
            // authorization produce the refusal rather than inventing one here.
            if (!_ctx.IsResolved || string.IsNullOrEmpty(_ctx.AccountId))
            {
                await next();
                return;
            }

            var endpoint = $"{http.Request.Method} {http.Request.Path}";
            var requestHash = await ComputeRequestHashAsync(http);

            var existing = await _db.IdempotencyRecords
                .AsNoTracking()
                .FirstOrDefaultAsync(r =>
                    r.AccountId == _ctx.AccountId &&
                    r.Key == key &&
                    r.Endpoint == endpoint,
                    http.RequestAborted);

            if (existing != null)
            {
                if (!string.Equals(existing.RequestHash, requestHash, StringComparison.Ordinal))
                {
                    // Same key, different request. Replaying the stored response
                    // here would report success for an order that was never
                    // created — a fake success, which is worse than a clear error.
                    _logger.LogWarning(
                        "[IDEMPOTENCY] Key reused with a different payload on {Endpoint}.", endpoint);

                    context.Result = Error(409, "IDEMPOTENCY_KEY_REUSED",
                        "تم استخدام مفتاح العملية لطلب مختلف");
                    return;
                }

                // Same key, same request: replay the original response verbatim so a
                // retry is indistinguishable from the first call.
                _logger.LogInformation("[IDEMPOTENCY] Replaying stored response for {Endpoint}.", endpoint);

                context.Result = new ContentResult
                {
                    StatusCode = existing.StatusCode,
                    ContentType = "application/json; charset=utf-8",
                    Content = existing.ResponseBody
                };
                return;
            }

            var executed = await next();

            // Only SUCCESSFUL results are recorded. Storing a failure would pin the
            // caller to it: a retry after a transient 500 would replay the 500
            // forever instead of being allowed to succeed.
            if (executed.Exception != null) return;

            var (status, body) = Describe(executed.Result);
            if (status is < 200 or >= 300) return;

            try
            {
                _db.IdempotencyRecords.Add(new IdempotencyRecord
                {
                    AccountId = _ctx.AccountId,
                    Key = key,
                    Endpoint = endpoint,
                    RequestHash = requestHash,
                    StatusCode = status,
                    ResponseBody = body
                });

                await _db.SaveChangesAsync(http.RequestAborted);
            }
            catch (Exception ex) when (ex is DbUpdateException or InvalidOperationException)
            {
                // Lost a race with a concurrent identical request. The unique index
                // on (AccountId, Key, Endpoint) rejected the second row — the work
                // is already done and recorded, so this is not an error.
                foreach (var entry in _db.ChangeTracker.Entries<IdempotencyRecord>().ToList())
                    entry.State = EntityState.Detached;
            }
        }

        /// <summary>
        /// Hashes the raw request body together with the query string.
        ///
        /// The BODY IS NOT STORED, only its SHA-256. The body carries delivery
        /// addresses and order contents; keeping it would make this table a second,
        /// longer-lived copy of that personal data. A hash answers the only question
        /// asked of it — "is this the same request?" — without retaining what the
        /// request said.
        /// </summary>
        private static async Task<string> ComputeRequestHashAsync(HttpContext http)
        {
            // Rewindable: the model binder has already consumed the body by the time
            // an action filter runs, so without buffering there is nothing left to read.
            http.Request.EnableBuffering();
            http.Request.Body.Position = 0;

            using var reader = new StreamReader(
                http.Request.Body, Encoding.UTF8, leaveOpen: true);
            var body = await reader.ReadToEndAsync();

            http.Request.Body.Position = 0;

            var material = $"{http.Request.QueryString}\n{body}";
            return Convert.ToHexString(
                SHA256.HashData(Encoding.UTF8.GetBytes(material)));
        }

        private static (int Status, string Body) Describe(IActionResult? result) => result switch
        {
            ObjectResult o => (o.StatusCode ?? 200, JsonSerializer.Serialize(o.Value, JsonOptions)),
            StatusCodeResult s => (s.StatusCode, ""),
            _ => (0, "")
        };

        /// <summary>Must match the API's wire format, or a replayed response would
        /// use different field names from the original.</summary>
        private static readonly JsonSerializerOptions JsonOptions = new()
        {
            PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower,
            DictionaryKeyPolicy = JsonNamingPolicy.SnakeCaseLower
        };

        private static IActionResult Error(int status, string code, string message) =>
            new ObjectResult(new { code, message, detail = message, errors = new { } })
            {
                StatusCode = status
            };
    }

    /// <summary>Applies <see cref="IdempotencyFilter"/> to an action.</summary>
    [AttributeUsage(AttributeTargets.Method | AttributeTargets.Class)]
    public sealed class IdempotentAttribute : TypeFilterAttribute
    {
        public IdempotentAttribute() : base(typeof(IdempotencyFilter)) { }
    }
}
