# Windows 使用指南

[← 返回总览](./README.md) · [文档导航](../README.md) | [English](../../windows/README.md) | **简体中文** | [繁體中文](../zh-TW/windows.md)

面向 **Windows 10 / 11** 开发工作站的原生 PowerShell 初始化与环境恢复工具，集成 `winget`、`.NET` 全局工具、官方安装包引导，以及模块化的 PowerShell、Git 与资源管理器开发者偏好设置。

---

## 1. 前置准备

1. 确认终端可执行 `winget --version`（若缺失，请参照 [Microsoft WinGet 指南](https://learn.microsoft.com/windows/package-manager/winget/) 更新 **应用安装程序 / App Installer**）。首次使用如需同意源协议，请先运行一次 `winget list --source winget`。
2. 打开 **Windows PowerShell 5.1** 或 **PowerShell 7+**。

---

## 2. 快速开始（零 Git 一键安装与交互向导）

### 2.1 零 Git 一键启动（推荐）

新机无需预装 Git 或手工下载仓库：

```powershell
# 交互式装机向导
irm https://raw.githubusercontent.com/AGIBuild/genesis/main/install.ps1 | iex
```

> `install.ps1` 会自动下载 `genesis-windows.zip` 并按 `SHA256SUMS` 校验，解压至 `%LOCALAPPDATA%\genesis\app`，在 `%LOCALAPPDATA%\genesis\bin` 生成 `genesis.ps1` / `genesis.cmd` 命令并加入用户 `PATH`，随后直接启动交互向导。

### 2.2 参数化无头一键装机

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/AGIBuild/genesis/main/install.ps1))) -Action Install -Profile DotNet,Dev -Personalize all -ConfigureShell
```

### 2.3 国内网络加速（GitHub 代理）

```powershell
$env:GENESIS_GH_PROXY = 'https://ghfast.top'
irm https://ghfast.top/https://raw.githubusercontent.com/AGIBuild/genesis/main/install.ps1 | iex
```

### 2.4 克隆仓库后本地运行

如果已在本地克隆仓库，可在仓库根目录直接执行：

```powershell
.\windows\Setup.ps1 -Action Setup
```

### 2.5 安装脚本环境变量

| 变量名 | 默认值 | 说明 |
| :--- | :--- | :--- |
| `GENESIS_VERSION` | `latest` | 指定安装的 Release 标签（例如 `v1.0.0`） |
| `GENESIS_GH_PROXY` | *（空）* | GitHub Release 下载加速代理前缀 |
| `GENESIS_INSTALL_DIR` | `%LOCALAPPDATA%\genesis\app` | 运行时脚本与软件清单的安装目录 |
| `GENESIS_BIN_DIR` | `%LOCALAPPDATA%\genesis\bin` | `genesis.ps1` 与 `genesis.cmd` 入口脚本所在目录 |
| `GENESIS_SKIP_RUN` | `0` | 设为 `1` 时仅完成安装，不立即启动向导 |
| `GENESIS_NO_MODIFY_PATH` | `0` | 设为 `1` 时不自动写入用户环境变量 `PATH` |

交互向导分三步引导完成装机：
1. **自动安装软件**：展示内置分组（`base`、`dotnet`、`ai`、`dev`、`personal`）及本机已装版本号；使用 `↑`/`↓` 移动、`Space` 单选、`g` 整组切换、`a` 全选、`Enter` 开始安装，并在实时看板中刷新状态。
2. **官方下载兜底**：对尚未安装的应用，可按需勾选打开官方安装包或官方下载页。
3. **工具配置与系统个性化**：按需启用 PowerShell Profile、`PSReadLine` 预测补全与历史隐私过滤、Git 别名与工作流、`.NET` 环境与开发证书、VS Code / Cursor 扩展及 Windows 开发者系统偏好。本机已有配置文件一律保留不覆盖。

---

## 3. 命令行参数参考

通过 `install.ps1` 安装后可在任意终端直接调用 `genesis`（克隆仓库本地运行则使用 `.\windows\Setup.ps1`）：

```powershell
# 启动交互式向导
genesis -Action Setup

# 只读预览缺失软件与个性化项状态
.\windows\Setup.ps1 -Action Plan -Profile DotNet,AI,Dev -Personalize all

# 按分组或软件 ID 安装
.\windows\Setup.ps1 -Action Install -Profile DotNet,Dev
.\windows\Setup.ps1 -Action Install -Only dotnet-sdk,dotnet-ef,node,pnpm -ConfigureShell

# 定向执行个性化配置项
.\windows\Setup.ps1 -Action Install -Only git -Personalize git_aliases,git_workflow,git_bc,gitignore_global,ps_readline

# 装机验收检查
.\windows\Setup.ps1 -Action Check -Profile DotNet,Dev -ConfigureShell
```

| 参数 | 说明 |
| :--- | :--- |
| `-Action <Setup\|Plan\|Install\|Check>` | 选择交互向导（`Setup`）或命令行模式（默认 `Plan`） |
| `-Profile <分组,...>` | 叠加软件分组（默认始终自动包含 `base`） |
| `-Only <id,...>` | 仅处理指定的软件 ID |
| `-Personalize <key,...\|all>` | 执行指定的非破坏性配置项或 `all` |
| `-AppSource <Winget\|Official>` | 优先使用 `Winget`（默认）或官方下载链接（`Official`） |
| `-ConfigureShell` | 同时检查/补齐当前 PowerShell 宿主对应的 `$PROFILE.CurrentUserAllHosts` |

---

## 4. 软件分组与个性化配置项

### 内置软件分组

| 分组 | 代表软件 |
| :--- | :--- |
| `base` | `Git`、`ripgrep` |
| `dotnet` | `.NET SDK`、`Visual Studio Professional`、`ILSpy`、`dotnet-ef`、`dotnet-outdated`、`dotnet-counters`、`dotnet-trace`、`dotnet-dump` |
| `ai` | `GitHub Copilot CLI`、`Cursor`、`Cursor CLI`、`DeepSeek Harness`、`Bionic` |
| `dev` | `Node.js`、`pnpm`、`VS Code`、`DBeaver`、`Bruno`、`gh`、`Windows Terminal`、`JetBrainsMono Nerd Font`、`PowerShell`、`Beyond Compare`、`FFmpeg`、`yt-dlp`、`jq`、`fzf`、`fd`、`bat` |
| `personal` | `1Password`、`Microsoft PowerToys`、`Google Chrome`、`网易云音乐` |

### 非破坏性个性化配置项

| 配置 Key | 所属分组 | 作用说明 |
| :--- | :--- | :--- |
| `profile` | `dotfiles` | 缺失时创建 `$PROFILE.CurrentUserAllHosts`（自动加载 `Profile.local.ps1` 与 `~/.dotnet/tools`） |
| `gitignore_global` | `dotfiles` | 配置 `~/.gitignore_global`（全局忽略 `Thumbs.db`、`.DS_Store`、`.vs`/`.idea` 与 `.env`） |
| `git_identity` | `git` | 引导写入 `~/.gitconfig.local` 本机提交身份（`user.name` / `user.email`） |
| `git_aliases` | `git` | 通过 `include.path` 配置 Pro Git 经典别名（`co`/`br`/`ci`/`st`/`lg`/`undo` 等） |
| `git_workflow` | `git` | 配置默认 `main` 分支、`pull.rebase`、`rebase.autoStash` 与 `push.autoSetupRemote` |
| `git_bc` | `git` | 自动探测 `BComp.exe` 并将 Beyond Compare 配置为 Git 默认 Diff / Merge 工具 |
| `ps_readline` | `shell & runtime` | 开启 `HistoryAndPlugin` 预测补全、上下方向键前缀检索与 `Tab` 菜单补全 |
| `ps_history` | `shell & runtime` | 50,000 条去重历史记录 + 空格开头的敏感命令自动不记入历史 |
| `ps_fzf_aliases` | `shell & runtime` | 配置 `fzf` 的 `fd` + `bat` 高亮预览及 `ll`/`la`/`..`/`...` 快捷函数 |
| `dotnet_env` | `shell & runtime` | 默认关闭 `.NET` CLI 遥测与启动横幅，自动将 `~/.dotnet/tools` 加入 `PATH` |
| `dotnet_dev_certs` | `shell & runtime` | 生成并信任本地 ASP.NET Core HTTPS 开发证书 |
| `pnpm_shortcuts` | `shell & runtime` | 配置 `pn` 与 `pnx` PowerShell 快捷函数 |
| `editor_exts` | `editor & system` | 按 [editor-extensions.json](../../windows/catalog/editor-extensions.json) 为 VS Code / Cursor 安装核心扩展 |
| `windows_dev_prefs` | `editor & system` | 资源管理器显示文件扩展名与隐藏文件、开启长路径支持（>260 字符）及开发者模式引导 |

---

## 5. 自定义清单与本机私有配置

编辑 [windows/catalog/software.json](../../windows/catalog/software.json) 新增或调整软件项（请勿写死具体版本号；按大版本拆分的 WinGet 包可使用 `.*` 通配符自动解析最新稳定大版本）：

```json
{
  "id": "firefox",
  "name": "Mozilla Firefox",
  "profile": "personal",
  "winget": "Mozilla.Firefox",
  "detectName": "Mozilla Firefox",
  "officialUrl": "https://www.mozilla.org/firefox/new/",
  "desc": "现代网页浏览器"
}
```

本机私有配置可写入 PowerShell Profile 同目录下的 `Profile.local.ps1` 与 `~/.gitconfig.local`，不会进入仓库。完整清单字段规范参见 [清单与架构参考](./customization.md)。
