# Multi-Account Architecture

## Principle: identity ≠ account
- **User** = the authenticated human: credentials, verified email/phone, password,
  identity providers, refresh tokens, device sessions, security settings. **Unchanged**
  from Sprint 1; it stays the JWT subject.
- **Account** = a switchable Shoofha identity/workspace (personal / business / creator).
- **AccountMember** = the membership edge (User ↔ Account) carrying a per-account role.

One User owns/accesses many Accounts. The JWT never encodes the account — the active
account is chosen per-request via a validated header. This avoids storing multiple
credentials/JWTs on the device (the explicit anti-requirement).

## Relationship to the existing `Store`
Decision: **do not rename or split `Store`.** Every existing FK (Product, Reel, Order,
CartItem→Product→Store, Conversation, Review, LiveStream) points at `Store.Id`.
Instead, `Store` becomes "the business profile attached to a Business Account":
- add `Store.AccountId` (FK → Account) — the owning business account.
- keep `Store.OwnerId` (FK → User) during migration for back-compat, then treat it as
  "created-by"; authorization moves to AccountMember.
- **Drop the `UNIQUE(Store.OwnerId)` index** (this is the core conflict: it enforces
  one store per user). Replace with `UNIQUE(Store.AccountId)` — one business profile
  per business account. A User can then own several Business Accounts, each with a Store.

## Entities (new)
```
Account
  Id            string PK (guid)
  Username      string UNIQUE (handle, e.g. @hamza_cars)
  DisplayName   string
  AvatarUrl     string?
  Bio           string?
  AccountType   string   -- personal | business | creator
  Status        string   -- active | suspended | deleted
  IsVerified    bool
  CreatedAt / UpdatedAt

AccountMember
  Id            string PK
  AccountId     string FK -> Account (cascade)
  UserId        string FK -> User (cascade)
  MembershipRole string  -- owner | admin | manager | staff | viewer
  Status        string   -- active | invited | revoked
  InvitedByUserId string?
  JoinedAt
  UNIQUE(AccountId, UserId)
  INDEX(UserId, Status)     -- "list my accounts"
  INDEX(AccountId, Status)  -- "list members"
```
Added columns: `Store.AccountId` (FK Account, unique), `User.LastActiveAccountId` (FK Account, nullable).

## Active-account context (official strategy)
1. Access/refresh tokens authenticate the **User** (Sprint 1 flow unchanged).
2. Flutter sends the active account on every account-scoped request:
   `X-Shoofha-Account-Id: <accountId>`.
3. **The backend never trusts the header.** An `IAccountContext` (scoped service,
   populated by a lightweight middleware/action filter) validates that the JWT user is
   an `AccountMember` with `Status=active` on that account, then exposes
   `AccountContext { AccountId, AccountType, MembershipRole }`.
4. Account-scoped endpoints read `AccountContext`; every resource query filters by the
   validated `AccountId` (never by the raw header).
5. Missing/invalid/unauthorized header on an account-scoped route → `403 ACCOUNT_FORBIDDEN`.
   Personal-only or identity routes (auth, users/me) ignore the header.
6. Persistence: `PUT /accounts/active` sets `User.LastActiveAccountId`; Flutter also
   stores it in secure storage for instant boot. On restart the app restores it and
   re-validates on first call.

No new login session is issued per switch (no proven security need for it; recent-auth
step-up is reserved for sensitive membership actions — see ACCOUNT_SECURITY_MODEL).

## Backend building blocks (planned)
- `Domain/Entities/Account.cs`, `AccountMember.cs`
- `Application/Interfaces/IAccountContext.cs` + `Infrastructure/Services/AccountContextAccessor.cs`
- `WebApi/Filters/AccountScopedAttribute.cs` (resolves + validates the header)
- `WebApi/Controllers/AccountsController.cs`
- `Application/DTOs/AccountDtos.cs` (AccountResponseDto, AccountMemberDto, Create/Update/Invite)

## Flutter building blocks (planned)
- `lib/features/accounts/domain/account_models.dart`
- `lib/features/accounts/application/account_controller.dart` (Riverpod; holds active account)
- `lib/core/api/account_api.dart`
- `ApiClient` injects `X-Shoofha-Account-Id` from the active account controller.
- Account-scoped Riverpod providers use `.family`/invalidation keyed by active accountId so
  cart/feed/messages/notifications/dashboard reset on switch (see UX + security docs).
- `AccountSwitcherSheet`, `AccountManagementScreen`, `CreateAccountScreen` (design system reuse).

## Why not device-side multi-credential
Storing N passwords/JWTs locally (the Instagram-naive approach) is rejected: it multiplies
credential-theft surface and can't honor server-side membership revocation. One identity +
server-authorized memberships gives the same UX with central control and a clean future
extension point for linking separately-authenticated identities (a future `UserIdentityLink`
table), which we design for but do not build now.
