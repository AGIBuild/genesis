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
# Option 1: Zero-Git bootstrap on an uncloned Mac (downloads & verifies GitHub Release)
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh

# Option 2: Cloned repository root (executes local scripts directly — zero release download)
./install.sh
./install.sh --profile fullstack
```

The interactive TUI walks through role selection and three stages:
0. **Role Preset Selection**: Pick `fullstack`, `dotnet`, `frontend`, `ai-creator`, `minimal`, or `custom` (or pass `--profile <role>` on the CLI) to pre-check recommended items while keeping **100% interactive freedom** to check or uncheck any item.
1. **Automated Software & AI Skills Installation**: Displays built-in categories (`base`, `dotnet`, `ai`, `ai-skills`, `dev`, `personal`, `shell`) and skips already installed tools/skills. Navigate with `↑`/`↓`, toggle items with `Space`, toggle a group with `g`, select all with `a`, and press `Enter` to install with live progress tracking.
2. **Official Download Fallbacks**: Offers evergreen `.dmg` downloads or official download pages for any remaining uninstalled desktop apps.
3. **Tool & System Personalization**: Applies modular Git aliases/workflows, Oh My Zsh plugins, Zsh history privacy, `.NET` environment & HTTPS dev certs, VS Code / Cursor extensions, and macOS Finder/keyboard developer defaults—without overwriting existing user files.

---

## 3. CLI Commands & Flags

```sh
# Read-only preview by role preset or category profile
./install.sh plan --profile fullstack --personalize all

# Install by role/profile or targeted software & AI skill IDs
./install.sh apply --profile ai-creator
./install.sh apply --only ambitious-ai,ffmpeg-skill --packages-only

# Upgrade all installed global AI Skills to latest GitHub commits
./install.sh apply --only git,node --upgrade-skills --packages-only

# Verify installation and configuration states
./install.sh check --profile dotnet
```

| Flag | Description |
| :--- | :--- |
| `--profile <name,...>` | Role preset (`fullstack`, `dotnet`, `frontend`, `ai-creator`, `minimal`) or category (`base`, `ai`, `ai-skills`, `dev`, `personal`, `shell`); pre-selects items in `setup` mode |
| `--only <id,...>` | Restrict CLI execution (or pre-select in `setup` mode) to comma-separated catalog IDs |
| `--personalize <key,...\|all>` | Run (or pre-select in `setup` mode) specific personalization keys or `all` |
| `--app-source <brew\|official>` | Prefer Homebrew (`brew`, default) or official DMG/download pages (`official`) |
| `--oh-my-zsh` | Shorthand to add the `shell` profile |
| `--packages-only` | Process software & AI skills only and skip dotfile/config checks |
| `--upgrade-skills` | Run `npx skills update -g -y` to upgrade installed global AI Skills to newest versions |

---

## 4. Roles, Categories & Personalization Keys

### Built-in Role Presets ([catalog/roles.list](./catalog/roles.list))

| Role | Focus |
| :--- | :--- |
| `fullstack` | `.NET` + Web (`Node.js`/`pnpm`) + Containers/DB + AI workbenches + core engineering AI Skills |
| `dotnet` | `.NET SDK`, `ILSpy`, `.NET` global tools, `VS Code`, `OrbStack`, `DBeaver`, `Bruno`, `Beyond Compare`, `Copilot CLI`, `Cursor`, and architecture AI Skills |
| `frontend` | `mise`, `Node.js`, `pnpm`, `VS Code`, `Chrome`, `Cursor`, `Copilot CLI`, `modern-web-guidance`, `ambitious-ai`, `find-skills` |
| `ai-creator` | All AI coding agents & workbenches + `FFmpeg`/`yt-dlp` + **all 19 global `ai-skills`** |
| `minimal` | `chezmoi`, `git`, `ripgrep`, `gh`, `jq`, `fzf`, `fd`, `bat` |

### Built-in Software & Skill Categories ([catalog/software.list](./catalog/software.list))

| Category | Included Highlights |
| :--- | :--- |
| `base` | `chezmoi`, `git`, `ripgrep` |
| `dotnet` | `.NET SDK`, `ILSpy`, `dotnet-ef`, `dotnet-outdated`, `dotnet-counters`, `dotnet-trace`, `dotnet-dump` |
| `ai` | `GitHub Copilot CLI`, `Cursor`, `Cursor CLI`, `DeepSeek Harness`, `Bionic` |
| `ai-skills` | `ambitious-ai`, `archify`, `book-to-skill`, `dotnet-skills`, `drawio-skill`, `explainer-video-skills`, `ffmpeg-skill`, `find-skills`, `frontend-design`, `humanizer`, `i-have-adhd`, `impeccable`, `last30days`, `modern-web-guidance`, `motion-skills`, `openmotion`, `ponytail`, `ui-ux-pro-max`, `web-animation-skills` |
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
