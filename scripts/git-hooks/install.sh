#!/bin/sh
# Installs the secret-scan git hooks (gitleaks) for this clone. Docs: scripts/git-hooks/README.md.
#
#   sh scripts/git-hooks/install.sh                pinned gitleaks + hooks (never overwrites someone else's hook)
#   sh scripts/git-hooks/install.sh --check        show what is installed, change nothing
#   sh scripts/git-hooks/install.sh --no-download  don't download; use gitleaks from PATH (brew/winget/scoop)
#
# The pinned binary goes to <git common dir>/gitleaks/<version>/ — shared by all worktrees, outside the work tree.
# macOS, Linux, Windows (Git Bash; the hooks run under Git for Windows' sh).

GITLEAKS_VERSION=8.30.1
TEMPLATE_MARKER="gitleaks-hook-template"   # whole file is ours: may be replaced
SCAN_MARKER="gitleaks-hook-scan"           # someone's hook that already calls the scan: leave alone

check_only=no
download=yes
for arg in "$@"; do
    case "$arg" in
        --check) check_only=yes ;;
        --no-download) download=no ;;
        -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
        *) echo "unknown option: $arg" >&2; exit 2 ;;
    esac
done

ROOT="$(git rev-parse --show-toplevel)" || exit 1
SRC="$ROOT/scripts/git-hooks"
COMMON="$(cd "$(git rev-parse --git-common-dir)" && pwd)"
HOOKS="$(git rev-parse --git-path hooks)"
case "$HOOKS" in /*|[A-Za-z]:*) ;; *) HOOKS="$ROOT/$HOOKS" ;; esac
mkdir -p "$HOOKS"
BIN_DIR="$COMMON/gitleaks/$GITLEAKS_VERSION"

# -- platform -> release asset and its pinned sha256 (from the release's checksums.txt, = GitHub's asset digest)
os="$(uname -s)"; arch="$(uname -m)"
case "$os/$arch" in
    Darwin/arm64)                 asset=darwin_arm64.tar.gz;  sha=b40ab0ae55c505963e365f271a8d3846efbc170aa17f2607f13df610a9aeb6a5 ;;
    Darwin/x86_64)                asset=darwin_x64.tar.gz;    sha=dfe101a4db2255fc85120ac7f3d25e4342c3c20cf749f2c20a18081af1952709 ;;
    Linux/x86_64)                 asset=linux_x64.tar.gz;     sha=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb ;;
    Linux/aarch64|Linux/arm64)    asset=linux_arm64.tar.gz;   sha=e4a487ee7ccd7d3a7f7ec08657610aa3606637dab924210b3aee62570fb4b080 ;;
    MINGW*/x86_64|MSYS*/x86_64|CYGWIN*/x86_64)
                                  asset=windows_x64.zip;      sha=d29144deff3a68aa93ced33dddf84b7fdc26070add4aa0f4513094c8332afc4e ;;
    MINGW*/aarch64|MINGW*/arm64|MSYS*/aarch64|MSYS*/arm64)
                                  asset=windows_arm64.zip;    sha=b95f5e4f5c425cedca7ee203d9afd29597e692c4924a12ed42f970537c72cc0f ;;
    *)                            asset="" ;;
esac
exe=gitleaks
case "$asset" in *.zip) exe=gitleaks.exe ;; esac

hook_state() {  # absent | ours | patched | lfs-stock | foreign
    if [ ! -f "$HOOKS/$1" ]; then echo absent
    elif grep -q "$TEMPLATE_MARKER" "$HOOKS/$1"; then echo ours
    elif grep -q "$SCAN_MARKER" "$HOOKS/$1"; then echo patched
    elif [ "$1" = pre-push ] && grep -q 'git lfs pre-push "\$@"' "$HOOKS/$1" &&
         [ "$(grep -v '^[[:space:]]*#' "$HOOKS/$1" | grep -c '[^[:space:]]')" -le 2 ]; then
        echo lfs-stock   # the hook `git lfs install` writes: our template does the same LFS upload
    else echo foreign
    fi
}

if [ "$check_only" = yes ]; then
    echo "hooks dir:   $HOOKS"
    if [ -x "$BIN_DIR/$exe" ]; then echo "gitleaks:    $BIN_DIR/$exe ($("$BIN_DIR/$exe" version))"
    elif command -v gitleaks >/dev/null 2>&1; then echo "gitleaks:    PATH, $(gitleaks version) (pinned: $GITLEAKS_VERSION)"
    else echo "gitleaks:    NOT INSTALLED"
    fi
    [ -f "$HOOKS/gitleaks-check.sh" ] && echo "check script: installed" || echo "check script: missing"
    [ -f "$HOOKS/gitleaks.toml" ] && echo "fallback config: installed" || echo "fallback config: missing (re-run install.sh)"
    echo "pre-commit:  $(hook_state pre-commit)"
    echo "pre-push:    $(hook_state pre-push)"
    exit 0
fi

sha256() {
    if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1" | cut -d' ' -f1
    else sha256sum "$1" | cut -d' ' -f1
    fi
}

# -- 1. pinned binary
if [ -x "$BIN_DIR/$exe" ]; then
    echo "gitleaks $GITLEAKS_VERSION already installed: $BIN_DIR/$exe"
elif [ "$download" = no ] || [ -z "$asset" ]; then
    [ -z "$asset" ] && echo "no pinned build for $os/$arch — install gitleaks $GITLEAKS_VERSION yourself (it must be on PATH)"
    command -v gitleaks >/dev/null 2>&1 || { echo "gitleaks not found on PATH" >&2; exit 1; }
    echo "using gitleaks from PATH: $(gitleaks version) (pinned: $GITLEAKS_VERSION)"
else
    tmp="$(mktemp -d 2>/dev/null || mktemp -d -t gitleaks)"
    file="gitleaks_${GITLEAKS_VERSION}_$asset"
    url="https://github.com/gitleaks/gitleaks/releases/download/v$GITLEAKS_VERSION/$file"
    echo "downloading $url"
    curl -fsSL -o "$tmp/$file" "$url" || { echo "download failed" >&2; rm -rf "$tmp"; exit 1; }
    got="$(sha256 "$tmp/$file")"
    if [ "$got" != "$sha" ]; then
        echo "CHECKSUM MISMATCH for $file (got $got, pinned $sha) — not installed" >&2
        rm -rf "$tmp"; exit 1
    fi
    mkdir -p "$BIN_DIR"
    case "$file" in
        *.tar.gz) tar -xzf "$tmp/$file" -C "$BIN_DIR" gitleaks ;;
        *.zip)
            if command -v unzip >/dev/null 2>&1; then unzip -o -q "$tmp/$file" gitleaks.exe -d "$BIN_DIR"
            else powershell.exe -NoProfile -Command "Expand-Archive -Force '$tmp/$file' '$BIN_DIR'"
            fi ;;
    esac
    rm -rf "$tmp"
    chmod +x "$BIN_DIR/$exe" 2>/dev/null
    [ -x "$BIN_DIR/$exe" ] || { echo "extraction failed" >&2; exit 1; }
    echo "installed gitleaks $("$BIN_DIR/$exe" version) (sha256 verified) -> $BIN_DIR/$exe"
fi

# -- 2. hooks
cp "$SRC/gitleaks-check.sh" "$HOOKS/gitleaks-check.sh" && chmod +x "$HOOKS/gitleaks-check.sh"
echo "check script -> $HOOKS/gitleaks-check.sh"
# fallback config for branches older than .gitleaks.toml (re-run install.sh after changing the config)
if [ -f "$ROOT/.gitleaks.toml" ]; then
    cp "$ROOT/.gitleaks.toml" "$HOOKS/gitleaks.toml"
    echo "fallback config -> $HOOKS/gitleaks.toml"
fi

for hook in pre-commit pre-push; do
    case "$(hook_state "$hook")" in
        absent|ours)
            cp "$SRC/$hook" "$HOOKS/$hook" && chmod +x "$HOOKS/$hook"
            echo "$hook -> installed" ;;
        patched)
            echo "$hook: your own hook, already calls the secret scan — left alone" ;;
        lfs-stock)
            backup="$HOOKS/$hook.bak-$(date +%Y%m%d-%H%M%S)"
            cp -p "$HOOKS/$hook" "$backup"
            cp "$SRC/$hook" "$HOOKS/$hook" && chmod +x "$HOOKS/$hook"
            echo "$hook: Git LFS's stock hook replaced by ours (same LFS upload + secret scan; backup: $backup)" ;;
        foreign)
            echo "$hook: an existing hook without the secret scan was left alone. To add the scan, put this into it:"
            if [ "$hook" = pre-commit ]; then
                echo "  sh \"\$(dirname \"\$0\")/gitleaks-check.sh\" staged || exit 1  # $SCAN_MARKER"
            else
                echo "  (read stdin once: PUSH_REFS=\$(cat), then)"
                # shellcheck disable=SC2016  # the literal text is what the user pastes
                printf '%s\n' '  printf '"'"'%s\n'"'"' "$PUSH_REFS" | sh "$(dirname "$0")/gitleaks-check.sh" push || exit 1  # '"$SCAN_MARKER"
            fi ;;
    esac
done
echo "done. Check: sh scripts/git-hooks/install.sh --check"
