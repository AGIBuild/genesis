import os
from pathlib import Path
import plistlib
import pty
import re
import select
import shutil
import subprocess
import tempfile
import time
import unittest


ANSI_RE = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")


def strip_ansi(text):
    return ANSI_RE.sub("", text)


class MacOSSetupTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root = Path(temp.name)
        self.mac = root / "macos"
        shutil.copytree(
            Path(__file__).resolve().parents[1],
            self.mac,
            ignore=shutil.ignore_patterns("tests", "__pycache__"),
        )
        for shared_dir in ("locales", "shared"):
            shutil.copytree(Path(__file__).resolve().parents[2] / shared_dir, root / shared_dir)
        (self.mac / "catalog/software.list").write_text(
            "chezmoi       | chezmoi            | base     | brew:chezmoi                               | formula:chezmoi              | -                            | -                           | 点文件配置管理工具\n"
            "git           | Git                | base     | brew:git                                   | formula:git                  | -                            | -                           | 分布式版本控制系统\n"
            "ripgrep       | ripgrep            | base     | brew:ripgrep                               | formula:ripgrep              | -                            | -                           | 极速全文搜索工具\n"
            "mise          | mise               | dev      | brew:mise                                  | formula:mise                 | -                            | -                           | 多语言版本管理器\n"
            "editor        | Editor Fixture     | dev      | cask:editor-fixture                        | app:Genesis Editor.app       | -                            | https://example.com/editor  | 主力代码编辑器\n"
            "browser       | Browser Fixture    | personal | cask:browser-fixture                       | app:Genesis Browser.app      | https://example.com/b.dmg    | https://example.com/browser | 日常网页浏览器\n"
            "music         | Music Fixture      | personal | -                                          | app:Genesis Music.app        | -                            | https://example.org/music   | 在线音乐桌面端\n"
            "oh-my-zsh     | Oh My Zsh          | shell    | git:https://github.com/ohmyzsh/ohmyzsh.git | omz:~/.oh-my-zsh             | -                            | -                           | Zsh 配置增强框架\n"
        )
        self.home = root / "home"
        self.home.mkdir()
        self.log = root / "calls"
        self.log.touch()
        self.state_formula = root / "formula.state"
        self.state_formula.write_text("git 2.52.0\n")
        self.state_cask = root / "cask.state"
        self.state_cask.write_text("")
        self.state_dotnet_sdk = root / "dotnet-sdk.state"
        self.state_dotnet_sdk.write_text("")
        self.state_dotnet_tool = root / "dotnet-tool.state"
        self.state_dotnet_tool.write_text("")

        bin_path = root / "bin"
        bin_path.mkdir()
        stubs = {
            "brew": r'''
if [[ $1 == "--cache" ]]; then
  echo "${FAKE_BREW_CACHE:-}"
  exit 0
elif [[ $1 == "--repository" ]]; then
  echo "${FAKE_BREW_REPO:-}"
  exit 0
elif [[ $1 == "update" ]]; then
  echo "brew:update" >> "$LOG"
  if [[ -n ${SIMULATE_SLOW_UPDATE:-} ]]; then
    sleep 30
  fi
  exit 0
elif [[ $* == "list --formula --versions" ]]; then
  cat "$FORMULA_STATE"
elif [[ $* == "list --cask --versions" ]]; then
  cat "$CASK_STATE"
elif [[ $1 == "install" ]]; then
  flag=$2
  pkg=$4
  if [[ $flag == "--formula" ]]; then
    entry="brew \"$pkg\""
  else
    entry="cask \"$pkg\""
  fi
  echo "brew:$entry" >> "$LOG"
  if [[ -n ${SIMULATE_PROGRESS:-} ]]; then
    dl_tmp="$TMPDIR/dl-${pkg}.incomplete"
    dd if=/dev/zero of="$dl_tmp" bs=1048576 count=4 2>/dev/null
    # Spawn a real child named `curl` with `--output <dl_tmp>` while producing ZERO stdout (simulating Ruby buffering!)
    curl --silent --output "$dl_tmp" "https://example.com/$pkg" &
    cpid=$!
    wait "$cpid" || true
    rm -f "$dl_tmp"
  fi
  if [[ ${FAIL_ENTRY:-} == "$entry" ]]; then
    echo "Simulated network failure for $pkg" >&2
    exit 1
  fi
  if [[ $flag == "--formula" ]]; then
    echo "$pkg 1.0.0" >> "$FORMULA_STATE"
  else
    echo "$pkg 150.1" >> "$CASK_STATE"
    if [[ $pkg == dotnet-sdk ]]; then
      echo "11.0.100 [/usr/local/share/dotnet/sdk]" >> "$DOTNET_SDK_STATE"
    fi
  fi
fi
''',
            "dotnet": r'''
[[ -s "$DOTNET_SDK_STATE" ]] || exit 1
if [[ $1 == "--list-sdks" ]]; then
  cat "$DOTNET_SDK_STATE"
elif [[ $* == "tool list --global" ]]; then
  printf '包 ID                     版本         命令\n-------------------------------------------------------\n'
  cat "$DOTNET_TOOL_STATE"
elif [[ $1 == "tool" && $2 == "install" && $3 == "--global" ]]; then
  echo "dotnet-tool:$4" >> "$LOG"
  printf '%s  10.0.1  %s\n' "$4" "$4" >> "$DOTNET_TOOL_STATE"
elif [[ $1 == "dev-certs" && $2 == "https" ]]; then
  if [[ ${3:-} == "--check" ]]; then
    [[ -f "$HOME/devcert.trusted" ]]
    exit $?
  elif [[ ${3:-} == "--trust" ]]; then
    touch "$HOME/devcert.trusted"
    echo "dotnet:dev-certs-trust" >> "$LOG"
    exit 0
  fi
fi
''',
            "curl": 'out=""; while (($#)); do if [[ $1 == --output ]]; then out=$2; shift 2; else url=$1; shift; fi; done; if [[ -n ${SIMULATE_PROGRESS:-} ]]; then sleep 0.45; else touch "$out"; echo "curl:$url->$(basename "$out")" >> "$LOG"; fi',
            "xattr": 'echo "xattr:$2" >> "$LOG"; exit "${QUARANTINE_STATUS:-0}"',
            "open": 'echo "open:$*" >> "$LOG"',
            "xcode-select": "exit 0",
            "defaults": r'''
state_file="$HOME/defaults.state"
touch "$state_file"
if [[ $1 == "write" ]]; then
  domain=$2; key=$3; val=$5
  [[ $val == "true" ]] && val="1"
  printf '%s:%s=%s\n' "$domain" "$key" "$val" >> "$state_file"
  exit 0
elif [[ $1 == "read" ]]; then
  domain=$2; key=$3
  awk -F= -v k="$domain:$key" '$1 == k { v=$2; found=1 } END { if (found) print v; else exit 1 }' "$state_file"
  exit $?
fi
''',
            "code": r'''
state_file="$HOME/vscode-exts.state"
touch "$state_file"
if [[ $1 == "--list-extensions" ]]; then
  cat "$state_file"
elif [[ $1 == "--install-extension" ]]; then
  echo "$2" >> "$state_file"
  echo "code-ext:$2" >> "$LOG"
fi
''',
            "grok-build": r'''
state_file="$HOME/grok-build-exts.state"
touch "$state_file"
if [[ $1 == "--list-extensions" ]]; then
  cat "$state_file"
elif [[ $1 == "--install-extension" ]]; then
  echo "$2" >> "$state_file"
  echo "grok-build-ext:$2" >> "$LOG"
fi
''',
            "git": r'''
if [[ $1 == -C ]]; then echo f00ba12; exit 0; fi
if [[ $1 == config ]]; then
  GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$HOME/.gitconfig" exec /usr/bin/git "$@"
fi
echo "git:$*" >> "$LOG"
target="${!#}"
mkdir -p "$target/.git"
touch "$target/oh-my-zsh.sh"
''',
        }
        for name, body in stubs.items():
            path = bin_path / name
            path.write_text(f"#!/bin/bash\nset -eu\n{body}\n")
            path.chmod(0o700)

        self.env = dict(
            os.environ,
            HOME=str(self.home),
            LOG=str(self.log),
            FORMULA_STATE=str(self.state_formula),
            CASK_STATE=str(self.state_cask),
            DOTNET_SDK_STATE=str(self.state_dotnet_sdk),
            DOTNET_TOOL_STATE=str(self.state_dotnet_tool),
            GENESIS_OS_OVERRIDE="Darwin",
            PATH=f"{bin_path}:/usr/bin:/bin",
            TMPDIR=str(root),
        )
        self.env.pop("ZSH", None)

    def run_cli(self, *args, status=0):
        proc = subprocess.run(
            ["/bin/bash", str(self.mac / "bootstrap.sh"), *args],
            cwd=self.mac,
            env=self.env,
            capture_output=True,
            text=True,
            timeout=10,
        )
        self.assertEqual(proc.returncode, status, proc.stdout + proc.stderr)
        return proc.stdout + proc.stderr

    def run_wizard_steps(self, steps, extra_env=None, status=0, wizard_args=None):
        env = dict(self.env, GENESIS_FORCE_COLOR="1")
        env.pop("NO_COLOR", None)
        if extra_env:
            env.update(extra_env)

        cmd = ["/bin/bash", str(self.mac / "bootstrap.sh"), "setup"]
        if wizard_args:
            cmd.extend(wizard_args)

        master, slave = pty.openpty()
        transcript = bytearray()
        try:
            proc = subprocess.Popen(
                cmd,
                cwd=self.mac,
                env=env,
                stdin=slave,
                stdout=slave,
                stderr=slave,
            )
            os.close(slave)
            slave = -1

            step_idx = 0
            recent = ""
            deadline = time.monotonic() + 12.0

            while True:
                if time.monotonic() > deadline:
                    proc.kill()
                    self.fail(f"Wizard timed out at step {step_idx}. Transcript:\n{strip_ansi(transcript.decode(errors='replace'))}")

                ready, _, _ = select.select([master], [], [], 0.1)
                if ready:
                    try:
                        chunk = os.read(master, 4096)
                    except OSError:
                        break
                    if not chunk:
                        break
                    transcript.extend(chunk)
                    recent += strip_ansi(chunk.decode(errors="replace"))
                    if step_idx < len(steps):
                        wait_for, payload = steps[step_idx]
                        if wait_for in recent:
                            os.write(master, payload)
                            recent = ""
                            step_idx += 1
                elif proc.poll() is not None:
                    break

            rc = proc.wait(timeout=5)
            raw_text = transcript.decode(errors="replace")
            self.assertEqual(rc, status, strip_ansi(raw_text))
            return raw_text
        finally:
            if slave >= 0:
                os.close(slave)
            os.close(master)

    def install_app_bundle(self, bundle_name, version):
        contents = self.home / "Applications" / bundle_name / "Contents"
        contents.mkdir(parents=True, exist_ok=True)
        (contents / "Info.plist").write_bytes(plistlib.dumps({"CFBundleShortVersionString": version}))

    def test_domain_catalog_validation_and_custom_profile(self):
        with (self.mac / "catalog/software.list").open("a") as f:
            f.write("figma | Figma | design | cask:figma | app:Figma.app | - | https://www.figma.com/downloads/\n")
        out = self.run_cli("plan", "--profile", "design", "--packages-only")
        self.assertIn("Missing:   Figma (Homebrew cask: figma)", out)

        (self.mac / "catalog/software.list").write_text(
            "bad | Bad | base | - | app:Bad.app | https://example.com/a.dmg | -\n"
        )
        err = self.run_cli("plan", "--packages-only", status=1)
        self.assertIn("without a fallback official_page", err)

        # Verify hardcoded package version pins and versioned DMG URLs are rejected!
        (self.mac / "catalog/software.list").write_text(
            "pinned | Pinned | base | cask:dotnet-sdk@10 | dotnet-sdk:any | - | -\n"
        )
        pin_err = self.run_cli("plan", "--packages-only", status=1)
        self.assertIn("hardcoded version pin", pin_err)

        (self.mac / "catalog/software.list").write_text(
            "verurl | VerURL | base | - | app:Ver.app | https://example.com/App_3.1.14.dmg | https://example.com\n"
        )
        url_err = self.run_cli("plan", "--packages-only", status=1)
        self.assertIn("hardcoded version in official_dmg", url_err)

    def test_preview_and_check_are_read_only(self):
        out = self.run_cli("plan", "--profile", "personal", "--app-source", "official", "--oh-my-zsh", "--packages-only")
        self.assertIn("Installed: Git (2.52.0)", out)
        self.assertIn("official DMG: https://example.com/b.dmg", out)
        self.assertIn("official download page: https://example.org/music", out)
        self.run_cli("check", "--profile", "personal", "--oh-my-zsh", "--packages-only", status=1)
        self.assertEqual(self.log.read_text(), "")

    def test_official_dmg_uses_item_filename_and_enforces_quarantine(self):
        self.run_cli("apply", "--only", "browser,music", "--app-source", "official", "--packages-only")
        calls = self.log.read_text().splitlines()
        self.assertEqual(calls[:2], ["curl:https://example.com/b.dmg->browser.dmg", "xattr:com.apple.quarantine"])
        self.assertTrue(calls[2].startswith("open:") and calls[2].endswith("/browser.dmg"))
        self.assertEqual(calls[3:], ["open:https://example.org/music"])

        self.log.write_text("")
        self.env["QUARANTINE_STATUS"] = "1"
        self.run_cli("apply", "--only", "browser", "--app-source", "official", "--packages-only", status=1)
        self.assertNotIn("open:", self.log.read_text())

    def test_dotnet_sdk_and_global_tools_single_pass_and_real_catalog(self):
        # First verify the real production macOS catalog loads and validates cleanly!
        real_mac = Path(__file__).resolve().parents[1]
        proc = subprocess.run(
            ["/bin/bash", str(real_mac / "bootstrap.sh"), "plan", "--profile", "dotnet", "--profile", "ai", "--profile", "dev", "--profile", "personal", "--packages-only"],
            cwd=real_mac,
            env=self.env,
            capture_output=True,
            text=True,
            timeout=10,
        )
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        for expected in (
            ".NET SDK", "dotnet-ef", "dotnet-outdated-tool", "dotnet-counters", "dotnet-trace", "dotnet-dump",
            "GitHub Copilot CLI", "Grok Build", "Cursor CLI", "DeepSeek Harness", "Splash",
            "Node.js", "pnpm", "OrbStack", "DBeaver Community", "Bruno", "GitHub CLI", "iTerm2",
            "Beyond Compare", "FFmpeg", "yt-dlp", "jq", "fzf", "fd", "bat", "1Password",
        ):
            self.assertIn(expected, proc.stdout)

        # Now verify fresh-machine single-pass apply syncs Homebrew index, installs unpinned dotnet-sdk first, then dotnet-ef!
        apply_proc = subprocess.run(
            ["/bin/bash", str(real_mac / "bootstrap.sh"), "apply", "--only", "dotnet-sdk,dotnet-ef", "--packages-only"],
            cwd=real_mac,
            env=self.env,
            capture_output=True,
            text=True,
            timeout=10,
        )
        self.assertEqual(apply_proc.returncode, 0, apply_proc.stdout + apply_proc.stderr)
        self.assertEqual(self.log.read_text().splitlines(), ["brew:update", 'brew:cask "dotnet-sdk"', "dotnet-tool:dotnet-ef"])

        check_proc = subprocess.run(
            ["/bin/bash", str(real_mac / "bootstrap.sh"), "check", "--only", "dotnet-sdk,dotnet-ef", "--packages-only"],
            cwd=real_mac,
            env=self.env,
            capture_output=True,
            text=True,
            timeout=10,
        )
        self.assertEqual(check_proc.returncode, 0, check_proc.stdout + check_proc.stderr)
        self.assertIn("11.0.100", check_proc.stdout)
        self.assertIn("10.0.1", check_proc.stdout)

    def test_fault_isolation_installs_healthy_items_when_one_fails(self):
        self.env["FAIL_ENTRY"] = 'brew "mise"'
        self.run_cli("apply", "--only", "ripgrep,mise", "--packages-only", status=1)
        self.assertIn("ripgrep 1.0.0", self.state_formula.read_text())

        # Verify slow/hung `brew update` auto-times-out in 1s and proceeds immediately to install items!
        self.env.pop("FAIL_ENTRY", None)
        self.env["SIMULATE_SLOW_UPDATE"] = "1"
        self.env["GENESIS_SYNC_TIMEOUT_SECS"] = "1"
        t_start = time.monotonic()
        self.run_cli("apply", "--only", "chezmoi", "--packages-only")
        self.assertLess(time.monotonic() - t_start, 5.0)
        self.assertIn("chezmoi 1.0.0", self.state_formula.read_text())

        # Verify fresh Homebrew API cache skips `brew update` completely (0.0s)!
        self.log.write_text("")
        cache_dir = Path(self.env["TMPDIR"]) / "brew-cache"
        (cache_dir / "api").mkdir(parents=True)
        (cache_dir / "api/cask_names.txt").write_text("cursor\n")
        self.env["FAKE_BREW_CACHE"] = str(cache_dir)
        self.run_cli("apply", "--only", "mise", "--packages-only")
        self.assertNotIn("brew:update", self.log.read_text())
        self.assertIn("mise 1.0.0", self.state_formula.read_text())

    def test_wizard_arrow_space_navigation_colors_no_overwrite_and_two_phase_flow(self):
        # Pre-populate a custom ~/.zshrc to verify existing files are NEVER overwritten and cannot be selected!
        custom_zshrc = "# User's existing custom zshrc\nexport MY_CUSTOM_VAR=1\n"
        (self.home / ".zshrc").write_text(custom_zshrc)

        # Phase 1 selectable automatic items (git is already installed v2.52.0):
        #   0: chezmoi, 1: ripgrep, 2: mise, 3: Editor Fixture, 4: Browser Fixture, 5: Oh My Zsh
        # Navigate Down x3 to Editor Fixture (3), Space, Down to Browser Fixture (4), Space, Enter!
        # Phase 2: Editor & Browser are now installed (v150.1), leaving ONLY Music Fixture (0): Space + Enter!
        # Phase 3 (Tool & System Personalization): ~/.zshrc is ALREADY present ('existing file preserved'),
        # Select first two missing items ([0]=~/.gitconfig, [1]=~/.gitignore_global) + Down to [2]=Git user.name & email!
        raw = self.run_wizard_steps([
            ("Role preset:", b"\r"),
            ("Selected: 0/6", b"\x1b[B\x1b[B\x1b[B \x1b[B \r"),
            ("Install these 2 item(s) automatically? [Y/n]:", b"\n"),
            ("Selected: 0/1", b" \r"),
            ("Open official installers or download pages for these 1 item(s)? [Y/n]:", b"y\n"),
            ("Selected: 0/", b" \x1b[B \x1b[B \r"),
            ("Create these 3 missing configuration item(s)? [Y/n]:", b"\n"),
            ("Git user.name:", b"Novo\n"),
            ("Git user.email:", b"novo@example.com\n"),
        ], extra_env={"SIMULATE_PROGRESS": "1", "LANG": "zh_CN.UTF-8", "GENESIS_LANG": "en"})
        plain = strip_ansi(raw)
        # Menus and the live board repaint changed lines only (clear-then-redraw flickers).
        self.assertNotIn("\x1b[2K", raw)
        auto_part, rest = plain.split("==> 2. Official downloads")
        manual_part, config_part = rest.split("==> 3. Tool & System Personalization")

        # Verify real-time Live Status Board transitions via unbuffered kernel process-tree inspection:
        # queued -> downloading 4.0 MB (even with zero stdout from brew!) -> installed · 150.1 -> Completed: 2/2 installed
        self.assertIn("Installing 2 selected item(s) — live status", auto_part)
        self.assertIn("queued", auto_part)
        self.assertIn("downloading 4.0 MB", auto_part)
        self.assertIn("Completed: 2/2 installed", auto_part)

        # Verify distinct ANSI colors for installed (green), version (cyan), uninstalled (yellow), selected (bold magenta)
        self.assertIn("\x1b[32minstalled\x1b[0m", raw)
        self.assertIn("\x1b[36m2.52.0\x1b[0m", raw)
        self.assertIn("\x1b[33mnot installed\x1b[0m", raw)
        self.assertIn("\x1b[1;35m[●]\x1b[0m", raw)

        # Verify semantic aligned columns, descriptions, Phase 1 -> Phase 2 re-detection, and strict non-overwrite in Phase 3
        self.assertIn("[✓] Git", auto_part)
        self.assertIn("installed · 2.52.0", auto_part)
        self.assertIn("— Distributed version control system [brew:git]", auto_part)
        self.assertIn("[✓] Editor Fixture", manual_part)
        self.assertIn("installed · 150.1", manual_part)
        self.assertIn("— 主力代码编辑器 [Official Download Page]", manual_part)
        self.assertIn("[✓] Browser Fixture", manual_part)
        self.assertIn("— 日常网页浏览器 [Official DMG]", manual_part)
        self.assertIn("[✓] ~/.zshrc", config_part)
        self.assertIn("installed · existing file preserved", config_part)
        self.assertIn("— Zsh startup & Oh My Zsh loader template", config_part)
        self.assertEqual((self.home / ".zshrc").read_text(), custom_zshrc)
        self.assertTrue((self.home / ".gitconfig").is_file())
        self.assertTrue((self.home / ".gitignore_global").is_file())
        self.assertIn("Installed automatically: 2", config_part)
        self.assertIn("Official downloads opened: 1", config_part)
        local_git = (self.home / ".gitconfig.local").read_text()
        self.assertIn("name = Novo", local_git)
        self.assertIn("email = novo@example.com", local_git)

        # Also verify CLI apply never overwrites custom ~/.zshrc
        self.run_cli("apply", "--only", "git")
        self.assertEqual((self.home / ".zshrc").read_text(), custom_zshrc)

        # Verify viewport scrolling in small terminals (GENESIS_TUI_HEIGHT=10) and 'g' group-toggle shortcut!
        small_tty_raw = self.run_wizard_steps(
            [("Role preset:", b"\r"), ("Selected: 0/4", b"g"), ("Selected: 2/4", b"q")],
            extra_env={"GENESIS_TUI_HEIGHT": "10"},
        )
        small_plain = strip_ansi(small_tty_raw)
        self.assertIn("more below", small_plain)
        self.assertIn("Selected: 2/4", small_plain)
        # Verify NO_COLOR disables color escape sequences while 'q' exits cleanly
        no_color_raw = self.run_wizard_steps(
            [("Role preset:", b"\r"), ("Selected: 0/", b"q")],
            extra_env={"NO_COLOR": "1", "GENESIS_FORCE_COLOR": "0"},
        )
        self.assertNotIn("\x1b[32m", no_color_raw)
        self.assertIn("Setup stopped.", no_color_raw)

    def test_tui_navigation_repaints_only_changed_lines(self):
        # Ten Down presses must never clear-then-redraw (flicker): unchanged rows are painted exactly once.
        raw = self.run_wizard_steps([
            ("Role preset:", b"\r"),
            ("Selected: 0/6", b"\x1b[B" * 10 + b"\x1b"),
        ])
        self.assertNotIn("\x1b[2K", raw)
        self.assertEqual(strip_ansi(raw).count("[✓] Git"), 1)
        self.assertIn("Setup stopped.", strip_ansi(raw))

        # Scrolling a constrained viewport changes frame height (more above / more below) and cleans up with CSI J.
        scroll_raw = self.run_wizard_steps(
            [
                ("Role preset:", b"\r"),
                ("more below", b"\x1b[B\x1b[B\x1b[B\x1b[B\x1b[B\x1b[B"),
                ("more above", b"\x1b"),
            ],
            extra_env={"GENESIS_TUI_HEIGHT": "10", "GENESIS_TUI_WIDTH": "80"},
        )
        self.assertNotIn("\x1b[2K", scroll_raw)
        self.assertIn("\x1b[J", scroll_raw)
        self.assertIn("Setup stopped.", strip_ansi(scroll_raw))

    def test_personalization_suite_pro_git_aliases_shell_modules_and_macos_defaults(self):
        real_mac = Path(__file__).resolve().parents[1]
        self.state_dotnet_sdk.write_text("11.0.100 [/usr/local/share/dotnet/sdk]\n")
        custom_zshrc = "# Existing custom zshrc\nexport FOO=bar\n"
        (self.home / ".zshrc").write_text(custom_zshrc)

        proc = subprocess.run(
            ["/bin/bash", str(real_mac / "bootstrap.sh"), "apply", "--only", "git", "--personalize", "all"],
            cwd=real_mac,
            env=self.env,
            capture_output=True,
            text=True,
            timeout=15,
        )
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)

        # 1. Existing ~/.zshrc content is preserved, with modular loader appended cleanly!
        zshrc_after = (self.home / ".zshrc").read_text()
        self.assertTrue(zshrc_after.startswith(custom_zshrc))
        self.assertIn(".config/genesis/zsh.d", zshrc_after)

        # 2. Verify canonical Pro Git Book aliases + workflow + Beyond Compare resolve via real `git config --includes`!
        def git_get(key):
            res = subprocess.run(
                ["/usr/bin/git", "config", "--file", str(self.home / ".gitconfig"), "--includes", "--get", key],
                env=dict(self.env, HOME=str(self.home)),
                capture_output=True,
                text=True,
                check=True,
            )
            return res.stdout.strip()

        self.assertEqual(git_get("alias.co"), "checkout")
        self.assertEqual(git_get("alias.br"), "branch")
        self.assertEqual(git_get("alias.ci"), "commit")
        self.assertEqual(git_get("alias.st"), "status")
        self.assertEqual(git_get("alias.unstage"), "reset HEAD --")
        self.assertEqual(git_get("alias.last"), "log -1 HEAD")
        self.assertEqual(git_get("alias.visual"), "!gitk")
        self.assertEqual(git_get("alias.p"), "pull")
        self.assertEqual(git_get("pull.rebase"), "true")
        self.assertEqual(git_get("push.autosetupremote"), "true")
        self.assertEqual(git_get("diff.tool"), "bc")
        self.assertEqual(git_get("merge.tool"), "bc")

        # 3. Verify check passes for all personalizations!
        chk = subprocess.run(
            ["/bin/bash", str(real_mac / "bootstrap.sh"), "check", "--only", "git", "--personalize", "all"],
            cwd=real_mac,
            env=self.env,
            capture_output=True,
            text=True,
            timeout=15,
        )
        self.assertEqual(chk.returncode, 0, chk.stdout + chk.stderr)
        self.assertIn("code-ext:ms-dotnettools.csdevkit", self.log.read_text())
        self.assertIn("dotnet:dev-certs-trust", self.log.read_text())

        # 4. Simulate outdated GENESIS-managed configs (e.g. pre-`p = pull` git-aliases.inc & stale zsh module),
        #    verify plan/check detect Outdated, and rerun via `setup` TUI updates them while preserving user ~/.zshrc!
        (self.home / ".config/genesis/git-aliases.inc").write_text("[alias]\n    co = checkout\n")
        (self.home / ".config/genesis/zsh.d/15-history.zsh").write_text("HISTSIZE=1000\n")

        outdated_plan = subprocess.run(
            ["/bin/bash", str(real_mac / "bootstrap.sh"), "plan", "--only", "git", "--personalize", "git_aliases,zsh_history"],
            cwd=real_mac,
            env=self.env,
            capture_output=True,
            text=True,
            timeout=15,
        )
        self.assertEqual(outdated_plan.returncode, 0, outdated_plan.stdout + outdated_plan.stderr)
        self.assertIn("Outdated: Git Aliases", strip_ansi(outdated_plan.stdout))
        self.assertIn("Outdated: Zsh History & Privacy", strip_ansi(outdated_plan.stdout))

        outdated_chk = subprocess.run(
            ["/bin/bash", str(real_mac / "bootstrap.sh"), "check", "--only", "git", "--personalize", "git_aliases,zsh_history"],
            cwd=real_mac,
            env=self.env,
            capture_output=True,
            text=True,
            timeout=15,
        )
        self.assertEqual(outdated_chk.returncode, 1)
        self.assertIn("Outdated: Git Aliases", strip_ansi(outdated_chk.stdout))

        # Verify `setup` wizard exposes outdated items as selectable (`update available`) and updates them cleanly!
        # In test catalog (`self.mac`), Git Aliases & Zsh History & Privacy are in Phase 3 alongside missing items.
        # Select all ('a') in Phase 3 or skip Phase 1/2 and toggle Git Aliases in Phase 3:
        rerun_raw = self.run_wizard_steps([
            ("Role preset:", b"\r"),
            ("Selected: 0/6", b"\r"),
            ("Selected: 0/3", b"\r"),
            ("Selected: 0/3", b"\x1b[B \x1b[B \r"),
            ("Create these 2 missing configuration item(s)? [Y/n]:", b"\n"),
        ])
        rerun_plain = strip_ansi(rerun_raw)
        self.assertIn("update available", rerun_plain)
        self.assertIn("Updated: Git Aliases", rerun_plain)
        self.assertIn("Updated: Zsh History & Privacy", rerun_plain)
        self.assertEqual(git_get("alias.p"), "pull")
        self.assertTrue((self.home / ".zshrc").read_text().startswith(custom_zshrc))

    def test_clean_architecture_layer_boundaries_and_open_closed_plugin_registry(self):
        real_mac = Path(__file__).resolve().parents[1]
        # 1. Dependency Rule guard: Domain and UseCases must contain zero UI ANSI color variables ($C_*)
        for rel in ("lib/domain/catalog.sh", "lib/domain/registry.sh", "lib/usecases/setup_service.sh"):
            src = (real_mac / rel).read_text()
            self.assertNotIn("$C_", src, f"UI color variable leaked into {rel}")
            self.assertNotIn("theme_section", src, f"UI theme call leaked into {rel}")

        # 2. Open/Closed Principle: register a brand-new 'cargo' provider & detector without modifying Domain/UseCases/UI!
        cat_file = self.mac / "catalog/custom.list"
        cat_file.write_text("ripgrep-rs | ripgrep-rs | dev | cargo:ripgrep | cargo-bin:rg | - | - | Rust crate tool\n")
        script = f"""
set -euo pipefail
source "{self.mac}/lib/domain/registry.sh"
source "{self.mac}/lib/domain/catalog.sh"
source "{self.mac}/lib/usecases/setup_service.sh"
source "{self.mac}/../shared/theme.sh"
source "{self.mac}/lib/ui/presenter.sh"
theme_init
presenter_bind ui_presenter_handle

CARGO_INSTALLED=false
cargo_avail() {{ return 0; }}
cargo_reason() {{ printf 'cargo missing\\n'; }}
cargo_noop() {{ return 0; }}
cargo_valid() {{ [[ $1 =~ ^[a-z0-9_-]+$ ]]; }}
cargo_label() {{ printf 'cargo crate: %s\\n' "$1"; }}
cargo_install_one() {{ CARGO_INSTALLED=true; echo "cargo:$1" >> "$LOG"; }}
cargo_detect() {{ $CARGO_INSTALLED && printf '14.1.0\\n'; }}

registry_register_provider cargo 15 cargo_avail cargo_reason cargo_noop '' cargo_install_one cargo_noop cargo_valid cargo_label
registry_register_detector cargo-bin cargo_detect cargo_valid

catalog_load "{cat_file}"
catalog_filter_indices '' dev
service_run_cli apply brew true '' "${{FILTERED_INDICES[@]}}"
service_run_cli check brew true '' "${{FILTERED_INDICES[@]}}"
"""
        proc = subprocess.run(["/bin/bash", "-c", script], env=self.env, capture_output=True, text=True, timeout=10)
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertIn("cargo:ripgrep", self.log.read_text())
        self.assertIn("Installed: ripgrep-rs (14.1.0)", proc.stdout)

    def test_auto_installs_missing_homebrew_and_dependent_prerequisites(self):
        real_mac = Path(__file__).resolve().parents[1]
        bin_path = Path(self.env["PATH"].split(":")[0])
        saved_brew = (bin_path / "brew").read_text()
        saved_git = (bin_path / "git").read_text()
        (bin_path / "brew").unlink()

        fake_prefix = Path(self.env["TMPDIR"]) / "homebrew-prefix"
        # Replace curl stub so downloading Homebrew's install.sh emits a fake installer that installs `brew` into fake_prefix/bin.
        (bin_path / "curl").write_text(
            "#!/bin/bash\n"
            "set -eu\n"
            'out=""\n'
            'while (($#)); do if [[ $1 == --output ]]; then out=$2; shift 2; else url=$1; shift; fi; done\n'
            'echo "curl:$url" >> "$LOG"\n'
            'if [[ $url == *"Homebrew/install"* ]]; then\n'
            '  cat > "$out" <<\'INSTALL_EOF\'\n'
            '#!/bin/bash\n'
            'set -eu\n'
            'echo "homebrew:installed" >> "$LOG"\n'
            'mkdir -p "$HOMEBREW_PREFIX/bin"\n'
            'cp "$SAVED_BREW_BIN" "$HOMEBREW_PREFIX/bin/brew"\n'
            'chmod +x "$HOMEBREW_PREFIX/bin/brew"\n'
            'INSTALL_EOF\n'
            'else\n'
            '  touch "$out"\n'
            'fi\n'
        )
        (bin_path / "curl").chmod(0o700)

        saved_brew_file = Path(self.env["TMPDIR"]) / "saved_brew"
        saved_brew_file.write_text(saved_brew)
        saved_brew_file.chmod(0o700)

        fresh_env = dict(
            self.env,
            HOMEBREW_PREFIX=str(fake_prefix),
            GENESIS_SKIP_DEFAULT_BREW_DIRS="1",
            SAVED_BREW_BIN=str(saved_brew_file),
        )

        # 1. Read-only `plan` and `check` must NOT install Homebrew when it is missing.
        plan_proc = subprocess.run(
            ["/bin/bash", str(real_mac / "bootstrap.sh"), "plan", "--only", "dotnet-ef", "--packages-only"],
            cwd=real_mac,
            env=fresh_env,
            capture_output=True,
            text=True,
            timeout=10,
        )
        self.assertEqual(plan_proc.returncode, 0, plan_proc.stdout + plan_proc.stderr)
        self.assertEqual(self.log.read_text(), "")
        self.assertFalse((fake_prefix / "bin/brew").exists())

        # 2. Single-pass `apply --only dotnet-ef` on a fresh Mac (no Homebrew, no .NET SDK)
        #    automatically installs Homebrew -> dotnet-sdk -> dotnet-ef!
        apply_proc = subprocess.run(
            ["/bin/bash", str(real_mac / "bootstrap.sh"), "apply", "--only", "dotnet-ef", "--packages-only"],
            cwd=real_mac,
            env=fresh_env,
            capture_output=True,
            text=True,
            timeout=15,
        )
        self.assertEqual(apply_proc.returncode, 0, apply_proc.stdout + apply_proc.stderr)
        calls = self.log.read_text().splitlines()
        self.assertIn("homebrew:installed", calls)
        self.assertIn('brew:cask "dotnet-sdk"', calls)
        self.assertIn("dotnet-tool:dotnet-ef", calls)
        self.assertLess(calls.index("homebrew:installed"), calls.index('brew:cask "dotnet-sdk"'))
        self.assertLess(calls.index('brew:cask "dotnet-sdk"'), calls.index("dotnet-tool:dotnet-ef"))

        # 3. `apply --only oh-my-zsh` without working git (no Xcode CLT, no git) auto-installs git first, then clones Oh My Zsh!
        (bin_path / "git").unlink()
        self.state_formula.write_text("")
        (bin_path / "xcode-select").write_text("#!/bin/bash\nexit 2\n")
        (bin_path / "xcode-select").chmod(0o700)
        # Teach fake brew to install working git into fake_prefix/bin when `brew install --formula -- git` runs.
        saved_git_file = Path(self.env["TMPDIR"]) / "saved_git"
        saved_git_file.write_text(saved_git)
        saved_git_file.chmod(0o700)
        (fake_prefix / "bin/brew").write_text(
            saved_brew.replace(
                'echo "$pkg 1.0.0" >> "$FORMULA_STATE"',
                'echo "$pkg 1.0.0" >> "$FORMULA_STATE"\n'
                '    if [[ $pkg == git ]]; then cp "$SAVED_GIT_BIN" "$HOMEBREW_PREFIX/bin/git" && chmod +x "$HOMEBREW_PREFIX/bin/git"; fi',
            )
        )
        (fake_prefix / "bin/brew").chmod(0o700)
        self.log.write_text("")
        omz_env = dict(fresh_env, SAVED_GIT_BIN=str(saved_git_file))
        omz_proc = subprocess.run(
            ["/bin/bash", str(real_mac / "bootstrap.sh"), "apply", "--only", "oh-my-zsh", "--packages-only"],
            cwd=real_mac,
            env=omz_env,
            capture_output=True,
            text=True,
            timeout=15,
        )
        self.assertEqual(omz_proc.returncode, 0, omz_proc.stdout + omz_proc.stderr)
        omz_calls = self.log.read_text().splitlines()
        self.assertIn('brew:brew "git"', omz_calls)
        self.assertTrue(any(c.startswith("git:clone") for c in omz_calls), omz_calls)
        self.assertTrue((self.home / ".oh-my-zsh/oh-my-zsh.sh").is_file())

        # 4. Interactive `setup` wizard on a fresh Mac without Homebrew prompts to install Homebrew first,
        #    then unlocks all Phase 1 items as selectable!
        shutil.rmtree(fake_prefix)
        self.log.write_text("")
        self.state_formula.write_text("git 2.52.0\n")
        (bin_path / "git").write_text(saved_git)
        (bin_path / "git").chmod(0o700)
        raw = self.run_wizard_steps(
            [
                ("Install Homebrew now? [Y/n]:", b"\n"),
                ("Role preset:", b"\r"),
                ("Selected: 0/5", b" \r"),
                ("Install these 1 item(s) automatically? [Y/n]:", b"\n"),
                ("Selected: 0/3", b"\r"),
                ("Selected: 0/", b"\r"),
            ],
            extra_env={
                "HOMEBREW_PREFIX": str(fake_prefix),
                "GENESIS_SKIP_DEFAULT_BREW_DIRS": "1",
                "SAVED_BREW_BIN": str(saved_brew_file),
            },
        )
        plain = strip_ansi(raw)
        self.assertIn("0. Required Prerequisites", plain)
        self.assertIn("Homebrew is ready.", plain)
        self.assertNotIn("unavailable: Homebrew not installed", plain)
        self.assertIn("Installed automatically: 1", plain)
        self.assertIn("homebrew:installed", self.log.read_text())

    def test_global_agent_skills_install_untracked_upgrade_and_check(self):
        import json

        repo_root = Path(__file__).resolve().parents[2]
        real_mac = Path(__file__).resolve().parents[1]
        bin_path = Path(self.env["PATH"].split(":")[0])

        # 1. Root `./install.sh` inside a cloned repository uses local scripts directly (zero GitHub Release download).
        local_env = dict(self.env, GENESIS_BIN_DIR=str(self.home / ".local/bin"))
        root_plan = subprocess.run(
            ["sh", str(repo_root / "install.sh"), "plan", "--only", "ambitious-ai", "--packages-only"],
            cwd=repo_root,
            env=local_env,
            capture_output=True,
            text=True,
            timeout=10,
        )
        self.assertEqual(root_plan.returncode, 0, root_plan.stdout + root_plan.stderr)
        self.assertIn("Using local repository checkout", root_plan.stdout)
        self.assertIn("Missing:   ambitious-ai (npx skills: AGIBuild/ambitious-ai (ambitious-ai))", strip_ansi(root_plan.stdout))
        self.assertEqual(self.log.read_text(), "")
        self.assertFalse((self.home / ".local/bin/genesis").exists(), "Read-only plan should not write shim")

        # 2. Teach brew stub to materialize `node` + `npx` and `ffmpeg` when installed as prerequisites!
        npx_stub_body = (
            "#!/bin/bash\n"
            "set -eu\n"
            'echo "npx:$*" >> "$LOG"\n'
            'if [[ ${1:-} == "--yes" ]]; then shift; fi\n'
            'if [[ ${1:-} == "skills" && ${2:-} == "add" ]]; then\n'
            '  source=$3; shift 3\n'
            '  skill=""\n'
            '  while (($#)); do\n'
            '    if [[ $1 == "-s" || $1 == "--skill" ]]; then skill=$2; shift 2; else shift; fi\n'
            '  done\n'
            '  python3 - "$HOME" "$source" "$skill" <<\'PY\'\n'
            'import json, os, sys\n'
            'home, src, sk = sys.argv[1], sys.argv[2], sys.argv[3]\n'
            'parts = src.split("/")\n'
            'repo = "/".join(parts[:2])\n'
            'subpath = "/".join(parts[2:])\n'
            'names = ["csharp-expert", "csharp-refactoring", "msbuild"] if sk == "*" else [sk]\n'
            'p = os.path.join(home, ".agents", ".skill-lock.json")\n'
            'data = json.load(open(p)) if os.path.exists(p) else {"version": 3, "skills": {}}\n'
            'for name in names:\n'
            '  sdir = os.path.join(home, ".agents", "skills", name)\n'
            '  os.makedirs(sdir, exist_ok=True)\n'
            '  with open(os.path.join(sdir, "SKILL.md"), "w") as f:\n'
            '    f.write(f"---\\nname: {name}\\n---\\n")\n'
            '  entry = {"source": repo, "sourceType": "github", "commit": "a579e35000000"}\n'
            '  if subpath:\n'
            '    entry["skillPath"] = f"{subpath}/skills/{name}/SKILL.md"\n'
            '  data.setdefault("skills", {})[name] = entry\n'
            'os.makedirs(os.path.dirname(p), exist_ok=True)\n'
            'json.dump(data, open(p, "w"), indent=2)\n'
            'PY\n'
            'fi\n'
        )
        saved_npx = Path(self.env["TMPDIR"]) / "saved_npx"
        saved_npx.write_text(npx_stub_body)
        saved_npx.chmod(0o700)

        brew_src = (bin_path / "brew").read_text()
        (bin_path / "brew").write_text(
            brew_src.replace(
                'echo "$pkg 1.0.0" >> "$FORMULA_STATE"',
                'echo "$pkg 1.0.0" >> "$FORMULA_STATE"\n'
                '    if [[ $pkg == node ]]; then\n'
                '      cp "$SAVED_NPX_BIN" "$BIN_DIR/npx" && chmod +x "$BIN_DIR/npx"\n'
                '      printf "#!/bin/bash\\necho v24.0.0\\n" > "$BIN_DIR/node" && chmod +x "$BIN_DIR/node"\n'
                '    elif [[ $pkg == ffmpeg ]]; then\n'
                '      printf "#!/bin/bash\\necho 8.0\\n" > "$BIN_DIR/ffmpeg" && chmod +x "$BIN_DIR/ffmpeg"\n'
                '    fi',
            )
        )
        (bin_path / "brew").chmod(0o700)

        skill_env = dict(local_env, SAVED_NPX_BIN=str(saved_npx), BIN_DIR=str(bin_path))

        # Selecting `ffmpeg-skill,ambitious-ai` on a fresh machine (no Node.js, no FFmpeg) auto-expands
        # `node` + `ffmpeg`, installs them via brew first, then installs both skills via `npx skills add`,
        # and registers the local `genesis` CLI shim!
        fresh_apply = subprocess.run(
            ["sh", str(repo_root / "install.sh"), "apply", "--only", "ffmpeg-skill,ambitious-ai", "--packages-only"],
            cwd=repo_root,
            env=skill_env,
            capture_output=True,
            text=True,
            timeout=15,
        )
        self.assertEqual(fresh_apply.returncode, 0, fresh_apply.stdout + fresh_apply.stderr)
        self.assertTrue((self.home / ".local/bin/genesis").is_file())
        calls = self.log.read_text().splitlines()
        self.assertIn('brew:brew "node"', calls)
        self.assertIn('brew:brew "ffmpeg"', calls)
        self.assertIn("npx:--yes skills add kajisho5/ffmpeg-skill -g -s ffmpeg-skill -a codex cursor github-copilot -y", calls)
        self.assertIn("npx:--yes skills add AGIBuild/ambitious-ai -g -s ambitious-ai -a codex cursor github-copilot -y", calls)
        self.assertLess(calls.index('brew:brew "node"'), calls.index("npx:--yes skills add AGIBuild/ambitious-ai -g -s ambitious-ai -a codex cursor github-copilot -y"))

        chk_ok = subprocess.run(
            ["sh", str(repo_root / "install.sh"), "check", "--only", "ffmpeg-skill,ambitious-ai", "--packages-only"],
            cwd=repo_root,
            env=skill_env,
            capture_output=True,
            text=True,
            timeout=10,
        )
        self.assertEqual(chk_ok.returncode, 0, chk_ok.stdout + chk_ok.stderr)
        self.assertIn("Installed: ambitious-ai (a579e35)", strip_ansi(chk_ok.stdout))

        # 3. Untracked skill on disk fails `check`, and `apply --upgrade-skills` re-tracks it + upgrades existing skills!
        lock_file = self.home / ".agents/.skill-lock.json"
        lock_data = json.loads(lock_file.read_text())
        del lock_data["skills"]["ambitious-ai"]
        lock_file.write_text(json.dumps(lock_data, indent=2))
        self.log.write_text("")

        untracked_chk = subprocess.run(
            ["/bin/bash", str(real_mac / "bootstrap.sh"), "check", "--only", "ambitious-ai", "--packages-only"],
            cwd=real_mac,
            env=skill_env,
            capture_output=True,
            text=True,
            timeout=10,
        )
        self.assertEqual(untracked_chk.returncode, 1)

        upgrade_apply = subprocess.run(
            ["/bin/bash", str(real_mac / "bootstrap.sh"), "apply", "--only", "ambitious-ai", "--packages-only", "--upgrade-skills"],
            cwd=real_mac,
            env=skill_env,
            capture_output=True,
            text=True,
            timeout=15,
        )
        self.assertEqual(upgrade_apply.returncode, 0, upgrade_apply.stdout + upgrade_apply.stderr)
        self.assertEqual(
            self.log.read_text().splitlines(),
            [
                "npx:--yes skills add AGIBuild/ambitious-ai -g -s ambitious-ai -a codex cursor github-copilot -y",
                "npx:--yes skills update -g -y",
            ],
        )

        # 3b. Subpath wildcard skill pack (`dotnet-skills` -> `dotnet/skills/plugins/dotnet#*`):
        #     An unrelated sibling plugin (`plugins/dotnet-maui/...`) must NOT satisfy `plugins/dotnet#*`,
        #     installing invokes `skills add dotnet/skills/plugins/dotnet -g -s *`, and check reports tracked count + SHA!
        maui_dir = self.home / ".agents/skills/maui-theming"
        maui_dir.mkdir(parents=True, exist_ok=True)
        (maui_dir / "SKILL.md").write_text("---\nname: maui-theming\n---\n")
        lock_data = json.loads(lock_file.read_text())
        lock_data["skills"]["maui-theming"] = {
            "source": "dotnet/skills",
            "sourceType": "github",
            "commit": "7d18ed3000000",
            "skillPath": "plugins/dotnet-maui/skills/maui-theming/SKILL.md",
        }
        lock_file.write_text(json.dumps(lock_data, indent=2))
        self.log.write_text("")

        dotnet_chk_before = subprocess.run(
            ["/bin/bash", str(real_mac / "bootstrap.sh"), "check", "--only", "dotnet-skills", "--packages-only"],
            cwd=real_mac,
            env=skill_env,
            capture_output=True,
            text=True,
            timeout=10,
        )
        self.assertEqual(dotnet_chk_before.returncode, 1, "Sibling plugin plugins/dotnet-maui must not match plugins/dotnet#*")

        dotnet_apply = subprocess.run(
            ["/bin/bash", str(real_mac / "bootstrap.sh"), "apply", "--only", "dotnet-skills", "--packages-only"],
            cwd=real_mac,
            env=skill_env,
            capture_output=True,
            text=True,
            timeout=15,
        )
        self.assertEqual(dotnet_apply.returncode, 0, dotnet_apply.stdout + dotnet_apply.stderr)
        self.assertIn(
            "npx:--yes skills add dotnet/skills/plugins/dotnet -g -s * -a codex cursor github-copilot -y",
            self.log.read_text().splitlines(),
        )

        dotnet_chk_after = subprocess.run(
            ["/bin/bash", str(real_mac / "bootstrap.sh"), "check", "--only", "dotnet-skills", "--packages-only"],
            cwd=real_mac,
            env=skill_env,
            capture_output=True,
            text=True,
            timeout=10,
        )
        self.assertEqual(dotnet_chk_after.returncode, 0, dotnet_chk_after.stdout + dotnet_chk_after.stderr)
        self.assertIn("Installed: dotnet-skills (a579e35 · 3 skills)", strip_ansi(dotnet_chk_after.stdout))

        # Verify dotnet role preset includes dotnet-skills
        dotnet_role_plan = subprocess.run(
            ["/bin/bash", str(real_mac / "bootstrap.sh"), "plan", "--profile", "dotnet", "--packages-only"],
            cwd=real_mac,
            env=skill_env,
            capture_output=True,
            text=True,
            timeout=10,
        )
        self.assertEqual(dotnet_role_plan.returncode, 0, dotnet_role_plan.stdout + dotnet_role_plan.stderr)
        self.assertIn("dotnet-skills", strip_ansi(dotnet_role_plan.stdout))

        # 4. Interactive Mode with `--profile minimal`: pre-selects `minimal` pending items (`chezmoi` + `ripgrep` = 2/6),
        #    while keeping ALL 6 uninstalled items visible so the user can UNCHECK `chezmoi` (Space),
        #    CHECK `mise` (Down x2, Space — outside `minimal`!), and confirm!
        self.log.write_text("")
        role_raw = self.run_wizard_steps(
            [
                ("Selected: 2/6", b" \x1b[B\x1b[B \r"),
                ("Install these 2 item(s) automatically? [Y/n]:", b"\n"),
                ("Selected: 0/3", b"\r"),
                ("Selected:", b"q"),
            ],
            wizard_args=["--profile", "minimal"],
        )
        role_plain = strip_ansi(role_raw)
        self.assertIn("Role / profile pre-selected: minimal", role_plain)
        role_calls = self.log.read_text().splitlines()
        self.assertIn('brew:brew "ripgrep"', role_calls)
        self.assertIn('brew:brew "mise"', role_calls)
        self.assertNotIn('brew:brew "chezmoi"', role_calls)

    def test_i18n_dictionary_integrity_precedence_live_switch_and_narrow_width(self):
        import json

        repo_root = Path(__file__).resolve().parents[2]
        locales_dir = repo_root / "locales"

        def parse_lang_file(path):
            data = {}
            for lineno, raw_line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                line = raw_line.strip()
                if not line or line.startswith("#"):
                    continue
                self.assertIn("=", line, f"{path}:{lineno} missing '='")
                k, v = raw_line.split("=", 1)
                k = k.strip()
                self.assertNotIn(k, data, f"Duplicate key '{k}' in {path}:{lineno}")
                self.assertTrue(v, f"Empty value for key '{k}' in {path}:{lineno}")
                data[k] = v
            return data

        en_map = parse_lang_file(locales_dir / "en.lang")
        zh_cn_map = parse_lang_file(locales_dir / "zh-CN.lang")
        zh_tw_map = parse_lang_file(locales_dir / "zh-TW.lang")

        # 1. Exact key symmetry and placeholder parity across en, zh-CN, and zh-TW!
        self.assertEqual(set(en_map.keys()), set(zh_cn_map.keys()), "Key mismatch between en.lang and zh-CN.lang")
        self.assertEqual(set(en_map.keys()), set(zh_tw_map.keys()), "Key mismatch between en.lang and zh-TW.lang")
        ph_re = re.compile(r"\{[0-9]+\}")
        for k in en_map:
            en_ph = sorted(ph_re.findall(en_map[k]))
            cn_ph = sorted(ph_re.findall(zh_cn_map[k]))
            tw_ph = sorted(ph_re.findall(zh_tw_map[k]))
            self.assertEqual(en_ph, cn_ph, f"Placeholder mismatch for '{k}' between en and zh-CN")
            self.assertEqual(en_ph, tw_ph, f"Placeholder mismatch for '{k}' between en and zh-TW")

        # 2. 100% coverage of all software IDs, role IDs, and personalization config keys across macOS, Linux, and Windows!
        def read_pipe_ids(path):
            ids = []
            for raw_line in path.read_text(encoding="utf-8").splitlines():
                line = raw_line.strip()
                if not line or line.startswith("#"):
                    continue
                ids.append(line.split("|", 1)[0].strip())
            return ids

        all_item_ids = set(read_pipe_ids(repo_root / "macos/catalog/software.list"))
        all_item_ids.update(read_pipe_ids(repo_root / "linux/catalog/software.list"))
        win_items = json.loads((repo_root / "windows/catalog/software.json").read_text(encoding="utf-8"))
        all_item_ids.update(it["id"] for it in win_items)
        for item_id in sorted(all_item_ids):
            self.assertIn(f"item.{item_id}.desc", en_map, f"Missing i18n description for software '{item_id}'")

        all_role_ids = set(read_pipe_ids(repo_root / "macos/catalog/roles.list"))
        all_role_ids.update(read_pipe_ids(repo_root / "linux/catalog/roles.list"))
        win_roles = json.loads((repo_root / "windows/catalog/roles.json").read_text(encoding="utf-8"))
        all_role_ids.update(r["id"] for r in win_roles)
        for role_id in sorted(all_role_ids):
            self.assertIn(f"role.{role_id}.desc", en_map, f"Missing i18n description for role '{role_id}'")

        cfg_keys = set()
        for src_path in (
            repo_root / "macos/lib/adapters/dotfiles.sh",
            repo_root / "macos/lib/adapters/personalization.sh",
            repo_root / "linux/lib/adapters/dotfiles.sh",
            repo_root / "linux/lib/adapters/personalization.sh",
        ):
            cfg_keys.update(re.findall(r"registry_register_config\s+([a-z0-9_]+)", src_path.read_text(encoding="utf-8")))
        for ps_path in (repo_root / "windows/lib/Adapters.ps1", repo_root / "windows/lib/Personalization.ps1"):
            cfg_keys.update(re.findall(r"Register-GenesisConfigTarget\s+-Key\s+'([a-z0-9_]+)'", ps_path.read_text(encoding="utf-8")))
        for cfg_key in sorted(cfg_keys):
            self.assertIn(f"cfg.{cfg_key}.desc", en_map, f"Missing i18n description for config '{cfg_key}'")

        # 3. Bash 5.2+ '&' & '{0}' safety check in i18n_t!
        safety_script = f"""
set -euo pipefail
source "{self.mac}/../shared/i18n.sh"
i18n_init "{self.mac}" macos en
out=$(i18n_t ui.badge.unavailable 'unavailable: {{0}}' 'A & B {{0}} \\ test')
printf '%s\\n' "$out"
"""
        safe_proc = subprocess.run(["/bin/bash", "-c", safety_script], env=self.env, capture_output=True, text=True, timeout=5)
        self.assertEqual(safe_proc.returncode, 0, safe_proc.stderr)
        self.assertEqual(safe_proc.stdout.strip(), r"unavailable: A & B {0} \ test")

        # 4. 4-level precedence + C/GBK non-UTF-8 safety + invalid --lang rejection
        real_mac = Path(__file__).resolve().parents[1]
        base_env = dict(self.env, GENESIS_SKIP_APPLE_LOCALE="1")
        for k in ("LC_ALL", "LC_MESSAGES", "LANG", "GENESIS_LANG"):
            base_env.pop(k, None)

        # C and GBK consoles fall back to English (never garbled UTF-8 CJK)
        for unsafe_loc in ("C", "POSIX", "zh_CN.GBK"):
            p = subprocess.run(
                ["/bin/bash", str(real_mac / "bootstrap.sh"), "plan", "--only", "netease-music", "--packages-only"],
                cwd=real_mac,
                env=dict(base_env, LANG=unsafe_loc),
                capture_output=True,
                text=True,
                timeout=10,
            )
            self.assertEqual(p.returncode, 0, p.stderr)
            self.assertIn("NetEase Cloud Music", p.stdout)
            self.assertIn("Online music streaming", p.stdout)
            self.assertTrue("Installed:" in p.stdout or "Missing:" in p.stdout, p.stdout)

        # LANG=zh_CN.UTF-8 auto-detects zh-CN; --lang zh-TW overrides GENESIS_LANG=en & LANG=zh_CN.UTF-8
        p_cn = subprocess.run(
            ["/bin/bash", str(real_mac / "bootstrap.sh"), "plan", "--only", "netease-music", "--packages-only"],
            cwd=real_mac,
            env=dict(base_env, LANG="zh_CN.UTF-8"),
            capture_output=True,
            text=True,
            timeout=10,
        )
        self.assertEqual(p_cn.returncode, 0, p_cn.stderr)
        self.assertIn("网易云音乐", p_cn.stdout)
        self.assertIn("在线音乐流媒体", p_cn.stdout)
        self.assertTrue("已安装:" in p_cn.stdout or "未安装:" in p_cn.stdout, p_cn.stdout)

        p_tw = subprocess.run(
            ["/bin/bash", str(real_mac / "bootstrap.sh"), "plan", "--only", "netease-music", "--lang", "zh-TW", "--packages-only"],
            cwd=real_mac,
            env=dict(base_env, LANG="zh_CN.UTF-8", GENESIS_LANG="en"),
            capture_output=True,
            text=True,
            timeout=10,
        )
        self.assertEqual(p_tw.returncode, 0, p_tw.stderr)
        self.assertIn("網易雲音樂", p_tw.stdout)
        self.assertIn("線上音樂串流", p_tw.stdout)
        self.assertTrue("已安裝:" in p_tw.stdout or "未安裝:" in p_tw.stdout, p_tw.stdout)

        bad_lang = subprocess.run(
            ["/bin/bash", str(real_mac / "bootstrap.sh"), "plan", "--only", "git", "--lang", "xx-INVALID"],
            cwd=real_mac,
            env=base_env,
            capture_output=True,
            text=True,
            timeout=10,
        )
        self.assertNotEqual(bad_lang.returncode, 0)

        # 5. Live 'l'-key hot-switching inside interactive PTY wizard:
        #    Start in en, check 1 item with Space ('Selected: 1/6'), press 'l' -> zh-CN ('已选: 1/6' + '[base · 基础工具]'),
        #    press 'l' -> zh-TW ('已選: 1/6' + '[base · 基礎工具]'), quit cleanly -> verify preference persisted to ~/.config/genesis/lang!
        live_raw = self.run_wizard_steps(
            [
                ("Role preset:", b"\r"),
                ("Selected: 0/6", b" "),
                ("Selected: 1/6", b"l"),
                ("已选: 1/6", b"l"),
                ("已選: 1/6", b"q"),
            ],
            extra_env={"LANG": "en_US.UTF-8", "GENESIS_SKIP_APPLE_LOCALE": "1"},
        )
        live_plain = strip_ansi(live_raw)
        self.assertIn("1. Automatic installation", live_plain)
        self.assertIn("1. 自动安装", live_plain)
        self.assertIn("[base · 基础工具]", live_plain)
        self.assertIn("1. 自動安裝", live_plain)
        self.assertIn("[base · 基礎工具]", live_plain)
        self.assertIn("已結束安裝精靈。", live_plain)
        self.assertEqual((self.home / ".config/genesis/lang").read_text(encoding="utf-8").strip(), "zh-TW")

        # Next run with NO --lang and LANG=en_US.UTF-8 honors persisted ~/.config/genesis/lang = zh-TW!
        persisted_raw = self.run_wizard_steps(
            [("目前預設:", b"q")],
            extra_env={"LANG": "en_US.UTF-8", "GENESIS_SKIP_APPLE_LOCALE": "1"},
        )
        self.assertIn("GENESIS macOS 互動式安裝精靈", strip_ansi(persisted_raw))

        # 6. Narrow terminal width (GENESIS_TUI_WIDTH=76) truncates long descriptions gracefully with '…'
        narrow_raw = self.run_wizard_steps(
            [("Role preset:", b"\r"), ("Selected: 0/6", b"q")],
            extra_env={"GENESIS_LANG": "en", "GENESIS_TUI_WIDTH": "76"},
        )
        self.assertIn("…", strip_ansi(narrow_raw))


if __name__ == "__main__":
    unittest.main()
