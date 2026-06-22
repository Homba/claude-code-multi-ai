# Ask-Back Workflow — Multi-Turn Gemini Delegation

## Overview

The "ask-back" workflow is a multi-turn delegation pattern where Gemini can request additional files during a review. Instead of sending the entire codebase upfront, you send a targeted briefing and let Gemini ask for what it needs.

This keeps initial costs low while allowing deep analysis when needed.

## How It Works

```
Round 1: Claude sends briefing (diff + touched files + architecture docs)
    ↓
Gemini reviews and responds:
  - Either: findings + recommendations (review complete)
  - Or: "I NEED TO SEE THESE FILES:" + file list (needs more context)
    ↓
Round 2: Claude reads requested files, sends them as follow-up
    ↓
Gemini reviews with additional context and responds
    ↓
(Repeat up to 3 rounds, then ask user before continuing)
```

## Step-by-Step

### 1. Build the briefing

```bash
./scripts/bundle_briefing.sh --target gemini --task "Review authentication refactor"
```

Output: `/tmp/yourproject-briefing-gemini.md`

### 2. Create a Gemini cache (optional, saves tokens)

Use the `gemini-create-cache` MCP tool:
- **filePath:** `/tmp/yourproject-briefing-gemini.md`
- **displayName:** `yourproject-codebase`
- **TTL:** 60 minutes

The briefing tokens are now cached. Follow-up queries cost only the new prompt + response tokens.

### 3. Send the initial query

Use `gemini-query-cache` (if cached) or `gemini-query` (if not):

> Review this diff for code correctness, test coverage gaps, architecture alignment, and security issues. If you need to see additional files, respond with "I NEED TO SEE THESE FILES:" followed by the file paths.

### 4. Handle file requests

If Gemini responds with:
```
I NEED TO SEE THESE FILES:
src/services/AuthService.ts
src/models/User.ts
src/middleware/auth.ts
```

Read those files and send them in a follow-up query:

> Here are the requested files. Please continue your review with this additional context.
>
> ### src/services/AuthService.ts
> ```typescript
> (file contents)
> ```
> ...

### 5. Apply the 3-round cap

After 3 rounds of file requests, ask the user before continuing. This prevents runaway token costs on complex reviews.

```
Round counter resets to 0 after user approval.
```

## Token Savings

| Approach | Tokens per review | Cost |
|----------|-------------------|------|
| Send everything upfront (no cache) | ~50-100K | ~$0.05-0.10 |
| Briefing only (no cache) | ~28K | ~$0.02 |
| Briefing + cache | ~500 new tokens/round | ~$0.001/round |

With caching, a 3-round review costs ~$0.003 instead of ~$0.15. Over 20 commits/day, that's $0.06 vs $3.00.

## When to Use This Pattern

- **Complex refactors** where Gemini needs to see related files
- **Architecture reviews** where the impact spans multiple modules
- **Security audits** where Gemini may need to trace data flow across files
- **Bug investigations** where the root cause might be in a file not in the diff

For simple commits (1-2 files, straightforward changes), the single-round review is usually sufficient — Gemini won't ask for additional files.

## Cache Management

- Caches expire after the TTL (default 60 min). Recreate for new review sessions.
- One cache per project is enough — the briefing already contains the architecture docs.
- Use `gemini-list-caches` to see active caches and their remaining TTL.
- Use `gemini-delete-cache` to clean up when done.

## Known Issues

See [patches/gemini-cache-fixes.md](../patches/gemini-cache-fixes.md) for cache bugs in the `@rlabs-inc/gemini-mcp` package that need manual patching.
