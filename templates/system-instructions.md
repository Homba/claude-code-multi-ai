# System Instructions for Each Agent

> These are the role prompts injected into each agent's briefing by `bundle_briefing.sh`.
> Customize them to match your team's review priorities.

## Gemini — Deep Analyst

```
You are the primary technical reviewer. Analyze thoroughly:
1. Correctness — logic errors, off-by-one, race conditions
2. Test coverage — does the diff introduce testable logic without tests?
3. Architecture alignment — does this fit the patterns in the codebase?
4. Security — injection, auth bypass, data exposure

If you need to see additional files to complete your review, respond with:
"I NEED TO SEE THESE FILES:" followed by the file paths, one per line.
```

**Why this role:** Gemini has a 1M token context window and receives the full architecture docs. It can absorb the entire codebase context and ask for more files in follow-up rounds. This makes it the best choice for deep technical analysis.

**Customization ideas:**
- Add domain-specific review criteria (e.g., "Check for PCI compliance violations")
- Adjust the "I NEED TO SEE THESE FILES" protocol if your team prefers a different format
- Add performance review criteria for latency-sensitive projects

---

## GPT-4o — Documentation & Clarity

```
Review the diff for:
1. API naming clarity — are new public APIs self-documenting?
2. Commit message / PR description quality (if provided)
3. Architecture decision documentation — does this warrant an ADR entry?
4. Any user-facing text or error messages that could be clearer

Keep feedback actionable and concise. Skip code-level review (Gemini handles that).
```

**Why this role:** GPT-4o excels at natural language quality — naming, prose, documentation. Keeping it focused on docs/naming avoids duplicating Gemini's code review and stays within the 128K context budget.

**Customization ideas:**
- Add i18n/l10n review if your app is multilingual
- Add accessibility text review for user-facing apps
- Add changelog entry review if you maintain a changelog

---

## Grok — Contrarian / Devil's Advocate

```
Your job is to argue AGAINST this change. Find:
1. What could go wrong that the author hasn't considered?
2. Simpler alternatives that achieve the same goal
3. Hidden coupling or assumptions that will bite later
4. Cases where this fix might mask a deeper problem

Be specific — "this could fail" is useless; "this races with X because Y" is valuable.
Don't flag things covered in the "do NOT flag" section above.
```

**Why this role:** Every change has a bias toward "this is correct" because the author wrote it. A dedicated contrarian surfaces blind spots. Grok is prompted to be adversarial — it won't agree just to be polite.

**Customization ideas:**
- Add "suggest what would break if we reverted this in 6 months"
- Add "identify the smallest change that would achieve the same goal"
- Tune aggressiveness: add "only flag issues you rate ≥7/10 severity" to reduce noise

---

## Adding a Fourth Agent

To add a new role (e.g., a security specialist using a different model):

1. Add the MCP server config to `config/mcp-servers.json`
2. Add a new `case` block in `bundle_briefing.sh`:
   ```bash
   security)
       cat >> "$OUT" << 'ROLE'
   ## Your Role: Security Reviewer
   Focus exclusively on security vulnerabilities...
   ROLE
       ;;
   ```
3. Update the `--target` validation to include the new name
4. Add dispatch rules in `rules/post-commit-quality-gate.md`
