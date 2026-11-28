# macOS 使用说明

## 前置准备

1. 按需安装命令行工具：`xcode-select --install`
2. 按 [Homebrew 官网](https://brew.sh/) 安装 Homebrew。

## 交互式安装（推荐）

在仓库根目录执行：

```sh
./macos/bootstrap.sh setup
```

向导分三步引导完成装机：
1. **自动安装软件**：列出所有内置分组（`base`、`dotnet`、`ai`、`dev`、`personal`、`shell`），自动跳过已安装项；用 `↑`/`↓` 移动、`Space` 单选、`g` 整组切换、`a` 全选、`Enter` 开始安装，并实时展示下载与安装进度。
2. **官方下载引导**：对仍未安装的应用，可按需勾选自动下载打开官方安装包或官方下载页。
3. **工具配置与系统个性化**：按需勾选 Git 别名与分支策略、Oh My Zsh 插件与历史隐私过滤、`.NET` 环境与 HTTPS 证书、VS Code / Cursor 扩展、macOS 开发者系统偏好。本机已有配置文件一律保留不覆盖。

## 命令行模式

```sh
# 预览缺失软件与个性化项（只读）
./macos/bootstrap.sh plan --profile dotnet --profile ai --profile dev --personalize all

# 按分组或按软件 ID 安装
./macos/bootstrap.sh apply --profile dotnet --profile dev
./macos/bootstrap.sh apply --only dotnet-sdk,dotnet-ef,node,pnpm --packages-only

# 指定执行个性化配置项
./macos/bootstrap.sh apply --only git --personalize git_aliases,git_workflow,git_bc,gitignore_global,omz_plugins

# 验收检查
./macos/bootstrap.sh check --profile dotnet --profile dev
```

常用参数：
- `--profile <分组>`：叠加软件分组（默认始终包含 `base`）
- `--only <id,...>`：仅处理指定的软件 ID
- `--app-source official`：优先使用官方安装包或官网下载页
- `--personalize <key,...|all>`：指定运行配置/个性化项
- `--packages-only`：仅处理软件，跳过配置文件检查

## 添加或修改软件

编辑 [catalog/software.list](./catalog/software.list)，每行 8 列（竖线分隔，请勿写死具体版本号）：

```text
id | 显示名称 | 分组 | 自动安装源 | 已安装检测规则 | 官方常青安装包 | 官方下载页 | 一句话用途说明
```

示例：
- 命令行工具：`jq | jq | dev | brew:jq | formula:jq | - | - | 命令行 JSON 解析与格式化工具`
- 桌面应用：`chrome | Google Chrome | personal | cask:google-chrome | app:Google Chrome.app | https://dl.google.com/chrome/mac/universal/stable/GGRO/googlechrome.dmg | https://www.google.com/chrome/ | 主力网页浏览器`
- `.NET` 全局工具：`dotnet-ef | dotnet-ef | dotnet | dotnet-tool:dotnet-ef | dotnet-tool:dotnet-ef | - | - | EF Core 数据库迁移工具`

本机私有配置可写在 `~/.zshrc.local` 与 `~/.gitconfig.local`，不会进入仓库。
