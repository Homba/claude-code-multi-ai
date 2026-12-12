"""Tests for the secret-scan git hooks (this folder) in throwaway repos.

    GITLEAKS_TEST_BIN=<path to gitleaks> python3 -m unittest discover -s scripts/git-hooks -p 'test_*.py'

Needs gitleaks 8.30.1: GITLEAKS_TEST_BIN, else `gitleaks` on PATH, else the hook tests are skipped.
Self-contained: each test repo gets its own .gitleaks.toml, so the file works unchanged in any repo.
Every "secret" here is invented and built at run time (random characters), so this file contains none.
"""
import os
import random
import re
import shutil
import string
import subprocess
import tempfile
import unittest
from pathlib import Path

HOOK_SRC = Path(__file__).resolve().parent
VERSION = "8.30.1"
BIN = os.environ.get("GITLEAKS_TEST_BIN") or shutil.which("gitleaks")

# The test repo's config: defaults + one allowlist for the catch-all rule in a fixture folder.
TEST_CONFIG = """title = "hook tests"
[extend]
useDefault = true
[[allowlists]]
description = "generic-api-key in test fixtures"
targetRules = ["generic-api-key"]
paths = ['''(^|/)tests/fixtures/''']
"""


def fake_github_token() -> str:
    """A random string in the shape of a GitHub personal access token (provider-specific rule)."""
    return "ghp_" + "".join(random.choices(string.ascii_letters + string.digits, k=36))


def fake_generic_secret() -> str:
    """A random high-entropy value assigned to an api_key variable (catch-all generic-api-key rule)."""
    return "".join(random.choices(string.ascii_letters + string.digits, k=32))


SECRET_NAME = re.compile(r"KEY|TOKEN|SECRET|PASSWORD|CREDENTIAL", re.I)


def run(cmd, cwd, env=None, stdin=None):
    # Never hand the developer's real keys (often exported in the shell) to a child whose output we may print.
    base = {k: v for k, v in os.environ.items() if not SECRET_NAME.search(k)}
    return subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, input=stdin,
                          env={**base, "GIT_TERMINAL_PROMPT": "0", **(env or {})})


@unittest.skipUnless(BIN, "gitleaks not available (set GITLEAKS_TEST_BIN)")
class HookTests(unittest.TestCase):
    main_branch = "main"

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="gitleaks-hooks-test-"))
        self.repo = self.tmp / "repo"
        self.repo.mkdir()
        self.git("init", "-q", "-b", self.main_branch)
        self.git("config", "user.email", "test@example.invalid")
        self.git("config", "user.name", "Test")
        self.git("config", "core.hooksPath", str(self.repo / ".git" / "hooks"))  # ignore a global hooksPath
        shutil.copytree(HOOK_SRC, self.repo / "scripts" / "git-hooks",
                        ignore=shutil.ignore_patterns("__pycache__", "test_*.py"))
        (self.repo / ".gitleaks.toml").write_text(TEST_CONFIG)
        (self.repo / "README.md").write_text("test repo\n")
        self.git("add", "README.md", ".gitleaks.toml", "scripts")
        self.git("commit", "-q", "-m", "init")  # no hooks installed yet
        # the pinned binary where install.sh would put it (no download in tests)
        bin_dir = self.repo / ".git" / "gitleaks" / VERSION
        bin_dir.mkdir(parents=True)
        shutil.copy(BIN, bin_dir / "gitleaks")

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def git(self, *args, cwd=None, env=None, check=True):
        r = run(["git", *args], cwd or self.repo, env)
        if check and r.returncode != 0:
            self.fail(f"git {' '.join(args)} failed: {r.stderr}")
        return r

    def install(self, *args):
        r = run(["sh", "scripts/git-hooks/install.sh", *args], self.repo)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        return r.stdout

    def commit_file(self, rel, content, env=None, cwd=None):
        base = cwd or self.repo
        path = base / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)
        self.git("add", rel, cwd=base)
        return self.git("commit", "-m", f"add {rel}", cwd=base, env=env, check=False)

    def add_remote(self):
        remote = self.tmp / "remote.git"
        run(["git", "init", "-q", "--bare", str(remote)], self.tmp)
        self.git("remote", "add", "origin", str(remote))
        self.git("push", "-q", "origin", self.main_branch)  # before hooks: the remote has the init commit

    # -- pre-commit

    def test_clean_commit_passes(self):
        self.install()
        r = self.commit_file("notes.txt", "nothing secret here\n")
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_fake_key_is_blocked_and_redacted(self):
        self.install()
        token = fake_github_token()
        r = self.commit_file("tmp/fake_key.txt", f"token = {token}\n")
        self.assertNotEqual(r.returncode, 0, "commit with a key must be blocked")
        self.assertIn("blocked", r.stderr)
        self.assertNotIn(token, r.stdout + r.stderr, "the secret must never be printed")
        self.assertEqual(self.git("rev-list", "--count", "HEAD").stdout.strip(), "1")

    def test_generic_secret_allowed_in_fixture_path_only(self):
        self.install()
        line = f'api_key = "{fake_generic_secret()}"\n'
        self.assertEqual(self.commit_file("tests/fixtures/config.py", line).returncode, 0)
        self.assertNotEqual(self.commit_file("src/config.py", line).returncode, 0)

    def test_provider_key_blocked_even_in_fixture_path(self):
        self.install()
        r = self.commit_file("tests/fixtures/token.py", f't = "{fake_github_token()}"\n')
        self.assertNotEqual(r.returncode, 0)

    def test_gitleaks_allow_comment(self):
        self.install()
        r = self.commit_file("docs/example.md", f"token = {fake_github_token()}  # gitleaks:allow\n")
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_skip_variable(self):
        self.install()
        r = self.commit_file("tmp/k.txt", f"token = {fake_github_token()}\n", env={"SKIP_GITLEAKS": "1"})
        self.assertEqual(r.returncode, 0)
        self.assertIn("SKIP_GITLEAKS=1", r.stderr)

    def test_missing_binary_blocks(self):
        self.install()
        shutil.rmtree(self.repo / ".git" / "gitleaks")
        r = self.commit_file("notes.txt", "x\n", env={"PATH": "/usr/bin:/bin"})
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("not installed", r.stderr)

    def test_worktree_uses_shared_hooks_and_binary(self):
        self.install()
        wt = self.tmp / "wt"
        self.git("worktree", "add", "-q", "-b", "feature/x", str(wt))
        r = self.commit_file("tmp/k.txt", f"token = {fake_github_token()}\n", cwd=wt)
        self.assertNotEqual(r.returncode, 0)

    # -- fallback config for branches older than .gitleaks.toml

    def old_branch_without_config(self):
        self.git("checkout", "-q", "-b", "feature/old")
        self.git("rm", "-q", ".gitleaks.toml")
        self.git("commit", "-q", "-m", "branch without the config")

    def test_branch_without_config_uses_installed_copy(self):
        self.install()
        self.assertTrue((self.repo / ".git" / "hooks" / "gitleaks.toml").exists())
        self.old_branch_without_config()
        r = self.commit_file("tests/fixtures/config.py", f'api_key = "{fake_generic_secret()}"\n')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("copy installed with the hooks", r.stderr)
        self.assertNotEqual(self.commit_file("tmp/k.txt", f"token = {fake_github_token()}\n").returncode, 0,
                            "provider keys are still blocked on an old branch")

    def test_without_fallback_copy_old_branch_falls_back_to_defaults(self):
        self.install()
        (self.repo / ".git" / "hooks" / "gitleaks.toml").unlink()
        self.old_branch_without_config()
        r = self.commit_file("tests/fixtures/config.py", f'api_key = "{fake_generic_secret()}"\n')
        self.assertNotEqual(r.returncode, 0)

    # -- pre-push

    def test_pre_push_blocks_a_key_committed_past_pre_commit(self):
        self.add_remote()
        self.install()
        self.assertEqual(self.commit_file("ok.txt", "fine\n").returncode, 0)
        self.assertEqual(self.git("push", "-q", "origin", self.main_branch, check=False).returncode, 0)
        self.commit_file("tmp/k.txt", f"token = {fake_github_token()}\n", env={"SKIP_GITLEAKS": "1"})
        r = self.git("push", "origin", self.main_branch, check=False)
        self.assertNotEqual(r.returncode, 0, "pre-push must block")
        self.assertIn("[gitleaks]", r.stderr)

    def test_pre_push_new_branch_with_key_is_blocked(self):
        self.add_remote()
        self.install()
        self.git("checkout", "-q", "-b", "feature/leaky")
        self.commit_file("tmp/k.txt", f"token = {fake_github_token()}\n", env={"SKIP_GITLEAKS": "1"})
        self.assertNotEqual(self.git("push", "origin", "feature/leaky", check=False).returncode, 0)

    def test_pre_push_new_branch_scans_only_its_commits(self):
        """A key in the main line's old history does not block pushing a clean new branch."""
        self.add_remote()
        self.commit_file("old.py", f'API_KEY = "{fake_github_token()}"\n')  # before the hooks exist
        self.git("push", "-q", "origin", self.main_branch)
        self.install()
        self.git("checkout", "-q", "-b", "feature/clean")
        self.commit_file("a.txt", "clean\n")
        r = self.git("push", "origin", "feature/clean", check=False)
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_removing_a_key_is_not_blocked(self):
        """Cleaning up an old leak must go through: gitleaks scans added lines only."""
        self.add_remote()
        self.commit_file("old.py", f'API_KEY = "{fake_github_token()}"\n')  # before the hooks exist
        self.git("push", "-q", "origin", self.main_branch)
        self.install()
        r = self.commit_file("old.py", 'API_KEY = os.environ["API_KEY"]\n')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.git("push", "origin", self.main_branch, check=False).returncode, 0)

    def test_pre_push_without_git_lfs_in_a_repo_without_lfs(self):
        """No git-lfs on PATH and no LFS in .gitattributes: the push must not be blocked for that."""
        self.add_remote()
        self.install()
        self.commit_file("ok.txt", "fine\n")
        lfs_free = self.tmp / "bin"
        lfs_free.mkdir()
        os.symlink(shutil.which("git"), lfs_free / "git")
        r = self.git("push", "origin", self.main_branch, env={"PATH": f"{lfs_free}:/usr/bin:/bin"}, check=False)
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_pre_push_without_git_lfs_in_an_lfs_repo_blocks(self):
        self.add_remote()
        self.install()
        self.commit_file(".gitattributes", "*.bin filter=lfs diff=lfs merge=lfs -text\n")
        lfs_free = self.tmp / "bin"
        lfs_free.mkdir()
        os.symlink(shutil.which("git"), lfs_free / "git")
        r = self.git("push", "origin", self.main_branch, env={"PATH": f"{lfs_free}:/usr/bin:/bin"}, check=False)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("git-lfs is not installed", r.stderr)

    # -- existing hooks

    def test_foreign_hooks_left_alone(self):
        hooks = self.repo / ".git" / "hooks"
        (hooks / "pre-commit").write_text("#!/bin/sh\necho my own check\nexit 0\n")
        (hooks / "pre-push").write_text("#!/bin/sh\necho my own push check\nexit 0\n")
        before = {n: (hooks / n).read_bytes() for n in ("pre-commit", "pre-push")}
        out = self.install()
        self.assertEqual(out.count("left alone"), 2)
        self.assertIn("gitleaks-hook-scan", out, "prints the line to add")
        # the printed pre-push line must be pasteable as is (sh's echo would turn its \n into a line break)
        self.assertIn("printf '%s\\n' \"$PUSH_REFS\" | sh \"$(dirname \"$0\")/gitleaks-check.sh\" push || exit 1", out)
        self.assertIn("sh \"$(dirname \"$0\")/gitleaks-check.sh\" staged || exit 1", out)
        for n, content in before.items():
            self.assertEqual((hooks / n).read_bytes(), content, n)

    def test_lfs_stock_pre_push_replaced_with_backup(self):
        hooks = self.repo / ".git" / "hooks"
        stock = ('#!/bin/sh\ncommand -v git-lfs >/dev/null 2>&1 || { printf >&2 "\\n%s\\n\\n" "git-lfs was not found"; '
                 'exit 2; }\ngit lfs pre-push "$@"\n')
        (hooks / "pre-push").write_text(stock)
        out = self.install()
        self.assertIn("stock hook replaced", out)
        self.assertIn("gitleaks-hook-template", (hooks / "pre-push").read_text())
        backups = list(hooks.glob("pre-push.bak-*"))
        self.assertEqual(len(backups), 1)
        self.assertEqual(backups[0].read_text(), stock)

    def test_reinstall_replaces_our_own_hooks(self):
        self.install()
        self.assertIn("pre-commit -> installed", self.install())

    def test_check_mode_changes_nothing(self):
        r = run(["sh", "scripts/git-hooks/install.sh", "--check"], self.repo)
        self.assertEqual(r.returncode, 0)
        self.assertIn("pre-commit:  absent", r.stdout)
        self.assertFalse((self.repo / ".git" / "hooks" / "pre-commit").exists())


class MasterBranchHookTests(HookTests):
    """The same behaviour in a repo whose main line is called master."""
    main_branch = "master"


class ConfigTests(unittest.TestCase):
    def test_pinned_version_matches_everywhere(self):
        for f in ("gitleaks-check.sh", "install.sh"):
            self.assertIn(f"GITLEAKS_VERSION={VERSION}", (HOOK_SRC / f).read_text(), f)

    def test_shell_scripts_parse(self):
        for f in ("install.sh", "gitleaks-check.sh", "pre-commit", "pre-push"):
            self.assertEqual(run(["sh", "-n", str(HOOK_SRC / f)], HOOK_SRC).returncode, 0, f)


if __name__ == "__main__":
    unittest.main()
