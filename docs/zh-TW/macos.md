# macOS 使用指南

[← 返回總覽](./README.md) · [文檔導覽](../README.md) | [English](../../macos/README.md) | [简体中文](../zh-CN/macos.md) | **繁體中文**

面向 **macOS**（Apple Silicon 與 Intel）開發工作站的互動式與命令列初始化工具，整合 Homebrew Formula / Cask、`.NET` 全域工具、常青 DMG / 官方下載頁備援，以及模組化的 Zsh、Git 與 macOS 開發者偏好設定。

---

## 1. 前置準備

全新 Mac 無需提前手動安裝相依工具：
1. 若本機尚未安裝 **Homebrew**（或 **Xcode 命令列工具**），GENESIS 會在安裝軟體前自動安裝 Homebrew（安裝過程中會自動補齊 Xcode CLT）。
2. 工具之間的相依性也會自動補齊：例如單獨勾選 `.NET` 全域工具時會自動先安裝 `.NET SDK`，單獨勾選 `Oh My Zsh` 且缺少可用 `git` 時會自動先安裝 `Git`。

---

## 2. 互動式安裝（推薦）

支援零 Git 一行指令啟動，或於複製儲存庫後直接執行：

```sh
# 方式一：零 Git 一鍵安裝並啟動（自動註冊 ~/.local/bin/genesis）
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh

# 方式二：儲存庫根目錄本機啟動
./macos/bootstrap.sh setup
```

互動精靈分三階段引導裝機：
1. **自動安裝軟體**：列出內建分組（`base`、`dotnet`、`ai`、`dev`、`personal`、`shell`），自動略過本機已安裝工具；使用 `↑`/`↓` 移動、`Space` 單選、`g` 整組切換、`a` 全選、`Enter` 執行，並即時顯示安裝進度看板。
2. **官方下載備援**：針對仍未安裝的桌面應用程式，可按需勾選自動下載開啟官方常青 `.dmg` 或官方下載頁。
3. **工具設定與系統個人化**：按需啟用 Git 別名與工作流程、Oh My Zsh 外掛與歷史隱私過濾、`.NET` 環境與開發憑證、VS Code / Cursor 延伸模組及 macOS 開發者系統偏好。本機既有設定檔一律保留不覆寫。

---

## 3. 命令列參數參考

```sh
# 唯讀預覽缺失軟體與個人化項目狀態
./macos/bootstrap.sh plan --profile dotnet --profile ai --profile dev --personalize all

# 按分組或指定軟體 ID 安裝
./macos/bootstrap.sh apply --profile dotnet --profile dev
./macos/bootstrap.sh apply --only dotnet-sdk,dotnet-ef,node,pnpm --packages-only

# 指定執行個人化設定項
./macos/bootstrap.sh apply --only git --personalize git_aliases,git_workflow,git_bc,gitignore_global,omz_plugins

# 裝機驗收檢查
./macos/bootstrap.sh check --profile dotnet --profile dev
```

| 參數 | 說明 |
| :--- | :--- |
| `--profile <分組>` | 疊加軟體分組（可重複傳入；預設始終包含 `base`） |
| `--only <id,...>` | 僅處理指定的軟體 ID（逗號分隔） |
| `--personalize <key,...\|all>` | 執行指定的非破壞性設定項或 `all` |
| `--app-source <brew\|official>` | 優先使用 Homebrew（預設 `brew`）或官方安裝檔/下載頁（`official`） |
| `--oh-my-zsh` | 疊加 `shell` 分組的快捷參數 |
| `--packages-only` | 僅處理軟體套件，略過設定檔檢查 |

---

## 4. 軟體分組與個人化設定項

### 內建軟體分組

| 分組 | 代表軟體 |
| :--- | :--- |
| `base` | `chezmoi`、`git`、`ripgrep` |
| `dotnet` | `.NET SDK`、`ILSpy`、`dotnet-ef`、`dotnet-outdated`、`dotnet-counters`、`dotnet-trace`、`dotnet-dump` |
| `ai` | `GitHub Copilot CLI`、`Cursor`、`Cursor CLI`、`DeepSeek Harness`、`Bionic` |
| `dev` | `mise`、`Node.js`、`pnpm`、`VS Code`、`OrbStack`、`DBeaver`、`Bruno`、`gh`、`iTerm2`、`JetBrainsMono Nerd Font`、`Beyond Compare`、`FFmpeg`、`yt-dlp`、`jq`、`fzf`、`fd`、`bat` |
| `personal` | `1Password`、`Rectangle`、`Google Chrome`、`網易雲音樂` |
| `shell` | `Oh My Zsh` |

### 非破壞性個人化設定項

| 設定 Key | 所屬分組 | 作用說明 |
| :--- | :--- | :--- |
| `zshrc` | `dotfiles` | 缺失時建立 `~/.zshrc` 基礎範本（自動載入 `~/.zshrc.local`） |
| `gitconfig` | `dotfiles` | 缺失時建立 `~/.gitconfig` 基礎範本（自動引入 `~/.gitconfig.local`） |
| `gitignore_global` | `dotfiles` | 設定 `~/.gitignore_global`（全域忽略 `.DS_Store`、IDE 快取與本機環境檔） |
| `git_identity` | `git` | 引導寫入 `~/.gitconfig.local` 本機提交身分（`user.name` / `user.email`） |
| `git_aliases` | `git` | 透過 `include.path` 設定 Pro Git 經典別名（`co`/`br`/`ci`/`st`/`lg`/`undo` 等） |
| `git_workflow` | `git` | 設定預設 `main` 分支、`pull.rebase`、`rebase.autoStash` 與 `push.autoSetupRemote` |
| `git_bc` | `git` | 將 Beyond Compare 設為 Git 預設圖形化 Diff / Merge 工具 |
| `omz_plugins` | `shell & runtime` | 安裝並啟用 `zsh-autosuggestions` 與 `zsh-syntax-highlighting` |
| `zsh_history` | `shell & runtime` | 50,000 筆跨工作階段去重歷史 + 空白字元開頭敏感指令不留痕 |
| `zsh_fzf_aliases` | `shell & runtime` | 整合 `Ctrl+R`/`Ctrl+T` 模糊搜尋（`fd` + `bat` 預覽）與快速導覽別名 |
| `dotnet_env` | `shell & runtime` | 預設關閉 `.NET` CLI 遙測與啟動橫幅，自動將 `~/.dotnet/tools` 加入 `PATH` |
| `dotnet_dev_certs` | `shell & runtime` | 產生並信任本機 ASP.NET Core HTTPS 開發憑證 |
| `mise_pnpm` | `shell & runtime` | 在 Zsh 中自動啟用 `mise` 並設定 `pn` / `pnx` 快捷別名 |
| `editor_exts` | `editor & system` | 依 [editor-extensions.list](../../macos/catalog/editor-extensions.list) 為 VS Code / Cursor 補齊核心延伸模組 |
| `macos_defaults` | `editor & system` | Finder 顯示副檔名/路徑列/狀態列、禁止外接磁碟產生 `.DS_Store`、加快鍵盤重複輸入速率 |

---

## 5. 自訂清單與本機私有設定

編輯 [macos/catalog/software.list](../../macos/catalog/software.list)（8 欄直線分隔，請勿寫死特定版本號）：

```text
id | 顯示名稱 | 分組 | 自動安裝源 | 已安裝偵測規則 | 官方常青安裝檔 | 官方下載頁 | 一句話用途說明
```

範例：
- **命令列工具**：`jq | jq | dev | brew:jq | formula:jq | - | - | 命令列 JSON 解析與格式化工具`
- **桌面應用**：`chrome | Google Chrome | personal | cask:google-chrome | app:Google Chrome.app | https://dl.google.com/chrome/mac/universal/stable/GGRO/googlechrome.dmg | https://www.google.com/chrome/ | 主力網頁瀏覽器`
- **`.NET` 全域工具**：`dotnet-ef | dotnet-ef | dotnet | dotnet-tool:dotnet-ef | dotnet-tool:dotnet-ef | - | - | EF Core 資料庫移轉工具`

本機私有環境變數與金鑰請寫入 `~/.zshrc.local` 與 `~/.gitconfig.local`（不會納入 Git 追蹤）。更多格式細節請見 [清單與架構參考](./customization.md)。
