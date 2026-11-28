# Windows 使用指南

[← 返回總覽](./README.md) · [文檔導覽](../README.md) | [English](../../windows/README.md) | [简体中文](../zh-CN/windows.md) | **繁體中文**

面向 **Windows 10 / 11** 開發工作站的原生 PowerShell 初始化與環境復原工具，整合 `winget`、`.NET` 全域工具、官方安裝檔備援，以及模組化的 PowerShell、Git 與檔案總管開發者偏好設定。

---

## 1. 前置準備

1. 確認終端機可執行 `winget --version`（若缺失，請參照 [Microsoft WinGet 指南](https://learn.microsoft.com/windows/package-manager/winget/) 更新 **應用程式安裝程式 / App Installer**）。首次使用如需同意來源條款，請先執行一次 `winget list --source winget`。
2. 開啟 **Windows PowerShell 5.1** 或 **PowerShell 7+**。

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

若已於本機複製儲存庫，可在儲存庫根目錄直接執行：

```powershell
.\windows\Setup.ps1 -Action Setup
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

互動精靈分三階段引導完成裝機：
1. **自動安裝軟體**：顯示內建分組（`base`、`dotnet`、`ai`、`dev`、`personal`）及本機已安裝版本號；使用 `↑`/`↓` 移動、`Space` 單選、`g` 整組切換、`a` 全選、`Enter` 開始安裝，並於即時看板更新進度。
2. **官方下載備援**：針對尚未安裝的應用程式，可按需勾選啟動官方安裝檔或開啟官方下載頁。
3. **工具設定與系統個人化**：按需啟用 PowerShell Profile、`PSReadLine` 預測補全與歷史隱私過濾、Git 別名與工作流程、`.NET` 環境與開發憑證、VS Code / Cursor 延伸模組及 Windows 開發者系統偏好。本機既有設定檔一律保留不覆寫。

---

## 3. 命令列參數參考

透過 `install.ps1` 安裝後可於任意終端機直接呼叫 `genesis`（複製儲存庫本機執行則使用 `.\windows\Setup.ps1`）：

```powershell
# 啟動互動式精靈
genesis -Action Setup

# 唯讀預覽缺失軟體與個人化項目狀態
.\windows\Setup.ps1 -Action Plan -Profile DotNet,AI,Dev -Personalize all

# 按分組或軟體 ID 安裝
.\windows\Setup.ps1 -Action Install -Profile DotNet,Dev
.\windows\Setup.ps1 -Action Install -Only dotnet-sdk,dotnet-ef,node,pnpm -ConfigureShell

# 指定執行個人化設定項
.\windows\Setup.ps1 -Action Install -Only git -Personalize git_aliases,git_workflow,git_bc,gitignore_global,ps_readline

# 裝機驗收檢查
.\windows\Setup.ps1 -Action Check -Profile DotNet,Dev -ConfigureShell
```

| 參數 | 說明 |
| :--- | :--- |
| `-Action <Setup\|Plan\|Install\|Check>` | 選擇互動精靈（`Setup`）或命令列模式（預設 `Plan`） |
| `-Profile <分組,...>` | 疊加軟體分組（預設始終自動包含 `base`） |
| `-Only <id,...>` | 僅處理指定的軟體 ID |
| `-Personalize <key,...\|all>` | 執行指定的非破壞性設定項或 `all` |
| `-AppSource <Winget\|Official>` | 優先使用 `Winget`（預設）或官方下載連結（`Official`） |
| `-ConfigureShell` | 同時檢查/補齊當前 PowerShell 宿主對應的 `$PROFILE.CurrentUserAllHosts` |

---

## 4. 軟體分組與個人化設定項

### 內建軟體分組

| 分組 | 代表軟體 |
| :--- | :--- |
| `base` | `Git`、`ripgrep` |
| `dotnet` | `.NET SDK`、`Visual Studio Professional`、`ILSpy`、`dotnet-ef`、`dotnet-outdated`、`dotnet-counters`、`dotnet-trace`、`dotnet-dump` |
| `ai` | `GitHub Copilot CLI`、`Cursor`、`Cursor CLI`、`DeepSeek Harness`、`Bionic` |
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
