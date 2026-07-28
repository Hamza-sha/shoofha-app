# HANDOFF — Current State

_Last updated: 2026-07-26. Latest gate: **PHASE 2 — IDENTITY, API PARITY & RELEASE READINESS (in progress, local branch)**. Previous milestones below are unchanged and still current._

## Milestone PHASE 2 — Identity, API parity & release readiness (**LOCAL BRANCH, NOT PUSHED**)

Branch `phase2/identity-api-parity-release-readiness`, created from `2b93c9d`
(== `origin/main`). **Nothing pushed, nothing merged, nothing deployed.**

### Verified live Firebase state — Phase 1 rollout is COMPLETE

The "not deployed / not verified" language that used to appear below is
**superseded**. The actual, verified state is:

| Item | Verified state |
| --- | --- |
| Firestore rules | **Deployed successfully** to `shoofha-d4705` and **verified in the Firebase Console** |
| Storage rules | **Deployed successfully** and **verified in the Firebase Console** |
| Default Storage bucket | **`shoofha-d4705.firebasestorage.app`** — confirmed |
| Additional buckets | **None found** |
| Flutter security tests | **36 / 36 passed** |
| Firebase emulator rules tests | **53 / 53 passed** |
| Live unprivileged Client SDK smoke tests | **13 / 13 passed** |
| Public product image reads | still work |
| Cross-user Firestore reads | denied |
| Chats / conversations / messages / notifications | contained |
| Direct Storage writes (stores, products, reels, avatars, chat) | denied |

**Phase 1 deploy blockers 1–3 are CLOSED.** CLI authentication, live-ruleset
verification/backup, and bucket verification were all completed during the
Phase 1 rollout.

The live rules are now **security controls**. They must not be weakened.

### Still outstanding (unchanged by Phase 2)

- **Application: NOT released.** No build has shipped.
- **Anonymous Auth provider: STILL ENABLED.** Not disabled.
- **No Firebase user deleted. No token revoked.**
- **Service-account key: not rotated.** Audit complete; execution is owner-only.

### Phase 2 status at a glance

| Area | Status |
| --- | --- |
| Uploads | **.NET endpoint implemented + 43 tests**; storage destination is an owner decision |
| Password mirroring | **removed**; backend is the only password store |
| App Check | **server verification implemented + 27 tests**; enforcement **off** by default |
| Card payments | correctness bugs fixed; **still gated off** — `PAYMENT_READINESS_REPORT.md` |
| COD | **working and preserved** |
| Chat | **contained**; ADR written, **owner decision required** |
| Push notifications | .NET FCM was a mock reporting success; now **fails honestly**. Still not implemented |
| CI | non-deploying workflow added locally |

Reports: [`PHASE_2_BASELINE_VERIFICATION.md`](../remediation/PHASE_2_BASELINE_VERIFICATION.md),
[`PHASE_2_IDENTITY_API_PARITY_REPORT.md`](../remediation/PHASE_2_IDENTITY_API_PARITY_REPORT.md),
[`RELEASE_GATES.md`](../release/RELEASE_GATES.md).

---

## Milestone PHASE 1 — P0 Security Containment (**MERGED** — 2026-07-26)

**Merged into `main` via [PR #1](https://github.com/Hamza-sha/shoofha-app/pull/1)** after three
review rounds, using a merge commit (not squash) so the security and review history is preserved.

| | |
|---|---|
| Merge commit | `e5e17d53a1597e7678c2247ee3ebea6bd7b4f738` |
| Approved head before merge | `0f7a825ed6629a7d70d483f094caebdec282284e` |
| Baseline it started from | `3de2096` |
| Branch | `fix/p0-security-containment-01` — retained, not deleted |

### ⚠️ HISTORICAL — superseded by the Phase 2 section above

> The subsection below described the state **at Phase 1 merge time**, when the
> rules had been written but not yet deployed. **It is now out of date and is
> retained only as history.**
>
> **The rules have since been deployed to `shoofha-d4705` and verified in the
> Firebase Console. Deploy blockers 1–3 are CLOSED.** See the Phase 2 section
> above for the verified current state.

- ~~**Firebase Rules: NOT deployed.**~~ → **Deployed and Console-verified.**
- **Application: still NOT released.** This remains true. Releasing the merged
  build is a separate, explicit step. The chat-unavailable state, disabled Visa
  row and legacy anonymous-session cleanup all live in that build — a rules-only
  deployment does not deliver them.
- **Anonymous provider: still NOT disabled** in the Firebase Console. Still true.
- ~~**Phase 2: NOT started.**~~ → Phase 2 is in progress on a local branch.

Still disabled by design: **Firestore chat**, **electronic payment (Visa/card)**, and
**direct Firebase uploads**. COD is the only working payment path and is unaffected.

Historical deploy preconditions, **all now closed**:

1. ~~Firebase CLI is not authenticated~~ → **CLOSED**; deployment ran successfully.
2. ~~Live Firestore/Storage rulesets not verified or backed up~~ → **CLOSED**;
   verified in the Console.
3. ~~Actual default and additional Storage buckets not verified~~ → **CLOSED**;
   the default bucket is **`shoofha-d4705.firebasestorage.app`** and **no
   additional bucket was found**. The `…appspot.com` entry in
   `firebase_options.dart`'s **web** block is therefore a stale/placeholder
   value, not a second live bucket — see `PHASE_2_IDENTITY_API_PARITY_REPORT.md`.

Project ID consistency is **PASS** (`shoofha-d4705` everywhere).

Full detail: [`docs/remediation/PHASE_1_SECURITY_REPORT.md`](../remediation/PHASE_1_SECURITY_REPORT.md)
and [`docs/remediation/PHASE_1_BASELINE_FINDINGS.md`](../remediation/PHASE_1_BASELINE_FINDINGS.md).

- **Anonymous Firebase auth removed** (P0-SEC-002). It ran on every launch solely so the open
  Firebase rules would pass, making every install an authorized identity. Removed from three call
  sites (startup + two catch-block fallbacks); `ensureSignedIn()` deleted. Guarded by
  `test/security/no_anonymous_auth_test.dart`.
  **Legacy sessions are also cleaned up:** removing the sign-in call stops *new* anonymous
  sessions, but Firebase persists the token on device, so `clearLegacyAnonymousSession()` runs at
  startup and signs out an anonymous session left behind by an older build. It signs out **only**
  anonymous users — a real (phone / email / Google) user is never signed out — never creates a
  session, and never blocks startup if it fails.
- **Firestore fail-closed** (P0-SEC-001). `chats/**`, `conversations/**`, `notifications/**` denied;
  `users/{userId}` restricted to self-access (was readable by every signed-in user).
- **Firebase Storage fail-closed** (P0-SEC-003). Writes to `stores/`, `products/`, `reels/` and all
  of `chat/` denied. `avatars/**` writes also denied (review decision — the avatar URL is a
  backend-owned Postgres column and nothing writes to that Storage path). Public reads of
  storefront assets retained so existing images keep rendering.
- **Why containment instead of participant rules:** chat `participants` hold backend PostgreSQL
  UUIDs while `request.auth.uid` is a Firebase UID, and **no mapping exists anywhere in the repo**.
  A participant rule would compare unrelated identifiers — security theatre. Resolving this needs an
  owner decision (.NET custom tokens vs. moving chat to .NET REST/SignalR).
- **Payments contained** (P0-PAY-CONTAINMENT). `pk_test_placeholder` removed from startup; the key
  now comes from `--dart-define=STRIPE_PUBLISHABLE_KEY` and Stripe refuses to initialize without a
  valid one. .NET `sk_test_placeholder` / `whsec_placeholder` fallbacks replaced with fail-closed
  503s. The Visa path was already broken (posts to a route that does not exist on .NET) and silently
  swallowed its 404 — it now states plainly that electronic payment is unavailable. COD untouched.
- **Fake order numbers removed:** checkout no longer fabricates `SH-<millis>` ids.
- **Capability gates** (`lib/core/config/feature_gates.dart`): `electronicPaymentsEnabled`,
  `firebaseChatEnabled`, `directFirebaseUploadsEnabled` — all `false`; `cashOnDeliveryEnabled` true.
  Compile-time, deliberately not Remote Config, each paired with an independent server/rules denial.
- **Tests (current):** `firebase-tests/` — **53/53** emulator rules tests (26 Firestore + 27
  Storage). `test/security/` — **36/36** Dart tests. `flutter test` **65/65**.
  `flutter analyze` unchanged at 20 pre-existing issues. `dotnet build` succeeds;
  `dotnet test` **458/459** as of 2026-07-27 (the one failure is the pre-existing
  SignalR test needing PostgreSQL). The earlier "137/138" was accurate when written
  and is superseded, not corrected — the suite has grown.
- **Red-to-Green evidence (historical, original Phase 1 suite before the review additions):**
  the original 50-test rules suite had **28 failures** against the baseline `3de2096` rules, and
  the 3-test anonymous-auth guard had **3 failures** against the baseline Flutter code. Those
  figures measure the original suites and are deliberately not restated against the current
  53/36 totals, which include tests added during code review.
- **Chat is unavailable in-app** as a direct, accepted consequence — it shows an explicit Arabic
  message rather than a spinner.
- **CRITICAL OWNER ACTIONS (still outstanding after the merge):**
  1. **Deploy the reviewed rules only after verifying and backing up the currently deployed live
     rulesets.** If the live rules still match the open baseline rules, the confirmed exposure
     remains active. Blocked on Firebase CLI authentication, live-ruleset verification, and a
     Storage bucket check; see the runbook.
  2. **Disable the Anonymous provider** in the Firebase Console — do this *after* shipping the app
     build containing `clearLegacyAnonymousSession()`. The two do different jobs: the app build
     clears persisted anonymous auth state on older clients at startup, while disabling the provider
     prevents **new** anonymous sign-in operations. Disabling it does **not** by itself sign out
     existing sessions or revoke their tokens; token revocation and anonymous-user deletion would be
     separate owner-controlled operations and are out of scope.
  3. **Rotate the Firebase service-account key** (pre-existing item).

## Milestone UX2A — Design System & Core Navigation Redesign (PASS — 2026-07-21)

_UX2A gate: DESIGN SYSTEM IMPLEMENTATION AND CORE NAVIGATION REDESIGN PASS — Implemented Design System V2 tokens, shared core buttons, inputs, cards, sheets, dialogs, chips, badges, system states, global page shell, redesigned main navigation with smooth indicator & RTL badge support, unit/widget test suite, and complete documentation._

- **Design Tokens V2 (`lib/core/theme/`):** Implemented semantic color tokens (`AppColors`), Arabic-first typography scale (`AppTypography` powered by `Cairo` font with zero negative tracking and text scaling up to 2.0x), motion scale (`AppMotion` with reduced-motion accessibility support), elevation system (`AppElevations`), corner radii (`AppRadius`), and spacing grid (`AppSpacing`).
- **Shared Core Components (`lib/core/widgets/`):**
  - Buttons (`shoofha_buttons.dart`): Primary, secondary, tertiary, destructive, compact, full-width, loading, disabled, and icon buttons with 48px touch targets.
  - Inputs (`shoofha_inputs.dart`): Text, password (smooth toggle), search, numeric, multiline with non-shifting validation error display.
  - Cards (`shoofha_cards.dart`): Standard, elevated, interactive, media, commerce, status, selection cards with solid non-blur fallbacks.
  - Sheets & Dialogs (`shoofha_sheets_dialogs.dart`): Adaptive bottom sheet, confirmation dialogs, and destructive action prompts.
  - Chips & Badges (`shoofha_chips_badges.dart`): Interactive filter chips, verified badges, and truthful count badges.
  - System States (`shoofha_system_states.dart`): Unified loading, empty, filtered empty, recoverable error, fatal error, offline, unavailable features, permission denied, account restricted, and deleted content states with developer diagnostic drawer.
- **Global Page Shell (`lib/core/widgets/shoofha_page_shell.dart`):** Top-level screen container standardizing safe areas, top app bar variants (standard, transparent media, collapsing, search, modal, commerce, AI experience), offline banners, and keyboard avoidance.
- **Core Navigation Redesign (`lib/features/main_shell/presentation/main_shell.dart`):** Floating glass navigation bar with smooth active tab sliding indicator, `PositionedDirectional` RTL badge placement, semantics accessibility labels, and long-press account switcher discoverability.
- **Verification & Tests (`test/ux2a_design_system_test.dart`):** Unit and widget test suite covering tokens, buttons, inputs, system states, loading, offline, and developer diagnostics.
- **Documentation:** `UX2A_IMPLEMENTATION_REPORT.md`, `UX2A_COMPONENT_INVENTORY.md`, `UX2A_NAVIGATION_ACCEPTANCE.md`, `UX2A_PERFORMANCE_REPORT.md`.

## Milestone UX1 — World-Class Experience Redesign (PHASE 0 & 1 COMPLETE)
- **Visual & UX Audit:** Classified 45+ screens across 20+ feature domains into `STRONG`, `NEEDS POLISH`, `NEEDS REDESIGN`, `FUNCTIONALLY BLOCKED`, `BACKEND-DEPENDENT`, and `DEFERRED` (`docs/design/UX1_VISUAL_AUDIT.md`).
- **Shoofha Design System V2 Specs:** Defined spacing tokens, typography scale (`Cairo`), surface elevation hierarchy, corner radius system, interaction/haptics standards, and responsive breakpoints (`docs/design/SHOOFHA_DESIGN_SYSTEM_V2.md`).
- **Category Experience Matrix:** Architected domain-specific experiences across all 10 Shoofha categories (`docs/design/CATEGORY_EXPERIENCE_MATRIX.md`).
- **Frontend/Backend Architectural Boundaries:** Defined strict non-negotiable boundaries, backend limitations, and `ExperienceAvailability` feature flag model (`docs/design/FRONTEND_BACKEND_BOUNDARIES.md`).

## Milestone SD2A — Discovery Completion (DONE except device, 2026-07-19)
- **Signed cursors** (CURSOR_SEMANTICS.md): HMAC v2 session tokens bound to account/surface/experiment.
- **Canonical surfaces**: home_for_you / home_following / explore / nearby / products / stores.
- **Real /reels endpoints** (`ReelsController`): list/search/create/like/save/view.

## Database & EF Core Migrations Sequence (`dotnet ef migrations list`)
1. `InitialBaseline`
2. `AddAccounts`
3. `AddAccountContext`
4. `AddStoreAccountForeignKey`
5. `AddBuyerAccountScoping`
6. `AddCheckoutAndOrderSnapshots`
7. `AddMessagingAccountScoping`
8. `AddFeedDiscovery` (SD1: FeedInteractionEvents, AccountContentFeedbacks, ExperimentAssignments, FeedRequestLogs)
