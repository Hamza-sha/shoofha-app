# Frontend / Backend Architectural Boundaries & Feature Flag Model

## Executive Summary
This document establishes strict architectural boundaries between the Shoofha Flutter application (`lib/`) and the ASP.NET Core 8 commerce backend (`shoofha-dotnet/`). UX1 is a FRONTEND-ONLY checkpoint designed to elevate visual presentation, category interactions, micro-animations, and UX quality. Under no circumstances will backend code, database schemas, API DTO contracts, or security rules be altered.

---

## 1. Non-Negotiable Architectural Boundaries

### 1.1 Backend Contract Integrity
- **Zero API Contract Modifications:** DTO JSON fields, endpoint URLs, HTTP status codes, query parameters, and snake_case naming policies remain 100% untouched.
- **Header Injection Discipline:** All requests inject `X-Shoofha-Account-Id` via `ApiClient` for account-scoped backend routing. The client must never attempt to override backend ownership checks or forge account IDs.
- **No Synthetic Success Responses:** Client logic must never invent fake HTTP 200 responses or fake transaction reference numbers for backend features that do not exist.

### 1.2 Multi-Account & Authorization Integrity
- **Account Context Isolation:** `ActiveAccountContext` strictly dictates the current workspace (Personal, Creator, Business). Switching accounts triggers provider refreshes and state resets without leaking cached state across sessions.
- **Role Enforcement:** UI elements for merchant management (e.g., store editing, product creation, live streaming) display ONLY when authorized by the active account's permissions (`isMerchant == true`).

---

## 2. Prototype vs. Production Feature Flag Model (`ExperienceAvailability`)

To safely introduce forward-looking category experiences (e.g. Virtual Try-On, Room Styler, Recipe Studio, Booking Engines) without breaking production guarantees or misleading users, Shoofha introduces a centralized frontend availability controller (`ExperienceAvailability`).

### 2.1 State Enum (`ExperienceStatus`)
```dart
enum ExperienceStatus {
  production,    // Fully backed by production .NET / SignalR endpoints
  preview,       // Client prototype backed by verified local visual fixtures & explicit demo label
  designDemo,    // Interactive design demo for upcoming capabilities
  comingSoon,    // Category placeholder with notification signup
  disabled       // Temporarily hidden or disabled by configuration
}
```

### 2.2 Availability Matrix

| Category Experience | Experience Status | Production Backend Endpoint | Prototype Fallback Handling |
| :--- | :--- | :--- | :--- |
| **Fitting Room Mode A** | `preview` | Client local calculation | Approximate metrics calculation, no backend call |
| **Fitting Room Mode B** | `designDemo` | Unsupported | Photo upload validation demo fixture, clear AI disclaimer |
| **Kitchen Studio** | `preview` | Multi-item Cart API | Client recipe bundle composer -> standard cart POST |
| **Room Styler** | `designDemo` | Unsupported | Interactive mood board & bundle composer -> standard cart |
| **Beauty Match** | `preview` | Standard Catalog API | Client shade matcher & routine stack -> standard cart |
| **Smart Compare** | `preview` | Standard Product API | Client spec side-by-side matrix -> standard cart |
| **Vehicle Showcase** | `preview` | Direct Store Messaging | Lead submission modal -> merchant chat endpoint |
| **Smart Booking** | `comingSoon` | Unsupported | Booking inquiry form -> direct store message |
| **Visit Experience** | `production` | Store Info & Maps API | Atmospheric media header & direct call/map actions |
| **Gift Finder** | `preview` | Standard Catalog API | Gift wizard -> custom wrapping options -> standard cart |
| **Daily Needs Reorder** | `production` | Order History & Cart API | Immediate reorder dispatch via standard cart API |

---

## 3. Safe Handling of Unsupported Backend Operations

When a user interacts with a feature in `preview` or `designDemo` status:
1. **Clear UI Labeling:** Display explicit Arabic disclaimers (e.g., *"نسخة استعراضية تجريبية — لا تمثل نتيجة ذكاء اصطناعي نهائية"* or *"تقدير تقريبي للملاءمة"*).
2. **Zero Unsent Payload Exposure:** Prototype data (such as temporary body profiles or room images in visual fixtures) is stored in local ephemeral state only and NEVER transmitted to production endpoints.
3. **Graceful Degradation:** If any real API endpoint returns `404 Not Found` or `501 Not Implemented`, the UI instantly transitions into a clean, human-readable error state (`ShoofhaErrorWidget`) with a manual retry option.
