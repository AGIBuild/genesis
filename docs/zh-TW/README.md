# GENESIS

[English](../../README.md) | [简体中文](../zh-CN/README.md) | **繁體中文**

面向 **macOS**、**Windows** 與 **Linux（Ubuntu / Debian 開發板與伺服器）** 的冪等、非破壞性新機初始化與開發環境復原工具。支援透過互動式終端機精靈按需勾選，或使用無頭（Headless）命令列一鍵自動化完成佈建。

---

## 專案簡介

每次更換電腦、重灌系統或燒錄新開發板，往往需要花費大量時間尋找安裝檔並手動還原 Git、Shell、執行階段與系統偏好設定。**GENESIS** 將整套裝機流程收斂為可重複執行的宣告式管線：

- **增量偵測，僅裝缺失項**：自動掃描本機已安裝軟體與版本號，智慧略過既有工具，可隨時重複執行。
- **多通道安裝備援**：支援原生套件管理員（`brew` / `winget` / `apt`）、自動識別 `arm64`/`amd64`/`armhf` 的 GitHub Releases 預編譯執行檔、`.NET` 全域工具、全域 AI Agent Skills（`npx skills`）及常青官方安裝檔引導。
- **根目錄雙模統一入口**：於儲存庫根目錄直接執行 `./install.sh`（macOS/Linux）或 `.\install.ps1`（Windows）——**本機 Clone 執行時自動略過 Release 下載、直接呼叫本儲存庫腳本**；未複製的新機則自動下載並完成 SHA-256 校驗後啟動。
- **角色化預設 + 互動自由選擇權**：內建全端、`.NET`、前端、AI 創作者、極簡與單板電腦等角色預設；即使透過 `--profile <角色>` 啟動互動模式，亦僅做初始預勾選，使用者仍可於完整選單中自由增刪每一項目。
- **多語系互動式介面（`English` / `简体中文` / `繁體中文`）**：預設自動符合系統語系（非 UTF-8 / 序列埠終端機自動安全降級為英文），支援 `--lang <en|zh-CN|zh-TW>`（Windows 為 `-Lang`）或 `GENESIS_LANG` 指定語系；於任意互動畫面按 **`l`** 即可原地即時切換語言且保留目前勾選狀態，偏好自動保存至 `~/.config/genesis/lang`。
- **模組化非破壞性設定**：透過 `~/.config/genesis/` 模組化載入機制與 `noclobber` 原子建立策略，一鍵補齊 Git 別名與 Rebase 工作流程、Bash / Zsh / PowerShell 歷史隱私保護與模糊搜尋、`bat`/`fd` 指令對應、`zram`/`mDNS` 開發板最佳化及編輯器延伸模組——**本機既有設定檔一律原樣保留，絕不覆寫**。

## 支援平台總覽

| 平台 | 適用環境 | 安裝通道 | 統一根入口 | 詳細文檔 |
| :--- | :--- | :--- | :--- | :--- |
| **Linux** | Ubuntu 與 Debian（Raspberry Pi、DragonBoard 410c、伺服器） | `apt`、GitHub Releases、`git`、`.deb` | `./install.sh` | [Linux 與開發板指南](./linux.md) |
| **macOS** | Apple Silicon 與 Intel Mac | Homebrew Formula / Cask、`dotnet tool`、`npx skills`、DMG | `./install.sh` | [macOS 使用指南](./macos.md) |
| **Windows** | Windows 10 / 11（PowerShell 5.1 與 7+） | `winget`、`dotnet tool`、`npx skills`、官方下載頁 | `.\install.ps1` | [Windows 使用指南](./windows.md) |

---

## 快速開始

### Linux（Raspberry Pi Ubuntu / DragonBoard 410c Debian）

```sh
# 方式一：未複製新機零 Git 一鍵啟動（下載並校驗 GitHub Release）
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh

# 方式二：複製儲存庫後根目錄直接執行（免下載 Release，直接使用本機腳本）
./install.sh --profile sbc

# 無頭開發板 / cloud-init 全自動佈建（支援 --mirror tuna|ustc|aliyun）
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh -s -- apply --profile sbc --personalize all --yes
```

> 詳見 [Linux 與開發板指南](./linux.md)（包含 `cloud-init` 燒錄自動佈建、鏡像站加速與 `.deb` 離線部署）。

### macOS

```sh
# 方式一：未複製新機零 Git 一鍵安裝並啟動
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh

# 方式二：複製儲存庫後於根目錄執行（免下載 Release；預勾選角色並保留互動自由選擇權）
./install.sh
./install.sh --profile fullstack
```

> 缺失的 Homebrew、`.NET SDK`、`Node.js` 與 `Git` 前置相依工具皆會自動按需補齊。詳見 [macOS 使用指南](./macos.md)。

### Windows

```powershell
# 方式一：未複製新機零 Git 一鍵安裝並啟動（互動式精靈）
irm https://raw.githubusercontent.com/AGIBuild/genesis/main/install.ps1 | iex

# 方式二：複製儲存庫後於根目錄執行（免下載 Release；預勾選角色並保留互動自由選擇權）
.\install.ps1
.\install.ps1 -Profile FullStack
```

> 需使用 Windows PowerShell 5.1 或 PowerShell 7+（缺失 `winget` 時會自動註冊安裝）。詳見 [Windows 使用指南](./windows.md)。

---

## 互動精靈快捷鍵

執行 `setup` / `-Action Setup` 時，終端機精靈會分階段引導完成「自動安裝軟體 → 官方安裝檔備援 → 工具與系統個人化設定」：

| 按鍵 | 作用 |
| :--- | :--- |
| `↑` / `↓`（或 `k` / `j`） | 上下移動游標 |
| `Space`（空白鍵） | 勾選 / 取消當前項目 |
| `g` | 勾選 / 取消當前分組內的全部待裝項目 |
| `a` | 全選 / 取消全選所有待裝項目 |
| `Enter` | 確認並執行當前階段（未勾選任何項目時自動略過本階段） |
| `q` / `Esc` | 隨時安全退出 |

---

## 命令列自動化工作流程（`plan` → `apply` → `check`）

除互動式精靈外，各平台均提供一致的「唯讀預覽 → 指定安裝 → 狀態驗收」生命週期指令：

```sh
# Linux (Ubuntu / Debian SBC)
./install.sh plan --profile iot-edge --personalize all
./install.sh apply --profile sbc --mirror tuna --personalize all --yes
./install.sh check --profile sbc

# macOS
./install.sh plan --profile fullstack
./install.sh apply --only git,dotnet-sdk,cursor,ambitious-ai --upgrade-skills
./install.sh check --profile dotnet
```

```powershell
# Windows
.\install.ps1 -Action Plan -Profile FullStack
.\install.ps1 -Action Install -Only git,dotnet-sdk,cursor,ambitious-ai -UpgradeSkills
.\install.ps1 -Action Check -Profile DotNet
```

---

## 文檔目錄與軟體清單

| 文檔 | 內容簡介 |
| :--- | :--- |
| [中英雙語文檔導覽](../README.md) | **English**、**简体中文**、**繁體中文** 完整文檔索引 |
| [Linux 與開發板指南](./linux.md) | 零 Git 啟動、`cloud-init`、Raspberry Pi / DragonBoard 410c 硬體選型與系統最佳化 |
| [macOS 使用指南](./macos.md) | Homebrew / Cask / `.NET` / AI Skills 安裝流程、角色預設、Zsh 模組及 macOS 開發者偏好設定 |
| [Windows 使用指南](./windows.md) | WinGet / `.NET` / AI Skills 自動化、角色預設、PowerShell 增強與 Windows 開發者系統設定 |
| [清單與架構參考](./customization.md) | 宣告式軟體與角色清單格式（`software.list` / `roles.list` / `software.json` / `roles.json`）、`~/.config/genesis/` 目錄規範與分層架構 |

### 宣告式軟體與角色清單

增刪軟體、全域 AI Skills 或角色預設無需修改腳本程式碼，直接編輯對應平台的清單檔案即可：

- **Linux**：[linux/catalog/software.list](../../linux/catalog/software.list) · [linux/catalog/roles.list](../../linux/catalog/roles.list)
- **macOS**：[macos/catalog/software.list](../../macos/catalog/software.list) · [macos/catalog/roles.list](../../macos/catalog/roles.list) · [macos/catalog/editor-extensions.list](../../macos/catalog/editor-extensions.list)
- **Windows**：[windows/catalog/software.json](../../windows/catalog/software.json) · [windows/catalog/roles.json](../../windows/catalog/roles.json) · [windows/catalog/editor-extensions.json](../../windows/catalog/editor-extensions.json)
