#!/bin/bash
#
# post-commit-check.sh — Quality gate that fires after every git commit.
#
# This script is triggered by Claude Code's PostToolUse hook (on Bash commands).
# It detects whether a git commit just happened, then prints a checklist for
# Claude to act on.
#
# NOTE: This hook ONLY fires when commits are made via Claude Code's Bash tool.
# Commits from a regular terminal, IDE, or CI pipeline will NOT trigger it.
# For team-wide enforcement, use a standard .git/hooks/post-commit instead.
#
# Install: add to .claude/settings.json under hooks.PostToolUse
# See README.md for the full settings.json snippet.

# Source file extensions to track (shared with bundle_briefing.sh)
SOURCE_EXT_PATTERN='\.(swift|kt|kts|py|ts|tsx|js|jsx|go|rs|java|c|cpp|h|rb|php)$'

# Only fire on actual git commit commands (not strings that happen to contain "git commit")
LAST_CMD="${CLAUDE_TOOL_INPUT:-}"
case "$LAST_CMD" in
    "git commit"*|"git -C"*"commit"*) ;;
    *) exit 0 ;;
esac

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || exit 0

echo ""
echo "=========================================="
echo "  POST-COMMIT QUALITY GATE"
echo "=========================================="
echo ""

# What changed in this commit?
CHANGED_FILES=$(git diff-tree --no-commit-id --name-only -r HEAD 2>/dev/null)
SOURCE_CHANGED=""
TEST_CHANGED=""
DOCS_CHANGED=""
FILE_COUNT=0

while IFS= read -r file; do
    if echo "$file" | grep -qE "$SOURCE_EXT_PATTERN"; then
        case "$file" in
            *[Tt]est*|*[Ss]pec*) TEST_CHANGED="yes" ;;
            *) SOURCE_CHANGED="yes"; FILE_COUNT=$((FILE_COUNT + 1)) ;;
        esac
    fi
    case "$file" in
        *.md|docs/*) DOCS_CHANGED="yes" ;;
    esac
done <<< "$CHANGED_FILES"

echo "Changed files:"
echo "$CHANGED_FILES" | head -20
echo ""

# 1. Gemini review
if [ -n "$SOURCE_CHANGED" ]; then
    echo "[CHECK] SOURCE FILES CHANGED — dispatch Gemini review"
    echo "  Run: bash scripts/bundle_briefing.sh --target gemini --task \"<commit summary>\""

    if [ -z "$TEST_CHANGED" ]; then
        echo "  [!] Source changed but NO test files updated — check for test gaps"
    fi

    # Multi-agent threshold
    if [ "$FILE_COUNT" -ge 3 ]; then
        echo ""
        echo "[CHECK] $FILE_COUNT SOURCE FILES — also dispatch GPT + Grok"
        echo "  Run: bash scripts/bundle_briefing.sh --target gpt --task \"...\""
        echo "  Run: bash scripts/bundle_briefing.sh --target grok --task \"...\""
    fi
else
    echo "[SKIP] No source files changed — skipping MCP review"
fi

# 2. Architecture / docs
if [ -n "$SOURCE_CHANGED" ]; then
    echo ""
    echo "[CHECK] ARCHITECTURE — regenerate docs if structural changes detected"
fi

# 3. Task board
echo ""
echo "[CHECK] TASK BOARD — does this commit advance any tracked tasks?"

echo ""
echo "=========================================="
