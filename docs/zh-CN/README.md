# GENESIS

[English](../../README.md) | **简体中文** | [繁體中文](../zh-TW/README.md)

面向 **macOS**、**Windows** 与 **Linux（Ubuntu / Debian 开发板与服务器）** 的幂等、非破坏性新机初始化与开发环境恢复工具。支持通过交互式终端向导按需勾选，或通过无头命令行一键自动化完成装机。

---

## 项目简介

每次更换电脑、重装系统或烧录新开发板，往往需要耗费大量时间查找安装包并手工恢复 Git、Shell、运行时与系统偏好。**GENESIS** 将整套装机流程收敛为可重复执行的声明式流水线：

- **增量检测，只装缺失项**：自动扫描本机已装软件及版本号，智能跳过已装项，可随时重复执行。
- **多渠道安装兜底**：支持原生包管理器（`brew` / `winget` / `apt`）、自动识别 `arm64`/`amd64`/`armhf` 的 GitHub Releases 预编译二进制、`.NET` 全局工具及常青官方安装包引导。
- **新机零 Git 一键启动**：内置严格兼容 POSIX `sh` 的 Linux/macOS 引导脚本 `install.sh`、Windows PowerShell 引导脚本 `install.ps1`（均支持 SHA-256 校验）与 `.deb` 安装包，新电脑或刚刷好镜像的开发板无需预装 Git 即可一行命令启动。
- **模块化非破坏性配置**：通过 `~/.config/genesis/` 模块化引入机制与 `noclobber` 原子创建策略，一键补齐 Git 别名与变基工作流、Bash / Zsh / PowerShell 历史隐私保护与模糊搜索、`bat`/`fd` 命令映射、`zram`/`mDNS` 开发板调优及编辑器扩展——**本机已有配置文件一律原样保留，绝不覆盖**。

## 支持平台总览

| 平台 | 适用环境 | 安装通道 | 启动入口 | 详细文档 |
| :--- | :--- | :--- | :--- | :--- |
| **Linux** | Ubuntu 与 Debian（树莓派、DragonBoard 410c、服务器） | `apt`、GitHub Releases、`git`、`.deb` | `install.sh` / `linux/bootstrap.sh` | [Linux 与开发板指南](./linux.md) |
| **macOS** | Apple Silicon 与 Intel Mac | Homebrew Formula / Cask、`dotnet tool`、DMG | `install.sh` / `macos/bootstrap.sh` | [macOS 使用指南](./macos.md) |
| **Windows** | Windows 10 / 11（PowerShell 5.1 与 7+） | `winget`、`dotnet tool`、官方下载页 | `install.ps1` / `windows\Setup.ps1` | [Windows 使用指南](./windows.md) |

---

## 快速开始

### Linux（树莓派 Ubuntu / DragonBoard 410c Debian）— 零 Git 一键启动

```sh
# 交互式装机向导
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh

# 无头开发板 / cloud-init 全自动装机（支持 --mirror tuna|ustc|aliyun）
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh -s -- apply --profile base,sbc --personalize all --yes
```

> 详见 [Linux 与开发板指南](./linux.md)（包含 `cloud-init` 烧录自动装机、国内镜像加速与 `.deb` 离线部署）。

### macOS

```sh
# 方式一：零 Git 一键安装并启动
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh

# 方式二：克隆仓库后本地运行
./macos/bootstrap.sh setup
```

> 首次自动安装建议先配置 [Homebrew](https://brew.sh/)（若仅使用官方安装包引导也可直接运行）。详见 [macOS 使用指南](./macos.md)。

### Windows

```powershell
# 方式一：零 Git 一键安装并启动（交互式向导）
irm https://raw.githubusercontent.com/AGIBuild/genesis/main/install.ps1 | iex

# 方式二：克隆仓库后本地运行
.\windows\Setup.ps1 -Action Setup
```

> 需使用 Windows PowerShell 5.1 或 PowerShell 7+，并确保 `winget` 可用。参数化一键命令与国内代理加速详见 [Windows 使用指南](./windows.md)。

---

## 交互向导快捷键

执行 `setup` / `-Action Setup` 时，终端向导分阶段引导完成「自动安装软件 → 官方安装包兜底 → 工具与系统个性化配置」：

| 按键 | 作用 |
| :--- | :--- |
| `↑` / `↓`（或 `k` / `j`） | 上下移动光标 |
| `Space`（空格） | 勾选 / 取消当前项 |
| `g` | 勾选 / 取消当前分组内的全部待装项 |
| `a` | 全选 / 取消全选所有待装项 |
| `Enter` | 确认并执行当前阶段（未勾选任何项时自动跳过本阶段） |
| `q` / `Esc` | 随时安全退出 |

---

## 命令行自动化工作流（`plan` → `apply` → `check`）

除交互式向导外，各平台均提供统一的「只读预览 → 定向安装 → 状态验收」生命周期命令：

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

## 文档目录与软件清单

| 文档 | 内容简介 |
| :--- | :--- |
| [中英双语文档导航](../README.md) | **English**、**简体中文**、**繁體中文** 全量文档索引 |
| [Linux 与开发板指南](./linux.md) | 零 Git 启动、`cloud-init`、树莓派 / DragonBoard 410c 硬件选型与系统调优 |
| [macOS 使用指南](./macos.md) | Homebrew / Cask / `.NET` 安装流、Zsh 与 Oh My Zsh 模块及 macOS 开发者偏好 |
| [Windows 使用指南](./windows.md) | WinGet 自动化、PowerShell `PSReadLine` 增强与 Windows 开发者系统设置 |
| [清单与架构参考](./customization.md) | 声明式软件清单格式（`software.list` / `software.json`）、`~/.config/genesis/` 目录规范与分层架构 |

### 声明式软件清单

增删软件无需改动脚本代码，直接编辑对应平台的清单文件即可：

- **Linux**：[linux/catalog/software.list](../../linux/catalog/software.list)
- **macOS**：[macos/catalog/software.list](../../macos/catalog/software.list) · [macos/catalog/editor-extensions.list](../../macos/catalog/editor-extensions.list)
- **Windows**：[windows/catalog/software.json](../../windows/catalog/software.json) · [windows/catalog/editor-extensions.json](../../windows/catalog/editor-extensions.json)
