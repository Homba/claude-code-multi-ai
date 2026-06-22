# Model Comparison — When to Use Which

## Quick Reference

| Scenario | Use | Why |
|----------|-----|-----|
| Code review (correctness, bugs) | Gemini | Full architecture context, 1M window, can ask for more files |
| Test coverage analysis | Gemini | Sees architecture docs to judge what's testable |
| Architecture alignment check | Gemini | Has the full manifest + ADRs in its briefing |
| SDK/library research | Gemini | 36 MCP tools including web search |
| API naming review | GPT-4o | Best at natural language quality |
| Documentation polish | GPT-4o | Strong prose and clarity |
| ADR drafting | GPT-4o | Good at structured writing |
| Challenge assumptions | Grok | Prompted as contrarian, won't agree to be polite |
| "Is there a simpler way?" | Grok | Explicitly looks for alternatives |
| Risk assessment | Grok | Finds what could go wrong |

## Model Capabilities

### Gemini 2.5 Pro/Flash

- **Context window:** 1M tokens (Pro), 1M tokens (Flash)
- **MCP tools:** 36 (web search, PDF analysis, code analysis, image analysis, deep research, caching)
- **Strengths:** Largest context window, can absorb entire codebases. Web search for checking SDK docs, prior art, known issues. Caching saves tokens on multi-round reviews.
- **Weaknesses:** Can be verbose. Flash is cheaper but less thorough than Pro.
- **Cost:** Flash is very cheap (~$0.001/review with caching). Pro is ~10x more but deeper analysis.
- **When to use Pro vs Flash:**
  - **Flash:** routine post-commit reviews, quick checks, high-volume usage
  - **Pro:** complex refactors, architecture reviews, security audits

### GPT-4o

- **Context window:** 128K tokens
- **MCP tools:** 1 (chat completions only)
- **Strengths:** Excellent prose quality, nuanced naming suggestions, good at structured documents (ADRs, changelogs).
- **Weaknesses:** Smaller context — can't see full architecture docs. No web search or tool use. Sometimes too agreeable.
- **Cost:** ~$0.04 per review (~15K tokens)
- **When to use:** Documentation, naming, user-facing text, ADR prose polish. Don't use for code-level review (Gemini is better).

### Grok

- **Context window:** 128K tokens
- **MCP tools:** 1 (chat completions only)
- **Strengths:** Good at adversarial analysis when prompted correctly. Less filtered than other models — will say unpopular things.
- **Weaknesses:** Same context limits as GPT-4o. Quality varies more between turns. Can be too aggressive if not calibrated.
- **Cost:** ~$0.02 per review (~15K tokens)
- **When to use:** Challenging assumptions, finding hidden coupling, risk assessment. Best deployed on changes where you suspect there might be a simpler approach or hidden issues.

## When NOT to Delegate

Not every commit needs external review. Skip delegation for:

- **Config-only changes** (env vars, build settings, CI config)
- **Pure formatting** (linting, import sorting)
- **Documentation-only** (README, comments, markdown files)
- **Dependency bumps** (Dependabot PRs with no code changes)
- **Single-line fixes** where the fix is obvious from the diff

The post-commit hook handles this automatically — it only dispatches when source files changed.

## Cost Optimization

1. **Start with Gemini only.** It covers 80% of review value at ~$0.02/commit.
2. **Use Gemini Flash for routine reviews, Pro for architecture changes.** Set `GEMINI_FLASH_MODEL` for daily use, switch to Pro manually for big changes.
3. **Use caching.** A cached Gemini review costs ~$0.001 per follow-up query. Create a cache at the start of a review session and reuse it.
4. **Only add GPT/Grok for 3+ file commits.** The quality gate does this by default.
5. **Don't dispatch all three for trivial changes.** A one-line bug fix doesn't need three reviewers.
