# GENESIS

[English](../../README.md) | [简体中文](../zh-CN/README.md) | **繁體中文**

面向 **macOS**、**Windows** 與 **Linux（Ubuntu / Debian 開發板與伺服器）** 的冪等、非破壞性新機初始化與開發環境復原工具。支援透過互動式終端機精靈按需勾選，或使用無頭（Headless）命令列一鍵自動化完成佈建。

---

## 專案簡介

每次更換電腦、重灌系統或燒錄新開發板，往往需要花費大量時間尋找安裝檔並手動還原 Git、Shell、執行階段與系統偏好設定。**GENESIS** 將整套裝機流程收斂為可重複執行的宣告式管線：

- **增量偵測，僅裝缺失項**：自動掃描本機已安裝軟體與版本號，智慧略過既有工具，可隨時重複執行。
- **多通道安裝備援**：支援原生套件管理員（`brew` / `winget` / `apt`）、自動識別 `arm64`/`amd64`/`armhf` 的 GitHub Releases 預編譯執行檔、`.NET` 全域工具及常青官方安裝檔引導。
- **新機零 Git 一鍵啟動**：內建嚴格相容 POSIX `sh` 的 Linux/macOS 引導腳本 `install.sh`、Windows PowerShell 引導腳本 `install.ps1`（皆含 SHA-256 校驗）與 `.deb` 套件，新電腦或剛燒錄好映像檔的開發板無需預裝 Git 即可一行指令啟動。
- **模組化非破壞性設定**：透過 `~/.config/genesis/` 模組化載入機制與 `noclobber` 原子建立策略，一鍵補齊 Git 別名與 Rebase 工作流程、Bash / Zsh / PowerShell 歷史隱私保護與模糊搜尋、`bat`/`fd` 指令對應、`zram`/`mDNS` 開發板最佳化及編輯器延伸模組——**本機既有設定檔一律原樣保留，絕不覆寫**。

## 支援平台總覽

| 平台 | 適用環境 | 安裝通道 | 啟動入口 | 詳細文檔 |
| :--- | :--- | :--- | :--- | :--- |
| **Linux** | Ubuntu 與 Debian（Raspberry Pi、DragonBoard 410c、伺服器） | `apt`、GitHub Releases、`git`、`.deb` | `install.sh` / `linux/bootstrap.sh` | [Linux 與開發板指南](./linux.md) |
| **macOS** | Apple Silicon 與 Intel Mac | Homebrew Formula / Cask、`dotnet tool`、DMG | `install.sh` / `macos/bootstrap.sh` | [macOS 使用指南](./macos.md) |
| **Windows** | Windows 10 / 11（PowerShell 5.1 與 7+） | `winget`、`dotnet tool`、官方下載頁 | `install.ps1` / `windows\Setup.ps1` | [Windows 使用指南](./windows.md) |

---

## 快速開始

### Linux（Raspberry Pi Ubuntu / DragonBoard 410c Debian）— 零 Git 一鍵啟動

```sh
# 互動式裝機精靈
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh

# 無頭開發板 / cloud-init 全自動佈建（支援 --mirror tuna|ustc|aliyun）
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh -s -- apply --profile base,sbc --personalize all --yes
```

> 詳見 [Linux 與開發板指南](./linux.md)（包含 `cloud-init` 燒錄自動佈建、鏡像站加速與 `.deb` 離線部署）。

### macOS

```sh
# 方式一：零 Git 一鍵安裝並啟動
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh

# 方式二：複製儲存庫後於本機執行
./macos/bootstrap.sh setup
```

> 首次自動安裝建議先設定 [Homebrew](https://brew.sh/)（若僅使用官方安裝檔引導亦可直接執行）。詳見 [macOS 使用指南](./macos.md)。

### Windows

```powershell
# 方式一：零 Git 一鍵安裝並啟動（互動式精靈）
irm https://raw.githubusercontent.com/AGIBuild/genesis/main/install.ps1 | iex

# 方式二：複製儲存庫後於本機執行
.\windows\Setup.ps1 -Action Setup
```

> 需使用 Windows PowerShell 5.1 或 PowerShell 7+，並確認 `winget` 可用。參數化一鍵指令與代理加速詳見 [Windows 使用指南](./windows.md)。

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
./linux/bootstrap.sh plan --profile base,sbc,dev --personalize all
./linux/bootstrap.sh apply --profile base,sbc --mirror tuna --personalize all --yes
./linux/bootstrap.sh check --profile base,sbc

# macOS
./macos/bootstrap.sh plan --profile dotnet --profile ai --profile dev
./macos/bootstrap.sh apply --only git,dotnet-sdk,cursor
./macos/bootstrap.sh check --profile dotnet --profile dev
```

```powershell
# Windows
.\windows\Setup.ps1 -Action Plan -Profile DotNet,AI,Dev
.\windows\Setup.ps1 -Action Install -Only git,dotnet-sdk,cursor
.\windows\Setup.ps1 -Action Check -Profile DotNet,Dev
```

---

## 文檔目錄與軟體清單

| 文檔 | 內容簡介 |
| :--- | :--- |
| [中英雙語文檔導覽](../README.md) | **English**、**简体中文**、**繁體中文** 完整文檔索引 |
| [Linux 與開發板指南](./linux.md) | 零 Git 啟動、`cloud-init`、Raspberry Pi / DragonBoard 410c 硬體選型與系統最佳化 |
| [macOS 使用指南](./macos.md) | Homebrew / Cask / `.NET` 安裝流程、Zsh 與 Oh My Zsh 模組及 macOS 開發者偏好設定 |
| [Windows 使用指南](./windows.md) | WinGet 自動化、PowerShell `PSReadLine` 增強與 Windows 開發者系統設定 |
| [清單與架構參考](./customization.md) | 宣告式軟體清單格式（`software.list` / `software.json`）、`~/.config/genesis/` 目錄規範與分層架構 |

### 宣告式軟體清單

增刪軟體無需修改腳本程式碼，直接編輯對應平台的清單檔案即可：

- **Linux**：[linux/catalog/software.list](../../linux/catalog/software.list)
- **macOS**：[macos/catalog/software.list](../../macos/catalog/software.list) · [macos/catalog/editor-extensions.list](../../macos/catalog/editor-extensions.list)
- **Windows**：[windows/catalog/software.json](../../windows/catalog/software.json) · [windows/catalog/editor-extensions.json](../../windows/catalog/editor-extensions.json)
