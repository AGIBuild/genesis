# Windows Setup Guide

[← Overview](../README.md) · [Docs Index](../docs/README.md) | **English** | [简体中文](../docs/zh-CN/windows.md) | [繁體中文](../docs/zh-TW/windows.md)

PowerShell-native workstation bootstrap and environment recovery toolkit for **Windows 10 / 11**, powered by `winget`, `.NET` global tools, official installer fallbacks, and modular PowerShell, Git, and Explorer developer personalization.

---

## 1. Prerequisites

1. Open **Windows PowerShell 5.1** or **PowerShell 7+**.
2. If **WinGet** (`App Installer`) is missing, GENESIS automatically registers or installs the latest WinGet package from Microsoft before installing software.
3. Dependent prerequisites are also resolved automatically—for example, selecting a `.NET` global tool automatically installs `.NET SDK` first, and all catalog software (including `Cursor CLI` and `NetEase Music`) supports automatic installation without opening a browser.

---

## 2. Quick Start (Zero-Git One-Line Installer & Interactive Setup)

### 2.1 Zero-Git One-Line Bootstrap (Recommended)

No pre-installed Git or manual download required:

```powershell
# Interactive setup wizard
irm https://raw.githubusercontent.com/AGIBuild/genesis/main/install.ps1 | iex
```

> `install.ps1` downloads `genesis-windows.zip`, verifies its checksum against `SHA256SUMS`, extracts to `%LOCALAPPDATA%\genesis\app`, creates `genesis.ps1` / `genesis.cmd` shims in `%LOCALAPPDATA%\genesis\bin`, adds the bin folder to your User `PATH`, and launches the setup wizard.

### 2.2 Headless / Parameterized One-Line Provisioning

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/AGIBuild/genesis/main/install.ps1))) -Action Install -Profile DotNet,Dev -Personalize all -ConfigureShell
```

### 2.3 GitHub Proxy Acceleration (Mainland China)

```powershell
$env:GENESIS_GH_PROXY = 'https://ghfast.top'
irm https://ghfast.top/https://raw.githubusercontent.com/AGIBuild/genesis/main/install.ps1 | iex
```

### 2.4 Local Repository Checkout (Zero Release Download)

If you already cloned the repository, run `.\install.ps1` directly from the repository root—GENESIS automatically detects the local checkout, skips downloading `genesis-windows.zip`, and executes your local workspace scripts directly:

```powershell
# Launch interactive wizard with Role Preset picker
.\install.ps1

# Pre-select a role preset while keeping full interactive choice in the TUI
.\install.ps1 -Profile FullStack
```

### 2.5 Installer Environment Variables

| Variable | Default | Purpose |
| :--- | :--- | :--- |
| `GENESIS_VERSION` | `latest` | Target release tag (e.g., `v1.0.0`) |
| `GENESIS_GH_PROXY` | *(empty)* | Prefix proxy URL for GitHub Release downloads |
| `GENESIS_INSTALL_DIR` | `%LOCALAPPDATA%\genesis\app` | Extraction directory for runtime scripts and catalogs |
| `GENESIS_BIN_DIR` | `%LOCALAPPDATA%\genesis\bin` | Directory where `genesis.ps1` & `genesis.cmd` shims are placed |
| `GENESIS_SKIP_RUN` | `0` | Set to `1` to install the `genesis` command without launching immediately |
| `GENESIS_NO_MODIFY_PATH` | `0` | Set to `1` to skip adding `GENESIS_BIN_DIR` to User `PATH` |

The interactive wizard guides you through three stages:
1. **Automated Software Installation**: Lists built-in profiles (`base`, `dotnet`, `ai`, `dev`, `personal`) alongside detected local versions. Use `↑`/`↓` to navigate, `Space` to toggle an item, `g` to toggle a group, `a` to toggle all, and `Enter` to install on a live status board.
2. **Official Download Fallbacks**: Launches official installers or download pages for any selected apps not yet installed.
3. **Tool & System Personalization**: Applies modular PowerShell `PSReadLine` & history enhancements, Git aliases/workflows, `.NET` environment & HTTPS dev certs, VS Code / Cursor extensions, and Windows Explorer / Long Path developer settings—never overwriting existing user configs.

---

## 3. CLI Commands & Parameters

Once installed via `install.ps1`, you can invoke `genesis` directly from any terminal (or `.\windows\Setup.ps1` from a cloned repo):

```powershell
# Launch interactive wizard (or pre-select a role while keeping full interactive choice)
.\install.ps1
.\install.ps1 -Profile FullStack

# Read-only preview of missing software, AI skills, and personalization states
.\install.ps1 -Action Plan -Profile FullStack -Personalize all

# Install by role/profile or specific package & AI skill IDs
.\install.ps1 -Action Install -Profile AICreator
.\install.ps1 -Action Install -Only ambitious-ai,ffmpeg-skill -UpgradeSkills

# Verify installation and configuration states
.\install.ps1 -Action Check -Profile DotNet -ConfigureShell
```

| Parameter | Description |
| :--- | :--- |
| `-Action <Setup\|Plan\|Install\|Check>` | Select interactive wizard (`Setup`) or CLI lifecycle mode |
| `-Profile <name,...>` | Role preset (`fullstack`, `dotnet`, `frontend`, `ai-creator`, `minimal`) or category (`base`, `dotnet`, `ai`, `ai-skills`, `dev`, `personal`); pre-selects items in `Setup` mode |
| `-Only <id,...>` | Restrict CLI execution (or pre-select in `Setup` mode) to specific catalog IDs |
| `-Personalize <key,...\|all>` | Run (or pre-select in `Setup` mode) specific personalization keys or `all` |
| `-AppSource <Winget\|Official>` | Prefer `Winget` (default) or official download URLs (`Official`) |
| `-ConfigureShell` | Include `$PROFILE.CurrentUserAllHosts` check/creation for the active PowerShell host |
| `-UpgradeSkills` | Run `npx skills update -g -y` to upgrade installed global AI Skills to newest versions |

---

## 4. Roles, Categories & Personalization Keys

### Built-in Role Presets ([catalog/roles.json](./catalog/roles.json))

| Role | Focus |
| :--- | :--- |
| `fullstack` | `.NET` + Web (`Node.js`/`pnpm`) + DB/API + AI coding agents + core engineering AI Skills |
| `dotnet` | `.NET SDK`, `Visual Studio Professional`, `ILSpy`, `.NET` global tools, `VS Code`, `DBeaver`, `Bruno`, `Beyond Compare`, and architecture AI Skills |
| `frontend` | `Node.js`, `pnpm`, `VS Code`, `Chrome`, `Cursor`, `Copilot CLI`, `modern-web-guidance`, `ambitious-ai`, `find-skills` |
| `ai-creator` | All AI coding agents & workbenches + `FFmpeg`/`yt-dlp` + **all 19 global `ai-skills`** |
| `minimal` | `Git`, `ripgrep`, `gh`, `PowerShell`, `jq`, `fzf`, `fd`, `bat` |

### Built-in Software & Skill Categories ([catalog/software.json](./catalog/software.json))

| Category | Included Highlights |
| :--- | :--- |
| `base` | `Git`, `ripgrep` |
| `dotnet` | `.NET SDK`, `Visual Studio Professional`, `ILSpy`, `dotnet-ef`, `dotnet-outdated`, `dotnet-counters`, `dotnet-trace`, `dotnet-dump` |
| `ai` | `GitHub Copilot CLI`, `Cursor`, `Cursor CLI`, `DeepSeek Harness`, `Bionic` |
| `ai-skills` | `ambitious-ai`, `archify`, `book-to-skill`, `dotnet-skills`, `drawio-skill`, `explainer-video-skills`, `ffmpeg-skill`, `find-skills`, `frontend-design`, `humanizer`, `i-have-adhd`, `impeccable`, `last30days`, `modern-web-guidance`, `motion-skills`, `openmotion`, `ponytail`, `ui-ux-pro-max`, `web-animation-skills` |
| `dev` | `Node.js`, `pnpm`, `VS Code`, `DBeaver`, `Bruno`, `gh`, `Windows Terminal`, `JetBrainsMono Nerd Font`, `PowerShell`, `Beyond Compare`, `FFmpeg`, `yt-dlp`, `jq`, `fzf`, `fd`, `bat` |
| `personal` | `1Password`, `Microsoft PowerToys`, `Google Chrome`, `NetEase Music` |

### Non-Destructive Personalization Keys

| Key | Group | Effect |
| :--- | :--- | :--- |
| `profile` | `dotfiles` | Creates `$PROFILE.CurrentUserAllHosts` if missing (loads `Profile.local.ps1` & `~/.dotnet/tools`) |
| `gitignore_global` | `dotfiles` | Configures `~/.gitignore_global` (`Thumbs.db`, `.DS_Store`, `.vs`/`.idea`, `.env`) |
| `git_identity` | `git` | Prompts for local `user.name` & `user.email` in `~/.gitconfig.local` |
| `git_aliases` | `git` | Adds Pro Git aliases (`co`, `br`, `ci`, `st`, `lg`, `undo`, etc.) via `include.path` |
| `git_workflow` | `git` | Configures `main` default branch, `pull.rebase`, `rebase.autoStash`, and `push.autoSetupRemote` |
| `git_bc` | `git` | Auto-detects `BComp.exe` and configures Beyond Compare as Git `diff.tool` & `merge.tool` |
| `ps_readline` | `shell & runtime` | Enables `HistoryAndPlugin` inline prediction, prefix history search, and `Tab` menu completion |
| `ps_history` | `shell & runtime` | Configures 50,000 deduplicated history items and omits space-prefixed sensitive commands |
| `ps_fzf_aliases` | `shell & runtime` | Configures `fd` + `bat` preview for `fzf` and `ll`/`la`/`..`/`...` helper functions |
| `dotnet_env` | `shell & runtime` | Sets `DOTNET_CLI_TELEMETRY_OPTOUT=1`, `DOTNET_NOLOGO=1`, and adds `~/.dotnet/tools` to `PATH` |
| `dotnet_dev_certs` | `shell & runtime` | Generates and trusts the local ASP.NET Core HTTPS development certificate |
| `pnpm_shortcuts` | `shell & runtime` | Adds `pn` and `pnx` PowerShell functions |
| `editor_exts` | `editor & system` | Installs declarative extensions from [catalog/editor-extensions.json](./catalog/editor-extensions.json) into VS Code / Cursor |
| `windows_dev_prefs` | `editor & system` | Shows file extensions & hidden files in Explorer, enables Win32 `LongPathsEnabled`, and guides Developer Mode |

---

## 5. Customizing Catalogs & Local Overrides

Edit [catalog/software.json](./catalog/software.json) to add or adjust packages (avoid hardcoding version numbers; major-version-split WinGet IDs support `.*` wildcards to resolve the latest stable major release automatically):

```json
{
  "id": "firefox",
  "name": "Mozilla Firefox",
  "profile": "personal",
  "winget": "Mozilla.Firefox",
  "detectName": "Mozilla Firefox",
  "officialUrl": "https://www.mozilla.org/firefox/new/",
  "desc": "Modern web browser"
}
```

Store machine-specific private overrides in `Profile.local.ps1` (next to your PowerShell `$PROFILE`) and `~/.gitconfig.local`. See [Customization & Architecture](../docs/customization.md) for full schema details.
