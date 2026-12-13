# Secret scan in the git hooks (gitleaks)

Blocks commits and pushes that add a key, token or password. Two lines of defence:

| Hook | Scans |
|---|---|
| **pre-commit** | the staged changes |
| **pre-push** | the commits being pushed (catches commits made with `SKIP_GITLEAKS=1` or on a machine without the hook) |

- **gitleaks 8.30.1, pinned.** `install.sh` downloads the release for your platform from GitHub and checks its
  SHA-256 against the value written in the script (from the release's `checksums.txt`, which matches GitHub's own
  asset digest). It lives in `<git common dir>/gitleaks/8.30.1/` — outside the work tree, shared by all worktrees.
- **Rules:** gitleaks' defaults plus `.gitleaks.toml` at the repo root (allowlists, each with a reason).
- **Output is redacted:** a finding shows the file, line and rule, never the secret.
- Hooks live in `.git/hooks/` (not versioned). The installed `gitleaks-check.sh` sits next to them, so the scan works on
  every branch, also ones older than these files. Same for the rules: `install.sh` copies `.gitleaks.toml` to
  `.git/hooks/gitleaks.toml`, used when a branch has no `.gitleaks.toml` of its own. After changing `.gitleaks.toml`,
  run `install.sh` again.
- Existing hooks are never overwritten. Git LFS's stock pre-push is replaced by ours (same LFS upload plus the scan,
  backup kept); any other existing hook is left alone and `install.sh` prints the line to add.

## Install

macOS / Linux, from the repo root:
```
sh scripts/git-hooks/install.sh
sh scripts/git-hooks/install.sh --check
```
Windows: the same in **Git Bash** (Git for Windows runs hooks with its own `sh`). Not tested on Windows.
Alternative: install gitleaks yourself (`brew install gitleaks`, `winget install Gitleaks.Gitleaks`), then
`sh scripts/git-hooks/install.sh --no-download`; the hooks then warn when its version isn't 8.30.1.

## Check that it works

Make a throwaway file with an invented token in the shape of a GitHub token (`ghp_` + 36 random letters/digits, typed
by hand), `git add` it and commit: the commit must fail with `[gitleaks] possible secret found (redacted above) —
blocked.` Then `git restore --staged <file>` and delete it. The automated version, in throwaway repos:
```
GITLEAKS_TEST_BIN=<path to gitleaks> python3 -m unittest discover -s scripts/git-hooks -p 'test_*.py'
```

## When it blocks you

1. **A real secret:** remove it. Keys belong in a password manager, the OS keychain or an untracked `.env`, never in a
   file git tracks. Already committed (not pushed)? Amend or drop that commit. Already pushed? Revoke the key —
   removing it from the file does not remove it from history.
2. **An invented value in a test or example:** end the line with the comment `gitleaks:allow`, or — for a whole fixture
   folder — add the path to `.gitleaks.toml` (prefer `targetRules = ["generic-api-key"]` so provider-specific rules
   stay on).
3. **Emergency only, never for agents:** `SKIP_GITLEAKS=1 git commit …` / `… git push`. Say why in the commit message.

Removing a key never blocks: gitleaks only looks at added lines.

## Upgrading gitleaks

Change `GITLEAKS_VERSION` in `install.sh` and `gitleaks-check.sh` and the six SHA-256 values in `install.sh` (from the
new release's `checksums.txt`; compare with `gh api repos/gitleaks/gitleaks/releases/tags/v<version> --jq
'.assets[] | .name + " " + .digest'`), run the tests, then `sh scripts/git-hooks/install.sh` in each clone.
