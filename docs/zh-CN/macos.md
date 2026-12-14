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
# 方式一：未克隆新机零 Git 一键安装并启动（下载并校验 GitHub Release）
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh

# 方式二：克隆仓库根目录本地启动（免下载 Release；支持传入角色预设并保留交互自由选择权）
./install.sh
./install.sh --profile fullstack
```

交互向导分角色预选与三阶段引导装机：
0. **角色预设选择（Role Preset）**：可交互选择 `fullstack`、`dotnet`、`frontend`、`ai-creator`、`minimal` 或 `custom`（也可命令行直接传 `--profile <角色>`），自动预勾选推荐项，同时**完整展示全部软件与 AI Skills 供你自由勾选或取消**。
1. **自动安装软件与 AI Skills**：列出内置分类（`base`、`dotnet`、`ai`、`ai-skills`、`dev`、`personal`、`shell`），自动跳过本机已装工具与已追踪 Skill；用 `↑`/`↓` 移动、`Space` 单选、`g` 整组切换、`a` 全选、`Enter` 执行，并实时显示安装进度看板。
2. **官方下载兜底**：对仍未安装的桌面应用，可按需勾选自动下载打开官方常青 `.dmg` 或官方下载页。
3. **工具配置与系统个性化**：按需启用 Git 别名与工作流、Oh My Zsh 插件与历史隐私过滤、`.NET` 环境与开发证书、VS Code / Cursor 扩展及 macOS 开发者系统偏好。本机已有配置文件一律保留不覆盖。

---

## 3. 命令行参数参考

```sh
# 只读预览角色预设或指定分组状态
./install.sh plan --profile fullstack --personalize all

# 按角色预设或指定软件 / AI Skill ID 安装（自动补齐缺失前置依赖）
./install.sh apply --profile ai-creator
./install.sh apply --only ambitious-ai,ffmpeg-skill --packages-only

# 将本机已安装的全局 AI Skills 一键升级至最新版本
./install.sh apply --only git,node --upgrade-skills --packages-only

# 装机验收检查
./install.sh check --profile dotnet
```

| 参数 | 说明 |
| :--- | :--- |
| `--profile <角色或分组,...>` | 指定角色预设（`fullstack`/`dotnet`/`frontend`/`ai-creator`/`minimal`）或分类（`base`/`ai`/`ai-skills`/`dev`/`personal`/`shell`）；交互模式下作为初始预勾选项 |
| `--only <id,...>` | 仅处理（或在交互模式下预勾选）指定的软件 / Skill ID |
| `--personalize <key,...\|all>` | 执行（或在交互模式下预勾选）指定的非破坏性配置项或 `all` |
| `--app-source <brew\|official>` | 优先使用 Homebrew（默认 `brew`）或官方安装包/下载页（`official`） |
| `--oh-my-zsh` | 叠加 `shell` 分组的快捷参数 |
| `--packages-only` | 仅处理软件与 AI Skills，跳过配置文件检查 |
| `--upgrade-skills` | 执行 `npx skills update -g -y` 将已安装的全局 AI Skills 升级至最新版本 |

---

## 4. 角色预设、软件分类与个性化配置项

### 内置角色预设（[macos/catalog/roles.list](../../macos/catalog/roles.list)）

| 角色 | 面向场景 |
| :--- | :--- |
| `fullstack` | 全栈研发（`.NET` + 前端 `Node.js`/`pnpm` + 容器数据库 + AI 工作台 + 核心研发 Skills） |
| `dotnet` | `.NET` 后端与桌面研发（`.NET` 全家桶 + `VS Code` / `OrbStack` / `DBeaver` / `Bruno` / `Beyond Compare` + 架构 Skills） |
| `frontend` | 现代前端研发（`mise`、`Node.js`、`pnpm`、`VS Code`、`Chrome`、`modern-web-guidance`、`ambitious-ai`、`find-skills`） |
| `ai-creator` | AI 智能体与多模态创作者（AI 编程工作台全家桶 + `FFmpeg`/`yt-dlp` + **全部 19 个全局 `ai-skills`**） |
| `minimal` | 极简命令行基础环境（`chezmoi`、`git`、`ripgrep`、`gh`、`jq`、`fzf`、`fd`、`bat`） |

### 内置软件与 AI Skills 分类

| 分类 | 代表项 |
| :--- | :--- |
| `base` | `chezmoi`、`git`、`ripgrep` |
| `dotnet` | `.NET SDK`、`ILSpy`、`dotnet-ef`、`dotnet-outdated`、`dotnet-counters`、`dotnet-trace`、`dotnet-dump` |
| `ai` | `GitHub Copilot CLI`、`Cursor`、`Cursor CLI`、`DeepSeek Harness`、`Bionic` |
| `ai-skills` | `ambitious-ai`、`archify`、`book-to-skill`、`dotnet-skills`、`drawio-skill`、`explainer-video-skills`、`ffmpeg-skill`、`find-skills`、`frontend-design`、`humanizer`、`i-have-adhd`、`impeccable`、`last30days`、`modern-web-guidance`、`motion-skills`、`openmotion`、`ponytail`、`ui-ux-pro-max`、`web-animation-skills` |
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
