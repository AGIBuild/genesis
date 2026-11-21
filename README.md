# GENESIS

从零恢复你的工作环境。一个仓库，两套独立的装机方案，各自采用分层 Clean Architecture（Domain / Use Cases / Adapters / UI）与单一声明式软件目录。

| 平台 | 指南 | 实现 | 软件清单（单一数据源） |
| --- | --- | --- | --- |
| macOS | [macOS 指南](macos/README.md) | Bash、Homebrew、chezmoi | [macos/catalog/software.list](macos/catalog/software.list) |
| Windows | [Windows 指南](windows/README.md) | PowerShell、WinGet | [windows/catalog/software.json](windows/catalog/software.json) |

## 核心设计原则

- **始终安装最新版本、零硬编码版本号**：软件目录与代码严禁硬编码具体版本号（如 `@10`、`.2022` 或带版本号的下载链接），领域校验层会主动拦截版本锁死配置；安装前自动同步最新包索引（`brew update` / `winget source update`），并对分大版本发布的 WinGet 包（如 `Microsoft.DotNet.SDK.*`、`ScooterSoftware.BeyondCompare.*`）动态解析最新正式大版本。同时对本机**已安装**的软件保持跳过不覆盖。
- **两阶段彩色交互选择（macOS 与 Windows 对齐）**：
  1. **自动安装阶段**：按分组列出软件，实时检测已安装状态与版本号，并使用**语义化色彩**区分**已安装（绿色）**、**版本号（青色）**、**未安装（黄色）**、**已勾选待装（亮品红）**与**不可用/失败（红色）**。使用 **方向键 `↑`/`↓` 移动光标（小窗口自动平滑滚屏）、`Space` 单项勾选、`g` 当前分组整组勾选、`a` 全选切换、`Enter` 确认、`q`/`Esc` 退出**。
  2. **官方下载阶段**：自动安装完成后重新检测状态，仅对尚未安装的应用提供官方安装包（DMG / Installer）或官方下载页勾选引导。
- **严格防覆盖与配置安全**：已安装的软件绝不重装或覆盖；已存在的配置文件（`~/.zshrc`、`~/.gitconfig`、PowerShell `$PROFILE`）一律标记为 `existing file preserved` 自动保留，**绝不覆盖**，仅对全新缺失的配置项提供方向键+空格逐个勾选创建。

## 内置软件清单总览

| 分组 | 软件 | 平台 | 一句话用途说明 |
| --- | --- | --- | --- |
| **`base`** | **Git** / **ripgrep** / **chezmoi** | 双端（chezmoi 仅 macOS） | 版本控制、极速代码全文搜索与跨机配置管理基础工具 |
| **`dotnet`** | **.NET SDK** | 双端 | 跨平台 .NET 核心编译与运行时（自动安装最新正式版） |
| **`dotnet`** | **Visual Studio Professional** | 仅 Windows | Windows 专业级 .NET 调试、性能剖析与桌面开发 IDE |
| **`dotnet`** | **ILSpy** | 双端 | 开源 .NET 程序集与 NuGet 包反编译查看器 |
| **`dotnet`** | **`dotnet-ef`** / **`dotnet-outdated-tool`** | 双端 | EF Core 数据库迁移工具与过期 NuGet 依赖扫描升级工具 |
| **`dotnet`** | **`dotnet-counters`** / **`trace`** / **`dump`** | 双端 | .NET 实时指标监控、火焰图采样与内存转储泄漏分析三件套 |
| **`ai`** | **GitHub Copilot CLI** | 双端 | 终端原生 GitHub Copilot 编程智能体 |
| **`ai`** | **Cursor** + **Cursor CLI** | 双端 | AI 原生代码编辑器与命令行编程智能体 (`cursor-agent`) |
| **`ai`** | **DeepSeek Harness** | 双端 | 插件化 AI Agent 桌面工作台 |
| **`ai`** | **Bionic** | 双端 | LM Studio 出品的本地与开源模型 AI Agent 桌面端 |
| **`dev`** | **Node.js** / **pnpm** / **mise** | 双端（mise 仅 macOS） | 前端工程化运行时、高速 Monorepo 包管理与多版本管理器 |
| **`dev`** | **Visual Studio Code** | 双端 | 轻量全能的主力代码编辑器 |
| **`dev`** | **OrbStack** | 仅 macOS | 启动极快、低内存占用的 macOS 容器与 Linux 环境 |
| **`dev`** | **DBeaver Community** / **Bruno** | 双端 | 免费跨平台多数据库图形客户端与 Git 友好的开源 API 调试工具 |
| **`dev`** | **GitHub CLI (`gh`)** | 双端 | 终端查看/创建 PR、Issue 与排查 GitHub Actions |
| **`dev`** | **iTerm2** / **Windows Terminal** + **PowerShell** | macOS / Windows | 现代多标签分屏终端模拟器与跨平台 PowerShell 环境 |
| **`dev`** | **JetBrainsMono Nerd Font** | 双端 | 支持终端图标与代码连字的编程等宽字体 |
| **`dev`** | **Beyond Compare** | 双端 | 强大的文件夹同步对比与三方代码合并工具 |
| **`dev`** | **FFmpeg** + **`yt-dlp`** | 双端 | 全能音视频转码处理与在线流媒体/字幕高清下载提取组合 |
| **`dev`** | **`jq`** / **`fzf`** / **`fd`** / **`bat`** | 双端 | 命令行 JSON 处理、交互模糊搜索、极速查找与高亮查看四件套 |
| **`personal`** | **1Password** | 双端 | 跨平台密码、Passkey 与 SSH 密钥安全管理器 |
| **`personal`** | **Rectangle** / **PowerToys** | macOS / Windows | 快捷键窗口分屏布局管理与系统效率增强套件 |
| **`personal`** | **Google Chrome** / **网易云音乐** | 双端 | 主力前端调试浏览器与在线音乐流媒体桌面客户端 |
| **`shell`** | **Oh My Zsh** | 仅 macOS | Zsh 插件、补全与终端主题配置管理框架 |

## 工具配置与系统个性化一览（第 3 阶段可逐项勾选，绝不覆盖已有配置）

- **Git 工作流与别名**（双端）：配置 [Pro Git 官方经典别名](https://git-scm.com/book/ms/v2/Git-Basics-Git-Aliases)（`co`/`br`/`ci`/`st`/`unstage`/`last`/`visual`）与高频短命令（`sw`/`cob`/`cm`/`ca`/`undo`/`lg`）、现代分支策略（`main` / `pull.rebase` / `autoStash` / `autoSetupRemote` / `fetch.prune`）、**Beyond Compare 默认 Diff/Merge 集成**以及全局 `~/.gitignore_global`（均通过 `~/.config/genesis/*.inc` 模块化 `include.path` 挂载，不破坏已有 `~/.gitconfig`）。
- **终端增强与隐私历史**（macOS Zsh / Windows PowerShell）：macOS 自动安装并启用 Oh My Zsh **`zsh-autosuggestions` + `zsh-syntax-highlighting`**；Windows 开启 **`PSReadLine` 历史预测与菜单补全**；双端配置 **50,000 条去重历史 + 空格开头命令隐私过滤**，并打通 `fzf` + `bat` + `fd` 高亮预览及 `ll`/`la`/`..`/`...` 快捷命令。
- **全栈开发与系统级偏好**（双端）：默认关闭 `.NET` 遥测与横幅并挂载全局工具 `PATH`、一键生成并信任 **ASP.NET Core HTTPS 本地开发证书**、激活 `mise` 与 `pn`/`pnx` 快捷别名、一键为 **VS Code / Cursor** 补齐核心全栈扩展（C# Dev Kit、ESLint、Prettier、EditorConfig、GitLens、Containers），以及可选应用 **macOS（Finder 扩展名/路径栏、禁外部盘 `.DS_Store`、键盘加速）** 与 **Windows（显示扩展名/隐藏文件、开启 >260 字符长路径与开发者模式引导）** 开发者系统偏好。

## 交互式安装

- macOS：`./macos/bootstrap.sh setup`
- Windows：`.\windows\Setup.ps1 -Action Setup`

根目录没有统一入口。两边的软件目录、配置和实现独立演进、互不耦合。
