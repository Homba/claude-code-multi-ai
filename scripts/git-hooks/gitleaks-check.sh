#!/bin/sh
# Secret scan for the git hooks. Installed next to the hooks by scripts/git-hooks/install.sh,
# so it works on every branch, also ones that predate it. Docs: scripts/git-hooks/README.md.
#
#   gitleaks-check.sh staged     pre-commit: the staged changes
#   gitleaks-check.sh push       pre-push: the commits being pushed ("<local ref> <local sha> <remote ref> <remote sha>"
#                                lines on stdin, as git hands them to pre-push)
#
# Uses the pinned gitleaks in <git common dir>/gitleaks/<version>/ (install.sh puts it there), else `gitleaks` on PATH.
# Findings are always redacted: the secret itself is never printed. Exit 1 blocks the commit/push.
# Emergency only, never for agents: SKIP_GITLEAKS=1 (say why in the commit message).

GITLEAKS_VERSION=8.30.1
MODE="$1"

say() { echo "  [gitleaks] $*" >&2; }

if [ "$SKIP_GITLEAKS" = "1" ]; then
    say "SKIP_GITLEAKS=1 — secret scan skipped"
    exit 0
fi

ROOT="$(git rev-parse --show-toplevel)" || exit 1
COMMON="$(cd "$(git rev-parse --git-common-dir)" && pwd)" || exit 1

BIN=""
for candidate in "$COMMON/gitleaks/$GITLEAKS_VERSION/gitleaks" "$COMMON/gitleaks/$GITLEAKS_VERSION/gitleaks.exe"; do
    [ -x "$candidate" ] && BIN="$candidate" && break
done
if [ -z "$BIN" ] && command -v gitleaks >/dev/null 2>&1; then
    BIN="gitleaks"
    found="$(gitleaks version 2>/dev/null | tr -d 'v\r')"
    [ "$found" = "$GITLEAKS_VERSION" ] || say "gitleaks on PATH is $found, pinned is $GITLEAKS_VERSION — run scripts/git-hooks/install.sh"
fi
if [ -z "$BIN" ]; then
    say "gitleaks $GITLEAKS_VERSION is not installed — blocked. Install it: sh scripts/git-hooks/install.sh"
    exit 1
fi

set -- --redact --no-banner --no-color -v
# Config: the branch's own .gitleaks.toml; a branch older than it gets the copy install.sh put next to the hooks
# (without it, gitleaks' defaults would flag whatever the config allowlists).
HOOK_DIR="$(cd "$(dirname "$0")" && pwd)"
if [ -f "$ROOT/.gitleaks.toml" ]; then
    set -- "$@" --config "$ROOT/.gitleaks.toml"
elif [ -f "$HOOK_DIR/gitleaks.toml" ]; then
    say "this branch has no .gitleaks.toml — using the copy installed with the hooks"
    set -- "$@" --config "$HOOK_DIR/gitleaks.toml"
fi

case "$MODE" in
    staged)
        "$BIN" git --pre-commit --staged "$@" "$ROOT" >&2
        rc=$?
        ;;
    push)
        rc=0
        # shellcheck disable=SC2034  # remote_ref: positional placeholder in git's pre-push line
        while read -r local_ref local_sha remote_ref remote_sha; do
            [ -z "$local_sha" ] && continue
            case "$local_sha" in 0000000000000000000000000000000000000000) continue ;; esac   # branch deletion
            case "$local_ref" in refs/tags/*) continue ;; esac
            if [ "$remote_sha" = "0000000000000000000000000000000000000000" ]; then
                # new branch on the remote: scan only what it adds on top of the main line
                base=""
                for main_line in develop main master; do
                    base=$(git merge-base "$local_sha" "$main_line" 2>/dev/null) && break
                done
                if [ -z "$base" ]; then
                    say "no merge base with develop/main/master for $local_ref — scanning its whole history"
                    range="$local_sha"
                elif [ "$base" = "$local_sha" ]; then
                    continue   # nothing beyond the main line (its commits went through pre-commit)
                else
                    range="$base..$local_sha"
                fi
            else
                range="$remote_sha..$local_sha"
            fi
            "$BIN" git --log-opts="$range" "$@" "$ROOT" >&2 || rc=1
        done
        ;;
    *)
        say "usage: gitleaks-check.sh staged|push"
        exit 2
        ;;
esac

if [ "$rc" -ne 0 ]; then
    say "possible secret found (redacted above) — blocked."
    say "Remove it and keep keys in a password manager / keychain / untracked .env instead. An invented test key:"
    say "add the path to .gitleaks.toml's allowlist, or end the line with the comment  gitleaks:allow"
    exit 1
fi
exit 0
