# CLAUDE.md

> Example CLAUDE.md showing how to reference the multi-AI setup. Add the
> "Multi-AI Collaboration" section below to your own CLAUDE.md.

## What This Is

<!-- Your project description here -->

## Build & Test Commands

<!-- Your build/test commands here -->

## Multi-AI Collaboration

Three external models are available as MCP tools for code review and research:

| Tool | Best for |
|------|----------|
| **Gemini** (36 tools: web search, code analysis, PDF, images) | Deep code review, architecture alignment, research, prior art |
| **GPT-4o** | Documentation polish, API naming review, prose quality |
| **Grok** | Contrarian second opinion, challenging assumptions |

### How to use

- **Automated:** The post-commit quality gate dispatches Gemini for every source commit. GPT + Grok are added for commits touching 3+ files.
- **Manual:** Ask Claude to delegate: `"Ask Gemini to review this diff"`, `"Use Grok to challenge this approach"`.
- **Briefing script:** `scripts/bundle_briefing.sh` auto-assembles context packages for each agent from the git diff. Always use it instead of manually copy-pasting code to MCP agents — they hallucinate without proper context.

### Context injection

When delegating to external models, always use the briefing script:

```bash
./scripts/bundle_briefing.sh --target gemini --task "Review for correctness"
./scripts/bundle_briefing.sh --target gpt --task "Review naming and docs"
./scripts/bundle_briefing.sh --target grok --task "Devil's advocate review"
```

This bundles CLAUDE.md, the git diff, full touched files, and (for Gemini) architecture docs into a single context package. External models don't have repo access — without the briefing, they will hallucinate.

### Rules

- `.claude/rules/post-commit-quality-gate.md` — quality gate checklist
- `.claude/rules/testing-policy.md` — when and how to write tests
