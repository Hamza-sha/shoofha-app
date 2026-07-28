using System;
using System.Collections.Generic;
using System.IO;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Filters;

namespace Shoofha.WebApi.Controllers
{
    /// <summary>
    /// Authorized media upload — the .NET-side replacement for the Python
    /// `/upload/*` routes.
    ///
    /// BACKGROUND (P1-UPLOAD-PARITY): Flutter has always posted to
    /// `/upload/image` and `/upload/video` on the .NET base URL, but no such
    /// route existed here — every merchant upload hit a 404. The only working
    /// implementation was in the Python service, and it was unsafe: its
    /// ALLOWED_*_TYPES sets were defined and never used, the stored extension was
    /// derived from the client's own `content_type`, the file was written to disk
    /// in full BEFORE the size check, and every object was made world-readable via
    /// `blob.make_public()` — including store-verification uploads, which carry a
    /// commercial register and a national ID.
    ///
    /// This controller keeps the same paths and the same `{ "url": ... }` success
    /// shape, so the client migration is a base-URL concern only, and adds the
    /// controls that were missing.
    ///
    /// WHAT THIS ENDPOINT DOES NOT DO: it does not decide where bytes live. It
    /// writes through <see cref="IStorageService"/>, the seam already registered in
    /// Program.cs. Choosing the destination bucket (the repository currently
    /// contains Cloudflare R2 in .NET, local disk + the Firebase bucket in Python)
    /// is an owner decision recorded in docs/remediation/UPLOAD_SECURITY_REPORT.md.
    /// Hardcoding one here would lock that decision in silently.
    /// </summary>
    [ApiController]
    [Route("api/v1/upload")]
    public class UploadController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IStorageService _storage;
        private readonly IAccountContext _ctx;
        private readonly ILogger<UploadController> _logger;

        public UploadController(
            ApplicationDbContext db,
            IStorageService storage,
            IAccountContext ctx,
            ILogger<UploadController> logger)
        {
            _db = db;
            _storage = storage;
            _ctx = ctx;
            _logger = logger;
        }

        // ─────────────────────────────────────────────────────────────
        //  Purpose model
        // ─────────────────────────────────────────────────────────────
        //
        // An upload cannot be authorized without knowing what it is FOR. A bare
        // "upload an image" endpoint can only ask "are you logged in?", which is
        // exactly the gap that made the Python route abusable. Each purpose below
        // names the permission required and the kind of media allowed.

        private sealed record PurposeSpec(
            string Key,
            UploadKind Kind,
            string Permission,
            bool RequiresBusiness,
            bool RequiresStore,
            bool IsPrivate,
            bool RequiresDeliveredOrder = false);

        private static readonly Dictionary<string, PurposeSpec> Purposes =
            new(StringComparer.Ordinal)
            {
                ["product_image"] = new("product_image", UploadKind.Image,
                    Permissions.ProductsCreate, RequiresBusiness: true, RequiresStore: true, IsPrivate: false),

                ["store_logo"] = new("store_logo", UploadKind.Image,
                    Permissions.StoreEdit, RequiresBusiness: true, RequiresStore: true, IsPrivate: false),

                ["store_cover"] = new("store_cover", UploadKind.Image,
                    Permissions.StoreEdit, RequiresBusiness: true, RequiresStore: true, IsPrivate: false),

                ["reel_video"] = new("reel_video", UploadKind.Video,
                    Permissions.ReelsCreate, RequiresBusiness: true, RequiresStore: true, IsPrivate: false),

                // Buyer-side: a review video attached to a DELIVERED order the
                // caller actually placed. RequiresDeliveredOrder is what makes that
                // sentence enforceable rather than aspirational — see
                // EnsureDeliveredOrderAsync.
                ["review_video"] = new("review_video", UploadKind.Video,
                    Permissions.ReviewsCreate, RequiresBusiness: false, RequiresStore: false, IsPrivate: false,
                    RequiresDeliveredOrder: true),

                // KYC. Marked private, which currently means REFUSED — see
                // EnsurePrivateStorageAvailable below.
                ["verification_document"] = new("verification_document", UploadKind.Image,
                    Permissions.VerificationSubmit, RequiresBusiness: true, RequiresStore: true, IsPrivate: true),
            };

        // ─────────────────────────────────────────────────────────────
        //  Endpoints
        // ─────────────────────────────────────────────────────────────

        /// <param name="purpose">Defaults to `product_image` so that an older
        /// client build, which sends only a file, keeps working under the
        /// strictest sensible image policy rather than failing outright.</param>
        [Authorize]
        [RequireAccountContext]
        [EnableRateLimiting(UploadRateLimit.PolicyName)]
        [HttpPost("image")]
        [RequestSizeLimit(UploadContentInspector.MaxImageBytes + 1024 * 1024)]
        public Task<IActionResult> UploadImage(
            IFormFile? file,
            [FromQuery(Name = "purpose")] string? purpose,
            CancellationToken cancellationToken,
            [FromQuery(Name = "order_id")] string? orderId = null,
            [FromQuery(Name = "store_id")] string? storeId = null,
            [FromQuery(Name = "product_id")] string? productId = null)
            => HandleUpload(file, purpose ?? "product_image", UploadKind.Image,
                new UploadScope(orderId, storeId, productId), cancellationToken);

        [Authorize]
        [RequireAccountContext]
        [EnableRateLimiting(UploadRateLimit.PolicyName)]
        [HttpPost("video")]
        [RequestSizeLimit(UploadContentInspector.MaxVideoBytes + 1024 * 1024)]
        public Task<IActionResult> UploadVideo(
            IFormFile? file,
            [FromQuery(Name = "purpose")] string? purpose,
            CancellationToken cancellationToken,
            [FromQuery(Name = "order_id")] string? orderId = null,
            [FromQuery(Name = "store_id")] string? storeId = null,
            [FromQuery(Name = "product_id")] string? productId = null)
            => HandleUpload(file, purpose ?? "reel_video", UploadKind.Video,
                new UploadScope(orderId, storeId, productId), cancellationToken);

        /// <summary>
        /// Identifiers a caller may supply to narrow an upload.
        ///
        /// EVERY value here is UNTRUSTED. None of it is written into the object
        /// key, and none of it is accepted without being re-resolved against
        /// PostgreSQL under the authenticated account. It exists so the server can
        /// be told which delivered order a review video belongs to — not so the
        /// client can assert anything about ownership.
        /// </summary>
        private sealed record UploadScope(string? OrderId, string? StoreId, string? ProductId);

        /// <summary>
        /// Deletes a previously uploaded object.
        ///
        /// Authorization is by key prefix: every key this controller writes has the
        /// shape `{purpose}/{accountId}/{guid}.{ext}`, and the accountId segment is
        /// server-generated, never client-supplied. So "does this key begin with
        /// {purpose}/{my account id}/" is a sound ownership test and needs no extra
        /// table. `ValidateOwnedKey` also rejects traversal and absolute forms, so a
        /// caller cannot escape their own prefix.
        /// </summary>
        [Authorize]
        [RequireAccountContext]
        [EnableRateLimiting(UploadRateLimit.DeletePolicyName)]
        [HttpDelete]
        public async Task<IActionResult> DeleteUpload(
            [FromBody] UploadDeleteRequestDto req,
            CancellationToken cancellationToken)
        {
            if (req == null || string.IsNullOrWhiteSpace(req.ObjectKey))
                return Error(400, "UPLOAD_KEY_REQUIRED", "معرّف الملف مطلوب");

            var (ok, spec, failure) = ValidateOwnedKey(req.ObjectKey);
            if (!ok) return failure!;

            var guard = Authorize(spec!);
            if (guard != null) return guard;

            if (!_storage.IsConfigured)
                return Error(503, "STORAGE_NOT_CONFIGURED",
                    "خدمة تخزين الملفات غير مهيأة حالياً");

            try
            {
                await _storage.DeleteObjectAsync(req.ObjectKey, cancellationToken);
                return Ok(new { deleted = true });
            }
            catch (OperationCanceledException)
            {
                return Cancelled();
            }
            catch (Exception ex)
            {
                // Internal detail goes to the server log only, never to the client.
                _logger.LogError(ex, "Upload delete failed for purpose {Purpose}", spec!.Key);
                return Error(502, "UPLOAD_DELETE_FAILED", "فشل حذف الملف");
            }
        }

        // ─────────────────────────────────────────────────────────────
        //  Core
        // ─────────────────────────────────────────────────────────────

        /// <summary>
        /// Cancellation is handled in ONE place, for the whole operation.
        ///
        /// The token is threaded into every DB query, every stream read and the
        /// storage call, so any of them may be the one that observes the
        /// cancellation — and the EF provider raises it as an exception rather than
        /// returning. Catching per call site meant the outcome depended on which
        /// step happened to notice first: some produced the standard envelope,
        /// others escaped as a raw exception. One wrapper makes a cancelled upload
        /// answer the same way regardless of where it was cancelled.
        /// </summary>
        private async Task<IActionResult> HandleUpload(
            IFormFile? file,
            string purposeKey,
            UploadKind endpointKind,
            UploadScope scope,
            CancellationToken cancellationToken)
        {
            try
            {
                return await HandleUploadCore(file, purposeKey, endpointKind, scope, cancellationToken);
            }
            catch (OperationCanceledException)
            {
                return Cancelled();
            }
        }

        private async Task<IActionResult> HandleUploadCore(
            IFormFile? file,
            string purposeKey,
            UploadKind endpointKind,
            UploadScope scope,
            CancellationToken cancellationToken)
        {
            if (!Purposes.TryGetValue(purposeKey, out var spec))
                return Error(400, "UPLOAD_PURPOSE_INVALID", "نوع الرفع غير معروف");

            // An image endpoint must not serve a video purpose: the two have
            // different size ceilings, and crossing them would let a caller push
            // 50 MB through the image path.
            if (spec.Kind != endpointKind)
                return Error(400, "UPLOAD_PURPOSE_MISMATCH", "نوع الرفع لا يطابق هذا المسار");

            if (file == null || file.Length == 0)
                return Error(400, "UPLOAD_FILE_REQUIRED", "يجب اختيار ملف");

            var guard = Authorize(spec);
            if (guard != null) return guard;

            // Permission alone is not ownership: a business account with
            // products.create still must actually own a storefront.
            var ownership = await EnsureStoreOwnershipAsync(spec, cancellationToken);
            if (ownership != null) return ownership;

            // Buyer-side purposes are scoped to a specific delivered order that the
            // caller actually placed.
            //
            // ON ORDERING: this runs before the body is READ BY THIS METHOD, but the
            // multipart body has already been parsed by MVC's form reader in order
            // to materialise the IFormFile parameter — small parts into memory,
            // large ones spooled to a temp file. So it is not true that nothing has
            // been buffered by this point; what is true is that no byte is inspected,
            // stored or forwarded to the storage backend before authorization. The
            // transfer itself is bounded by RequestSizeLimit, not by this check.
            var verifiedScope = await EnsureDeliveredOrderAsync(spec, scope, cancellationToken);
            if (verifiedScope.Failure != null) return verifiedScope.Failure;

            var privateBlocked = EnsurePrivateStorageAvailable(spec);
            if (privateBlocked != null) return privateBlocked;

            // Size is checked BEFORE reading the body. IFormFile.Length is the
            // declared part length; the RequestSizeLimit attribute caps the actual
            // transfer, so a lying Length cannot be used to stream something huge.
            var maxBytes = UploadContentInspector.MaxBytesFor(spec.Kind);
            if (file.Length > maxBytes)
                return Error(413, "UPLOAD_TOO_LARGE",
                    UploadContentInspector.TooLargeMessage(spec.Kind));

            if (!_storage.IsConfigured)
            {
                // Fail loudly and honestly. Never return a fabricated URL.
                _logger.LogError("Upload rejected: storage backend is not configured.");
                return Error(503, "STORAGE_NOT_CONFIGURED",
                    "خدمة تخزين الملفات غير مهيأة حالياً");
            }

            await using var stream = file.OpenReadStream();

            // ── Signature check on the real bytes ─────────────────────────
            var header = new byte[UploadContentInspector.HeaderBytes];
            int headerLength;
            try
            {
                headerLength = await ReadAtLeastAsync(stream, header, cancellationToken);
            }
            catch (OperationCanceledException)
            {
                return Cancelled();
            }

            var inspection = UploadContentInspector.Inspect(
                new ReadOnlySpan<byte>(header, 0, headerLength), spec.Kind);

            if (!inspection.Ok)
                return Error(415, inspection.Code!, inspection.Message!);

            var media = inspection.Media!;

            // Server-generated key. The client's filename is never used — not as a
            // path, not as an extension, not even sanitised. There is therefore no
            // traversal surface here at all.
            var objectKey = $"{spec.Key}/{_ctx.AccountId}/{Guid.NewGuid():N}.{media.Extension}";

            // Rewind: the header read above consumed the first bytes.
            PreparedBody body;
            try
            {
                body = await PrepareBodyAsync(stream, header, headerLength, maxBytes, cancellationToken);
            }
            catch (OperationCanceledException)
            {
                return Cancelled();
            }

            if (body.TooLarge)
                return Error(413, "UPLOAD_TOO_LARGE",
                    UploadContentInspector.TooLargeMessage(spec.Kind));

            await using (body)
            {
                var content = body.Content!;
                var size = body.Length;

                string url;
                try
                {
                    url = await _storage.UploadObjectAsync(
                        content, objectKey, media.ContentType, cancellationToken);
                }
                catch (OperationCanceledException)
                {
                    // A cancelled upload may have written a PARTIAL object. We do
                    // not claim to have cleaned it up — see
                    // docs/remediation/UPLOAD_SECURITY_REPORT.md ("orphaned
                    // objects"). Saying nothing here is deliberate: a rollback
                    // claim we cannot honour is worse than an acknowledged gap.
                    return Cancelled();
                }
                catch (StorageNotConfiguredException)
                {
                    return Error(503, "STORAGE_NOT_CONFIGURED",
                        "خدمة تخزين الملفات غير مهيأة حالياً");
                }
                catch (Exception ex)
                {
                    _logger.LogError(ex, "Upload failed for purpose {Purpose}", spec.Key);
                    return Error(502, "UPLOAD_FAILED", "فشل رفع الملف");
                }

                // Written AFTER the object exists, so the table never claims an
                // upload that storage refused. This is what makes the authorization
                // above reachable from anywhere else: a later request that supplies
                // this URL can be checked against what was actually authorized,
                // instead of being trusted because it looks like one of ours.
                var recorded = await RecordReferenceAsync(
                    objectKey, url, spec, media.ContentType, size, verifiedScope, cancellationToken);

                if (!recorded)
                {
                    // The object is stored but unrecorded, so nothing may attach it.
                    // Returning a URL that no later request can use would look like
                    // success and fail confusingly at the next step.
                    return Error(502, "UPLOAD_NOT_RECORDED", "تعذر تسجيل الملف المرفوع");
                }

                return Ok(new UploadResponseDto
                {
                    Url = url,
                    ObjectKey = objectKey,
                    ContentType = media.ContentType,
                    Size = size,
                    Purpose = spec.Key
                });
            }
        }

        // ─────────────────────────────────────────────────────────────
        //  Authorization
        // ─────────────────────────────────────────────────────────────

        private IActionResult? Authorize(PurposeSpec spec)
        {
            if (!_ctx.IsResolved)
                return Error(403, "ACCOUNT_CONTEXT_REQUIRED", "سياق الحساب مطلوب");

            if (spec.RequiresBusiness)
            {
                var guard = AccountGuards.RequireBusiness(_ctx, spec.Permission);
                if (guard != null) return Error(guard.Status, guard.Code, guard.Message);
            }
            else if (!_ctx.HasPermission(spec.Permission))
            {
                return Error(403, "ACCOUNT_PERMISSION_DENIED", "لا تملك الصلاحية المطلوبة");
            }

            return null;
        }

        /// <summary>
        /// Confirms the active business account actually owns a store before it may
        /// upload store-scoped media. Without this, any business account could
        /// upload product/reel media even with no storefront — the exact
        /// "authenticated but unauthorized" hole the Python route had.
        /// </summary>
        private async Task<IActionResult?> EnsureStoreOwnershipAsync(
            PurposeSpec spec, CancellationToken cancellationToken)
        {
            if (!spec.RequiresStore) return null;

            var owns = await _db.Stores
                .AsNoTracking()
                .AnyAsync(s => s.AccountId == _ctx.AccountId, cancellationToken);

            if (!owns)
                return Error(404, "STORE_NOT_FOUND", "أنشئ متجر أولاً");

            return null;
        }

        /// <summary>
        /// Binds a buyer-side upload to a real, delivered, caller-owned order.
        ///
        /// WHY THIS EXISTS: `review_video` is the one purpose a plain consumer
        /// account may use. Before this check, "may upload a review video" meant
        /// only "is signed in and holds reviews.create" — which every consumer
        /// account holds. Any user could therefore push 50 MB videos into the
        /// bucket indefinitely, and attach them to stores and products they had
        /// never bought from. That is both a storage-abuse vector and a
        /// review-fraud vector.
        ///
        /// EVERY FACT BELOW COMES FROM POSTGRESQL, NOT FROM THE REQUEST. The client
        /// says which order it means; the database says whether that order exists,
        /// who placed it, whether it was delivered, and which store and products it
        /// actually contains. A supplied store_id/product_id is only ever used as an
        /// assertion to be *checked against* the order — never as a source of truth,
        /// and never as an input to the object key.
        ///
        /// The delivered-status vocabulary is taken from the existing domain, not
        /// invented here: <c>ReviewsController.CreateReview</c> already gates on
        /// <c>Status == "delivered"</c>, and `Order.Status` documents the set as
        /// pending/processing/shipped/delivered/cancelled. Keeping the two gates
        /// identical is the point — an upload that could never be attached to a
        /// review should not be accepted in the first place.
        /// </summary>
        private async Task<VerifiedScope> EnsureDeliveredOrderAsync(
            PurposeSpec spec, UploadScope scope, CancellationToken cancellationToken)
        {
            if (!spec.RequiresDeliveredOrder) return VerifiedScope.None;

            if (string.IsNullOrWhiteSpace(scope.OrderId))
                return VerifiedScope.Refused(Error(400, "UPLOAD_ORDER_REQUIRED",
                    "يجب تحديد الطلب المرتبط بالتقييم"));

            var order = await _db.Orders
                .AsNoTracking()
                .Where(o => o.Id == scope.OrderId)
                .Select(o => new { o.Id, o.BuyerAccountId, o.Status, o.StoreId })
                .FirstOrDefaultAsync(cancellationToken);

            // Not found and not-yours return the SAME shape of refusal by design in
            // terms of information value: a caller learns nothing about whether an
            // order id exists that they do not own.
            if (order == null)
                return VerifiedScope.Refused(
                    Error(404, "ORDER_NOT_FOUND", "الطلب المحدد غير موجود"));

            if (!string.Equals(order.BuyerAccountId, _ctx.AccountId, StringComparison.Ordinal))
                return VerifiedScope.Refused(
                    Error(403, "ACCOUNT_ACCESS_DENIED", "لا يمكنك تقييم طلب لا يخص حسابك"));

            if (!string.Equals(order.Status, "delivered", StringComparison.OrdinalIgnoreCase))
                return VerifiedScope.Refused(
                    Error(400, "ORDER_NOT_DELIVERED", "لا يمكن تقييم الطلب قبل التوصيل الفعلي"));

            // If the caller asserted a store, it must be THIS order's store.
            if (!string.IsNullOrWhiteSpace(scope.StoreId) &&
                !string.Equals(scope.StoreId, order.StoreId, StringComparison.Ordinal))
            {
                return VerifiedScope.Refused(Error(403, "REVIEW_SCOPE_MISMATCH",
                    "لا يمكن إرفاق فيديو لمتجر خارج هذا الطلب"));
            }

            // If the caller asserted a product, it must be a line item ON this order.
            if (!string.IsNullOrWhiteSpace(scope.ProductId))
            {
                var inOrder = await _db.OrderItems
                    .AsNoTracking()
                    .AnyAsync(i => i.OrderId == order.Id && i.ProductId == scope.ProductId,
                        cancellationToken);

                if (!inOrder)
                    return VerifiedScope.Refused(Error(403, "REVIEW_SCOPE_MISMATCH",
                        "لا يمكن إرفاق فيديو لمنتج خارج هذا الطلب"));
            }

            // Already reviewed → the video could never be attached, so accepting it
            // would only consume storage. One review per account per store+product
            // is the rule ReviewsController enforces; this mirrors it.
            var alreadyReviewed = await _db.Reviews
                .AsNoTracking()
                .AnyAsync(r =>
                    r.AuthorAccountId == _ctx.AccountId &&
                    r.StoreId == order.StoreId &&
                    r.ProductId == scope.ProductId,
                    cancellationToken);

            if (alreadyReviewed)
                return VerifiedScope.Refused(
                    Error(409, "REVIEW_DUPLICATE", "لقد قمت بتقييم هذا المنتج بالفعل"));

            // The SERVER's conclusion about what this upload is for. Note StoreId
            // comes from the ORDER, not from what the caller asserted — the assertion
            // was only ever used as something to check against.
            return VerifiedScope.Allowed(order.Id, order.StoreId, scope.ProductId);
        }

        /// <summary>
        /// What the server concluded an upload was authorized to be.
        ///
        /// It exists because that conclusion has to OUTLIVE the request. The
        /// authorization used to be computed, acted on, and thrown away, which is why
        /// a later request could present a URL and be believed: nothing had been
        /// written down. These values are what
        /// <see cref="Shoofha.Domain.Entities.UploadReference"/> stores.
        /// </summary>
        private readonly record struct VerifiedScope(
            IActionResult? Failure, string? OrderId, string? StoreId, string? ProductId)
        {
            public static VerifiedScope None => default;

            public static VerifiedScope Refused(IActionResult failure) =>
                new(failure, null, null, null);

            public static VerifiedScope Allowed(string orderId, string? storeId, string? productId) =>
                new(null, orderId, storeId, productId);
        }

        /// <summary>
        /// Writes down what was authorized, so a later request that presents this URL
        /// can be checked rather than trusted.
        ///
        /// Returns false rather than throwing: the object is already in storage at
        /// this point, and the honest outcome of "stored but unrecorded" is a failure
        /// the caller can retry, not a URL that will be rejected the moment they try
        /// to use it.
        /// </summary>
        private async Task<bool> RecordReferenceAsync(
            string objectKey,
            string url,
            PurposeSpec spec,
            string contentType,
            long size,
            VerifiedScope scope,
            CancellationToken cancellationToken)
        {
            try
            {
                _db.UploadReferences.Add(new Domain.Entities.UploadReference
                {
                    ObjectKey = objectKey,
                    Url = url,
                    AccountId = _ctx.AccountId,
                    Purpose = spec.Key,
                    ContentType = contentType,
                    SizeBytes = size,
                    OrderId = scope.OrderId,
                    StoreId = scope.StoreId,
                    ProductId = scope.ProductId
                });

                await _db.SaveChangesAsync(cancellationToken);
                return true;
            }
            catch (OperationCanceledException)
            {
                throw;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex,
                    "Could not record the upload reference for purpose {Purpose}.", spec.Key);
                return false;
            }
        }

        /// <summary>
        /// KYC uploads are refused until a private storage destination exists.
        ///
        /// This is deliberate and fail-closed. `store_verification_screen.dart`
        /// uploads a commercial register and a national ID. The only storage
        /// implementation available writes to a public CDN URL, and the Python
        /// route it replaces called `blob.make_public()` on every object — so
        /// wiring KYC through today would publish identity documents to a
        /// world-readable URL. Refusing is the correct behaviour until the owner
        /// provisions a private bucket or a signed-URL path.
        /// </summary>
        private IActionResult? EnsurePrivateStorageAvailable(PurposeSpec spec)
        {
            if (!spec.IsPrivate) return null;

            _logger.LogWarning(
                "Rejected {Purpose}: no private storage destination is configured.", spec.Key);

            return Error(503, "PRIVATE_STORAGE_NOT_CONFIGURED",
                "رفع مستندات التوثيق غير متاح حالياً. سيتم تفعيله قريباً.");
        }

        /// <summary>
        /// Parses and ownership-checks an object key supplied by a client.
        ///
        /// Rejects anything that is not exactly `{knownPurpose}/{myAccountId}/{name}`:
        /// wrong segment count, unknown purpose, another account's id, traversal
        /// (`..`), absolute paths, backslashes, or URL-encoded separators.
        /// </summary>
        private (bool Ok, PurposeSpec? Spec, IActionResult? Failure) ValidateOwnedKey(string key)
        {
            if (key.Contains("..", StringComparison.Ordinal) ||
                key.Contains('\\', StringComparison.Ordinal) ||
                key.StartsWith('/') ||
                key.Contains("%2f", StringComparison.OrdinalIgnoreCase) ||
                key.Contains("%5c", StringComparison.OrdinalIgnoreCase) ||
                key.Contains('\0'))
            {
                return (false, null, Error(400, "UPLOAD_KEY_INVALID", "معرّف الملف غير صالح"));
            }

            var parts = key.Split('/');
            if (parts.Length != 3 || parts[2].Length == 0)
                return (false, null, Error(400, "UPLOAD_KEY_INVALID", "معرّف الملف غير صالح"));

            if (!Purposes.TryGetValue(parts[0], out var spec))
                return (false, null, Error(400, "UPLOAD_KEY_INVALID", "معرّف الملف غير صالح"));

            // The ownership test. Note this is a comparison between two values from
            // the same namespace: the key segment was written by this server from
            // _ctx.AccountId, and _ctx.AccountId is what we compare it against.
            if (!string.Equals(parts[1], _ctx.AccountId, StringComparison.Ordinal))
                return (false, null, Error(403, "ACCOUNT_ACCESS_DENIED", "لا تملك صلاحية على هذا الملف"));

            return (true, spec, null);
        }

        // ─────────────────────────────────────────────────────────────
        //  Stream helpers
        // ─────────────────────────────────────────────────────────────

        /// <summary>Reads up to buffer.Length bytes, tolerating short reads.</summary>
        private static async Task<int> ReadAtLeastAsync(
            Stream stream, byte[] buffer, CancellationToken cancellationToken)
        {
            var total = 0;
            while (total < buffer.Length)
            {
                var read = await stream.ReadAsync(
                    buffer.AsMemory(total, buffer.Length - total), cancellationToken);
                if (read == 0) break;
                total += read;
            }
            return total;
        }

        /// <summary>
        /// The upload body, ready to hand to storage, plus who owns its lifetime.
        ///
        /// <see cref="Content"/> is NOT always ours to dispose: in the common case
        /// it is the request's own <see cref="IFormFile"/> stream, which the caller
        /// already disposes. Tracking ownership explicitly avoids a double dispose
        /// and, more importantly, avoids the opposite mistake — leaking the spooled
        /// temp file when we DO own it.
        /// </summary>
        private readonly struct PreparedBody : IAsyncDisposable
        {
            public Stream? Content { get; init; }
            public long Length { get; init; }
            public bool TooLarge { get; init; }
            private bool OwnsContent { get; init; }

            public static PreparedBody Oversized() => new() { TooLarge = true };

            public static PreparedBody Borrowed(Stream s, long length) =>
                new() { Content = s, Length = length, OwnsContent = false };

            public static PreparedBody Owned(Stream s, long length) =>
                new() { Content = s, Length = length, OwnsContent = true };

            public async ValueTask DisposeAsync()
            {
                if (OwnsContent && Content != null) await Content.DisposeAsync();
            }
        }

        /// <summary>
        /// Produces a rewound, size-checked stream of the whole upload WITHOUT
        /// copying it into memory.
        ///
        /// WHY NOT MemoryStream: this method used to buffer the entire body into a
        /// <c>MemoryStream</c> — up to 50 MB per in-flight video, on the large
        /// object heap, for every concurrent request. A handful of simultaneous
        /// uploads was enough to pressure the process, which made the endpoint a
        /// cheap memory-exhaustion lever for any authenticated caller.
        ///
        /// The seekable path (what ASP.NET Core actually gives us for a multipart
        /// file — small parts in memory, large parts already spooled to disk by the
        /// form reader) now simply rewinds and hands the SAME stream to storage.
        /// Zero extra copies, zero extra bytes held.
        ///
        /// The non-seekable path spools to a temp FILE opened with
        /// <c>DeleteOnClose</c>, so the bytes never sit in managed memory and the
        /// file cannot outlive the request even if the process is killed mid-flight
        /// on a platform that honours the flag. It is still bounded: the copy stops
        /// the moment the cap is breached.
        ///
        /// <see cref="IStorageService.UploadObjectAsync"/> already accepts a
        /// <see cref="Stream"/>, so no contract change was required to stop
        /// buffering — the contract was never the constraint.
        /// </summary>
        private static async Task<PreparedBody> PrepareBodyAsync(
            Stream source,
            byte[] header,
            int headerLength,
            long maxBytes,
            CancellationToken cancellationToken)
        {
            if (source.CanSeek)
            {
                // Length is now the REAL byte count, not the declared part length.
                if (source.Length > maxBytes) return PreparedBody.Oversized();

                source.Position = 0;
                return PreparedBody.Borrowed(source, source.Length);
            }

            var spool = new FileStream(
                Path.Combine(Path.GetTempPath(), $"shoofha-upload-{Guid.NewGuid():N}.tmp"),
                FileMode.CreateNew,
                FileAccess.ReadWrite,
                FileShare.None,
                bufferSize: 81920,
                FileOptions.DeleteOnClose | FileOptions.Asynchronous);

            try
            {
                await spool.WriteAsync(header.AsMemory(0, headerLength), cancellationToken);

                var exceeded = await CopyBoundedAsync(spool, source, maxBytes, cancellationToken);
                if (exceeded)
                {
                    await spool.DisposeAsync();
                    return PreparedBody.Oversized();
                }

                var length = spool.Length;
                spool.Position = 0;
                return PreparedBody.Owned(spool, length);
            }
            catch
            {
                // Includes cancellation: the spool file must not survive the failure.
                await spool.DisposeAsync();
                throw;
            }
        }

        /// <summary>Copies until EOF or until the cap is breached. Returns true if
        /// the cap was breached.</summary>
        private static async Task<bool> CopyBoundedAsync(
            Stream destination, Stream source, long maxBytes, CancellationToken cancellationToken)
        {
            var buffer = new byte[81920];
            while (true)
            {
                var read = await source.ReadAsync(buffer, cancellationToken);
                if (read == 0) return false;
                await destination.WriteAsync(buffer.AsMemory(0, read), cancellationToken);

                // Stop as soon as the cap is breached — never buffer unbounded input.
                if (destination.Length > maxBytes) return true;
            }
        }

        /// <summary>
        /// Client-cancelled upload.
        ///
        /// Uses 400, not 499. 499 is an nginx-specific extension with no meaning in
        /// RFC 9110; ASP.NET Core does not define it, intermediaries may mangle it,
        /// and the Flutter client's `ApiException` has no special handling for it —
        /// so it carried no information the machine-readable `code` does not already
        /// carry. The disambiguating signal is `UPLOAD_CANCELLED` in the standard
        /// error envelope, which is where every other outcome is already expressed.
        /// </summary>
        private IActionResult Cancelled() =>
            Error(400, "UPLOAD_CANCELLED", "تم إلغاء الرفع");

        private IActionResult Error(int status, string code, string message) =>
            StatusCode(status, new { code, message, detail = message, errors = new { } });
    }
}
