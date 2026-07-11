# AI Ownership & Privacy Matrix (Correction 1)

AI data must NOT be scoped uniformly. The physical human's body data is **User-scoped** and
must never be reachable by business-account staff/managers/other members. Commercial styling
artifacts are **Account-scoped**.

## Scope of every AI resource
| Resource | Scope | Who can read | Who can write | Notes |
|---|---|---|---|---|
| BodyProfile | **User** | the user only | the user only | never exposed via any account/business route |
| MeasurementProfile | **User** | the user only | the user only | includes calibrated measurements |
| BodyPhoto (raw) | **User** | the user only | the user only | private R2, signed URL, deletable |
| PoseAnalysis (derived) | **User** | the user only | system (on behalf of user) | deleted when BodyPhoto deleted |
| ConsentRecord | **User** | the user only | the user only | versioned; required before body processing |
| raw body-media deletion state | **User** | the user only | the user only | audit trail, no image content logged |
| TryOnSession | **Account** (active) | account members per role | member ≥ staff | product/cart context is account-scoped |
| SavedLook | **Account** | members per role | member ≥ staff | belongs to the acting account |
| OutfitCollection | **Account** | members per role | member ≥ manager | curated sets |
| RoomStyleProject | **Account** | members per role | member ≥ staff | a Business Account may create one for a café/hotel/office/venue |
| RoomStyleRecommendation | **Account** | members per role | system | tied to a project |
| cart/product context | **Account** | members per role | member ≥ staff | per active account |

## Hard rules
1. **Body data is User-scoped even when the user is acting inside a Business Account.** Switching
   to a business account does NOT expose the human's BodyProfile/photos/measurements to that
   account's other members. Body endpoints live under `/api/v1/me/*` and resolve by JWT user,
   ignoring `X-Shoofha-Account-Id`.
2. A TryOnSession created while a user is in their Personal account is Personal-account-scoped;
   the same user in a Business account creates Business-account-scoped sessions. The **body model
   used** is always the acting user's own User-scoped body data, but the *session record* and any
   saved look belong to the active account.
3. RoomStyleProjects are always Account-scoped. A Business Account styling a commercial venue is
   the primary use case; a Personal account styling a home is equally valid.
4. Account-scoped AI reads/writes go through `IAccountContext` (B2) + the permission matrix in
   ACCOUNT_SECURITY_MODEL (owner/admin/manager/staff/viewer). Viewer = read-only.
5. Deleting the User's body photo cascades to PoseAnalysis and any derived try-on artifacts that
   embed the body image; account-scoped SavedLooks that reference a deleted body asset show a
   "source image removed" state rather than leaking the raw asset (see AI_MEDIA_LIFECYCLE).

## Enforcement
- Body routes: `[Authorize]`, resolve `userId` from JWT, never accept an account id for body data.
- Account AI routes: `[Authorize]` + `[AccountScoped]` (B2) + role gate; every query filtered by
  the validated `AccountId`; every child resource re-verified to belong to it.
- Tests (AI Checkpoint gates): staff of a business account cannot read the owner's BodyProfile;
  member of account A cannot read account B's RoomStyleProject; viewer cannot create a TryOnSession.
