# Windows 使用指南

[← 返回總覽](./README.md) · [文檔導覽](../README.md) | [English](../../windows/README.md) | [简体中文](../zh-CN/windows.md) | **繁體中文**

面向 **Windows 10 / 11** 開發工作站的原生 PowerShell 初始化與環境復原工具，整合 `winget`、`.NET` 全域工具、官方安裝檔備援，以及模組化的 PowerShell、Git 與檔案總管開發者偏好設定。

---

## 1. 前置準備

1. 開啟 **Windows PowerShell 5.1** 或 **PowerShell 7+**。
2. 若本機尚未安裝 **WinGet**（應用程式安裝程式 / App Installer），GENESIS 會在安裝軟體前自動註冊或從微軟官方安裝最新版 WinGet。
3. 工具之間的相依性也會自動補齊：例如單獨勾選 `.NET` 全域工具時會自動先安裝 `.NET SDK`，目錄中所有軟體（包含 `Cursor CLI` 與 `網易雲音樂`）均支援自動下載安裝最新版本，無需手動開啟瀏覽器。

---

## 2. 快速開始（零 Git 一鍵安裝與互動精靈）

### 2.1 零 Git 一鍵啟動（推薦）

新機無需預裝 Git 或手動下載儲存庫：

```powershell
# 互動式裝機精靈
irm https://raw.githubusercontent.com/AGIBuild/genesis/main/install.ps1 | iex
```

> `install.ps1` 會自動下載 `genesis-windows.zip` 並依 `SHA256SUMS` 驗證，解壓縮至 `%LOCALAPPDATA%\genesis\app`，於 `%LOCALAPPDATA%\genesis\bin` 建立 `genesis.ps1` / `genesis.cmd` 指令並加入使用者 `PATH`，隨後直接啟動互動精靈。

### 2.2 參數化無頭一鍵佈建

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/AGIBuild/genesis/main/install.ps1))) -Action Install -Profile DotNet,Dev -Personalize all -ConfigureShell
```

### 2.3 GitHub 代理加速

```powershell
$env:GENESIS_GH_PROXY = 'https://ghfast.top'
irm https://ghfast.top/https://raw.githubusercontent.com/AGIBuild/genesis/main/install.ps1 | iex
```

### 2.4 複製儲存庫後於本機執行

若已於本機複製儲存庫，直接於儲存庫根目錄執行 `.\install.ps1` 即可（自動識別本機儲存庫，略過下載 `genesis-windows.zip`，直接呼叫本機腳本）：

```powershell
# 啟動帶角色預設選擇的互動式精靈
.\install.ps1

# 指定角色預勾選進入互動模式（仍可於完整清單中自由增刪每一項目）
.\install.ps1 -Profile FullStack
```

### 2.5 安裝腳本環境變數

| 變數名稱 | 預設值 | 說明 |
| :--- | :--- | :--- |
| `GENESIS_VERSION` | `latest` | 指定安裝的 Release 標籤（例如 `v1.0.0`） |
| `GENESIS_GH_PROXY` | *（空）* | GitHub Release 下載加速代理網址前綴 |
| `GENESIS_INSTALL_DIR` | `%LOCALAPPDATA%\genesis\app` | 執行階段腳本與軟體清單的安裝目錄 |
| `GENESIS_BIN_DIR` | `%LOCALAPPDATA%\genesis\bin` | `genesis.ps1` 與 `genesis.cmd` 入口腳本所在目錄 |
| `GENESIS_SKIP_RUN` | `0` | 設為 `1` 時僅完成安裝，不立即啟動精靈 |
| `GENESIS_NO_MODIFY_PATH` | `0` | 設為 `1` 時不自動寫入使用者環境變數 `PATH` |

互動精靈分角色預選與三階段引導完成裝機：
0. **角色預設選擇（Role Preset）**：選擇 `fullstack`、`dotnet`、`frontend`、`ai-creator`、`minimal` 或 `custom`（或命令列傳入 `-Profile`），自動預勾選推薦項目並保留完全的手動調整權。
1. **自動安裝軟體與 AI Skills**：顯示內建分類（`base`、`dotnet`、`ai`、`ai-skills`、`dev`、`personal`）及本機已安裝版本/追蹤狀態；使用 `↑`/`↓` 移動、`Space` 單選、`g` 整組切換、`a` 全選、`Enter` 開始安裝。
2. **官方下載備援**：針對尚未安裝的應用程式，可按需勾選啟動官方安裝檔或開啟官方下載頁。
3. **工具設定與系統個人化**：按需啟用 PowerShell Profile、`PSReadLine` 預測補全與歷史隱私過濾、Git 別名與工作流程、`.NET` 環境與開發憑證、VS Code / Cursor 延伸模組及 Windows 開發者系統偏好。本機既有設定檔一律保留不覆寫。

---

## 3. 命令列參數參考

於儲存庫根目錄統一呼叫 `.\install.ps1`（安裝後亦可於任意終端機直接呼叫 `genesis`）：

```powershell
# 啟動互動式精靈（支援傳入角色做初始預勾選）
.\install.ps1
.\install.ps1 -Profile FullStack

# 唯讀預覽缺失軟體、AI Skills 與個人化項目狀態
.\install.ps1 -Action Plan -Profile FullStack -Personalize all

# 依角色/分類或指定軟體 & AI Skill ID 安裝
.\install.ps1 -Action Install -Profile ai-creator
.\install.ps1 -Action Install -Only ambitious-ai,ffmpeg-skill -UpgradeSkills

# 裝機驗收檢查
.\install.ps1 -Action Check -Profile DotNet -ConfigureShell
```

| 參數 | 說明 |
| :--- | :--- |
| `-Action <Setup\|Plan\|Install\|Check>` | 選擇互動精靈（`Setup`）或命令列模式 |
| `-Profile <角色或分類,...>` | 指定角色預設（`fullstack`/`dotnet`/`frontend`/`ai-creator`/`minimal`）或分類（`base`/`dotnet`/`ai`/`ai-skills`/`dev`/`personal`）；`Setup` 模式下作為初始預勾選 |
| `-Only <id,...>` | 僅處理（或於 `Setup` 模式下預勾選）指定的軟體 / Skill ID |
| `-Personalize <key,...\|all>` | 執行（或於 `Setup` 模式下預勾選）指定的非破壞性設定項或 `all` |
| `-AppSource <Winget\|Official>` | 優先使用 `Winget`（預設）或官方下載連結（`Official`） |
| `-ConfigureShell` | 同時檢查/補齊當前 PowerShell 宿主對應的 `$PROFILE.CurrentUserAllHosts` |
| `-UpgradeSkills` | 執行 `npx skills update -g -y` 將本機已追蹤的全域 AI Skills 升級至最新版本 |

---

## 4. 角色預設、軟體分類與個人化設定項

### 內建角色預設（[windows/catalog/roles.json](../../windows/catalog/roles.json)）

| 角色 | 面向場景 |
| :--- | :--- |
| `fullstack` | 全端研發（`.NET` + 前端 `Node.js`/`pnpm` + 資料庫/API + AI 程式設計智慧體 + 核心研發 Skills） |
| `dotnet` | `.NET` 後端與桌面研發（`.NET SDK`、`Visual Studio Professional`、`ILSpy`、全域工具、比對除錯與架構 Skills） |
| `frontend` | 現代前端研發（`Node.js`、`pnpm`、`VS Code`、`Chrome`、`modern-web-guidance`、`ambitious-ai`、`find-skills`） |
| `ai-creator` | AI 智慧體與多模態創作者（AI 工作台全家桶 + `FFmpeg`/`yt-dlp` + **全部 19 個全域 `ai-skills`**） |
| `minimal` | 極簡命令列基礎環境（`Git`、`ripgrep`、`gh`、`PowerShell`、`jq`、`fzf`、`fd`、`bat`） |

### 內建軟體與 AI Skills 分類

| 分類 | 代表項目 |
| :--- | :--- |
| `base` | `Git`、`ripgrep` |
| `dotnet` | `.NET SDK`、`Visual Studio Professional`、`ILSpy`、`dotnet-ef`、`dotnet-outdated`、`dotnet-counters`、`dotnet-trace`、`dotnet-dump` |
| `ai` | `GitHub Copilot CLI`、`Cursor`、`Cursor CLI`、`DeepSeek Harness`、`Bionic` |
| `ai-skills` | `ambitious-ai`、`archify`、`book-to-skill`、`dotnet-skills`、`drawio-skill`、`explainer-video-skills`、`ffmpeg-skill`、`find-skills`、`frontend-design`、`humanizer`、`i-have-adhd`、`impeccable`、`last30days`、`modern-web-guidance`、`motion-skills`、`openmotion`、`ponytail`、`ui-ux-pro-max`、`web-animation-skills` |
| `dev` | `Node.js`、`pnpm`、`VS Code`、`DBeaver`、`Bruno`、`gh`、`Windows Terminal`、`JetBrainsMono Nerd Font`、`PowerShell`、`Beyond Compare`、`FFmpeg`、`yt-dlp`、`jq`、`fzf`、`fd`、`bat` |
| `personal` | `1Password`、`Microsoft PowerToys`、`Google Chrome`、`網易雲音樂` |

### 非破壞性個人化設定項

| 設定 Key | 所屬分組 | 作用說明 |
| :--- | :--- | :--- |
| `profile` | `dotfiles` | 缺失時建立 `$PROFILE.CurrentUserAllHosts`（自動載入 `Profile.local.ps1` 與 `~/.dotnet/tools`） |
| `gitignore_global` | `dotfiles` | 設定 `~/.gitignore_global`（全域忽略 `Thumbs.db`、`.DS_Store`、`.vs`/`.idea` 與 `.env`） |
| `git_identity` | `git` | 引導寫入 `~/.gitconfig.local` 本機提交身分（`user.name` / `user.email`） |
| `git_aliases` | `git` | 透過 `include.path` 設定 Pro Git 經典別名（`co`/`br`/`ci`/`st`/`lg`/`undo` 等） |
| `git_workflow` | `git` | 設定預設 `main` 分支、`pull.rebase`、`rebase.autoStash` 與 `push.autoSetupRemote` |
| `git_bc` | `git` | 自動偵測 `BComp.exe` 並將 Beyond Compare 設為 Git 預設 Diff / Merge 工具 |
| `ps_readline` | `shell & runtime` | 啟用 `HistoryAndPlugin` 預測補全、上下方向鍵前綴搜尋與 `Tab` 選單補全 |
| `ps_history` | `shell & runtime` | 50,000 筆去重歷史紀錄 + 空白字元開頭的敏感指令自動不記入歷史 |
| `ps_fzf_aliases` | `shell & runtime` | 設定 `fzf` 的 `fd` + `bat` 語法醒目預覽及 `ll`/`la`/`..`/`...` 快捷函式 |
| `dotnet_env` | `shell & runtime` | 預設關閉 `.NET` CLI 遙測與啟動橫幅，自動將 `~/.dotnet/tools` 加入 `PATH` |
| `dotnet_dev_certs` | `shell & runtime` | 產生並信任本機 ASP.NET Core HTTPS 開發憑證 |
| `pnpm_shortcuts` | `shell & runtime` | 設定 `pn` 與 `pnx` PowerShell 快捷函式 |
| `editor_exts` | `editor & system` | 依 [editor-extensions.json](../../windows/catalog/editor-extensions.json) 為 VS Code / Cursor 安裝核心延伸模組 |
| `windows_dev_prefs` | `editor & system` | 檔案總管顯示副檔名與隱藏檔、啟用長路徑支援（>260 字元）及開發人員模式引導 |

---

## 5. 自訂清單與本機私有設定

編輯 [windows/catalog/software.json](../../windows/catalog/software.json) 新增或調整軟體項目（請勿寫死特定版本號；依主版本拆分的 WinGet 套件可使用 `.*` 萬用字元自動解析最新穩定主版本）：

```json
{
  "id": "firefox",
  "name": "Mozilla Firefox",
  "profile": "personal",
  "winget": "Mozilla.Firefox",
  "detectName": "Mozilla Firefox",
  "officialUrl": "https://www.mozilla.org/firefox/new/",
  "desc": "現代網頁瀏覽器"
}
```

本機私有設定可寫入 PowerShell Profile 同目錄下的 `Profile.local.ps1` 與 `~/.gitconfig.local`，不會進入儲存庫。完整清單欄位規範請參閱 [清單與架構參考](./customization.md)。
