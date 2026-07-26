# Candidate app — Group B QA checklist

* **Date:** 2026-07-26
* **Branch:** `phase2/identity-api-parity-release-readiness`
* **Purpose:** manual verification for internal/local QA. **No build has been released.**

---

## 0. Before you start

| Requirement | Value |
| --- | --- |
| .NET API | must be running on port `8080` |
| Physical Android device | `flutter run -d <device> --dart-define=API_BASE=http://192.168.1.137:8080/api/v1` |
| Emulator (Android) | default `10.0.2.2:8080`, no dart-define needed |
| iOS / desktop | default `localhost:8080` |
| Card payments | expected to be **unavailable** — that is a PASS, not a bug |
| Chat / messages | expected to show an Arabic unavailable state — a PASS |
| Store verification upload | expected to be **refused** with an Arabic message — a PASS |

Automated suites that must be green first:

```bash
flutter analyze && flutter test && flutter test test/security/
```

---

## 1. B-1 — Guest start creates no anonymous identity

| # | Step | Expected | ✓ |
| --- | --- | --- | --- |
| 1.1 | Uninstall, then install fresh. Cold start | App opens to welcome/home without sign-in | ☐ |
| 1.2 | Firebase Console → Authentication → Users | **No new Anonymous user appears** | ☐ |
| 1.3 | Browse products/stores as guest | Works without any identity | ☐ |
| 1.4 | Check logs | No `signInAnonymously`; no anonymous UID | ☐ |

## 2. B-3 — Legacy anonymous session cleanup

> Requires a device carrying an anonymous session from a **pre-Phase-1** build.
> **Upgrade in place — do not uninstall**, or the test is void.

| # | Step | Expected | ✓ |
| --- | --- | --- | --- |
| 2.1 | Old build installed, anonymous user confirmed in Console | Anonymous row exists | ☐ |
| 2.2 | Install candidate over it; cold start | Log: `[auth] cleared a legacy anonymous Firebase session` | ☐ |
| 2.3 | Startup timing | No hang; cleanup never blocks startup | ☐ |
| 2.4 | After cleanup | `currentUser` is null; no new anonymous session created | ☐ |
| 2.5 | Repeat with an **email/password** session | Session **preserved** | ☐ |
| 2.6 | Repeat with a **Google** session | Session **preserved** | ☐ |
| 2.7 | Repeat with a **phone** session | Session **preserved** | ☐ |
| 2.8 | Airplane mode, cold start | App starts; cleanup failure is logged, never a fake success | ☐ |

> **If 2.5–2.7 fail, stop and report.** Cleanup must only sign out anonymous users.

## 3. B-2 — Real authentication

| # | Step | Expected | ✓ |
| --- | --- | --- | --- |
| 3.1 | Email/password signup | Account created; OTP screen appears | ☐ |
| 3.2 | Console after signup | **No new Firebase email/password user** (mirroring removed) | ☐ |
| 3.3 | OTP verify | Tokens persisted only after verification | ☐ |
| 3.4 | Email/password login | Succeeds | ☐ |
| 3.5 | Wrong password | Arabic error; no crash; no partial login | ☐ |
| 3.6 | Google sign-in | Succeeds; Firebase Google user exists | ☐ |
| 3.7 | Phone OTP send + verify | Succeeds; Firebase phone user exists | ☐ |
| 3.8 | Logout, then relaunch | Session cleared; back to guest | ☐ |
| 3.9 | Log inspection | **No password, token, OTP code or UID in any log line** | ☐ |

## 4. B-4 — Public flows

| # | Step | Expected | ✓ |
| --- | --- | --- | --- |
| 4.1 | Home feed | Loads | ☐ |
| 4.2 | Search | Returns results | ☐ |
| 4.3 | Product details | Loads | ☐ |
| 4.4 | Add to cart / update qty / remove | Works | ☐ |
| 4.5 | Favourites / saved | Works | ☐ |
| 4.6 | Store profile | Loads | ☐ |
| 4.7 | Reels | Play | ☐ |
| 4.8 | Offline, then reconnect | Arabic offline state; recovers | ☐ |

## 5. B-5 / B-6 — COD checkout and order IDs

| # | Step | Expected | ✓ |
| --- | --- | --- | --- |
| 5.1 | Cart → checkout, fill address | Form validates in Arabic | ☐ |
| 5.2 | Select **الدفع عند الاستلام** | Selectable | ☐ |
| 5.3 | Place order | **Succeeds** | ☐ |
| 5.4 | Order id on success screen | A **backend** id. **No** `SH-<timestamp>`, no random client id | ☐ |
| 5.5 | Same id in order history | Matches | ☐ |
| 5.6 | Total | Matches server calculation incl. delivery fee | ☐ |
| 5.7 | Stock after order | Decremented | ☐ |
| 5.8 | Multi-store cart | One order per store, all backend ids | ☐ |
| 5.9 | Kill network mid-submit | Arabic error; **no fake success**; no phantom order | ☐ |

## 6. B-8 — Card payment remains unavailable

| # | Step | Expected | ✓ |
| --- | --- | --- | --- |
| 6.1 | Checkout payment options | Visa/MasterCard visibly **unavailable** | ☐ |
| 6.2 | Tap it | **Not selectable** | ☐ |
| 6.3 | Network inspector | **No request issued** | ☐ |
| 6.4 | Logs at startup | `[payments] Stripe not initialized: electronic payments are disabled` | ☐ |
| 6.5 | No spinner-then-success anywhere in this flow | Confirmed | ☐ |

## 7. B-7 — Messages show a clear Arabic unavailable state

| # | Step | Expected | ✓ |
| --- | --- | --- | --- |
| 7.1 | Open Messages | `المحادثات غير متاحة حالياً. نعمل على تفعيلها قريباً.` | ☐ |
| 7.2 | Not an infinite spinner | Loading resolves immediately | ☐ |
| 7.3 | Not an empty conversation list pretending success | Confirmed | ☐ |
| 7.4 | No raw `permission-denied` / stack trace | Confirmed | ☐ |
| 7.5 | Network inspector | **No Firestore request issued** | ☐ |

## 8. B-9 — No fake success after an API failure

| # | Step | Expected | ✓ |
| --- | --- | --- | --- |
| 8.1 | Stop the API, retry each write action | Arabic error each time | ☐ |
| 8.2 | No spinner resolving into success | Confirmed | ☐ |
| 8.3 | No localization **key** shown (e.g. `store_not_verified`) | Arabic sentence only | ☐ |
| 8.4 | No raw `Exception:` / `ApiException(500)` text | Confirmed | ☐ |
| 8.5 | Expired/invalid token | Auto logout → welcome, Arabic message | ☐ |

## 9. B-10 — Images render

| # | Step | Expected | ✓ |
| --- | --- | --- | --- |
| 9.1 | Store logos/covers | Render | ☐ |
| 9.2 | Product images | Render | ☐ |
| 9.3 | Reel thumbnails/video | Render | ☐ |
| 9.4 | Avatars | Render (or a clean placeholder) | ☐ |
| 9.5 | Legacy relative `/uploads/...` URLs | Still resolve via `UploadApi.fullUrl` | ☐ |

## 10. Uploads (new .NET endpoint)

| # | Step | Expected | ✓ |
| --- | --- | --- | --- |
| 10.1 | Merchant → add product with an image | Uploads; URL persisted; image renders | ☐ |
| 10.2 | Merchant → add reel with a video | Uploads; reel plays | ☐ |
| 10.3 | Order review with a video | Uploads | ☐ |
| 10.4 | Try uploading a **`.svg` renamed to `.png`** | **Rejected**, Arabic message about JPEG/PNG/WEBP | ☐ |
| 10.5 | Try an image **> 8 MB** | Rejected with an Arabic size message | ☐ |
| 10.6 | Try a video **> 50 MB** | Rejected | ☐ |
| 10.7 | **Store verification** (commercial register + national ID) | **Refused** with an Arabic message — KYC is fail-closed by design | ☐ |
| 10.8 | Personal (non-business) account attempts a product image | Rejected | ☐ |
| 10.9 | Storage not configured | 503 with Arabic message, **no fake URL** | ☐ |

> 10.1–10.3 require a configured storage destination. If none is configured yet,
> 10.9 is the expected outcome for all of them — see
> `docs/remediation/UPLOAD_SECURITY_REPORT.md` §3.

## 11. Accessibility / RTL / theming regression

| # | Step | Expected | ✓ |
| --- | --- | --- | --- |
| 11.1 | Arabic RTL layout | Correct throughout | ☐ |
| 11.2 | Text scale 1.3 / 1.6 / 2.0 | No overflow | ☐ |
| 11.3 | Light and dark mode | Both correct | ☐ |
| 11.4 | Bottom nav indicator in RTL | Aligned with the active tab | ☐ |
| 11.5 | Account switcher | Reachable and works | ☐ |

---

## 12. Sign-off

| Field | Value |
| --- | --- |
| Tester | |
| Date | |
| Build / commit | |
| Device(s) / OS | |
| API base used | |

**Blocking failures found:**

**Non-blocking observations:**

> Expected-unavailable outcomes (card payments, chat, KYC upload) are **PASS**
> conditions. Only mark a failure if something claims success without doing the
> work, shows an infinite spinner, shows a raw error or localization key, or a
> real flow (guest browsing, auth, COD, images) is broken.
