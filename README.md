# GENESIS

面向 **macOS**、**Windows** 与 **Linux（树莓派 Ubuntu / DragonBoard 410c Debian）** 的新机初始化与开发环境恢复工具。

## 解决什么问题

每次换新电脑、重装系统或烧录新开发板，都要花大量时间手动查找、下载工具，并重新配置 Git、终端、运行时与系统运维项。GENESIS 将整套装机流程收敛为一个可重复执行的交互式向导与无头命令行工具：

- **按需勾选，一目了然**：自动检测本机已安装软件与版本号，跳过已装项，只安装缺失软件。
- **多渠道兜底**：支持各平台原生包管理器（Homebrew / WinGet / APT）、GitHub Releases 预编译单二进制（自动识别 `arm64`/`amd64`/`armhf`，适配老版本 Debian 源）及官方下载页引导。
- **新机器零 Git 一键启动**：提供 POSIX `sh` 一键引导脚本与精简 Release 归档（含 SHA256 校验与 `.deb` 包），新刷好的开发板无需预装 Git 即可一行命令启动。
- **配置免重配且绝不覆盖**：一键补齐 Git 别名与分支策略、Bash / Zsh / PowerShell 自动补全与历史隐私保护、`batcat`/`fdfind` 软链映射、`tmux` / `zram` / `mDNS` 开发板优化、`.NET` 环境与编辑器扩展，**已有软件与个人配置文件一律原样保留，绝不覆盖**。

## 快速开始

### Linux（树莓派 Ubuntu / DragonBoard 410c Debian）— 零 Git 一键启动

```sh
# 交互式装机向导
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh

# 无头开发板 / cloud-init 全自动安装（支持 --mirror tuna|ustc|aliyun）
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh -s -- apply --profile base,sbc --personalize all --yes
```

> 详见 [Linux 使用说明](./linux/README.md)（包含 `cloud-init` 烧录自动装机、国内源加速与 `.deb` 安装）。

### macOS

```sh
# 方式一：一键安装并启动
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh

# 方式二：克隆仓库后本地运行
./macos/bootstrap.sh setup
```

> 前置条件：首次使用请先安装 [Homebrew](https://brew.sh/)（若仅使用官方下载页引导也可直接运行）。详见 [macOS 使用说明](./macos/README.md)。

### Windows

```powershell
.\windows\Setup.ps1 -Action Setup
```

> 前置条件：Windows PowerShell 5.1 或 PowerShell 7，并确保 `winget` 可用。详见 [Windows 使用说明](./windows/README.md)。

### 交互操作快捷键

| 按键 | 作用 |
| :--- | :--- |
| `↑` / `↓`（或 `k` / `j`） | 上下移动光标 |
| `Space`（空格） | 勾选 / 取消当前项 |
| `g` | 勾选 / 取消当前所在分组的全部待装项 |
| `a` | 全选 / 取消全选 |
| `Enter` | 确认执行当前阶段（未勾选任何项时直接跳过本阶段） |
| `q` / `Esc` | 随时安全退出 |

## 命令行模式（预览 / 指定安装 / 验收）

除交互式向导外，也支持直接通过参数执行只读预览、指定安装和装机验收：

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

## 自定义软件与扩展清单

增减软件无需修改脚本，直接编辑对应平台的清单文件即可：

- **Linux 软件清单**：[linux/catalog/software.list](./linux/catalog/software.list)
- **macOS 软件清单**：[macos/catalog/software.list](./macos/catalog/software.list)（编辑器扩展：[macos/catalog/editor-extensions.list](./macos/catalog/editor-extensions.list)）
- **Windows 软件清单**：[windows/catalog/software.json](./windows/catalog/software.json)（编辑器扩展：[windows/catalog/editor-extensions.json](./windows/catalog/editor-extensions.json)）
