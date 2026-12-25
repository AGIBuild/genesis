# 軟體清單與非破壞性設定架構參考

[← 返回總覽](./README.md) · [文檔導覽](../README.md) | [English](../customization.md) | [简体中文](../zh-CN/customization.md) | **繁體中文**

本文檔彙整 GENESIS 跨平台宣告式軟體清單格式、本機偵測規則、`~/.config/genesis/` 模組化設定目錄規範以及程式碼分層架構說明。

---

## 1. 宣告式單一事實來源（Single Source of Truth）

各平台皆透過獨立的宣告式清單檔管理所有軟體套件與延伸模組，不寫死特定版本號：

| 平台 | 軟體與 AI Skills 清單 | 角色預設清單 | 編輯器延伸模組清單 |
| :--- | :--- | :--- | :--- |
| **Linux** | [linux/catalog/software.list](../../linux/catalog/software.list) | [linux/catalog/roles.list](../../linux/catalog/roles.list) | *（無 — 專注於 CLI 與單板電腦場景）* |
| **macOS** | [macos/catalog/software.list](../../macos/catalog/software.list) | [macos/catalog/roles.list](../../macos/catalog/roles.list) | [macos/catalog/editor-extensions.list](../../macos/catalog/editor-extensions.list) |
| **Windows** | [windows/catalog/software.json](../../windows/catalog/software.json) | [windows/catalog/roles.json](../../windows/catalog/roles.json) | [windows/catalog/editor-extensions.json](../../windows/catalog/editor-extensions.json) |

---

## 2. 軟體清單欄位規範

### 2.1 直線分隔 `.list` 格式（Linux 與 macOS）

每行包含 8 個以 `|` 分隔的欄位：

```text
id | name | profile | auto_source | detect | official_installer | official_page | desc
```

- 留空的選填欄位（`auto_source`、`official_installer`、`official_page`）統一填寫 `-`。
- **`auto_source` 支援的安裝前綴**：
  - **macOS**：`brew:<formula>`、`cask:<token>`、`dotnet-tool:<pkg>`、`npx-skill:<owner>/<repo>[/<subpath>]#<skill|*>`、`git:<https_url>`、`-`
  - **Linux**：`apt:<pkg>`、`gh-release:<owner>/<repo>:<bin>`、`script:<https_url>`、`git:<https_url>`、`-`
- **`detect` 支援的本機偵測前綴**：
  - **macOS**：`formula:<formula>`、`cask:<token>`、`cmd:<bin>`、`app:<Bundle.app>`、`font:<Prefix>`、`dotnet-sdk:any`、`dotnet-tool:<pkg>`、`npx-skill:<owner>/<repo>[/<subpath>]#<skill|*>`、`omz:<dir>`
  - **Linux**：`dpkg:<pkg>`、`cmd:<bin>`、`omz:<dir>`

### 2.2 JSON 清單格式（Windows）

[windows/catalog/software.json](../../windows/catalog/software.json) 中每個項目皆為 JSON 物件：

| 欄位 | 必填 | 說明 |
| :--- | :--- | :--- |
| `id` | 是 | 穩定的 kebab-case 識別碼，供 `-Only` 參數指定安裝 |
| `name` | 是 | 介面顯示名稱 |
| `profile` | 是 | 所屬分組（`base`、`dotnet`、`ai`、`dev`、`personal`） |
| `winget` | 否 | WinGet 套件 ID；字尾支援 `.*` 萬用字元自動比對最新正式主版本 |
| `dotnetTool` | 否 | 透過 `dotnet tool install -g` 安裝的 NuGet 全域工具套件名 |
| `npxSkill` | 否 | 透過 `npx skills` 安裝至 `~/.agents/skills/` 的全域 AI Skill 規範（`<owner>/<repo>[/<subpath>]#<skill|*>`，如 `dotnet/skills/plugins/dotnet#*`） |
| `detectName` | 否 | 比對已安裝 Windows / WinGet 軟體名稱的正規表示式 |
| `detectCmd` | 否 | 檢查 `PATH` 中是否存在的可執行指令名稱 |
| `detectFont` | 否 | 比對使用者或系統字型目錄的萬用字元樣式 |
| `dotnetSdk` | 否 | 設為 `"any"` 時偵測本機是否已安裝任一版本 `.NET SDK` |
| `officialUrl` | 否 | 使用 `-AppSource Official` 或無 WinGet 套件時的官方下載連結 |
| `desc` | 是 | 一句話用途說明 |

### 2.3 編輯器延伸模組清單格式（macOS 與 Windows）

- **macOS**（[macos/catalog/editor-extensions.list](../../macos/catalog/editor-extensions.list)）：
  ```text
  extension_id | editors (all | vscode) | description
  ```
- **Windows**（[windows/catalog/editor-extensions.json](../../windows/catalog/editor-extensions.json)）：
  ```json
  { "id": "editorconfig.editorconfig", "editors": "all", "desc": "EditorConfig 跨編輯器程式碼格式規範支援" }
  ```
  當 `editors` 為 `all` 時會同時為本機已安裝的 VS Code 與 Cursor 安裝；設為 `vscode` 時僅安裝至 VS Code（例如 `ms-dotnettools.csdevkit`）。

### 2.4 角色預設清單格式（`roles.list` / `roles.json`）

角色預設將多個分類、額外軟體/Skill ID 與推薦個人化設定組合在一起；於互動模式（`setup`）下僅做初始預勾選，完整保留使用者逐項自由選擇權：

- **macOS 與 Linux**（[macos/catalog/roles.list](../../macos/catalog/roles.list)、[linux/catalog/roles.list](../../linux/catalog/roles.list)）：
  ```text
  role_id | title | profiles | extra_ids | personalize_keys | description
  ```
- **Windows**（[windows/catalog/roles.json](../../windows/catalog/roles.json)）：
  ```json
  { "id": "fullstack", "title": "Full-Stack Developer", "profiles": ["base", "dotnet", "ai", "dev"], "extraIds": ["ambitious-ai"], "personalize": ["all"], "desc": "..." }
  ```

---

## 3. 非破壞性設定目錄規範

GENESIS 絕不覆寫使用者既有的 dotfiles。基礎範本採用 `noclobber` 僅於檔案不存在時建立，所有進階增強設定皆獨立存放於 `~/.config/genesis/` 下，並透過 `include.path` 或模組化載入區段按需掛載：

```text
~/
├── .gitconfig                     # 僅缺失時建立；透過 [include] 掛載託管設定檔
├── .gitconfig.local               # 本機 Git 身分與私有設定（不納入版本控制）
├── .gitignore_global              # 僅缺失時建立
├── .zshrc / .bashrc / .tmux.conf  # 僅缺失時建立；結尾附加冪等的模組化載入區段
├── .zshrc.local                   # macOS 本機私有 Zsh 設定（不納入版本控制）
└── .config/genesis/
    ├── git-aliases.inc            # 透過 git config include.path 載入的別名集
    ├── git-workflow.inc           # 透過 git config include.path 載入的分支與 Rebase 規範
    ├── git-bc.inc                 # Beyond Compare 差異比對與合併設定（macOS & Windows）
    ├── bash.d/*.sh                # 模組化 Bash 增強片段（Linux）
    ├── zsh.d/*.zsh                # 模組化 Zsh 增強片段（macOS & Linux）
    └── pwsh.d/*.ps1               # 模組化 PowerShell 增強片段（Windows）
```

日後升級並重新執行 `apply` 或 `setup` 時，GENESIS 只會平滑更新 `~/.config/genesis/` 內受託管的模組檔，您的個人主設定檔始終維持原狀。

---

## 4. 程式碼分層架構

`linux/`、`macos/` 與 `windows/` 三端實作皆遵循一致的整潔架構（Clean Architecture）單向相依原則：

1. **領域層（Domain — `lib/domain/` · `Domain.ps1` / `Registry.ps1`）**：負責軟體清單解析、分組/ID 篩選，以及安裝器、偵測器與設定目標的策略註冊表。
2. **使用案例層（Use Cases — `lib/usecases/` · `UseCases.ps1`）**：編排 `plan`、`apply`/`install`、`check` 及三階段互動式精靈流程，不直接耦合作業系統指令或終端機 UI。
3. **介面卡層（Adapters — `lib/adapters/` · `Adapters.ps1` / `Personalization.ps1`）**：封裝各平台套件管理員（`apt`、`brew`、`winget`、`gh-release`、`dotnet-tool`）、`noclobber` 設定檔與 `~/.config/genesis/` 個人化策略。
4. **介面與展示層（UI & Presenter — `shared/` · `lib/ui/` · `ConsoleUI.ps1`）**：提供純鍵盤操作的互動式勾選介面、即時安裝狀態看板與結構化命令列輸出。
