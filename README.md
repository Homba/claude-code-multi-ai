# claude-code-multi-ai

Multi-AI code review with Claude Code — orchestrate Gemini, GPT, and Grok via MCP for automated post-commit quality gates.

## What This Is

A ready-to-use setup for turning [Claude Code](https://claude.ai/code) into a multi-agent review system. Claude acts as the orchestrator, delegating specialized reviews to three external AI models via [Model Context Protocol (MCP)](https://modelcontextprotocol.io):

| Agent | Role | Context budget |
|-------|------|---------------|
| **Gemini** | Deep analyst — code correctness, test coverage, architecture alignment | Full (~110KB) |
| **GPT-4o** | Documentation — API naming, prose quality, user-facing text | Trimmed (~60KB) |
| **Grok** | Contrarian — argues against the change, finds hidden coupling | Trimmed (~60KB) |

After every commit, a quality gate hook fires and Claude automatically:
1. Builds a context-injected briefing from the git diff
2. Dispatches Gemini for code + test + architecture review
3. Adds GPT + Grok for multi-file commits (3+ source files)
4. Acts on findings — writes missing tests, flags architecture concerns, reports a summary

## Why Three Models?

Each model has different strengths and blind spots. A single reviewer (even a good one) develops patterns it consistently misses. Using three models with distinct roles catches more issues:

- **Gemini** has a 1M token context window and 36 MCP tools (web search, PDF analysis, code review). It gets the full architecture docs and can ask for additional files.
- **GPT-4o** excels at prose and naming — things that are hard to review mechanically.
- **Grok** is deliberately prompted as a contrarian. Its job is to argue *against* the change, which surfaces assumptions the author didn't question.

The key innovation is **structured context injection**: a briefing script auto-assembles the right amount of context per agent from the git diff, so you never need to manually copy-paste files into prompts.

## Quick Start

You can use all three agents or start with **Gemini only** — it provides the highest value as a standalone reviewer (code correctness, test coverage, architecture alignment, plus 36 MCP tools including web search). GPT and Grok are optional additions for multi-perspective review.

### Automated Setup

```bash
# Clone this repo
git clone https://github.com/Homba/claude-code-multi-ai.git
cd claude-code-multi-ai

# Run the installer — it copies scripts, rules, and hooks into your project
./setup.sh /path/to/your/project
```

The installer prompts for Gemini-only vs full multi-agent setup, copies all files, and creates the Claude Code hook configuration.

### Manual Setup

If you prefer to set things up manually:

<details>
<summary>Click to expand manual steps</summary>

#### 1. Install Claude Code

```bash
npm install -g @anthropic-ai/claude-code
```

Or install the [VS Code extension](https://marketplace.visualstudio.com/items?itemName=anthropic.claude-code). You need a Claude Max subscription or API key.

#### 2. Get API keys

**Gemini-only setup** — just one key:

| Service | Where to get a key |
|---------|-------------------|
| Gemini | https://aistudio.google.com/apikey |

**Full multi-agent setup** — add two more:

| Service | Where to get a key |
|---------|-------------------|
| OpenAI | https://platform.openai.com/api-keys |
| Grok (xAI) | https://console.x.ai |

All services have free tiers or low-cost prepaid options.

#### 3. Configure MCP servers

Copy the template into your project's Claude config:

```bash
# Full setup (all three agents)
cp config/mcp-servers.json ~/.claude/projects/<your-project-path>/.claude.json

# Or Gemini-only setup
cp config/mcp-servers-gemini-only.json ~/.claude/projects/<your-project-path>/.claude.json

# Edit and replace YOUR_*_KEY placeholders with real keys
```

> **Note:** `<your-project-path>` is the full absolute path to your project with slashes replaced by dashes (e.g., `/Users/me/dev/myapp` becomes `Users-me-dev-myapp`). Claude Code creates this directory structure automatically on first launch.

Or tell Claude Code directly:

```
Please add the Gemini MCP server to my project config
```

See [config/](config/) for both templates.

#### 4. Add the briefing script

```bash
cp scripts/bundle_briefing.sh <your-repo>/scripts/
chmod +x <your-repo>/scripts/bundle_briefing.sh
```

#### 5. Add the quality gate rules

```bash
mkdir -p <your-repo>/.claude/rules
cp rules/post-commit-quality-gate.md <your-repo>/.claude/rules/
cp rules/testing-policy.md <your-repo>/.claude/rules/
```

#### 6. Set up the post-commit hook

```bash
mkdir -p <your-repo>/.claude/hooks
cp hooks/post-commit-check.sh <your-repo>/.claude/hooks/
chmod +x <your-repo>/.claude/hooks/post-commit-check.sh
```

Add the hook trigger to your `.claude/settings.json`:

```json
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          {
            "type": "command",
            "command": ".claude/hooks/post-commit-check.sh",
            "timeout": 10
          }
        ]
      }
    ]
  }
}
```

</details>

### After Setup

1. **Add your API keys** to the MCP config (the installer tells you where)
2. **Customize the review context header** — edit `scripts/bundle_briefing.sh` and replace the `Project Context` section with your project's domain-specific context. This tells reviewers what's intentional in your codebase so they don't flag it as a bug.
3. **Add the multi-AI section to your CLAUDE.md** — this tells Claude how to use the MCP agents and briefing script. See [examples/CLAUDE.md](examples/CLAUDE.md) for a template you can copy into your project's `CLAUDE.md`.
4. **Launch Claude Code** in your project and start committing!

## How It Works

### The Briefing Script

`scripts/bundle_briefing.sh` is the core of the system. It auto-assembles context packages from the git diff:

```bash
# Build briefings for each agent
./scripts/bundle_briefing.sh --target gemini --task "Review for correctness"
./scripts/bundle_briefing.sh --target gpt --task "Review naming and docs"
./scripts/bundle_briefing.sh --target grok --task "Devil's advocate review"
```

**Options:**
- `--target gemini|gpt|grok` — which agent (default: gemini)
- `--scope HEAD~1..HEAD|staged|<range>` — git diff range (default: last commit)
- `--task "description"` — one-line task injected into the briefing
- Extra positional args — additional files to include

**What each target gets:**

| Content | Gemini | GPT | Grok |
|---------|--------|-----|------|
| Review context header | yes | yes | yes |
| CLAUDE.md | yes | yes | yes |
| Architecture docs | yes | no | no |
| Git diff | yes | yes | yes |
| Full touched files | yes | yes | yes |

Gemini gets architecture docs because it reviews architecture alignment. GPT/Grok skip them to stay within their 128K context windows.

### The Post-Commit Quality Gate

When Claude commits code, the hook fires and checks:

1. **Gemini review** — dispatched for every source commit (code, tests, architecture)
2. **Architecture manifest** — regenerated if source files changed
3. **Arc42 / docs** — checked for staleness
4. **Task board** — updated if tasks are affected
5. **GPT + Grok** — added for commits touching 3+ source files

Claude dispatches Gemini in the background and continues with the other checks in parallel.

> **Important:** The quality gate hook uses Claude Code's `PostToolUse` event, which only fires when commits are made through Claude Code's Bash tool. Commits from a regular terminal, IDE, or CI pipeline will **not** trigger it. For team-wide enforcement, consider adapting the hook as a standard `.git/hooks/post-commit` script.

### Gemini Cache Workflow

For multi-round reviews, Gemini supports caching to save tokens:

1. Build briefing → `/tmp/...-briefing-gemini.md`
2. Create cache: `gemini-create-cache` (TTL 60 min)
3. Query via `gemini-query-cache` — briefing tokens are free (already cached)
4. Follow-up rounds cost only the new prompt + response tokens

See [patches/gemini-cache-fixes.md](patches/gemini-cache-fixes.md) for known issues and workarounds.

## File Structure

```
claude-code-multi-ai/
├── README.md                           # This file
├── setup.sh                            # Interactive installer
├── config/
│   ├── mcp-servers.json                # Full setup (Gemini + GPT + Grok)
│   └── mcp-servers-gemini-only.json    # Gemini-only setup
├── .gitleaks.toml                      # Secret-scan rules for this repo's own git hooks
├── scripts/
│   ├── bundle_briefing.sh              # Context-injection briefing builder
│   └── git-hooks/                      # Secret scan (gitleaks) for pre-commit + pre-push
├── rules/
│   ├── post-commit-quality-gate.md     # Quality gate behavioral rules
│   └── testing-policy.md               # Testing policy template
├── hooks/
│   └── post-commit-check.sh            # Post-commit hook script
├── templates/
│   ├── review-context-header.md        # Fill-in template for project context
│   └── system-instructions.md          # Role prompts for each agent + customization guide
├── docs/
│   ├── model-comparison.md             # When to use which model + cost optimization
│   └── ask-back-workflow.md            # Multi-turn Gemini delegation pattern
├── examples/
│   ├── CLAUDE.md                       # Example CLAUDE.md with multi-AI section
│   └── docs/
│       ├── architecture-manifest.md    # Example API surface manifest
│       ├── architecture-decisions.md   # Example ADR document
│       └── arc42-documentation.md      # Example arc42 template (all 12 sections)
└── patches/
    └── gemini-cache-fixes.md           # Gemini MCP cache bug workarounds
```

## Customization

### Review Context Header

The most important thing to customize is the review context header in `bundle_briefing.sh`. This tells external reviewers what's *intentional* in your codebase so they don't flag it as a bug.

Example from a hardware project:
```
- BT polling loop is intentional (no completion callback available)
- Empty catch blocks in frame processing are acceptable (frame drops are OK)
- session.stop() without start() is by design
```

Example from a web app:
```
- setTimeout in useEffect cleanup is intentional (debounce pattern)
- No CSRF tokens on internal API routes (behind VPN)
- Console.log statements in dev middleware are kept in production builds
```

### Adding More Agents

The system supports any MCP-compatible chat completions server. To add a fourth agent:

1. Add the server config to `mcp-servers.json`
2. Add a new `case` block in `bundle_briefing.sh` for the role prompt
3. Add dispatch rules in `post-commit-quality-gate.md`

### Architecture Documents

The briefing script automatically includes architecture docs in Gemini's briefing (if they exist at `docs/architecture-manifest.md` and `docs/architecture-decisions.md`). These give Gemini the context to check whether code changes align with your documented architecture.

See [examples/docs/](examples/docs/) for templates:

- **[architecture-manifest.md](examples/docs/architecture-manifest.md)** — API surface reference listing public types, methods, and module dependencies. Ideally auto-generated from your source tree.
- **[architecture-decisions.md](examples/docs/architecture-decisions.md)** — ADR (Architecture Decision Records) capturing what was decided, what was rejected, and why. Gemini checks new code against these to flag violations.
- **[arc42-documentation.md](examples/docs/arc42-documentation.md)** — Full [arc42](https://arc42.org) template with all 12 sections. The quality gate checks whether code changes affect any documented section.

### Adjusting Thresholds

- **3+ files for GPT/Grok**: Change this threshold in `post-commit-quality-gate.md` based on your token budget
- **Architecture docs inclusion**: If your architecture docs are small, include them for all agents
- **Gemini cache TTL**: Default 60 min; increase for long review sessions

### Keeping API Keys Out of Git

This setup handles three API keys, so a secret scan in the git hooks is a good companion. [scripts/git-hooks/](scripts/git-hooks/) blocks commits and pushes that add a key or token, using a pinned, checksum-verified [gitleaks](https://github.com/gitleaks/gitleaks) (findings are redacted). This repo uses it itself; to add it to your project, copy `scripts/git-hooks/` and `.gitleaks.toml`, then:

```bash
sh scripts/git-hooks/install.sh
sh scripts/git-hooks/install.sh --check
```

Details, exceptions for invented test keys, and what to do when it blocks you: [scripts/git-hooks/README.md](scripts/git-hooks/README.md).

## Token Costs

Approximate costs per commit review (as of June 2026):

| Agent | Tokens per review | Approx. cost |
|-------|-------------------|-------------|
| Gemini (cached) | ~500 new tokens | ~$0.001 |
| Gemini (uncached) | ~28K tokens | ~$0.02 |
| GPT-4o | ~15K tokens | ~$0.04 |
| Grok | ~15K tokens | ~$0.02 |

**Gemini-only**: a typical commit costs ~$0.02 (or ~$0.001 with caching). This is the recommended starting point.

**Full multi-agent**: multi-file commits with all three agents cost ~$0.08.

## Background

This setup was developed in production on a cross-platform mobile project (iOS, Android, Kotlin Multiplatform) where a solo developer needed to maintain code quality across multiple codebases with complex hardware and ML constraints.

The approach is domain-agnostic — the briefing script and quality gate work for any codebase where you want automated multi-perspective code review.

## License

MIT
