# Architecture Manifest

> Auto-generated API surface reference. Gemini uses this to verify that code changes align with documented architecture.
>
> **Tip:** Generate this automatically with a script that parses your source tree for public types, protocols, and service boundaries. Re-generate after structural changes.

Last generated: 2026-06-20

## Services

### AuthService

| Method | Signature | Description |
|--------|-----------|-------------|
| `login` | `(email: String, password: String) → Result<User>` | Authenticate user credentials |
| `logout` | `() → Void` | Clear session and revoke tokens |
| `refreshToken` | `() → Result<Token>` | Refresh expired access token |

### PaymentService

| Method | Signature | Description |
|--------|-----------|-------------|
| `createCheckout` | `(cart: Cart, method: PaymentMethod) → Result<Checkout>` | Initialize payment flow |
| `confirmPayment` | `(checkoutId: String, confirmation: PaymentConfirmation) → Result<Receipt>` | Finalize payment |
| `refund` | `(receiptId: String, reason: String) → Result<Refund>` | Process refund |

### NotificationService

| Method | Signature | Description |
|--------|-----------|-------------|
| `send` | `(userId: String, message: Notification) → Void` | Send push notification |
| `subscribe` | `(userId: String, topic: Topic) → Void` | Subscribe user to topic |
| `unsubscribe` | `(userId: String, topic: Topic) → Void` | Remove topic subscription |

## Models

### User
- `id: String`
- `email: String`
- `displayName: String`
- `role: UserRole` — `.admin`, `.member`, `.guest`
- `createdAt: Date`

### Cart
- `items: [CartItem]`
- `total: Decimal`
- `currency: Currency`

### Notification
- `title: String`
- `body: String`
- `priority: Priority` — `.high`, `.normal`, `.low`
- `payload: [String: Any]?`

## Module Dependencies

```
AuthService → TokenStore, NetworkClient
PaymentService → AuthService, NetworkClient, AnalyticsService
NotificationService → AuthService, PushProvider
```
