# Upload security report (P1-UPLOAD-PARITY)

* **Date:** 2026-07-26
* **Status:** endpoint implemented and tested · **storage destination awaiting owner**
* **Related:** `docs/remediation/PHASE_2_BASELINE_VERIFICATION.md` §5 F-1/F-2

---

## 1. What was broken

### 1.1 The endpoint did not exist

`lib/core/api/upload_api.dart` posted to `/upload/image` and `/upload/video` on
`ApiClient.baseUrl` — the **.NET** API. Searching every `.cs` file under
`shoofha-dotnet/` for an upload route returns **no match**.

`IStorageService` *was* registered (`Program.cs:68`) and *was* injected into
`StoresController` (`:24,:30`) — but `UploadFileAsync` and `DeleteFileAsync` were
**never called anywhere**. Wired and dead.

Every real upload therefore hit a 404:

| Call site | Purpose |
| --- | --- |
| `add_product_screen.dart:141` | product image |
| `add_reel_screen.dart:101` | reel video |
| `orders_list_screen.dart:679` | order review video |
| `store_verification_screen.dart:126,127` | **commercial register + national ID** |

### 1.2 The only working implementation (Python) was unsafe

`backend/app/api/routes/upload.py`:

| Defect | Detail |
| --- | --- |
| **No MIME allowlist at all** | `ALLOWED_IMAGE_TYPES` (line 14) and `ALLOWED_VIDEO_TYPES` (line 15) were defined and **never referenced** |
| **Client-controlled type** | extension derived from `file.content_type` via `mimetypes.guess_extension` (40, 107) |
| **Unknown → image** | `ext = "jpg"` / `"mp4"` fallback (44, 111) stored arbitrary content as media |
| **Disk write before size check** | full file written (56-57, 123-124) *then* size checked (62-66, 129-133) |
| **Everything world-readable** | `blob.make_public()` (74, 180) |
| **KYC published** | national ID + commercial register became public objects |
| **No ownership check** | any authenticated user could upload for any store |
| **Internal errors leaked** | `detail=f"...{str(e)}"` (86, 172, 192) |

---

## 2. What was implemented

`shoofha-dotnet/WebApi/Controllers/UploadController.cs` +
`Infrastructure/Services/UploadContentInspector.cs`.

Same paths and same `{ "url": ... }` success shape, so the client contract is
preserved.

### 2.1 Purpose-scoped authorization

An upload cannot be authorized without knowing what it is for. A purpose-less
endpoint can only ask "is anyone logged in?" — exactly the Python gap.

| Purpose | Kind | Permission | Business? | Store? | Private? |
| --- | --- | --- | --- | --- | --- |
| `product_image` | image | `products.create` | yes | yes | no |
| `store_logo` | image | `store.edit` | yes | yes | no |
| `store_cover` | image | `store.edit` | yes | yes | no |
| `reel_video` | video | `reels.create` | yes | yes | no |
| `review_video` | video | `reviews.create` | no | no | no |
| `verification_document` | image | `verification.submit` | yes | yes | **yes → refused** |

Ownership is checked separately from permission: a business account holding
`products.create` must **also** actually own a storefront
(`EnsureStoreOwnershipAsync`).

### 2.2 Controls

| Requirement | Implementation |
| --- | --- |
| Authenticated only | `[Authorize]` + `[RequireAccountContext]` |
| Server-side ownership | account/store checks above |
| MIME allowlist | jpeg/png/webp; mp4/quicktime/webm. **Positive** allowlist |
| Magic-byte validation | `UploadContentInspector` decides from bytes, never from the declared type or filename |
| Size limits | image 8 MB, video 50 MB — checked before the controller reads the body and again while copying. **CORRECTED 2026-07-27:** this row, and a code comment saying the order check ran "before a single byte is read", were both overstated. MVC's form reader has already parsed the multipart body to materialise the `IFormFile` — small parts in memory, large ones spooled to a temp file — before the action runs at all. What is true is that no byte is inspected, stored or forwarded to storage before authorization, and that the transfer itself is bounded by `RequestSizeLimit`, not by these checks |
| Safe object names | `{purpose}/{accountId}/{guid}.{ext}`, fully server-generated |
| No user-controlled paths | client filename is never used — not as a path, an extension, or even sanitised |
| SVG rejected | explicitly, including `<?xml`, DOCTYPE, comment and **UTF-8 BOM** prefixed forms |
| Executables rejected | PE (`MZ`), ELF, shebang, zip-family (`PK`, catches `.apk`/`.jar`), `<script`, `<?php` |
| Timeout/cancellation | **CORRECTED 2026-07-27.** "`CancellationToken` throughout" was **not true** when written: `EnsureStoreOwnershipAsync` ignored it, and cancellation was caught per call site so the outcome depended on which step noticed first. It is now threaded through every DB query, stream read and storage call, and handled once for the whole operation. **499 has been replaced by 400 + `UPLOAD_CANCELLED`** — 499 is an nginx extension with no RFC meaning, undefined in ASP.NET Core, and the Flutter client never treated it specially |
| Body handling | **Streamed, not buffered.** The seekable request stream is handed to storage directly (zero copies); a non-seekable body spools to a `DeleteOnClose` temp file. It previously buffered the whole body — up to 50 MB per in-flight video — into a `MemoryStream` |
| Rate limiting | Dedicated `upload` policy: 20 requests/min per **authenticated user identity** (`ClaimTypes.NameIdentifier`), **plus** a concurrency limiter of 3 in flight, **plus** a separate `upload-delete` policy of 30/min. **CORRECTED 2026-07-27:** this row previously said "per account". It was partitioned on `User.Identity.Name` — the display name — so two users who chose the same name shared one bucket, and the fallback when that claim was absent was a single shared constant. It is not per *account*: the limiter runs before MVC, where the only account identifier available is an unvalidated client header |
| Typed responses | `UploadResponseDto` |
| No secrets in logs | failures log a category and the purpose only |
| No public arbitrary upload | every path requires auth + permission + ownership |
| Ownership on delete | key prefix check + traversal rejection, **plus** a dedicated `upload-delete` rate-limit policy added 2026-07-27 (it previously inherited only the global 100/min budget while each call costs a storage round trip). **CORRECTED 2026-07-27:** this row previously said "delete/replace". **There is no replace endpoint.** Only `DELETE /api/v1/upload` exists; a replacement is a client-side delete followed by a new upload |
| Never fabricate a URL | storage failure → 502, no DTO, no URL |

### 2.3 Two deliberate security decisions

**KYC uploads fail closed.** `verification_document` returns 503
`PRIVATE_STORAGE_NOT_CONFIGURED`. The files are a commercial register and a
national ID; the only configured destination is public, and the Python route it
replaces called `make_public()` on every object. Publishing identity documents is
not an acceptable failure mode, so the flow stays closed until the owner
provisions private storage. The merchant sees an Arabic explanation — never a
fake success.

**Delete authorization is by key prefix, not a new table.** Every key is
`{purpose}/{accountId}/{guid}.{ext}` and the `accountId` segment is
server-written. So "does this key begin with `{purpose}/{my account id}/`" is a
sound ownership test between values from the *same* namespace. `ValidateOwnedKey`
additionally rejects `..`, backslashes, leading `/`, `%2f`/`%5c`, NUL, wrong
segment counts and unknown purposes. This avoids an EF migration, which this
environment cannot run (no PostgreSQL).

---

## 3. Storage destination — OWNER DECISION REQUIRED

The repository contains **three** candidate destinations, and the Phase 2 brief
names a fourth expectation:

| Candidate | Evidence | Notes |
| --- | --- | --- |
| **Cloudflare R2** | `CloudflareR2StorageService.cs`, the only .NET implementation; `CloudflareR2:PublicUrl` default `https://cdn.shoofha.com` | The .NET-registered default |
| **Local disk** | Python `settings.upload_dir`, returns `/uploads/{name}` | Not viable for production |
| **Firebase Storage** | Python `storage_mode == "firebase"` → `products/`, `reels/` | Needs the service-account key pending rotation |
| **`shoofha-d4705.firebasestorage.app`** | named in the Phase 2 brief | conflicts with the R2 evidence |

**This was not silently resolved.** `UploadController` writes through the
existing `IStorageService` seam, extended with key-explicit
`UploadObjectAsync` / `DeleteObjectAsync` / `PublicUrlFor`. Switching
destination is a DI registration plus configuration — no controller change.

Hardcoding `firebasestorage.app` would have (a) contradicted the only working
.NET implementation, and (b) required the service-account credential that is
pending rotation.

- [ ] **R2** (matches existing .NET code; needs `CloudflareR2:*` config)
- [ ] **Firebase Storage** (matches the brief; needs a rotated service-account key **and** an `IStorageService` implementation)
- [ ] Something else

**Additionally required regardless of choice:** a **private** bucket/prefix for
KYC and chat attachments.

---

## 4. Tests — 43, all passing

`shoofha-dotnet.Tests/UploadSecurityTests.cs` (+ `UploadContentInspectorTests`).

| Requirement from the brief | Test |
| --- | --- |
| valid upload | `Valid_product_image_upload_succeeds_and_key_is_account_scoped` |
| unauthenticated upload | `Unresolved_account_context_is_denied` |
| wrong-store upload | `Business_account_without_a_store_cannot_upload_store_media` |
| MIME spoofing | `Detected_content_type_wins_over_the_declared_one`, `Svg_disguised_as_png_is_rejected` |
| SVG rejection | `Svg_disguised_as_png_is_rejected`, `Svg_with_xml_declaration_or_bom_is_still_rejected` |
| oversized image | `Oversized_image_is_rejected_before_any_upload` |
| oversized video | `Oversized_video_is_rejected` |
| invalid bytes | `Arbitrary_invalid_bytes_are_rejected_not_defaulted_to_jpg` |
| path traversal | `Traversal_and_malformed_keys_are_rejected` (8 cases) |
| cross-account delete | `Cannot_delete_another_accounts_object` |
| delete authorization | `Owner_can_delete_their_own_object`, `Delete_requires_a_key` |
| **failure never fabricates a URL** | `Storage_exception_surfaces_as_failure_not_a_fake_url`, `Unconfigured_storage_fails_closed_and_returns_no_url`. **CORRECTED 2026-07-27:** this row was previously labelled "rollback on persistence failure". These tests prove no URL is invented on failure — they do **not** prove any rollback or cleanup, and none happens. A failure or cancellation partway through a storage write can leave an orphaned or partial object. See §6 |

Plus: at-the-limit boundary, cross-kind confusion both ways, empty/missing file,
personal account, viewer role, unknown purpose, purpose/endpoint mismatch, KYC
containment, HTML/PE/zip rejection, GIF exclusion, RIFF-that-is-not-WEBP, ISO
container with unknown brand, QuickTime brand mapping, WebM, truncated input,
and that the size message matches the enforced limit.

---

## 5. Flutter migration

`purpose` is a **required** named argument, so a new call site cannot silently
inherit the wrong permission and ownership rule. All four call sites updated.

Extension-derived MIME is retained **only as a multipart hint** and documented as
such — the server re-derives the real type, so a spoofed value cannot influence
what is stored.

Direct Firebase client uploads stay disabled:
`FeatureGates.directFirebaseUploadsEnabled` is untouched and `storage.rules`
still denies those writes.

---

## 6. Residual risk

| Risk | Status |
| --- | --- |
| Storage destination undecided | **OWNER** — endpoint is destination-agnostic |
| KYC upload unavailable | **Intentional.** Fail-closed; owner must provision private storage |
| Orphaned objects if the client abandons after upload | Known and **not cleaned up**. The flow is upload-then-persist; `UploadApi.delete` exists but is a client action, so an abandoned or cancelled upload can leave an object with nothing referencing it. **There is no server-side rollback and no sweeper.** Stated plainly because an earlier version of this report implied rollback existed |
| No virus/malware scanning | Out of scope; format validation is not content scanning |
| **EXIF / GPS not stripped — RELEASE GATE B11** | **Images are stored byte-for-byte**, so a photo's embedded GPS coordinates, capture timestamp and device identifiers are published with it on a public CDN URL. A merchant photographing stock at home publishes their home location. Server-side re-encode is **not implemented** in this pass. **Upload must not be described as production-ready while this is open.** |
| Python `/upload/*` still exists | Should be removed once Flutter is confirmed on .NET, per the CLAUDE.md AI-only boundary |
| Rate limiting | **RESOLVED 2026-07-27.** Dedicated `upload` policy (20/min per authenticated user identity) plus a concurrency limiter (3 in flight per authenticated user identity). The Python route bounded only request rate; the concurrency bound is new and is what actually caps simultaneous resource use |
| Review-video authorization | **RESOLVED 2026-07-27, IN TWO PARTS.** Part one: `review_video` required neither business nor store ownership and was tied to no order, so any consumer account could upload unlimited videos against stores it had never bought from — now bound to a delivered, caller-owned order verified in the database. Part two (**this was still open when part one was called resolved**): nothing connected that check to `Review.VideoUrl`, which was stored verbatim from the request body, so a caller could bypass the upload endpoint entirely and post an arbitrary external URL, or replay another account's. Successful uploads are now recorded in `UploadReferences`, and both the create **and update** review paths accept only a URL that resolves there, belongs to the active account, carries purpose `review_video`, and matches the review's order/store/product scope |
