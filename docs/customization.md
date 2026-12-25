# Customization & Architecture Reference

[← Overview](../README.md) · [Docs Index](./README.md) | **English** | [简体中文](./zh-CN/customization.md) | [繁體中文](./zh-TW/customization.md)

Reference guide for GENESIS declarative software catalogs, detection strategies, non-destructive configuration layout (`~/.config/genesis/`), and layered codebase architecture.

---

## 1. Declarative Catalog Design

Every platform maintains a **Single Source of Truth** catalog file with zero hardcoded package version numbers:

| Platform | Software & AI Skills Catalog | Role Presets Catalog | Editor Extensions Catalog |
| :--- | :--- | :--- | :--- |
| **Linux** | [linux/catalog/software.list](../linux/catalog/software.list) | [linux/catalog/roles.list](../linux/catalog/roles.list) | *(N/A — headless / CLI focused)* |
| **macOS** | [macos/catalog/software.list](../macos/catalog/software.list) | [macos/catalog/roles.list](../macos/catalog/roles.list) | [macos/catalog/editor-extensions.list](../macos/catalog/editor-extensions.list) |
| **Windows** | [windows/catalog/software.json](../windows/catalog/software.json) | [windows/catalog/roles.json](../windows/catalog/roles.json) | [windows/catalog/editor-extensions.json](../windows/catalog/editor-extensions.json) |

---

## 2. Catalog Schema Specifications

### 2.1 Pipe-Delimited `.list` Schema (Linux & macOS)

Each non-comment line contains 8 pipe-delimited (`|`) fields:

```text
id | name | profile | auto_source | detect | official_installer | official_page | desc
```

- **Use `-`** for any optional column (`auto_source`, `official_installer`, `official_page`) that does not apply.
- **Supported `auto_source` schemes**:
  - **macOS**: `brew:<formula>`, `cask:<token>`, `dotnet-tool:<pkg>`, `npx-skill:<owner>/<repo>[/<subpath>]#<skill|*>`, `git:<https_url>`, `-`
  - **Linux**: `apt:<pkg>`, `gh-release:<owner>/<repo>:<bin>`, `script:<https_url>`, `git:<https_url>`, `-`
- **Supported `detect` schemes**:
  - **macOS**: `formula:<formula>`, `cask:<token>`, `cmd:<bin>`, `app:<Bundle.app>`, `font:<Prefix>`, `dotnet-sdk:any`, `dotnet-tool:<pkg>`, `npx-skill:<owner>/<repo>[/<subpath>]#<skill|*>`, `omz:<dir>`
  - **Linux**: `dpkg:<pkg>`, `cmd:<bin>`, `omz:<dir>`

### 2.2 JSON Catalog Schema (Windows)

Each entry in [windows/catalog/software.json](../windows/catalog/software.json) is a JSON object:

| Field | Required | Description |
| :--- | :--- | :--- |
| `id` | Yes | Stable kebab-case identifier used with `-Only` |
| `name` | Yes | Human-readable display name |
| `profile` | Yes | Group name (`base`, `dotnet`, `ai`, `dev`, `personal`) |
| `winget` | No | WinGet package ID; trailing `.*` resolves the newest major version automatically |
| `dotnetTool` | No | NuGet package ID installed via `dotnet tool install -g` |
| `npxSkill` | No | Global AI Agent Skill spec (`<owner>/<repo>[/<subpath>]#<skill|*>`, e.g., `dotnet/skills/plugins/dotnet#*`) installed into `~/.agents/skills/` via `npx skills` |
| `detectName` | No | Regular expression matched against installed Windows / WinGet package names |
| `detectCmd` | No | Executable name checked on `PATH` |
| `detectFont` | No | Wildcard pattern matched against installed user/system fonts |
| `dotnetSdk` | No | Set `"any"` to detect an installed `.NET SDK` |
| `officialUrl` | No | Fallback download URL when `-AppSource Official` is used or no WinGet ID exists |
| `desc` | Yes | Concise one-line description |

### 2.3 Editor Extensions Schema (macOS & Windows)

- **macOS** ([macos/catalog/editor-extensions.list](../macos/catalog/editor-extensions.list)):
  ```text
  extension_id | editors (all | vscode) | description
  ```
- **Windows** ([windows/catalog/editor-extensions.json](../windows/catalog/editor-extensions.json)):
  ```json
  { "id": "editorconfig.editorconfig", "editors": "all", "desc": "EditorConfig support" }
  ```
  Setting `editors` to `all` installs into both VS Code and Cursor when present; `vscode` installs into VS Code only (e.g., proprietary Marketplace extensions like `ms-dotnettools.csdevkit`).

### 2.4 Role Presets Schema (`roles.list` / `roles.json`)

Role presets combine multiple categories, extra item IDs, and personalization targets—pre-checking items in interactive mode (`setup`) while preserving full manual toggle control:

- **macOS & Linux** ([macos/catalog/roles.list](../macos/catalog/roles.list), [linux/catalog/roles.list](../linux/catalog/roles.list)):
  ```text
  role_id | title | profiles | extra_ids | personalize_keys | description
  ```
- **Windows** ([windows/catalog/roles.json](../windows/catalog/roles.json)):
  ```json
  { "id": "fullstack", "title": "Full-Stack Developer", "profiles": ["base", "dotnet", "ai", "dev"], "extraIds": ["ambitious-ai"], "personalize": ["all"], "desc": "..." }
  ```

---

## 3. Non-Destructive Configuration Layout

GENESIS never overwrites existing user-owned dotfiles. Base templates use atomic `noclobber` creation, while modular enhancements live inside `~/.config/genesis/` and are wired additively:

```text
~/
├── .gitconfig                     # Created only if missing; wired via [include] paths
├── .gitconfig.local               # Machine-local Git identity & private overrides (untracked)
├── .gitignore_global              # Created only if missing
├── .zshrc / .bashrc / .tmux.conf  # Created only if missing; appended with modular loader hook
├── .zshrc.local                   # macOS local Zsh overrides (untracked)
└── .config/genesis/
    ├── git-aliases.inc            # Included via git config --global include.path
    ├── git-workflow.inc           # Included via git config --global include.path
    ├── git-bc.inc                 # Beyond Compare diff/merge integration (macOS & Windows)
    ├── bash.d/*.sh                # Modular Bash snippets (Linux)
    ├── zsh.d/*.zsh                # Modular Zsh snippets (macOS & Linux)
    └── pwsh.d/*.ps1               # Modular PowerShell snippets (Windows)
```

Re-running `apply` or `setup` updates managed files inside `~/.config/genesis/` cleanly if GENESIS brings new improvements, while keeping your personal dotfiles intact.

---

## 4. Layered Codebase Structure

Each platform implementation (`linux/`, `macos/`, `windows/`) follows the same inward-pointing Clean Architecture:

1. **Domain (`lib/domain/` · `Domain.ps1` / `Registry.ps1`)**: Catalog parsing, profile/ID filtering, and plugin registries for package installers, detectors, and configuration targets.
2. **Use Cases (`lib/usecases/` · `UseCases.ps1`)**: Orchestrates `plan`, `apply`/`install`, `check`, and multi-stage interactive wizard flows without coupling to OS commands or terminal rendering.
3. **Adapters (`lib/adapters/` · `Adapters.ps1` / `Personalization.ps1`)**: Platform-specific package managers (`apt`, `brew`, `winget`, `gh-release`, `dotnet-tool`), `noclobber` dotfiles, and modular `~/.config/genesis/` strategies.
4. **UI & Presenter (`shared/` · `lib/ui/` · `ConsoleUI.ps1`)**: Keyboard-driven interactive TUI selector, live execution status board, and structured CLI output.
