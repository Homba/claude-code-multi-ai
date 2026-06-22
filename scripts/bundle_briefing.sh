#!/bin/bash
#
# bundle_briefing.sh — Build a context briefing for MCP agent delegation.
#
# Usage:
#   ./scripts/bundle_briefing.sh [OPTIONS] [extra_files...]
#
# Options:
#   --target gemini|gpt|grok   Target agent (default: gemini)
#   --scope  DIFF_RANGE        Git diff range (default: HEAD~1..HEAD)
#                               Shortcuts: "staged" = --cached, "last" = HEAD~1..HEAD
#   --task   DESCRIPTION       One-line task description injected into the briefing
#   --help                     Show this usage information
#
# Output: /tmp/{project}-briefing-{target}.md
#
# Gemini gets the full briefing (CLAUDE.md + architecture docs + touched files).
# GPT/Grok get a trimmed briefing (CLAUDE.md + touched files only).
#
# CUSTOMIZE: Edit the "Project Context" section below for your project.
#            Edit SOURCE_EXTENSIONS to match your language stack.

set -e

# --- Configuration ---
# Add or remove extensions to match your project's languages.
SOURCE_EXTENSIONS='*.swift *.kt *.kts *.py *.ts *.tsx *.js *.jsx *.go *.rs *.java *.c *.cpp *.h *.rb *.php *.json *.md'

usage() {
    sed -n '2,/^$/{ s/^# //; s/^#//; p; }' "$0"
    exit 0
}

REPO_ROOT="$(git rev-parse --show-toplevel)"
PROJECT_NAME="$(basename "$REPO_ROOT")"
TARGET="gemini"
SCOPE="HEAD~1..HEAD"
TASK=""
EXTRA_FILES_COUNT=0

while [ $# -gt 0 ]; do
    case "$1" in
        --target)
            TARGET="$2"
            case "$TARGET" in
                gemini|gpt|grok) ;;
                *) printf "Error: --target must be gemini, gpt, or grok (got '%s')\n" "$TARGET" >&2; exit 1 ;;
            esac
            shift 2
            ;;
        --scope)
            case "$2" in
                staged) SCOPE="--cached" ;;
                last)   SCOPE="HEAD~1..HEAD" ;;
                *)      SCOPE="$2" ;;
            esac
            shift 2
            ;;
        --task) TASK="$2"; shift 2 ;;
        --help|-h) usage ;;
        --) shift; break ;;
        -*) printf "Error: unknown option '%s' (use --help for usage)\n" "$1" >&2; exit 1 ;;
        *) break ;;
    esac
done

OUT="/tmp/${PROJECT_NAME}-briefing-${TARGET}.md"

# Build the extension arguments for git diff
DIFF_PATHSPECS=""
for ext in $SOURCE_EXTENSIONS; do
    DIFF_PATHSPECS="$DIFF_PATHSPECS -- $ext"
done

# Resolve touched files from the diff
if [ "$SCOPE" = "--cached" ]; then
    eval "TOUCHED_FILES=\$(git diff --cached --name-only $DIFF_PATHSPECS 2>/dev/null || true)"
    DIFF_CONTENT=$(git diff --cached 2>/dev/null || true)
else
    eval "TOUCHED_FILES=\$(git diff --name-only \"$SCOPE\" $DIFF_PATHSPECS 2>/dev/null || true)"
    DIFF_CONTENT=$(git diff "$SCOPE" 2>/dev/null || true)
fi

# --- Start building the briefing ---
# CUSTOMIZE: Replace this header with your project's domain context.
# List intentional patterns, hardware constraints, and things reviewers
# should NOT flag. This eliminates false positives from generalist models.

cat > "$OUT" << HEADER
# ${PROJECT_NAME} Code Review Briefing

## Project Context (read before reviewing)

<!-- CUSTOMIZE THIS SECTION for your project. Examples: -->
<!-- - Hardware constraints (e.g., BT audio only, embedded, mobile) -->
<!-- - Data flow boundaries (e.g., all URLs are local files) -->
<!-- - Intentional patterns that look like bugs but aren't -->
<!-- - What severity to focus on (race conditions, memory leaks, etc.) -->

**Severity focus**: race conditions, deadlocks, memory leaks, data corruption, security issues.
Skip: style nits, naming suggestions, missing comments, theoretical edge cases.

HEADER

# Task description
if [ -n "$TASK" ]; then
    printf "## Task\n\n%s\n\n" "$TASK" >> "$OUT"
fi

# Role-specific instructions
case "$TARGET" in
    gemini)
        cat >> "$OUT" << 'ROLE'
## Your Role: Deep Analyst

You are the primary technical reviewer. Analyze thoroughly:
1. Correctness — logic errors, off-by-one, race conditions
2. Test coverage — does the diff introduce testable logic without tests?
3. Architecture alignment — does this fit the patterns in the codebase?
4. Security — injection, auth bypass, data exposure

If you need to see additional files to complete your review, respond with:
"I NEED TO SEE THESE FILES:" followed by the file paths, one per line.

ROLE
        ;;
    gpt)
        cat >> "$OUT" << 'ROLE'
## Your Role: Documentation & Clarity

Review the diff for:
1. API naming clarity — are new public APIs self-documenting?
2. Commit message / PR description quality (if provided)
3. Architecture decision documentation — does this warrant an ADR entry?
4. Any user-facing text or error messages that could be clearer

Keep feedback actionable and concise. Skip code-level review (Gemini handles that).

ROLE
        ;;
    grok)
        cat >> "$OUT" << 'ROLE'
## Your Role: Contrarian / Devil's Advocate

Your job is to argue AGAINST this change. Find:
1. What could go wrong that the author hasn't considered?
2. Simpler alternatives that achieve the same goal
3. Hidden coupling or assumptions that will bite later
4. Cases where this fix might mask a deeper problem

Be specific — "this could fail" is useless; "this races with X because Y" is valuable.
Don't flag things covered in the "do NOT flag" section above.

ROLE
        ;;
esac

# --- CLAUDE.md (always included if it exists) ---
if [ -f "$REPO_ROOT/CLAUDE.md" ]; then
    printf "\n---\n\n## CLAUDE.md (project constraints & conventions)\n\n" >> "$OUT"
    cat "$REPO_ROOT/CLAUDE.md" >> "$OUT"
fi

# --- Architecture docs (Gemini only) ---
if [ "$TARGET" = "gemini" ]; then
    for doc in "$REPO_ROOT/docs/architecture-manifest.md" "$REPO_ROOT/docs/architecture-decisions.md" "$REPO_ROOT/docs/architecture.md"; do
        if [ -f "$doc" ]; then
            docname="$(basename "$doc" .md)"
            printf "\n---\n\n## %s\n\n" "$docname" >> "$OUT"
            cat "$doc" >> "$OUT"
        fi
    done
fi

# --- Git diff ---
printf "\n---\n\n## Git Diff\n\n\`\`\`diff\n" >> "$OUT"
printf "%s" "$DIFF_CONTENT" >> "$OUT"
printf "\n\`\`\`\n" >> "$OUT"

# --- Full contents of touched files ---
if [ -n "$TOUCHED_FILES" ]; then
    printf "\n---\n\n## Full Contents of Changed Files\n\n" >> "$OUT"
    echo "$TOUCHED_FILES" | while IFS= read -r f; do
        if [ -f "$REPO_ROOT/$f" ]; then
            printf "### %s\n\n\`\`\`\n" "$f" >> "$OUT"
            cat "$REPO_ROOT/$f" >> "$OUT"
            printf "\n\`\`\`\n\n" >> "$OUT"
        fi
    done
fi

# --- Extra files (positional args, properly quoted) ---
if [ $# -gt 0 ]; then
    printf "\n---\n\n## Additional Context Files\n\n" >> "$OUT"
    for f in "$@"; do
        filepath="$f"
        if [ ! -f "$filepath" ]; then
            filepath="$REPO_ROOT/$f"
        fi
        if [ -f "$filepath" ]; then
            printf "### %s\n\n\`\`\`\n" "$f" >> "$OUT"
            cat "$filepath" >> "$OUT"
            printf "\n\`\`\`\n\n" >> "$OUT"
        else
            printf "### %s\n\n(file not found)\n\n" "$f" >> "$OUT"
        fi
    done
fi

# --- Size report ---
SIZE=$(wc -c < "$OUT" | tr -d ' ')
TOKENS_EST=$((SIZE / 4))

# Budget warnings for GPT/Grok (128K context ~ 512KB, but leave room for response)
if [ "$TARGET" != "gemini" ] && [ "$SIZE" -gt 400000 ]; then
    printf "\n---\n\n> **WARNING**: Briefing is %s bytes (~%s tokens). " "$SIZE" "$TOKENS_EST" >> "$OUT"
    printf "This may exceed %s's effective context. Consider reducing scope.\n" "$TARGET" >> "$OUT"
fi

printf "\nBriefing written to: %s\n" "$OUT" >&2
printf "  Target: %s | Size: %s bytes (~%s tokens)\n" "$TARGET" "$SIZE" "$TOKENS_EST" >&2
if [ -n "$TOUCHED_FILES" ]; then
    FILE_COUNT=$(echo "$TOUCHED_FILES" | wc -l | tr -d ' ')
    printf "  Changed files: %s\n" "$FILE_COUNT" >&2
fi
