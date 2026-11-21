# macOS

## 目录与分层架构

```text
macos/
├── bootstrap.sh                # 组合根（Composition Root）：参数路由与依赖反转装配
├── catalog/
│   └── software.list           # 单一声明式软件目录（分组、自动源、检测规则、官方下载源、一句话说明）
├── dotfiles/                   # 非破坏性（noclobber）配置模板：dot_zshrc 与 dot_gitconfig
└── lib/
    ├── domain/                 # 纯领域与端口层：目录规格守卫（catalog.sh）、插件注册表与 Presenter 端口（registry.sh）
    ├── usecases/               # 纯用例编排层（setup_service.sh）：零 ANSI/零 UI 耦合，通过策略优先级与责任链驱动安装检测
    ├── adapters/               # 基础设施插件层：自注册 Provider/Detector/Config 策略（system/homebrew/dotnet/git_repo/dotfiles）
    └── ui/                     # 表现与交互层：主题（theme.sh）、事件 Presenter（presenter.sh）、TUI 多选组件（tui.sh）、向导（console.sh）
```

## 新机上手（交互式向导）

1. 完成 macOS 初始化，以日常用户登录。按需运行 `xcode-select --install`，并按 [Homebrew 官网](https://brew.sh/) 安装 Homebrew。即使尚未安装 Homebrew，也可先进入向导使用官方下载阶段。
2. 获取 GENESIS 仓库（私有仓库请先完成认证，不要在仓库内保存凭据）。
3. 在仓库根目录执行：

   ```sh
   ./macos/bootstrap.sh setup
   ```

向导包含四个清晰步骤，并最终打印执行汇总：

1. **环境预检**：检查 macOS 版本与架构、Homebrew、Xcode CLT（避免未安装 CLT 时误触系统弹窗）以及本机 Git 身份状态。
2. **阶段一：自动安装（方向键 + 空格多选）**：按分组（`base`、`dotnet`、`ai`、`dev`、`personal`、`shell`）展示所有支持自动安装的软件，使用不同文本颜色清晰区分状态（支持 `NO_COLOR` 环境变量禁用颜色）：
   - **绿色 `[✓] ... installed`** + **青色版本号**：已安装项（光标自动跳过，避免误重装）
   - **黄色 `not installed`**：待安装可选项
   - **亮品红 `[●] ... selected`**：当前已勾选待装项
   - **按键操作**：`↑`/`↓`（或 `k`/`j`）移动光标，`Space` 勾选/取消当前项，`g` 切换当前整组，`a` 全选/全不选，`Enter` 确认选择（未勾选任何项时回车即跳过本阶段），`q` 或 `Esc` 安全退出。
   确认后展示实时安装状态看板（实时下载体积/速率、解压、安装完成），单个软件失败不会中断其余软件。
3. **阶段二：官方下载安装**：自动安装后自动刷新检测状态（例如刚通过 Homebrew 装好 Chrome，此处直接显示已安装版本，不再重复编号）。选择后，固定链接的官方安装包会自动下载、标记 `com.apple.quarantine`（触发 macOS Gatekeeper 签名校验）并打开；动态版本应用会打开官方下载页。
4. **阶段三：工具配置与系统个性化（逐项勾选，绝不覆盖已有配置）**：将点文件、Git 别名与工作流、Zsh 插件与历史、.NET 环境与 HTTPS 证书、编辑器扩展、macOS 开发者偏好等逐项列出：
   - 本机**已存在**的配置文件直接显示绿色 `[✓] ... — installed · existing file preserved`，光标自动跳过，**绝不覆盖你原有的配置**。
   - 仅当某项**缺失**时，才提供复选框供你通过 `↑`/`↓` + `Space` 逐个勾选创建。

## 按参数运行（非交互 / 自动化）

```sh
./macos/bootstrap.sh plan --profile dotnet --profile dev
./macos/bootstrap.sh apply --profile dotnet --profile dev --profile personal
./macos/bootstrap.sh apply --profile personal --app-source official --oh-my-zsh --packages-only
./macos/bootstrap.sh apply --only dotnet-sdk,dotnet-ef,node,pnpm --packages-only
./macos/bootstrap.sh apply --personalize git_aliases,git_workflow,git_bc,gitignore_global,omz_plugins,zsh_history,zsh_fzf_aliases,dotnet_env,mise_pnpm --only git
./macos/bootstrap.sh check --profile dotnet --profile dev
```

- 默认包含 `base` 分组；`--profile <分组>` 可叠加任意在 [catalog/software.list](catalog/software.list) 中定义的分组（内置 `base`、`dotnet`、`ai`、`dev`、`personal`、`shell`）；`--only <id,...>` 可精确指定软件 ID。
- 安装前会自动执行 `brew update --quiet` 同步最新公式库，并按**包管理器（Homebrew）优先 → `.NET Global Tools`（`dotnet tool install --global`）次之**的顺序执行，确保始终安装上游最新正式版；领域层禁止硬编码 `@版本号` 或带版本号的 DMG 链接。全新机器上同时勾选 `.NET SDK` 与 `dotnet-ef` / `dotnet-counters` 等全局工具即可一次到位。
- `--app-source official` 将具备官方下载源的应用切换为官方 DMG 或官网引导，基础命令行公式仍使用 Homebrew。
- `--oh-my-zsh` 等价于叠加 `shell` 分组（浅克隆官方仓库，不执行远程安装脚本，不覆盖 `.zshrc`）。
- `--packages-only` 跳过配置文件步骤。

## 如何添加新软件或新分组

只需编辑 [catalog/software.list](catalog/software.list)，无需修改任何脚本代码。每行 8 列（竖线分隔，两侧空格自动忽略，第 8 列用途描述会对齐展示在交互菜单与预览中）：

```text
id | 显示名称 | 分组 | 自动安装源 | 已安装版本检测 | 官方固定 DMG | 官方下载页 | 一句话用途说明
```

- **命令行工具**：`jq | jq | dev | brew:jq | formula:jq | - | - | 命令行 JSON 解析、过滤与格式化利器`
- **.NET 全局工具**：`dotnet-ef | dotnet-ef | dotnet | dotnet-tool:dotnet-ef | dotnet-tool:dotnet-ef | - | - | Entity Framework Core 数据库迁移与脚手架工具`
- **双渠道桌面应用**：`chrome | Google Chrome | personal | cask:google-chrome | app:Google Chrome.app | https://.../googlechrome.dmg | https://www.google.com/chrome/ | 主力前端调试与日常网页浏览器`
- **仅官网下载应用**：`netease-music | 网易云音乐 | personal | - | app:NeteaseMusic.app | - | https://music.163.com/#/download | 在线音乐流媒体与歌单桌面客户端`
- **新增自定义分组**：直接在第 3 列填写新分组名（如 `work`），向导和 `--profile work` 即自动支持。

## 本机例外与手动验收

- 本机私有 Zsh 配置写入 `~/.zshrc.local`；本机 Git 身份写入 `~/.gitconfig.local`。
- 登录 Apple ID、密码管理器、SSH 密钥、应用数据及公司 VPN/MDM 请手动恢复。
- 打开新终端确认 Zsh、`git config --get user.email` 和已装应用正常运行，并用 `./macos/bootstrap.sh check` 验收。
