# macOS 使用指南

[← 返回总览](./README.md) · [文档导航](../README.md) | [English](../../macos/README.md) | **简体中文** | [繁體中文](../zh-TW/macos.md)

面向 **macOS**（Apple Silicon 与 Intel）开发工作站的交互式与命令行初始化工具，集成 Homebrew Formula / Cask、`.NET` 全局工具、常青 DMG/官方下载页兜底，以及模块化的 Zsh、Git 与 macOS 开发者偏好配置。

---

## 1. 前置准备

全新 Mac 无需提前手动安装依赖：
1. 若本机尚未安装 **Homebrew**（或 **Xcode 命令行工具**），GENESIS 会在安装软件前自动安装 Homebrew（安装过程中会自动补齐 Xcode CLT）。
2. 工具间的依赖也会自动补齐：例如单独勾选 `.NET` 全局工具时会自动先安装 `.NET SDK`，单独勾选 `Oh My Zsh` 且缺少可用 `git` 时会自动先安装 `Git`。

---

## 2. 交互式安装（推荐）

支持零 Git 一行命令启动，或在克隆仓库后直接执行：

```sh
# 方式一：零 Git 一键安装并启动（自动注册 ~/.local/bin/genesis）
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh

# 方式二：仓库根目录本地启动
./macos/bootstrap.sh setup
```

交互向导分三步引导装机：
1. **自动安装软件**：列出内置分组（`base`、`dotnet`、`ai`、`dev`、`personal`、`shell`），自动跳过本机已装工具；用 `↑`/`↓` 移动、`Space` 单选、`g` 整组切换、`a` 全选、`Enter` 执行，并实时显示安装进度看板。
2. **官方下载兜底**：对仍未安装的桌面应用，可按需勾选自动下载打开官方常青 `.dmg` 或官方下载页。
3. **工具配置与系统个性化**：按需启用 Git 别名与工作流、Oh My Zsh 插件与历史隐私过滤、`.NET` 环境与开发证书、VS Code / Cursor 扩展及 macOS 开发者系统偏好。本机已有配置文件一律保留不覆盖。

---

## 3. 命令行参数参考

```sh
# 只读预览缺失软件与个性化项状态
./macos/bootstrap.sh plan --profile dotnet --profile ai --profile dev --personalize all

# 按分组或指定软件 ID 安装
./macos/bootstrap.sh apply --profile dotnet --profile dev
./macos/bootstrap.sh apply --only dotnet-sdk,dotnet-ef,node,pnpm --packages-only

# 定向执行个性化配置项
./macos/bootstrap.sh apply --only git --personalize git_aliases,git_workflow,git_bc,gitignore_global,omz_plugins

# 装机验收检查
./macos/bootstrap.sh check --profile dotnet --profile dev
```

| 参数 | 说明 |
| :--- | :--- |
| `--profile <分组>` | 叠加软件分组（可重复传入；默认始终包含 `base`） |
| `--only <id,...>` | 仅处理指定的软件 ID（逗号分隔） |
| `--personalize <key,...\|all>` | 执行指定的非破坏性配置项或 `all` |
| `--app-source <brew\|official>` | 优先使用 Homebrew（默认 `brew`）或官方安装包/下载页（`official`） |
| `--oh-my-zsh` | 叠加 `shell` 分组的快捷参数 |
| `--packages-only` | 仅处理软件包，跳过配置文件检查 |

---

## 4. 软件分组与个性化配置项

### 内置软件分组

| 分组 | 代表软件 |
| :--- | :--- |
| `base` | `chezmoi`、`git`、`ripgrep` |
| `dotnet` | `.NET SDK`、`ILSpy`、`dotnet-ef`、`dotnet-outdated`、`dotnet-counters`、`dotnet-trace`、`dotnet-dump` |
| `ai` | `GitHub Copilot CLI`、`Cursor`、`Cursor CLI`、`DeepSeek Harness`、`Bionic` |
| `dev` | `mise`、`Node.js`、`pnpm`、`VS Code`、`OrbStack`、`DBeaver`、`Bruno`、`gh`、`iTerm2`、`JetBrainsMono Nerd Font`、`Beyond Compare`、`FFmpeg`、`yt-dlp`、`jq`、`fzf`、`fd`、`bat` |
| `personal` | `1Password`、`Rectangle`、`Google Chrome`、`网易云音乐` |
| `shell` | `Oh My Zsh` |

### 非破坏性个性化配置项

| 配置 Key | 所属分组 | 作用说明 |
| :--- | :--- | :--- |
| `zshrc` | `dotfiles` | 缺失时创建 `~/.zshrc` 基础模板（自动加载 `~/.zshrc.local`） |
| `gitconfig` | `dotfiles` | 缺失时创建 `~/.gitconfig` 基础模板（自动引入 `~/.gitconfig.local`） |
| `gitignore_global` | `dotfiles` | 配置 `~/.gitignore_global`（全局忽略 `.DS_Store`、IDE 缓存与本地环境文件） |
| `git_identity` | `git` | 引导写入 `~/.gitconfig.local` 本机提交身份（`user.name` / `user.email`） |
| `git_aliases` | `git` | 通过 `include.path` 配置 Pro Git 经典别名（`co`/`br`/`ci`/`st`/`lg`/`undo` 等） |
| `git_workflow` | `git` | 配置默认 `main` 分支、`pull.rebase`、`rebase.autoStash` 与 `push.autoSetupRemote` |
| `git_bc` | `git` | 将 Beyond Compare 配置为 Git 默认图形化 Diff / Merge 工具 |
| `omz_plugins` | `shell & runtime` | 安装并启用 `zsh-autosuggestions` 与 `zsh-syntax-highlighting` |
| `zsh_history` | `shell & runtime` | 50,000 条跨会话去重历史 + 空格开头敏感命令不留痕 |
| `zsh_fzf_aliases` | `shell & runtime` | 打通 `Ctrl+R`/`Ctrl+T` 模糊搜索（`fd` + `bat` 预览）与快捷导航别名 |
| `dotnet_env` | `shell & runtime` | 默认关闭 `.NET` CLI 遥测与横幅，自动将 `~/.dotnet/tools` 加入 `PATH` |
| `dotnet_dev_certs` | `shell & runtime` | 生成并信任本地 ASP.NET Core HTTPS 开发证书 |
| `mise_pnpm` | `shell & runtime` | 在 Zsh 中自动激活 `mise` 并配置 `pn` / `pnx` 快捷别名 |
| `editor_exts` | `editor & system` | 按 [editor-extensions.list](../../macos/catalog/editor-extensions.list) 为 VS Code / Cursor 补齐核心扩展 |
| `macos_defaults` | `editor & system` | Finder 显示扩展名/路径栏/状态栏、禁止外置盘生成 `.DS_Store`、加快键盘连击速率 |

---

## 5. 自定义清单与本机私有配置

编辑 [macos/catalog/software.list](../../macos/catalog/software.list)（8 列竖线分隔，请勿写死具体版本号）：

```text
id | 显示名称 | 分组 | 自动安装源 | 已安装检测规则 | 官方常青安装包 | 官方下载页 | 一句话用途说明
```

示例：
- **命令行工具**：`jq | jq | dev | brew:jq | formula:jq | - | - | 命令行 JSON 解析与格式化利器`
- **桌面应用**：`chrome | Google Chrome | personal | cask:google-chrome | app:Google Chrome.app | https://dl.google.com/chrome/mac/universal/stable/GGRO/googlechrome.dmg | https://www.google.com/chrome/ | 主力网页浏览器`
- **`.NET` 全局工具**：`dotnet-ef | dotnet-ef | dotnet | dotnet-tool:dotnet-ef | dotnet-tool:dotnet-ef | - | - | EF Core 数据库迁移工具`

本机私有环境变量与密钥请写入 `~/.zshrc.local` 与 `~/.gitconfig.local`（不会被纳入 Git 追踪）。更多格式细节详见 [清单与架构参考](./customization.md)。
