# Post-Commit Quality Gate

When the post-commit hook fires (you'll see a "POST-COMMIT QUALITY GATE" system message after a git commit), act on each checklist item:

## 1. GEMINI REVIEW (code + tests + architecture)

**Always dispatch Gemini** for commits that touch source files. This is the primary external review.

1. Build the briefing: `bash scripts/bundle_briefing.sh --target gemini --task "<one-line commit summary>"`
2. Create a Gemini cache: `mcp__gemini__gemini-create-cache` with filePath of the briefing output, displayName `project-codebase`, TTL 60 min.
3. Query via `mcp__gemini__gemini-query-cache` with cacheName `project-codebase`. Ask Gemini to review for ALL of these:
   - **Code correctness**: logic errors, race conditions, deadlocks, memory leaks, security issues
   - **Test coverage**: does the diff introduce testable logic branches without corresponding tests?
   - **Architecture alignment**: does the change fit the documented patterns and constraints?
   - **ADR needed?**: is there a genuine architectural choice with alternatives that should be recorded?
4. If Gemini responds with "I NEED TO SEE THESE FILES:" — read those files and send a follow-up (up to 3 rounds).
5. Act on Gemini's findings:
   - **Test gaps**: write the tests, run the suite, report the count.
   - **Code issues**: fix them before moving on.
   - **Architecture concerns**: flag to the user with Gemini's reasoning.
   - **ADR recommendation**: draft the ADR entry if Gemini makes a convincing case.
6. If no testable logic changed (pure wiring, view-layer, config): state why in one sentence.

Spawn Gemini in the **background** so you can continue with checks 2-4 in parallel.

## 2. ARCHITECTURE / DOCUMENTATION

If the commit touches structural code:

1. Regenerate any auto-generated documentation (architecture manifests, API docs, etc.).
2. Check the diff — if the only change is a timestamp, discard it.
3. If real API surface changes appear, include the regenerated docs in a follow-up commit.

## 3. TASK BOARD

If the project uses a task board (e.g., `tasks.md`, GitHub Issues):

1. Skim the commit diff and message — does it close, advance, or unblock any task?
2. If yes: update the task's status and notes.
3. If no task is affected, state why briefly ("config-only change, no tasks affected").
4. Don't create a separate commit for task board updates alone — include them in the next substantive commit.

## 4. GPT / GROK (multi-file commits only, optional)

**Skip this section if only Gemini is configured.** Gemini alone covers code correctness, test coverage, and architecture — GPT and Grok add supplementary perspectives but are not required.

For commits touching **3+ source files** (and if GPT/Grok MCP servers are available), also dispatch them in the background:

1. Build briefings: `bash scripts/bundle_briefing.sh --target gpt --task "..."` and `--target grok`
2. **GPT** (`mcp__openai__chat-with-openai`): review API naming clarity, whether an ADR needs prose polish, user-facing text quality. Send contents of the GPT briefing as context.
3. **Grok** (`mcp__grok__chat-with-grok`): argue against the change — hidden coupling, simpler alternatives, masked deeper problems. Send contents of the Grok briefing as context.
4. Only act on GPT/Grok findings if they flag something concrete and actionable.

## Delegation Pattern

- **Every source commit**: Gemini (background). Don't block on its response — continue with other checks.
- **3+ file commits**: add GPT + Grok in parallel with Gemini (if configured).
- **Config/docs-only commits**: skip all external review. State "no source changes, skipping MCP review."
- When agents return, report a one-line summary of each agent's findings (or "no issues found").
- If agents disagree, present both views to the user rather than picking a side.
