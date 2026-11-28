# GENESIS

**English** | [简体中文](./docs/zh-CN/README.md) | [繁體中文](./docs/zh-TW/README.md)

Idempotent, non-destructive machine bootstrap and developer environment recovery toolkit for **macOS**, **Windows**, and **Linux (Ubuntu & Debian SBCs)**. Set up a fresh workstation or single-board computer in minutes using an interactive terminal wizard or a single headless CLI command.

---

## Overview

Setting up a new laptop, reinstalling an OS, or flashing an embedded Linux board usually means hours of hunting down installers and hand-editing dotfiles. **GENESIS** turns the entire provisioning workflow into a repeatable, declarative pipeline:

- **Incremental Detection**: Inspects installed packages and versions first, automatically skipping tools already present on the machine.
- **Multi-Channel Fallbacks**: Installs via native package managers (`brew` / `winget` / `apt`), architecture-aware GitHub Release binaries (`arm64` / `amd64` / `armhf`), `.NET` global tools, or evergreen official installers.
- **Zero-Git One-Line Bootstrap**: Ships a strict POSIX `sh` installer (`install.sh`) for Linux/macOS, a PowerShell installer (`install.ps1`) for Windows, SHA-256 checksum verification, and `.deb` packages—no pre-installed Git required on fresh machines or flashed images.
- **Non-Destructive Personalization**: Applies Git aliases and rebase workflows, Bash / Zsh / PowerShell history privacy and fuzzy completion, `bat`/`fd` shims, SBC `zram`/`mDNS` tuning, and editor extensions via modular `~/.config/genesis/` includes—**existing dotfiles and user configs are never overwritten**.

## Supported Platforms

| Platform | Target Environments | Package Channels | Entry Point | Guide |
| :--- | :--- | :--- | :--- | :--- |
| **Linux** | Ubuntu & Debian (Raspberry Pi, DragonBoard 410c, servers) | `apt`, GitHub Releases, `git`, `.deb` | `install.sh` / `linux/bootstrap.sh` | [Linux & SBC Guide](./linux/README.md) |
| **macOS** | Apple Silicon & Intel Macs | Homebrew Formulae & Casks, `dotnet tool`, DMG | `install.sh` / `macos/bootstrap.sh` | [macOS Guide](./macos/README.md) |
| **Windows** | Windows 10 / 11 (PowerShell 5.1 & 7+) | `winget`, `dotnet tool`, Official URLs | `install.ps1` / `windows\Setup.ps1` | [Windows Guide](./windows/README.md) |

---

## Quick Start

### Linux (Ubuntu / Debian SBCs) — Zero-Git Bootstrap

```sh
# Interactive TUI wizard
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh

# Headless / cloud-init unattended provisioning (supports --mirror tuna|ustc|aliyun)
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh -s -- apply --profile base,sbc --personalize all --yes
```

> See the [Linux & SBC Guide](./linux/README.md) for `cloud-init` templates, mirror acceleration, and `.deb` offline deployment.

### macOS

```sh
# Option 1: Zero-Git one-line installer
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh

# Option 2: Run directly from a cloned repository
./macos/bootstrap.sh setup
```

> Install [Homebrew](https://brew.sh/) beforehand for automated package installation (or run directly to use official installer fallbacks). See the [macOS Guide](./macos/README.md).

### Windows

```powershell
# Option 1: Zero-Git one-line installer (interactive wizard)
irm https://raw.githubusercontent.com/AGIBuild/genesis/main/install.ps1 | iex

# Option 2: Run directly from a cloned repository
.\windows\Setup.ps1 -Action Setup
```

> Requires Windows PowerShell 5.1 or PowerShell 7+ with `winget` available. See the [Windows Guide](./windows/README.md) for scripted one-line flags and proxy acceleration.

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
./linux/bootstrap.sh plan --profile base,sbc,dev --personalize all
./linux/bootstrap.sh apply --profile base,sbc --mirror tuna --personalize all --yes
./linux/bootstrap.sh check --profile base,sbc

# macOS
./macos/bootstrap.sh plan --profile dotnet --profile ai --profile dev
./macos/bootstrap.sh apply --only git,dotnet-sdk,cursor
./macos/bootstrap.sh check --profile dotnet --profile dev
```

```powershell
# Windows
.\windows\Setup.ps1 -Action Plan -Profile DotNet,AI,Dev
.\windows\Setup.ps1 -Action Install -Only git,dotnet-sdk,cursor
.\windows\Setup.ps1 -Action Check -Profile DotNet,Dev
```

---

## Documentation Structure

| Document | Description |
| :--- | :--- |
| [Documentation Hub](./docs/README.md) | Full index of all guides in **English**, **简体中文**, and **繁體中文** |
| [Linux & SBC Guide](./linux/README.md) | Zero-Git bootstrap, `cloud-init`, hardware sizing (Raspberry Pi / DragonBoard 410c), and SBC tuning |
| [macOS Guide](./macos/README.md) | Homebrew / Cask / `.NET` workflows, Zsh & Oh My Zsh modules, and macOS developer defaults |
| [Windows Guide](./windows/README.md) | WinGet automation, PowerShell `PSReadLine` modules, and Windows developer preferences |
| [Customization & Architecture](./docs/customization.md) | Declarative catalog schemas (`software.list` / `software.json`), `~/.config/genesis/` layout, and codebase layers |

### Declarative Catalogs

Add or remove packages by editing the platform catalog files directly—no script changes required:

- **Linux**: [linux/catalog/software.list](./linux/catalog/software.list)
- **macOS**: [macos/catalog/software.list](./macos/catalog/software.list) · [macos/catalog/editor-extensions.list](./macos/catalog/editor-extensions.list)
- **Windows**: [windows/catalog/software.json](./windows/catalog/software.json) · [windows/catalog/editor-extensions.json](./windows/catalog/editor-extensions.json)
