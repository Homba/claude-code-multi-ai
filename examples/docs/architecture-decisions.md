# Architecture Decisions

> Record significant architectural choices here — the kind where alternatives were considered and a deliberate trade-off was made. Gemini checks new code against these decisions to flag violations.
>
> Each entry should capture: what was decided, what alternatives were rejected, and why.

## 1. Token refresh handled by AuthService, not NetworkClient

**Decision:** `AuthService` owns token refresh. `NetworkClient` fires a callback on 401; AuthService intercepts, refreshes, and retries.

**Rejected alternative:** NetworkClient auto-refreshes on 401 internally.

**Why:** NetworkClient is used by services that don't require auth (public endpoints, health checks). Embedding auth logic there couples unrelated concerns. AuthService already owns the token lifecycle.

## 2. Optimistic UI updates for cart operations

**Decision:** Cart mutations update the UI immediately, then sync to the server. On conflict, server state wins and the UI reverts.

**Rejected alternative:** Wait for server confirmation before updating UI.

**Why:** Cart interactions (add/remove item, change quantity) feel sluggish with a network round-trip. Conflicts are rare (<0.1% of operations based on analytics). The revert path is simple because cart state is fully replaceable.

**Constraint:** Never apply optimistic updates to payment operations — those must wait for server confirmation.

## 3. Push notifications via abstracted PushProvider

**Decision:** `NotificationService` depends on a `PushProvider` protocol, not a concrete implementation (Firebase, APNs, etc.).

**Rejected alternative:** Direct Firebase SDK dependency.

**Why:** We need APNs for iOS and FCM for Android. A protocol boundary lets us swap providers per platform without changing `NotificationService`. Also simplifies testing — mock provider returns canned responses.

## 4. No ORM — raw SQL with typed query builders

**Decision:** Database access uses typed query builders (`QueryBuilder<User>`) that produce raw SQL. No ORM layer.

**Rejected alternative:** SQLAlchemy / Exposed / Room with full ORM mapping.

**Why:** Our query patterns are simple (CRUD + a few joins). An ORM adds a layer of abstraction that obscures what SQL actually runs, making performance debugging harder. The typed query builder gives compile-time safety without the mapping overhead.

**Constraint:** All queries must go through `QueryBuilder` — no raw SQL string literals outside of migrations.
