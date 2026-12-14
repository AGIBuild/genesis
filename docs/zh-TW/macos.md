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
# 方式一：未複製新機零 Git 一鍵安裝並啟動（下載並校驗 GitHub Release）
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh

# 方式二：複製儲存庫根目錄本機啟動（免下載 Release；支援傳入角色預設並保留互動自由選擇權）
./install.sh
./install.sh --profile fullstack
```

互動精靈分角色預選與三階段引導裝機：
0. **角色預設選擇（Role Preset）**：可互動選擇 `fullstack`、`dotnet`、`frontend`、`ai-creator`、`minimal` 或 `custom`（亦可於命令列直接傳入 `--profile <角色>`），自動預勾選推薦項目，同時**完整呈現全部軟體與 AI Skills 供你自由勾選或取消**。
1. **自動安裝軟體與 AI Skills**：列出內建分類（`base`、`dotnet`、`ai`、`ai-skills`、`dev`、`personal`、`shell`），自動略過本機已安裝工具與已追蹤 Skill；使用 `↑`/`↓` 移動、`Space` 單選、`g` 整組切換、`a` 全選、`Enter` 執行，並即時顯示安裝進度看板。
2. **官方下載備援**：針對仍未安裝的桌面應用程式，可按需勾選自動下載開啟官方常青 `.dmg` 或官方下載頁。
3. **工具設定與系統個人化**：按需啟用 Git 別名與工作流程、Oh My Zsh 外掛與歷史隱私過濾、`.NET` 環境與開發憑證、VS Code / Cursor 延伸模組及 macOS 開發者系統偏好。本機既有設定檔一律保留不覆寫。

---

## 3. 命令列參數參考

```sh
# 唯讀預覽角色預設或指定分組狀態
./install.sh plan --profile fullstack --personalize all

# 依角色預設或指定軟體 / AI Skill ID 安裝（自動補齊缺失前置相依工具）
./install.sh apply --profile ai-creator
./install.sh apply --only ambitious-ai,ffmpeg-skill --packages-only

# 將本機已安裝的全域 AI Skills 一鍵升級至最新版本
./install.sh apply --only git,node --upgrade-skills --packages-only

# 裝機驗收檢查
./install.sh check --profile dotnet
```

| 參數 | 說明 |
| :--- | :--- |
| `--profile <角色或分組,...>` | 指定角色預設（`fullstack`/`dotnet`/`frontend`/`ai-creator`/`minimal`）或分類（`base`/`ai`/`ai-skills`/`dev`/`personal`/`shell`）；互動模式下作為初始預勾選項目 |
| `--only <id,...>` | 僅處理（或於互動模式下預勾選）指定的軟體 / Skill ID |
| `--personalize <key,...\|all>` | 執行（或於互動模式下預勾選）指定的非破壞性設定項或 `all` |
| `--app-source <brew\|official>` | 優先使用 Homebrew（預設 `brew`）或官方安裝檔/下載頁（`official`） |
| `--oh-my-zsh` | 疊加 `shell` 分組的快捷參數 |
| `--packages-only` | 僅處理軟體與 AI Skills，略過設定檔檢查 |
| `--upgrade-skills` | 執行 `npx skills update -g -y` 將已安裝的全域 AI Skills 升級至最新版本 |

---

## 4. 角色預設、軟體分類與個人化設定項

### 內建角色預設（[macos/catalog/roles.list](../../macos/catalog/roles.list)）

| 角色 | 面向場景 |
| :--- | :--- |
| `fullstack` | 全端研發（`.NET` + 前端 `Node.js`/`pnpm` + 容器資料庫 + AI 工作台 + 核心研發 Skills） |
| `dotnet` | `.NET` 後端與桌面研發（`.NET` 全家桶 + `VS Code` / `OrbStack` / `DBeaver` / `Bruno` / `Beyond Compare` + 架構 Skills） |
| `frontend` | 現代前端研發（`mise`、`Node.js`、`pnpm`、`VS Code`、`Chrome`、`modern-web-guidance`、`ambitious-ai`、`find-skills`） |
| `ai-creator` | AI 智慧體與多模態創作者（AI 程式設計工作台全家桶 + `FFmpeg`/`yt-dlp` + **全部 19 個全域 `ai-skills`**） |
| `minimal` | 極簡命令列基礎環境（`chezmoi`、`git`、`ripgrep`、`gh`、`jq`、`fzf`、`fd`、`bat`） |

### 內建軟體與 AI Skills 分類

| 分類 | 代表項目 |
| :--- | :--- |
| `base` | `chezmoi`、`git`、`ripgrep` |
| `dotnet` | `.NET SDK`、`ILSpy`、`dotnet-ef`、`dotnet-outdated`、`dotnet-counters`、`dotnet-trace`、`dotnet-dump` |
| `ai` | `GitHub Copilot CLI`、`Cursor`、`Cursor CLI`、`DeepSeek Harness`、`Bionic` |
| `ai-skills` | `ambitious-ai`、`archify`、`book-to-skill`、`dotnet-skills`、`drawio-skill`、`explainer-video-skills`、`ffmpeg-skill`、`find-skills`、`frontend-design`、`humanizer`、`i-have-adhd`、`impeccable`、`last30days`、`modern-web-guidance`、`motion-skills`、`openmotion`、`ponytail`、`ui-ux-pro-max`、`web-animation-skills` |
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
