# Arc42 Architecture Documentation

> [Arc42](https://arc42.org) is a template for software architecture documentation. This example shows the 12 sections with enough content to demonstrate the format. Gemini and GPT can review whether code changes affect any documented section.

## 1. Introduction and Goals

### Requirements Overview

A SaaS platform for managing team subscriptions with automated billing, role-based access, and usage analytics.

### Quality Goals

| Priority | Quality Goal | Scenario |
|----------|-------------|----------|
| 1 | Reliability | Payment processing must not lose transactions, even during partial outages |
| 2 | Performance | Dashboard loads in <2s for teams up to 500 members |
| 3 | Security | All PII encrypted at rest; API keys never logged |

### Stakeholders

| Role | Expectations |
|------|-------------|
| Product owner | Feature velocity, user satisfaction metrics |
| Operations | Observability, low on-call burden |
| Security team | Compliance with SOC 2, no credential leaks |

## 2. Constraints

### Technical

- PostgreSQL 15+ (required by existing data team tooling)
- Kubernetes on AWS EKS (company standard)
- Node.js / TypeScript backend (team expertise)

### Organizational

- Two-person backend team, one frontend developer
- No dedicated SRE — developers own their services in production
- SOC 2 Type II compliance required by Q4

## 3. Context and Scope

### Business Context

```
[User] → [Web App] → [API Gateway] → [Backend Services]
                                           ↓
                                    [Stripe API] (payments)
                                    [SendGrid] (email)
                                    [Datadog] (monitoring)
```

### Technical Context

| System | Protocol | Purpose |
|--------|----------|---------|
| Stripe | HTTPS / webhooks | Payment processing, subscription management |
| SendGrid | HTTPS | Transactional email (invoices, invitations) |
| Datadog | Agent + HTTPS | Metrics, logs, traces |
| PostgreSQL | TCP/5432 | Primary data store |
| Redis | TCP/6379 | Session cache, rate limiting |

## 4. Solution Strategy

| Decision | Rationale |
|----------|-----------|
| Monolith-first | Team too small for microservices overhead; extract later if needed |
| Stripe for billing | Handles PCI compliance; we never touch card numbers |
| Server-side rendering + HTMX | Minimal JS bundle, fast initial load, team already knows HTML |
| Feature flags via environment | Simple; no external service dependency |

## 5. Building Block View

### Level 1 — System

```
┌─────────────────────────────────────────┐
│              API Monolith               │
│                                         │
│  ┌──────────┐ ┌──────────┐ ┌─────────┐ │
│  │  Auth     │ │ Billing  │ │ Teams   │ │
│  │  Module   │ │ Module   │ │ Module  │ │
│  └──────────┘ └──────────┘ └─────────┘ │
│  ┌──────────┐ ┌──────────┐             │
│  │ Analytics │ │ Notif.   │             │
│  │ Module    │ │ Module   │             │
│  └──────────┘ └──────────┘             │
└─────────────────────────────────────────┘
         ↓              ↓
    PostgreSQL        Redis
```

### Level 2 — Billing Module

| Component | Responsibility |
|-----------|---------------|
| `SubscriptionManager` | CRUD for plans, upgrades, downgrades |
| `InvoiceGenerator` | Monthly invoice creation, PDF rendering |
| `StripeWebhookHandler` | Process payment events, update subscription status |
| `UsageTracker` | Meter API calls per team for usage-based pricing |

## 6. Runtime View

### Subscription Upgrade Flow

```
User → API: POST /subscriptions/upgrade
  API → SubscriptionManager: validateUpgrade()
  SubscriptionManager → Stripe: createSubscriptionSchedule()
  Stripe → API (webhook): invoice.paid
  API → SubscriptionManager: activateNewPlan()
  API → NotificationModule: sendUpgradeConfirmation()
  API → User: 200 OK
```

### Payment Failure Recovery

```
Stripe → API (webhook): invoice.payment_failed
  API → SubscriptionManager: markPastDue()
  API → NotificationModule: sendPaymentFailedEmail()
  ... (3 retry attempts over 7 days) ...
  Stripe → API (webhook): customer.subscription.deleted
  API → SubscriptionManager: deactivateSubscription()
```

## 7. Deployment View

```
AWS EKS Cluster
├── Namespace: production
│   ├── api-monolith (3 replicas, 512MB RAM each)
│   ├── worker (1 replica, background jobs)
│   └── redis (1 replica, session cache)
├── RDS: PostgreSQL 15 (db.r6g.large, multi-AZ)
└── ALB: ingress controller → api-monolith
```

- **CI/CD:** GitHub Actions → build → test → deploy to EKS
- **Rollback:** Previous deployment kept; `kubectl rollout undo` within 5 min

## 8. Crosscutting Concepts

### Authentication

JWT access tokens (15 min TTL) + refresh tokens (7 day TTL). Refresh handled by AuthModule, not at the HTTP layer. See ADR #1.

### Error Handling

All service methods return `Result<T, AppError>`. HTTP handlers map `AppError` variants to status codes. No uncaught exceptions in request handlers.

### Logging

Structured JSON logs (pino). PII fields (`email`, `name`) are redacted by a log transform. Request IDs propagated via `x-request-id` header.

## 9. Architecture Decisions

See [architecture-decisions.md](architecture-decisions.md) for the full ADR log.

## 10. Quality Requirements

### Quality Tree

```
Quality
├── Reliability
│   ├── No lost payments (Stripe webhooks are idempotent)
│   └── Graceful degradation (analytics can fail without affecting billing)
├── Performance
│   ├── p95 API latency < 200ms
│   └── Dashboard load < 2s
└── Security
    ├── No PII in logs
    ├── Encrypted at rest (RDS + application-level for sensitive fields)
    └── Rate limiting on auth endpoints (100 req/min/IP)
```

## 11. Risks and Technical Debt

| Risk | Impact | Mitigation |
|------|--------|------------|
| Monolith grows too large | Slow deploys, blast radius | Monitor module boundaries; extract billing first if needed |
| Stripe API changes | Payment flow breaks | Pin API version, test against Stripe test mode in CI |
| Single Redis instance | Session loss on failure | Acceptable — sessions re-created on next login; upgrade to cluster if SLA requires |
| No load testing | Unknown breaking point | Schedule load test before launching enterprise tier |

## 12. Glossary

| Term | Definition |
|------|-----------|
| Team | A billing entity; one team has one subscription and N members |
| Seat | A member slot within a team; pricing is per-seat |
| Plan | A subscription tier (Free, Pro, Enterprise) with specific limits |
| Usage-based | Billing component charged per API call above the plan's included quota |
