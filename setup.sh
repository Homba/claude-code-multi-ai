#!/bin/bash
#
# setup.sh — Install claude-code-multi-ai into your project.
#
# Usage:
#   ./setup.sh /path/to/your/project
#   ./setup.sh                          # prompts for path interactively

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# --- Get target project path ---
TARGET_DIR="${1:-}"
if [ -z "$TARGET_DIR" ]; then
    printf "Enter the path to your project: "
    read -r TARGET_DIR
fi

# Expand ~ and resolve
TARGET_DIR="${TARGET_DIR/#\~/$HOME}"
TARGET_DIR="$(cd "$TARGET_DIR" 2>/dev/null && pwd)" || {
    printf "Error: directory '%s' does not exist.\n" "$1" >&2
    exit 1
}

if [ ! -d "$TARGET_DIR/.git" ]; then
    printf "Error: '%s' is not a git repository.\n" "$TARGET_DIR" >&2
    exit 1
fi

PROJECT_NAME="$(basename "$TARGET_DIR")"

# --- Choose setup type ---
echo ""
echo "Setup type:"
echo "  1) Gemini only (recommended starting point)"
echo "  2) Full multi-agent (Gemini + GPT + Grok)"
echo ""
printf "Choose [1/2] (default: 1): "
read -r SETUP_TYPE
SETUP_TYPE="${SETUP_TYPE:-1}"

# --- Copy files ---
echo ""
echo "Installing into: $TARGET_DIR"

# Briefing script
mkdir -p "$TARGET_DIR/scripts"
cp "$SCRIPT_DIR/scripts/bundle_briefing.sh" "$TARGET_DIR/scripts/"
chmod +x "$TARGET_DIR/scripts/bundle_briefing.sh"
echo "  + scripts/bundle_briefing.sh"

# Quality gate rules
mkdir -p "$TARGET_DIR/.claude/rules"
cp "$SCRIPT_DIR/rules/post-commit-quality-gate.md" "$TARGET_DIR/.claude/rules/"
cp "$SCRIPT_DIR/rules/testing-policy.md" "$TARGET_DIR/.claude/rules/"
echo "  + .claude/rules/post-commit-quality-gate.md"
echo "  + .claude/rules/testing-policy.md"

# Post-commit hook
mkdir -p "$TARGET_DIR/.claude/hooks"
cp "$SCRIPT_DIR/hooks/post-commit-check.sh" "$TARGET_DIR/.claude/hooks/"
chmod +x "$TARGET_DIR/.claude/hooks/post-commit-check.sh"
echo "  + .claude/hooks/post-commit-check.sh"

# Settings.json (create or warn)
SETTINGS_FILE="$TARGET_DIR/.claude/settings.json"
if [ -f "$SETTINGS_FILE" ]; then
    echo ""
    echo "  [!] .claude/settings.json already exists — not overwriting."
    echo "      Add this hook config manually if not already present:"
    echo ""
    echo '      "hooks": {'
    echo '        "PostToolUse": [{'
    echo '          "matcher": "Bash",'
    echo '          "hooks": [{ "type": "command", "command": ".claude/hooks/post-commit-check.sh", "timeout": 10 }]'
    echo '        }]'
    echo '      }'
else
    cat > "$SETTINGS_FILE" << 'SETTINGS'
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
SETTINGS
    echo "  + .claude/settings.json"
fi

# --- MCP server config ---
echo ""
CLAUDE_PROJECTS_DIR="$HOME/.claude/projects"
# Claude Code uses the full path with dashes
PROJECT_PATH_ENCODED=$(echo "$TARGET_DIR" | sed 's|/|-|g; s|^-||')
MCP_DIR="$CLAUDE_PROJECTS_DIR/$PROJECT_PATH_ENCODED"

if [ -d "$MCP_DIR" ]; then
    MCP_FILE="$MCP_DIR/.claude.json"
    if [ -f "$MCP_FILE" ]; then
        echo "  [!] $MCP_FILE already exists — not overwriting."
        echo "      See config/ in this repo for MCP server templates to add manually."
    else
        if [ "$SETUP_TYPE" = "2" ]; then
            cp "$SCRIPT_DIR/config/mcp-servers.json" "$MCP_FILE"
            echo "  + MCP config (full: Gemini + GPT + Grok)"
        else
            cp "$SCRIPT_DIR/config/mcp-servers-gemini-only.json" "$MCP_FILE"
            echo "  + MCP config (Gemini only)"
        fi
        echo ""
        echo "  IMPORTANT: Edit $MCP_FILE"
        echo "  and replace YOUR_*_KEY placeholders with real API keys."
    fi
else
    echo "  [!] Claude Code project directory not found at:"
    echo "      $MCP_DIR"
    echo ""
    echo "  This is normal if you haven't launched Claude Code in this project yet."
    echo "  Run 'claude' in $TARGET_DIR first, then re-run this setup,"
    echo "  or copy a config template manually:"
    if [ "$SETUP_TYPE" = "2" ]; then
        echo "      cp config/mcp-servers.json $MCP_DIR/.claude.json"
    else
        echo "      cp config/mcp-servers-gemini-only.json $MCP_DIR/.claude.json"
    fi
fi

# --- Done ---
echo ""
echo "=========================================="
echo "  Setup complete for: $PROJECT_NAME"
echo "=========================================="
echo ""
echo "Next steps:"
echo "  1. Edit scripts/bundle_briefing.sh — customize the 'Project Context' section"
echo "  2. Add your API keys to the MCP config (see above)"
echo "  3. Add the multi-AI section to your CLAUDE.md (see examples/CLAUDE.md)"
echo "  4. Launch Claude Code in your project and start committing!"
echo ""
echo "Optional: copy example docs to get started:"
echo "  mkdir -p $TARGET_DIR/docs"
echo "  cp examples/docs/architecture-manifest.md $TARGET_DIR/docs/"
echo "  cp examples/docs/architecture-decisions.md $TARGET_DIR/docs/"
echo ""
