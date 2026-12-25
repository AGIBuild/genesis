import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import tarfile
import tempfile
import unittest


ANSI_RE = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")


def strip_ansi(text):
    return ANSI_RE.sub("", text)


class LinuxSetupTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.repo_root = Path(__file__).resolve().parents[2]
        self.linux_dir = self.root / "linux"
        shutil.copytree(
            self.repo_root / "linux",
            self.linux_dir,
            ignore=shutil.ignore_patterns("tests", "__pycache__"),
        )
        for shared_dir in ("locales", "shared"):
            shutil.copytree(self.repo_root / shared_dir, self.root / shared_dir)

        self.home = self.root / "home"
        self.home.mkdir()
        self.log = self.root / "calls.log"
        self.log.touch()
        self.dpkg_state = self.root / "dpkg.state"
        self.dpkg_state.write_text("git\tinstall ok installed\t1:2.43.0-1ubuntu7\n")
        self.systemd_state = self.root / "systemd.state"
        self.systemd_state.touch()

        self.os_release = self.root / "os-release"
        self.os_release.write_text(
            'ID=debian\n'
            'VERSION_CODENAME=bookworm\n'
            'PRETTY_NAME="Debian GNU/Linux 12 (DragonBoard 410c)"\n'
        )
        self.meminfo = self.root / "meminfo"
        self.meminfo.write_text("MemTotal:         980000 kB\n")
        self.zram_cfg = self.root / "etc/default/zramswap"

        # Create a real tarball fixture for gh-release installer test (fzf arm64)
        self.gh_asset = self.root / "fzf-0.60.0-linux_arm64.tar.gz"
        fake_fzf = self.root / "fzf"
        fake_fzf.write_text("#!/bin/sh\necho '0.60.0 (test)'\n")
        fake_fzf.chmod(0o755)
        with tarfile.open(self.gh_asset, "w:gz") as tf:
            tf.add(fake_fzf, arcname="fzf")

        self.bin_dir = self.root / "bin"
        self.bin_dir.mkdir()
        stubs = {
            "dpkg-query": r'''
cat "$DPKG_STATE"
''',
            "apt-get": r'''
echo "apt-get:$*" >> "$LOG"
if [[ $1 == "update" ]]; then
  exit 0
fi
if [[ $1 == "install" ]]; then
  pkg="${@: -1}"
  printf '%s\tinstall ok installed\t1.2.3-1\n' "$pkg" >> "$DPKG_STATE"
  if [[ $pkg == "bat" ]]; then
    printf '#!/bin/sh\necho "bat 0.24.0"\n' > "$FAKE_BIN/batcat"
    chmod +x "$FAKE_BIN/batcat"
  elif [[ $pkg == "fd-find" ]]; then
    printf '#!/bin/sh\necho "fdfind 9.0.0"\n' > "$FAKE_BIN/fdfind"
    chmod +x "$FAKE_BIN/fdfind"
  elif [[ $pkg == "ripgrep" ]]; then
    printf '#!/bin/sh\necho "ripgrep 14.1.0"\n' > "$FAKE_BIN/rg"
    chmod +x "$FAKE_BIN/rg"
  fi
  exit 0
fi
''',
            "sudo": r'''
echo "sudo:$*" >> "$LOG"
"$@"
''',
            "systemctl": r'''
echo "systemctl:$*" >> "$LOG"
if [[ $1 == "is-enabled" ]]; then
  grep -Fxq "$2" "$SYSTEMD_STATE"
  exit $?
elif [[ $1 == "enable" ]]; then
  svc="${@: -1}"
  echo "$svc" >> "$SYSTEMD_STATE"
  exit 0
fi
''',
            "curl": r'''
out=""
url=""
while (($#)); do
  case $1 in
    -o|--output) out=$2; shift 2 ;;
    -H|--retry) shift 2 ;;
    -*) shift ;;
    *) url=$1; shift ;;
  esac
done
if [[ $url == *"/releases/latest" ]]; then
  printf '{"assets":[{"browser_download_url":"https://example.invalid/fzf-0.60.0-linux_amd64.tar.gz"},{"browser_download_url":"https://example.invalid/fzf-0.60.0-linux_arm64.tar.gz"}]}\n'
elif [[ -n $out ]]; then
  cp "$GH_ASSET" "$out"
fi
''',
        }

        for name, body in stubs.items():
            p = self.bin_dir / name
            p.write_text("#!/usr/bin/env bash\nset -euo pipefail\n" + body)
            p.chmod(0o755)

    def env(self, extra=None):
        e = os.environ.copy()
        e.update(
            {
                "HOME": str(self.home),
                "PATH": f"{self.bin_dir}:/usr/bin:/bin",
                "LOG": str(self.log),
                "DPKG_STATE": str(self.dpkg_state),
                "SYSTEMD_STATE": str(self.systemd_state),
                "FAKE_BIN": str(self.bin_dir),
                "GH_ASSET": str(self.gh_asset),
                "GENESIS_OS_OVERRIDE": "Linux",
                "GENESIS_ARCH_OVERRIDE": "aarch64",
                "GENESIS_OS_RELEASE_FILE": str(self.os_release),
                "GENESIS_MEMINFO_FILE": str(self.meminfo),
                "GENESIS_ZRAM_CONFIG": str(self.zram_cfg),
                "GENESIS_SUDO_CMD": str(self.bin_dir / "sudo"),
                "GENESIS_INDEX_TTL_MINS": "0",
                "NO_COLOR": "1",
            }
        )
        if extra:
            e.update(extra)
        return e

    def run_cli(self, *args, extra_env=None):
        return subprocess.run(
            ["bash", str(self.linux_dir / "bootstrap.sh"), *args],
            env=self.env(extra_env),
            text=True,
            capture_output=True,
        )

    def test_real_catalog_loads_and_plans(self):
        res = self.run_cli("plan", "--profile", "base,sbc,dev", "--personalize", "all")
        self.assertEqual(res.returncode, 0, res.stderr)
        out = strip_ansi(res.stdout)
        self.assertIn("Installed: Git (1:2.43.0-1ubuntu7)", out)
        self.assertIn("Missing:   tmux (APT package: tmux)", out)
        self.assertIn("Missing:   fzf (GitHub Release: junegunn/fzf (fzf))", out)
        self.assertIn("Missing:   zram-tools (APT package: zram-tools)", out)
        self.assertIn("Missing: bat/fd Shims & PATH", out)

    def test_apply_apt_and_gh_release_and_personalization(self):
        # Pre-create a user-owned ~/.tmux.conf to verify no-clobber guarantee.
        user_tmux = self.home / ".tmux.conf"
        user_tmux.write_text("# my custom tmux config\n")

        res = self.run_cli(
            "apply",
            "--only",
            "bat,fd,fzf,zram-tools,avahi-daemon",
            "--personalize",
            "cli_shims,git_aliases,git_workflow,gitignore_global,bash_history,bash_fzf_aliases,tmux_config,zram_swap,avahi_mdns",
            "--yes",
        )
        self.assertEqual(res.returncode, 0, res.stdout + "\n" + res.stderr)

        # APT update ran once and packages installed with --no-install-recommends
        calls = self.log.read_text()
        self.assertEqual(calls.count("apt-get:update"), 1)
        self.assertIn("apt-get:install -y --no-install-recommends bat", calls)
        self.assertIn("apt-get:install -y --no-install-recommends zram-tools", calls)

        # gh-release installed ARM64 fzf into ~/.local/bin/fzf
        fzf_bin = self.home / ".local/bin/fzf"
        self.assertTrue(fzf_bin.is_file())
        self.assertTrue(os.access(fzf_bin, os.X_OK))

        # Debian/Ubuntu shims created
        self.assertTrue((self.home / ".local/bin/bat").is_symlink())
        self.assertTrue((self.home / ".local/bin/fd").is_symlink())

        # Modular bashrc loader + history + fzf aliases created
        bashrc = (self.home / ".bashrc").read_text()
        self.assertIn(".config/genesis/bash.d", bashrc)
        self.assertTrue((self.home / ".config/genesis/bash.d/15-history.sh").is_file())
        self.assertTrue((self.home / ".config/genesis/bash.d/20-fzf-aliases.sh").is_file())

        # User's existing ~/.tmux.conf was NEVER overwritten
        self.assertEqual(user_tmux.read_text(), "# my custom tmux config\n")

        # zram config written and systemd services enabled
        zram_text = self.zram_cfg.read_text()
        self.assertIn("ALGO=lz4", zram_text)
        self.assertIn("PERCENT=50", zram_text)
        self.assertIn("systemctl:enable --now avahi-daemon", calls)

        # Git aliases include `p = pull`
        git_p = subprocess.run(
            ["git", "config", "--file", str(self.home / ".gitconfig"), "--includes", "--get", "alias.p"],
            env=self.env(),
            text=True,
            capture_output=True,
            check=True,
        )
        self.assertEqual(git_p.stdout.strip(), "pull")

        # Subsequent check passes cleanly
        chk = self.run_cli(
            "check",
            "--only",
            "bat,fd,fzf,zram-tools,avahi-daemon",
            "--personalize",
            "cli_shims,git_aliases,git_workflow,gitignore_global,bash_history,bash_fzf_aliases,tmux_config,zram_swap,avahi_mdns",
        )
        self.assertEqual(chk.returncode, 0, chk.stdout + "\n" + chk.stderr)

        # Simulate outdated GENESIS-managed configs and verify plan/check/apply rerun updates them
        (self.home / ".config/genesis/git-aliases.inc").write_text("[alias]\n    co = checkout\n")
        (self.home / ".config/genesis/bash.d/15-history.sh").write_text("export HISTSIZE=1000\n")

        out_plan = self.run_cli("plan", "--only", "git", "--personalize", "git_aliases,bash_history")
        self.assertEqual(out_plan.returncode, 0, out_plan.stdout + "\n" + out_plan.stderr)
        self.assertIn("Outdated: Git Aliases", strip_ansi(out_plan.stdout))
        self.assertIn("Outdated: Bash History & Privacy", strip_ansi(out_plan.stdout))

        out_chk = self.run_cli("check", "--only", "git", "--personalize", "git_aliases,bash_history")
        self.assertEqual(out_chk.returncode, 1)

        upd = self.run_cli("apply", "--only", "git", "--personalize", "git_aliases,bash_history", "--yes")
        self.assertEqual(upd.returncode, 0, upd.stdout + "\n" + upd.stderr)
        self.assertIn("Updated: Git Aliases", strip_ansi(upd.stdout))
        self.assertIn("Updated: Bash History & Privacy", strip_ansi(upd.stdout))
        git_p2 = subprocess.run(
            ["git", "config", "--file", str(self.home / ".gitconfig"), "--includes", "--get", "alias.p"],
            env=self.env(),
            text=True,
            capture_output=True,
            check=True,
        )
        self.assertEqual(git_p2.stdout.strip(), "pull")
        self.assertEqual(user_tmux.read_text(), "# my custom tmux config\n")
        chk2 = self.run_cli("check", "--only", "git", "--personalize", "git_aliases,bash_history")
        self.assertEqual(chk2.returncode, 0, chk2.stdout + "\n" + chk2.stderr)

    def test_apt_mirror_switch_for_ubuntu_arm64_and_debian(self):
        # 1. Raspberry Pi Ubuntu ARM64 (ubuntu-ports)
        ubuntu_rel = self.root / "ubuntu-os-release"
        ubuntu_rel.write_text('ID=ubuntu\nVERSION_CODENAME=noble\nPRETTY_NAME="Ubuntu 24.04 LTS"\n')
        ubuntu_src = self.root / "ubuntu.sources"
        ubuntu_src.write_text("URIs: http://ports.ubuntu.com/ubuntu-ports/\n")

        res = self.run_cli(
            "apply",
            "--only",
            "git",
            "--packages-only",
            "--mirror",
            "tuna",
            extra_env={
                "GENESIS_OS_RELEASE_FILE": str(ubuntu_rel),
                "GENESIS_APT_UBUNTU_SOURCES": str(ubuntu_src),
            },
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertTrue(Path(str(ubuntu_src) + ".genesis.bak").is_file())
        self.assertIn("https://mirrors.tuna.tsinghua.edu.cn/ubuntu-ports/", ubuntu_src.read_text())

        # 2. DragonBoard 410c Debian (sources.list)
        deb_src = self.root / "sources.list"
        deb_src.write_text(
            "deb http://deb.debian.org/debian bookworm main\n"
            "deb http://security.debian.org/debian-security bookworm-security main\n"
        )
        res2 = self.run_cli(
            "apply",
            "--only",
            "git",
            "--packages-only",
            "--mirror",
            "ustc",
            extra_env={
                "GENESIS_APT_SOURCES_LIST": str(deb_src),
                "GENESIS_APT_DEBIAN_SOURCES": str(self.root / "nonexistent.sources"),
            },
        )
        self.assertEqual(res2.returncode, 0, res2.stderr)
        deb_text = deb_src.read_text()
        self.assertIn("https://mirrors.ustc.edu.cn/debian bookworm", deb_text)
        self.assertIn("https://mirrors.ustc.edu.cn/debian-security bookworm-security", deb_text)

    def test_package_release_and_zero_git_installer(self):
        # 1. Strict POSIX sh syntax check on install.sh
        syn = subprocess.run(["sh", "-n", str(self.repo_root / "install.sh")], text=True, capture_output=True)
        self.assertEqual(syn.returncode, 0, syn.stderr)

        # 2. Build release artifacts into a temp dist dir
        dist_dir = self.root / "dist"
        pkg = subprocess.run(
            ["bash", str(self.repo_root / "scripts/package-release.sh"), str(dist_dir)],
            env={**os.environ, "GENESIS_RELEASE_VERSION": "v1.2.3"},
            text=True,
            capture_output=True,
        )
        self.assertEqual(pkg.returncode, 0, pkg.stdout + "\n" + pkg.stderr)
        linux_tar = dist_dir / "genesis-linux.tar.gz"
        macos_tar = dist_dir / "genesis-macos.tar.gz"
        windows_zip = dist_dir / "genesis-windows.zip"
        deb_file = dist_dir / "genesis_1.2.3_all.deb"
        sums_file = dist_dir / "SHA256SUMS"
        for f in (linux_tar, macos_tar, windows_zip, deb_file, sums_file):
            self.assertTrue(f.is_file(), f"missing artifact {f}")

        # Verify shared locales/ dictionaries are bundled into every release archive!
        with tarfile.open(linux_tar, "r:gz") as tf:
            linux_members = set(tf.getnames())
        self.assertIn("locales/en.lang", linux_members)
        self.assertIn("locales/zh-CN.lang", linux_members)
        self.assertIn("locales/zh-TW.lang", linux_members)
        # shared/{i18n,theme,tui}.sh are sourced by both unix bootstraps via "$root/../shared".
        for shared_sh in ("shared/i18n.sh", "shared/theme.sh", "shared/tui.sh"):
            self.assertIn(shared_sh, linux_members)
        with tarfile.open(macos_tar, "r:gz") as tf:
            macos_members = set(tf.getnames())
        for shared_sh in ("shared/i18n.sh", "shared/theme.sh", "shared/tui.sh"):
            self.assertIn(shared_sh, macos_members)
        self.assertIn("locales/en.lang", macos_members)
        self.assertIn("locales/zh-CN.lang", macos_members)

        # Verify shared/ scripts are also bundled inside the .deb payload (handles dpkg-deb zst/xz and ar fallback).
        if shutil.which("dpkg-deb"):
            deb_listing = subprocess.run(["dpkg-deb", "-c", str(deb_file)], capture_output=True, text=True, check=True).stdout
            for shared_sh in ("usr/share/genesis/shared/i18n.sh", "usr/share/genesis/shared/theme.sh", "usr/share/genesis/shared/tui.sh"):
                self.assertIn(shared_sh, deb_listing)
        else:
            import io
            deb_data = subprocess.run(["ar", "p", str(deb_file), "data.tar.gz"], capture_output=True, check=True)
            with tarfile.open(fileobj=io.BytesIO(deb_data.stdout), mode="r:*") as tf:
                deb_members = {m.lstrip("./") for m in tf.getnames()}
            for shared_sh in ("usr/share/genesis/shared/i18n.sh", "usr/share/genesis/shared/theme.sh", "usr/share/genesis/shared/tui.sh"):
                self.assertIn(shared_sh, deb_members)
        import zipfile
        with zipfile.ZipFile(windows_zip, "r") as zf:
            win_members = set(zf.namelist())
        self.assertIn("locales/en.lang", win_members)
        self.assertIn("locales/zh-CN.lang", win_members)
        self.assertIn("locales/zh-TW.lang", win_members)

        # Verify checksums match
        expected_hash = hashlib.sha256(linux_tar.read_bytes()).hexdigest()
        expected_win_hash = hashlib.sha256(windows_zip.read_bytes()).hexdigest()
        sums_text = sums_file.read_text()
        self.assertIn(expected_hash, sums_text)
        self.assertIn(expected_win_hash, sums_text)

        # 3. Run install.sh end-to-end with local file:// URLs (zero-Git) and pass-through `plan`
        inst_home = self.root / "fresh-board-home"
        inst_home.mkdir()
        inst_env = self.env(
            {
                "HOME": str(inst_home),
                "GENESIS_ARCHIVE_URL": linux_tar.as_uri(),
                "GENESIS_CHECKSUMS_URL": sums_file.as_uri(),
                "GENESIS_INSTALL_DIR": str(inst_home / ".local/share/genesis"),
                "GENESIS_BIN_DIR": str(inst_home / ".local/bin"),
            }
        )
        # Use real system curl/python3 for file:// URLs while keeping stubbed dpkg-query/apt-get isolated from host packages
        inst_bin = self.root / "inst-bin"
        inst_bin.mkdir()
        for stub_name in ("dpkg-query", "apt-get"):
            shutil.copy2(self.bin_dir / stub_name, inst_bin / stub_name)
        inst_env["PATH"] = f"{inst_bin}:/usr/bin:/bin"

        inst = subprocess.run(
            ["sh", str(self.repo_root / "install.sh"), "plan", "--only", "git,tmux", "--packages-only"],
            env=inst_env,
            text=True,
            capture_output=True,
        )
        self.assertEqual(inst.returncode, 0, inst.stdout + "\n" + inst.stderr)
        self.assertIn("Verified SHA256 checksum for genesis-linux.tar.gz", inst.stdout)
        self.assertIn("Missing:   tmux (APT package: tmux)", strip_ansi(inst.stdout))
        self.assertTrue((inst_home / ".local/bin/genesis").is_file())
        self.assertTrue((inst_home / ".local/share/genesis/locales/zh-CN.lang").is_file())

        # Verify installed zero-Git `genesis` shim supports `--lang zh-CN` directly from extracted locales!
        inst_zh = subprocess.run(
            [str(inst_home / ".local/bin/genesis"), "plan", "--only", "tmux", "--lang", "zh-CN", "--packages-only"],
            env=inst_env,
            text=True,
            capture_output=True,
        )
        self.assertEqual(inst_zh.returncode, 0, inst_zh.stdout + "\n" + inst_zh.stderr)
        self.assertIn("未安装:", strip_ansi(inst_zh.stdout))
        self.assertIn("终端多路复用器", strip_ansi(inst_zh.stdout))

        # 4. Run install.sh inside local repo checkout WITHOUT GENESIS_ARCHIVE_URL:
        #    must execute local scripts directly without downloading any release archive, and resolve role `iot-edge`!
        local_env = self.env(
            {
                "HOME": str(inst_home),
                "GENESIS_BIN_DIR": str(inst_home / "clone-bin"),
            }
        )
        local_run = subprocess.run(
            ["sh", str(self.repo_root / "install.sh"), "plan", "--profile", "iot-edge", "--packages-only"],
            env=local_env,
            text=True,
            capture_output=True,
        )
        self.assertEqual(local_run.returncode, 0, local_run.stdout + "\n" + local_run.stderr)
        self.assertIn("Using local repository checkout", local_run.stdout)
        self.assertNotIn("Downloading genesis-linux.tar.gz", local_run.stdout)
        self.assertIn("Docker Engine", strip_ansi(local_run.stdout))
        self.assertIn("GitHub CLI", strip_ansi(local_run.stdout))

    def test_auto_installs_missing_prerequisites_and_dotnet_sdk_script(self):
        # 1. `apply --only oh-my-zsh` without git automatically adds `apt:git` first, then clones Oh My Zsh.
        #    Hide host /usr/bin/git by building an isolated PATH with standard coreutils/bash/awk/etc. but no `git` initially.
        iso_bin = self.root / "iso-bin"
        iso_bin.mkdir()
        for f in self.bin_dir.iterdir():
            if f.name == "git":
                continue
            shutil.copy2(f, iso_bin / f.name)
        for tool in ("awk", "sed", "grep", "cat", "cp", "mv", "rm", "mkdir", "chmod", "touch", "date", "head", "find", "mktemp", "tar", "install", "env", "tr", "uname", "basename", "dirname", "pwd", "bash", "sh", "cmp", "sleep", "kill", "ps", "id"):
            src = shutil.which(tool)
            if src:
                dst = iso_bin / tool
                if not dst.exists():
                    dst.symlink_to(src)

        saved_git_file = self.root / "saved_git_bin"
        saved_git_file.write_text(
            "#!/usr/bin/env bash\nset -eu\n"
            'if [[ $1 == -C ]]; then echo f00ba12; exit 0; fi\n'
            'echo "git:$*" >> "$LOG"\n'
            'target="${!#}"\n'
            'mkdir -p "$target/.git"\n'
            'touch "$target/oh-my-zsh.sh"\n'
        )
        saved_git_file.chmod(0o755)
        # Teach apt-get stub to materialize `git` into iso_bin when `apt-get install ... git` runs.
        apt_stub = (iso_bin / "apt-get").read_text()
        (iso_bin / "apt-get").write_text(
            apt_stub.replace(
                "printf '%s\\tinstall ok installed\\t1.2.3-1\\n' \"$pkg\" >> \"$DPKG_STATE\"",
                "printf '%s\\tinstall ok installed\\t1.2.3-1\\n' \"$pkg\" >> \"$DPKG_STATE\"\n"
                '  if [[ $pkg == "git" ]]; then cp "$SAVED_GIT_BIN" "$ISO_BIN/git" && chmod +x "$ISO_BIN/git"; fi',
            )
        )
        (iso_bin / "apt-get").chmod(0o755)

        # Teach curl stub to emit a fake dotnet-install.sh that creates `$HOME/.dotnet/dotnet`.
        (iso_bin / "curl").write_text(
            "#!/usr/bin/env bash\nset -eu\n"
            'out=""\nurl=""\n'
            'while (($#)); do case $1 in -o|--output) out=$2; shift 2 ;; -H) shift 2 ;; -*) shift ;; *) url=$1; shift ;; esac; done\n'
            'if [[ $url == *dotnet-install.sh* ]]; then\n'
            '  cat > "$out" <<\'DOTNET_EOF\'\n'
            '#!/usr/bin/env bash\nset -eu\n'
            'echo "script:dotnet-install $*" >> "$LOG"\n'
            'mkdir -p "$HOME/.dotnet"\n'
            'printf \'#!/usr/bin/env bash\\necho 10.0.100\\n\' > "$HOME/.dotnet/dotnet"\n'
            'chmod +x "$HOME/.dotnet/dotnet"\n'
            'DOTNET_EOF\n'
            '  exit 0\n'
            'fi\n'
            'exit 1\n'
        )
        (iso_bin / "curl").chmod(0o755)

        self.dpkg_state.write_text("")
        self.log.write_text("")
        res = self.run_cli(
            "apply",
            "--only",
            "oh-my-zsh,dotnet-sdk",
            "--packages-only",
            "--yes",
            extra_env={
                "PATH": str(iso_bin),
                "ISO_BIN": str(iso_bin),
                "SAVED_GIT_BIN": str(saved_git_file),
                "ZSH": str(self.home / ".oh-my-zsh"),
            },
        )
        self.assertEqual(res.returncode, 0, res.stdout + "\n" + res.stderr)
        calls = self.log.read_text().splitlines()
        self.assertTrue(any("apt-get:install" in c and c.endswith(" git") for c in calls), calls)
        self.assertTrue(any(c.startswith("git:clone") for c in calls), calls)
        self.assertTrue(any(c.startswith("script:dotnet-install") for c in calls), calls)
        self.assertTrue((self.home / ".oh-my-zsh/oh-my-zsh.sh").is_file())
        self.assertTrue((self.home / ".dotnet/dotnet").is_file())

    def test_linux_i18n_serial_c_locale_protection_and_live_tui_switch(self):
        import pty
        import select
        import time

        # 1. C / POSIX / non-UTF-8 GBK serial terminals must auto-fallback to English (no garbled CJK).
        for unsafe_loc in ("C", "POSIX", "zh_CN.GBK"):
            r = self.run_cli("plan", "--only", "picocom", "--packages-only", extra_env={"LANG": unsafe_loc, "LC_ALL": ""})
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn("Missing:", r.stdout)
            self.assertIn("Minimal serial terminal debugger", r.stdout)

        # 2. UTF-8 Chinese locale auto-selects zh-CN, and --lang zh-TW overrides.
        r_cn = self.run_cli("plan", "--only", "picocom", "--packages-only", extra_env={"LANG": "zh_CN.UTF-8", "LC_ALL": ""})
        self.assertEqual(r_cn.returncode, 0, r_cn.stderr)
        self.assertIn("未安装:", r_cn.stdout)
        self.assertIn("极简串口终端调试工具", r_cn.stdout)

        r_tw = self.run_cli("plan", "--only", "picocom", "--lang", "zh-TW", "--packages-only", extra_env={"LANG": "zh_CN.UTF-8", "LC_ALL": ""})
        self.assertEqual(r_tw.returncode, 0, r_tw.stderr)
        self.assertIn("未安裝:", r_tw.stdout)
        self.assertIn("極簡序列埠終端除錯工具", r_tw.stdout)

        # 3. Live 'l'-key switch inside Linux PTY wizard preserves checkbox selections and persists ~/.config/genesis/lang.
        env = self.env({"LANG": "en_US.UTF-8", "LC_ALL": "", "GENESIS_FORCE_COLOR": "1"})
        env.pop("NO_COLOR", None)
        master, slave = pty.openpty()
        transcript = bytearray()
        steps = [
            ("Role preset:", b"\r"),
            ("Selected: 0/", b"\x1b[B\x1b[B\x1b[A "),
            ("Selected: 1/", b"l"),
            ("已选: 1/", b"l"),
            ("已選: 1/", b"\x1b"),
        ]
        try:
            proc = subprocess.Popen(
                ["bash", str(self.linux_dir / "bootstrap.sh"), "setup"],
                cwd=self.linux_dir,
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
                    self.fail(f"Linux wizard timed out at step {step_idx}:\n{strip_ansi(transcript.decode(errors='replace'))}")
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
            raw = transcript.decode(errors="replace")
            plain = strip_ansi(raw)
            self.assertEqual(rc, 0, plain)
            self.assertNotIn("\x1b[2K", raw)
            # Installed Git row is painted once per language (en, zh-CN, zh-TW), not on arrow moves.
            self.assertEqual(len(re.findall(r"\[✓\] Git\b", plain)), 3)  # \b: CI hosts may also have "GitHub CLI" installed
            self.assertIn("1. Automatic installation (APT & GitHub Releases)", plain)
            self.assertIn("1. 自动安装（APT 与 GitHub Releases）", plain)
            self.assertIn("1. 自動安裝（APT 與 GitHub Releases）", plain)
            self.assertEqual((self.home / ".config/genesis/lang").read_text(encoding="utf-8").strip(), "zh-TW")
        finally:
            if slave >= 0:
                os.close(slave)
            os.close(master)


if __name__ == "__main__":
    unittest.main()
