# 软件清单与非破坏性配置架构参考

[← 返回总览](./README.md) · [文档导航](../README.md) | [English](../customization.md) | **简体中文** | [繁體中文](../zh-TW/customization.md)

本文档汇总 GENESIS 跨平台声明式软件清单格式、本机检测规则、`~/.config/genesis/` 模块化配置目录规范以及代码分层架构说明。

---

## 1. 声明式单一事实源（Single Source of Truth）

各平台通过独立的声明式清单文件管理所有软件包与扩展，不写死具体版本号：

| 平台 | 软件与 AI Skills 清单 | 角色预设清单 | 编辑器扩展清单 |
| :--- | :--- | :--- | :--- |
| **Linux** | [linux/catalog/software.list](../../linux/catalog/software.list) | [linux/catalog/roles.list](../../linux/catalog/roles.list) | *（无 — 面向 CLI 与开发板场景）* |
| **macOS** | [macos/catalog/software.list](../../macos/catalog/software.list) | [macos/catalog/roles.list](../../macos/catalog/roles.list) | [macos/catalog/editor-extensions.list](../../macos/catalog/editor-extensions.list) |
| **Windows** | [windows/catalog/software.json](../../windows/catalog/software.json) | [windows/catalog/roles.json](../../windows/catalog/roles.json) | [windows/catalog/editor-extensions.json](../../windows/catalog/editor-extensions.json) |

---

## 2. 软件清单字段规范

### 2.1 竖线分隔 `.list` 格式（Linux 与 macOS）

每行包含 8 个以 `|` 分隔的字段：

```text
id | name | profile | auto_source | detect | official_installer | official_page | desc
```

- 留空的可选列（`auto_source`、`official_installer`、`official_page`）统一填写 `-`。
- **`auto_source` 支持的安装前缀**：
  - **macOS**：`brew:<formula>`、`cask:<token>`、`dotnet-tool:<pkg>`、`npx-skill:<owner>/<repo>[/<subpath>]#<skill|*>`、`git:<https_url>`、`-`
  - **Linux**：`apt:<pkg>`、`gh-release:<owner>/<repo>:<bin>`、`script:<https_url>`、`git:<https_url>`、`-`
- **`detect` 支持的本机检测前缀**：
  - **macOS**：`formula:<formula>`、`cask:<token>`、`cmd:<bin>`、`app:<Bundle.app>`、`font:<Prefix>`、`dotnet-sdk:any`、`dotnet-tool:<pkg>`、`npx-skill:<owner>/<repo>[/<subpath>]#<skill|*>`、`omz:<dir>`
  - **Linux**：`dpkg:<pkg>`、`cmd:<bin>`、`omz:<dir>`

### 2.2 JSON 清单格式（Windows）

[windows/catalog/software.json](../../windows/catalog/software.json) 中每个软件项为一个 JSON 对象：

| 字段 | 必填 | 说明 |
| :--- | :--- | :--- |
| `id` | 是 | 稳定短横线标识符，用于 `-Only` 参数指定安装 |
| `name` | 是 | 界面展示名称 |
| `profile` | 是 | 所属分组（`base`、`dotnet`、`ai`、`dev`、`personal`） |
| `winget` | 否 | WinGet 包 ID；末尾支持 `.*` 通配自动匹配最新正式大版本 |
| `dotnetTool` | 否 | 通过 `dotnet tool install -g` 安装的 NuGet 工具包名 |
| `npxSkill` | 否 | 通过 `npx skills` 安装到 `~/.agents/skills/` 的全局 AI Skill 规范（`<owner>/<repo>[/<subpath>]#<skill|*>`，如 `dotnet/skills/plugins/dotnet#*`） |
| `detectName` | 否 | 匹配已安装 Windows / WinGet 软件名称的正则表达式 |
| `detectCmd` | 否 | 检查 `PATH` 中是否存在的可执行命令名 |
| `detectFont` | 否 | 匹配用户或系统字体目录的通配符模式 |
| `dotnetSdk` | 否 | 设为 `"any"` 时检测本机是否已安装任意版本 `.NET SDK` |
| `officialUrl` | 否 | `-AppSource Official` 或无 WinGet 包时的官方下载页链接 |
| `desc` | 是 | 一句话用途说明 |

### 2.3 编辑器扩展清单格式（macOS 与 Windows）

- **macOS**（[macos/catalog/editor-extensions.list](../../macos/catalog/editor-extensions.list)）：
  ```text
  extension_id | editors (all | vscode) | description
  ```
- **Windows**（[windows/catalog/editor-extensions.json](../../windows/catalog/editor-extensions.json)）：
  ```json
  { "id": "editorconfig.editorconfig", "editors": "all", "desc": "EditorConfig 跨编辑器代码格式规范支持" }
  ```
  当 `editors` 为 `all` 时同时为本机已安装的 VS Code 与 Cursor 安装；设为 `vscode` 时仅安装到 VS Code（如 `ms-dotnettools.csdevkit`）。

### 2.4 角色预设清单格式（`roles.list` / `roles.json`）

角色预设将多个分类、额外软件/Skill ID 与推荐个性化配置组合在一起；在交互模式（`setup`）下仅做初始预勾选，完整保留用户逐项自由选择权：

- **macOS 与 Linux**（[macos/catalog/roles.list](../../macos/catalog/roles.list)、[linux/catalog/roles.list](../../linux/catalog/roles.list)）：
  ```text
  role_id | title | profiles | extra_ids | personalize_keys | description
  ```
- **Windows**（[windows/catalog/roles.json](../../windows/catalog/roles.json)）：
  ```json
  { "id": "fullstack", "title": "Full-Stack Developer", "profiles": ["base", "dotnet", "ai", "dev"], "extraIds": ["ambitious-ai"], "personalize": ["all"], "desc": "..." }
  ```

---

## 3. 非破坏性配置目录规范

GENESIS 绝不覆盖用户已有的点文件。基础模板采用 `noclobber` 仅缺失时创建，所有增强配置均独立存放在 `~/.config/genesis/` 下，通过 `include.path` 或模块化加载钩子按需挂载：

```text
~/
├── .gitconfig                     # 仅缺失时创建；通过 [include] 挂载托管片段
├── .gitconfig.local               # 本机 Git 身份与私有配置（不进入版本库）
├── .gitignore_global              # 仅缺失时创建
├── .zshrc / .bashrc / .tmux.conf  # 仅缺失时创建；末尾追加幂等的模块化加载段
├── .zshrc.local                   # macOS 本机私有 Zsh 配置（不进入版本库）
└── .config/genesis/
    ├── git-aliases.inc            # 通过 git config include.path 引入的别名集
    ├── git-workflow.inc           # 通过 git config include.path 引入的分支与变基规范
    ├── git-bc.inc                 # Beyond Compare 差异对比与合并配置（macOS & Windows）
    ├── bash.d/*.sh                # 模块化 Bash 增强片段（Linux）
    ├── zsh.d/*.zsh                # 模块化 Zsh 增强片段（macOS & Linux）
    └── pwsh.d/*.ps1               # 模块化 PowerShell 增强片段（Windows）
```

后续升级重跑 `apply` 或 `setup` 时，GENESIS 仅平滑更新 `~/.config/genesis/` 内由其托管的模块文件，您的个人主配置文件始终安全无虞。

---

## 4. 代码库分层架构

`linux/`、`macos/` 与 `windows/` 三端实现遵循一致的整洁架构（Clean Architecture）单向依赖原则：

1. **领域层（Domain — `lib/domain/` · `Domain.ps1` / `Registry.ps1`）**：负责软件清单解析、分组/ID 过滤，以及安装器、检测器和配置目标的策略注册表。
2. **用例层（Use Cases — `lib/usecases/` · `UseCases.ps1`）**：编排 `plan`、`apply`/`install`、`check` 及三阶段交互式向导流程，不直接耦合具体系统命令或终端 UI。
3. **适配器层（Adapters — `lib/adapters/` · `Adapters.ps1` / `Personalization.ps1`）**：封装各平台包管理器（`apt`、`brew`、`winget`、`gh-release`、`dotnet-tool`）、`noclobber` 点文件与 `~/.config/genesis/` 配置策略。
4. **界面与展示层（UI & Presenter — `shared/` · `lib/ui/` · `ConsoleUI.ps1`）**：提供纯键盘驱动的交互式勾选器、实时安装进度看板与结构化命令行输出。
