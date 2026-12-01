# GENESIS

**English** | [简体中文](./docs/zh-CN/README.md) | [繁體中文](./docs/zh-TW/README.md)

Idempotent, non-destructive machine bootstrap and developer environment recovery toolkit for **macOS**, **Windows**, and **Linux (Ubuntu & Debian SBCs)**. Set up a fresh workstation or single-board computer in minutes using an interactive terminal wizard or a single headless CLI command.

---

## Overview

Setting up a new laptop, reinstalling an OS, or flashing an embedded Linux board usually means hours of hunting down installers and hand-editing dotfiles. **GENESIS** turns the entire provisioning workflow into a repeatable, declarative pipeline:

- **Incremental Detection**: Inspects installed packages and versions first, automatically skipping tools already present on the machine.
- **Multi-Channel Fallbacks**: Installs via native package managers (`brew` / `winget` / `apt`), architecture-aware GitHub Release binaries (`arm64` / `amd64` / `armhf`), `.NET` global tools, global AI Agent Skills (`npx skills`), or evergreen official installers.
- **Unified Dual-Mode Root Entry**: Run `./install.sh` (macOS/Linux) or `.\install.ps1` (Windows) directly from the repository root—**local clones execute workspace scripts directly with zero release download**, while fresh uncloned machines automatically download and SHA-256 verify the latest GitHub Release bundle.
- **Role-Based Presets with Full Interactive Choice**: Choose a role preset (`fullstack`, `dotnet`, `frontend`, `ai-creator`, `minimal`, `sbc`, `server`, `iot-edge`) interactively or via `--profile <role>` to pre-select recommended tools and AI Skills while keeping every item toggleable in the TUI.
- **Multi-Language Interactive TUI (`English` / `简体中文` / `繁體中文`)**: Automatically matches your system locale (with automatic English fallback on non-UTF-8/serial terminals), supports `--lang <en|zh-CN|zh-TW>` (`-Lang` on Windows) or `GENESIS_LANG`, and lets you press **`l`** inside any interactive menu to switch languages live in-place without losing selections (persisted to `~/.config/genesis/lang`).
- **Non-Destructive Personalization**: Applies Git aliases and rebase workflows, Bash / Zsh / PowerShell history privacy and fuzzy completion, `bat`/`fd` shims, SBC `zram`/`mDNS` tuning, and editor extensions via modular `~/.config/genesis/` includes—**existing dotfiles and user configs are never overwritten**.

## Supported Platforms

| Platform | Target Environments | Package Channels | Unified Root Entry | Guide |
| :--- | :--- | :--- | :--- | :--- |
| **Linux** | Ubuntu & Debian (Raspberry Pi, DragonBoard 410c, servers) | `apt`, GitHub Releases, `git`, `.deb` | `./install.sh` | [Linux & SBC Guide](./linux/README.md) |
| **macOS** | Apple Silicon & Intel Macs | Homebrew Formulae & Casks, `dotnet tool`, `npx skills`, DMG | `./install.sh` | [macOS Guide](./macos/README.md) |
| **Windows** | Windows 10 / 11 (PowerShell 5.1 & 7+) | `winget`, `dotnet tool`, `npx skills`, Official URLs | `.\install.ps1` | [Windows Guide](./windows/README.md) |

---

## Quick Start

### Linux (Ubuntu / Debian SBCs)

```sh
# Option 1: Fresh machine without clone (downloads & verifies GitHub Release)
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh

# Option 2: Cloned repository root (runs local scripts directly — no release download)
./install.sh --profile sbc

# Headless / cloud-init unattended provisioning (supports --mirror tuna|ustc|aliyun)
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh -s -- apply --profile sbc --personalize all --yes
```

> See the [Linux & SBC Guide](./linux/README.md) for `cloud-init` templates, mirror acceleration, and `.deb` offline deployment.

### macOS

```sh
# Option 1: Fresh Mac without clone (downloads & verifies GitHub Release)
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh

# Option 2: Cloned repository root (runs local scripts directly; pre-selects role while keeping interactive choice)
./install.sh
./install.sh --profile fullstack
```

> Homebrew, `.NET SDK`, `Node.js`, and `Git` prerequisites are installed automatically when needed. See the [macOS Guide](./macos/README.md).

### Windows

```powershell
# Option 1: Fresh PC without clone (downloads & verifies GitHub Release)
irm https://raw.githubusercontent.com/AGIBuild/genesis/main/install.ps1 | iex

# Option 2: Cloned repository root (runs local scripts directly; pre-selects role while keeping interactive choice)
.\install.ps1
.\install.ps1 -Profile FullStack
```

> Requires Windows PowerShell 5.1 or PowerShell 7+ (WinGet is bootstrapped automatically if missing). See the [Windows Guide](./windows/README.md).

---

## Interactive Wizard Controls

When running `setup` / `-Action Setup`, the interactive TUI guides you through automated package installation, official installer fallbacks, and non-destructive system personalization:

| Key | Action |
| :--- | :--- |
| `↑` / `↓` (or `k` / `j`) | Move cursor up or down |
| `Space` | Toggle current item |
| `g` | Toggle all pending items in the current group |
| `a` | Select all / deselect all pending items |
| `Enter` | Confirm and execute current stage (skips stage if nothing is selected) |
| `q` / `Esc` | Quit safely at any time |

---

## Headless CLI Workflow (`plan` → `apply` → `check`)

Every platform supports read-only previews, targeted installation by profile or package ID, and post-setup verification:

```sh
# Linux (Ubuntu / Debian SBC)
./install.sh plan --profile iot-edge --personalize all
./install.sh apply --profile sbc --mirror tuna --personalize all --yes
./install.sh check --profile sbc

# macOS
./install.sh plan --profile fullstack
./install.sh apply --only git,dotnet-sdk,cursor,ambitious-ai --upgrade-skills
./install.sh check --profile dotnet
```

```powershell
# Windows
.\install.ps1 -Action Plan -Profile FullStack
.\install.ps1 -Action Install -Only git,dotnet-sdk,cursor,ambitious-ai -UpgradeSkills
.\install.ps1 -Action Check -Profile DotNet
```

---

## Documentation Structure

| Document | Description |
| :--- | :--- |
| [Documentation Hub](./docs/README.md) | Full index of all guides in **English**, **简体中文**, and **繁體中文** |
| [Linux & SBC Guide](./linux/README.md) | Zero-Git bootstrap, `cloud-init`, hardware sizing (Raspberry Pi / DragonBoard 410c), and SBC tuning |
| [macOS Guide](./macos/README.md) | Homebrew / Cask / `.NET` / AI Skills workflows, role presets, Zsh modules, and macOS developer defaults |
| [Windows Guide](./windows/README.md) | WinGet / `.NET` / AI Skills automation, role presets, PowerShell modules, and Windows developer preferences |
| [Customization & Architecture](./docs/customization.md) | Declarative catalog & role schemas (`software.list` / `roles.list` / `software.json` / `roles.json`), `~/.config/genesis/` layout, and codebase layers |

### Declarative Catalogs

Add or remove packages, AI Skills, or role presets by editing the platform catalog files directly—no script changes required:

- **Linux**: [linux/catalog/software.list](./linux/catalog/software.list) · [linux/catalog/roles.list](./linux/catalog/roles.list)
- **macOS**: [macos/catalog/software.list](./macos/catalog/software.list) · [macos/catalog/roles.list](./macos/catalog/roles.list) · [macos/catalog/editor-extensions.list](./macos/catalog/editor-extensions.list)
- **Windows**: [windows/catalog/software.json](./windows/catalog/software.json) · [windows/catalog/roles.json](./windows/catalog/roles.json) · [windows/catalog/editor-extensions.json](./windows/catalog/editor-extensions.json)
