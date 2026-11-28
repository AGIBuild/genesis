# Linux & SBC Setup Guide

[← Overview](../README.md) · [Docs Index](../docs/README.md) | **English** | [简体中文](../docs/zh-CN/linux.md) | [繁體中文](../docs/zh-TW/linux.md)

Zero-Git initialization and operations toolkit for **Ubuntu** (e.g., Raspberry Pi Ubuntu Server / Desktop) and **Debian** (e.g., DragonBoard 410c), featuring low-memory safeguards, dual `apt` + GitHub Release binary installation channels, and non-destructive system tuning.

---

## 1. Quick Start (Zero-Git Bootstrap)

### 1.1 Interactive Setup Wizard (Recommended)

```sh
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh
```

> Minimal image without `curl`? Use `wget -qO- https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh`.
> `install.sh` downloads and verifies the release archive via `SHA256SUMS`, installs to `~/.local/share/genesis`, creates `~/.local/bin/genesis`, and reconnects `/dev/tty` to launch the interactive wizard.

### 1.2 Headless SBC / `cloud-init` Provisioning

Run unattended on first boot after flashing an SD card or eMMC image:

```sh
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh -s -- apply --profile base,sbc --personalize all --yes
```

Example `cloud-init` (`user-data`) snippet:

```yaml
runcmd:
  - curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh -s -- apply --profile base,sbc --personalize all --yes
```

### 1.3 Mirror & GitHub Proxy Acceleration (Mainland China)

```sh
# Switch APT mirror (tuna / ustc / aliyun) with automatic *.genesis.bak backup
GENESIS_GH_PROXY=https://ghfast.top \
  curl -fsSL https://ghfast.top/https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | \
  sh -s -- apply --profile base,sbc --mirror tuna --personalize all --yes
```

### 1.4 `.deb` Package Deployment

Download `genesis_<version>_all.deb` from [GitHub Releases](https://github.com/AGIBuild/genesis/releases) for fleet or air-gapped staging:

```sh
sudo apt install -y ./genesis_<version>_all.deb
genesis setup
```

### 1.5 Installer Environment Variables

| Variable | Default | Purpose |
| :--- | :--- | :--- |
| `GENESIS_VERSION` | `latest` | Target release tag (e.g., `v1.0.0`) |
| `GENESIS_GH_PROXY` | *(empty)* | Prefix proxy URL for GitHub Release downloads |
| `GENESIS_INSTALL_DIR` | `~/.local/share/genesis` | Extraction directory for runtime scripts and catalogs |
| `GENESIS_BIN_DIR` | `~/.local/bin` | Directory where the `genesis` CLI wrapper is placed |
| `GENESIS_SKIP_RUN` | `0` | Set to `1` to install the `genesis` binary without launching immediately |

---

## 2. Hardware Profiles & Sizing Guide

| Profile | Focus | Raspberry Pi (Ubuntu) | DragonBoard 410c (1 GB RAM / 8 GB eMMC) |
| :--- | :--- | :--- | :--- |
| `base` | Core CLI (`git`, `curl`, `tmux`, `vim`, `rg`, `fd`, `bat`, `fzf`, `jq`, `rsync`, `htop`, `ncdu`) | Strongly recommended | Strongly recommended |
| `sbc` | Hardware & network ops (`picocom`, `usbutils`, `i2c-tools`, `gpiod`, `openssh-server`, `avahi-daemon`, `iperf3`, `zram-tools`) | Strongly recommended | Strongly recommended (especially `zram-tools`) |
| `dev` | Modern developer tools (`mise`, `uv`, `gh`, `chezmoi`, `python3-venv`, `build-essential`) | Recommended | Cherry-pick as needed (`build-essential` is ~200 MB) |
| `runtime` | Containers & heavy runtimes (`docker`, `docker-compose`, `nodejs`, `dotnet-sdk`) | Recommended (>= 2 GB RAM) | Use with caution (wizard warns on low RAM) |
| `shell` | Terminal enhancements (`zsh`, `starship`, `oh-my-zsh`) | Optional | Lightweight `starship` recommended |

---

## 3. CLI Commands & Flags

Once installed via `install.sh` or `.deb`, invoke `genesis` directly (or `./linux/bootstrap.sh` from a git checkout):

```sh
# Launch interactive setup wizard
genesis setup

# Read-only preview of missing packages and personalization targets
genesis plan --profile base,sbc,dev --personalize all

# Apply selected profiles, mirror, and personalization targets
genesis apply --profile base,sbc --personalize cli_shims,git_aliases,git_workflow,bash_history,bash_fzf_aliases,tmux_config,zram_swap --yes
genesis apply --only git,tmux,ripgrep,fzf,ncdu --packages-only --yes

# Verify installed packages and configuration states
genesis check --profile base,sbc --personalize cli_shims,git_aliases,git_workflow
```

| Flag | Description |
| :--- | :--- |
| `--profile <name[,name...]>` | Add one or more profiles (`base` is always included by default) |
| `--only <id,...>` | Filter execution to specific catalog item IDs |
| `--personalize <key,...\|all>` | Apply specific non-destructive configuration keys or `all` |
| `--mirror <tuna\|ustc\|aliyun>` | Switch APT sources before setup/apply (backs up original files to `*.genesis.bak`) |
| `--app-source <auto\|apt\|official>` | Select package installation channel (`auto` by default) |
| `--packages-only` | Process software packages only and skip dotfile/config checks |
| `--yes` / `-y` / `--non-interactive` | Run unattended without interactive prompts |

---

## 4. Non-Destructive Personalization Keys

All managed snippets live under `~/.config/genesis/` or use `noclobber` creation—existing user files are preserved untouched:

| Key | Group | Effect |
| :--- | :--- | :--- |
| `gitconfig` | `dotfiles` | Creates `~/.gitconfig` template if missing (includes `~/.gitconfig.local`) |
| `cli_shims` | `dotfiles` | Links `~/.local/bin/bat -> batcat` & `~/.local/bin/fd -> fdfind` and ensures `~/.local/bin` is on `PATH` |
| `gitignore_global` | `dotfiles` | Configures `~/.gitignore_global` for OS, editor, and `.env` artifacts |
| `git_identity` | `git` | Prompts for `user.name` & `user.email` in `~/.gitconfig.local` (interactive mode) |
| `git_aliases` | `git` | Adds canonical Pro Git aliases (`co`, `br`, `ci`, `st`, `lg`, `undo`, etc.) via `include.path` |
| `git_workflow` | `git` | Sets `init.defaultBranch=main`, `pull.rebase=true`, `rebase.autoStash=true`, and `push.autoSetupRemote=true` |
| `bash_history` | `shell & terminal` | Enables 50,000 deduplicated history entries and ignores space-prefixed sensitive commands |
| `bash_fzf_aliases` | `shell & terminal` | Integrates `Ctrl+R`/`Ctrl+T` fuzzy search with `fd` + `bat` preview and `ll`/`la`/`..`/`...` shortcuts |
| `tmux_config` | `shell & terminal` | Creates `~/.tmux.conf` with mouse support, 256-color mode, and 20k scrollback if absent |
| `mise_shell` | `shell & terminal` | Activates `mise` runtime management in Bash / Zsh |
| `starship_prompt` | `shell & terminal` | Enables the lightweight `starship` prompt in Bash / Zsh |
| `zram_swap` | `sbc system` | Configures `/etc/default/zramswap` (`ALGO=lz4`, `PERCENT=50`) and enables `zramswap.service` |
| `avahi_mdns` | `sbc system` | Enables `avahi-daemon` and `ssh` on boot for `<hostname>.local` LAN discovery |

---

## 5. Customizing the Software Catalog

Edit [catalog/software.list](./catalog/software.list) (8 pipe-delimited columns, no hardcoded versions):

```text
id | display_name | profile | auto_source | detect_rule | official_pkg | official_page | description
```

Supported `auto_source` prefixes:
- `apt:<package>` — Installs via `apt-get install -y --no-install-recommends`
- `gh-release:<owner>/<repo>:<bin>` — Resolves latest GitHub Release asset for `arm64` / `amd64` / `armhf` and installs into `~/.local/bin/<bin>`
- `git:<https_url>` — Performs a shallow `git clone`

See [Customization & Architecture](../docs/customization.md) for full catalog and detector specifications.
