# macOS Setup Guide

[← Overview](../README.md) · [Docs Index](../docs/README.md) | **English** | [简体中文](../docs/zh-CN/macos.md) | [繁體中文](../docs/zh-TW/macos.md)

Interactive and headless workstation bootstrapper for **macOS** (Apple Silicon & Intel), combining Homebrew Formulae & Casks, `.NET` global tools, evergreen DMG/official download fallbacks, and modular Zsh, Git, and macOS developer personalization.

---

## 1. Prerequisites

No manual pre-installation is required on a fresh Mac:
1. If **Homebrew** (or **Xcode Command Line Tools**) is missing, GENESIS automatically installs Homebrew (which also installs Xcode CLT if needed) before installing packages.
2. Dependent prerequisites are also resolved automatically—for example, selecting a `.NET` global tool automatically installs `.NET SDK` first, and selecting `Oh My Zsh` automatically installs `Git` if no working `git` is available.

---

## 2. Interactive Setup (Recommended)

Run via the zero-Git one-line installer or directly from the repository root:

```sh
# Option 1: Zero-Git bootstrap (installs `genesis` to ~/.local/bin)
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh

# Option 2: Local repository checkout
./macos/bootstrap.sh setup
```

The interactive TUI walks through three stages:
1. **Automated Software Installation**: Displays built-in profiles (`base`, `dotnet`, `ai`, `dev`, `personal`, `shell`) and skips already installed tools. Navigate with `↑`/`↓`, toggle items with `Space`, toggle a group with `g`, select all with `a`, and press `Enter` to install with live progress tracking.
2. **Official Download Fallbacks**: Offers evergreen `.dmg` downloads or official download pages for any remaining uninstalled desktop apps.
3. **Tool & System Personalization**: Applies modular Git aliases/workflows, Oh My Zsh plugins, Zsh history privacy, `.NET` environment & HTTPS dev certs, VS Code / Cursor extensions, and macOS Finder/keyboard developer defaults—without overwriting existing user files.

---

## 3. CLI Commands & Flags

```sh
# Read-only preview of missing packages and personalization states
./macos/bootstrap.sh plan --profile dotnet --profile ai --profile dev --personalize all

# Install by profile or targeted package IDs
./macos/bootstrap.sh apply --profile dotnet --profile dev
./macos/bootstrap.sh apply --only dotnet-sdk,dotnet-ef,node,pnpm --packages-only

# Apply specific personalization targets
./macos/bootstrap.sh apply --only git --personalize git_aliases,git_workflow,git_bc,gitignore_global,omz_plugins

# Verify installation and configuration states
./macos/bootstrap.sh check --profile dotnet --profile dev
```

| Flag | Description |
| :--- | :--- |
| `--profile <name>` | Include a software profile (repeatable; `base` is always included) |
| `--only <id,...>` | Restrict execution to comma-separated catalog IDs |
| `--personalize <key,...\|all>` | Run specific personalization keys or `all` |
| `--app-source <brew\|official>` | Prefer Homebrew (`brew`, default) or official DMG/download pages (`official`) |
| `--oh-my-zsh` | Shorthand to add the `shell` profile |
| `--packages-only` | Process software packages only and skip dotfile/config checks |

---

## 4. Profiles & Personalization Keys

### Built-in Software Profiles

| Profile | Included Highlights |
| :--- | :--- |
| `base` | `chezmoi`, `git`, `ripgrep` |
| `dotnet` | `.NET SDK`, `ILSpy`, `dotnet-ef`, `dotnet-outdated`, `dotnet-counters`, `dotnet-trace`, `dotnet-dump` |
| `ai` | `GitHub Copilot CLI`, `Cursor`, `Cursor CLI`, `DeepSeek Harness`, `Bionic` |
| `dev` | `mise`, `Node.js`, `pnpm`, `VS Code`, `OrbStack`, `DBeaver`, `Bruno`, `gh`, `iTerm2`, `JetBrainsMono Nerd Font`, `Beyond Compare`, `FFmpeg`, `yt-dlp`, `jq`, `fzf`, `fd`, `bat` |
| `personal` | `1Password`, `Rectangle`, `Google Chrome`, `NetEase Music` |
| `shell` | `Oh My Zsh` |

### Non-Destructive Personalization Keys

| Key | Group | Effect |
| :--- | :--- | :--- |
| `zshrc` | `dotfiles` | Creates `~/.zshrc` template if missing (sources `~/.zshrc.local`) |
| `gitconfig` | `dotfiles` | Creates `~/.gitconfig` template if missing (includes `~/.gitconfig.local`) |
| `gitignore_global` | `dotfiles` | Configures `~/.gitignore_global` (`.DS_Store`, IDE caches, `.env` files) |
| `git_identity` | `git` | Prompts for local `user.name` & `user.email` in `~/.gitconfig.local` |
| `git_aliases` | `git` | Adds Pro Git aliases (`co`, `br`, `ci`, `st`, `lg`, `undo`, etc.) via `include.path` |
| `git_workflow` | `git` | Configures `main` default branch, `pull.rebase`, `rebase.autoStash`, and `push.autoSetupRemote` |
| `git_bc` | `git` | Configures Beyond Compare as default Git `diff.tool` and `merge.tool` |
| `omz_plugins` | `shell & runtime` | Installs and enables `zsh-autosuggestions` and `zsh-syntax-highlighting` |
| `zsh_history` | `shell & runtime` | Configures 50,000 deduplicated history entries + space-prefix privacy filter |
| `zsh_fzf_aliases` | `shell & runtime` | Wires `Ctrl+R`/`Ctrl+T` fuzzy search with `fd` + `bat` preview and navigation aliases |
| `dotnet_env` | `shell & runtime` | Disables `.NET` CLI telemetry/banner and adds `~/.dotnet/tools` to `PATH` |
| `dotnet_dev_certs` | `shell & runtime` | Generates and trusts the local ASP.NET Core HTTPS development certificate |
| `mise_pnpm` | `shell & runtime` | Activates `mise` in Zsh and adds `pn` / `pnx` shortcuts |
| `editor_exts` | `editor & system` | Installs declarative extensions from [catalog/editor-extensions.list](./catalog/editor-extensions.list) into VS Code / Cursor |
| `macos_defaults` | `editor & system` | Shows Finder file extensions/path bar/status bar, disables external `.DS_Store`, and speeds up key repeat |

---

## 5. Customizing Catalogs & Local Overrides

Edit [catalog/software.list](./catalog/software.list) (8 pipe-delimited columns, without pinning specific version numbers):

```text
id | display_name | profile | auto_source | detect_rule | official_dmg | official_page | description
```

Examples:
- **CLI tool**: `jq | jq | dev | brew:jq | formula:jq | - | - | Command-line JSON processor`
- **Desktop app**: `chrome | Google Chrome | personal | cask:google-chrome | app:Google Chrome.app | https://dl.google.com/chrome/mac/universal/stable/GGRO/googlechrome.dmg | https://www.google.com/chrome/ | Primary web browser`
- **.NET global tool**: `dotnet-ef | dotnet-ef | dotnet | dotnet-tool:dotnet-ef | dotnet-tool:dotnet-ef | - | - | EF Core migration CLI`

Machine-private secrets and overrides belong in `~/.zshrc.local` and `~/.gitconfig.local`, which are never tracked in Git. See [Customization & Architecture](../docs/customization.md) for full details.
