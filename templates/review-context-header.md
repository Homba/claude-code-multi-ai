# Review Context Header Template

> Copy this into the `Project Context` section of `scripts/bundle_briefing.sh`.
> Replace the placeholders with your project's specifics. This header eliminates
> false positives by telling AI reviewers what's intentional in your codebase.

## Project Context (read before reviewing)

**What this project does:** <!-- e.g., "A REST API for managing team subscriptions" -->

**Target platforms:** <!-- e.g., "Node.js 20+ on AWS EKS", "iOS 17+ / Android 14+" -->

**Key constraints:**
- <!-- e.g., "All data must be encrypted at rest (SOC 2 requirement)" -->
- <!-- e.g., "Max 200ms p95 API latency" -->
- <!-- e.g., "Must work offline — no network calls in the critical path" -->

**Intentional patterns — do NOT flag:**
- <!-- e.g., "Polling loop in WorkerService (no push notification available)" -->
- <!-- e.g., "Empty catch blocks in event handlers (events are best-effort)" -->
- <!-- e.g., "setTimeout in useEffect cleanup (debounce, not a leak)" -->
- <!-- e.g., "No CSRF tokens on internal API routes (behind VPN)" -->

**Data boundaries:**
- <!-- e.g., "Audio files are always local — file:// URLs, never network" -->
- <!-- e.g., "Database queries go through QueryBuilder only, never raw SQL" -->
- <!-- e.g., "All PII stays in the User service, never passed to analytics" -->

**Severity focus:** race conditions, deadlocks, memory leaks, data corruption, security issues.
Skip: style nits, naming suggestions, missing comments, theoretical edge cases.

---

## Examples by Domain

### Web Backend
```
**Intentional patterns — do NOT flag:**
- setTimeout in useEffect cleanup is intentional (debounce pattern)
- No CSRF tokens on internal API routes (behind VPN)
- Console.log statements in dev middleware are kept in production builds
- Empty catch in webhook handler (idempotent — Stripe retries on failure)
```

### Mobile App
```
**Intentional patterns — do NOT flag:**
- Polling loop for BT device state (no completion callback available)
- Empty catch blocks in frame processing (frame drops are acceptable)
- Force-unwrap on database fields (schema migration guarantees non-null)
- Background task with no error reporting (fire-and-forget telemetry)
```

### CLI Tool
```
**Intentional patterns — do NOT flag:**
- process.exit(1) in command handlers (expected for CLI error reporting)
- Synchronous file reads at startup (config loading, runs once)
- No input validation on internal subcommands (only reachable via dispatch)
```

### Embedded / IoT
```
**Intentional patterns — do NOT flag:**
- Busy-wait in sensor polling loop (hardware has no interrupt support)
- Fixed-size buffers without overflow check (hardware guarantees max message size)
- No graceful shutdown handler (device power-cycles on reset)
```
