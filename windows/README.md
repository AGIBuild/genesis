# Windows

## 目录与分层架构

```text
windows/
├── Setup.ps1                   # 组合根（Composition Root）：参数绑定与依赖反转装配
├── catalog/
│   └── software.json           # 单一声明式软件目录（WinGet ID、.NET 工具、注册表/命令检测、官方下载源、用途说明）
├── config/
│   └── Profile.ps1             # PowerShell 配置模板（自动配置 ~/.dotnet/tools PATH 并加载 Profile.local.ps1）
└── lib/
    ├── Registry.ps1            # 端口与插件注册表：Provider 策略、Detector 责任链、Config 策略与 Presenter 事件总线
    ├── Domain.ps1              # 纯领域层：目录规格校验（防版本号写死 Specification）、分组/ID 过滤、渠道决策
    ├── UseCases.ps1            # 纯用例层：零 Write-Host/零 ANSI 依赖，通过事件端口与策略注册表编排 Plan/Install/Check
    ├── Adapters.ps1            # 适配器插件层：WinGet 动态通配解析、进程 PATH 热同步、.NET CLI、卸载注册表、Git 身份
    └── ConsoleUI.ps1           # 表现与交互层：语义色彩、Console Presenter、方向键+空格对齐 TUI 与汇总报告
```

## 新机上手（交互式向导）

1. 完成 Windows 初始化，确认 `winget --version` 可用（若缺失，参照 [微软 WinGet 指南](https://learn.microsoft.com/windows/package-manager/winget/) 更新 App Installer）。首次使用 WinGet 如需接受源协议，先运行一次 `winget list --source winget`。
2. 打开 Windows PowerShell 5.1 或 PowerShell 7，进入仓库根目录：

   ```powershell
   .\windows\Setup.ps1 -Action Setup
   ```

向导流程与体验：

1. **自动安装阶段（WinGet，方向键 + 空格多选）**：通过单次 `winget export --include-versions` JSON 快照（避免中英文表头差异和窄终端 ID 截断问题，同时回退支持精确 `winget list` 与系统卸载注册表检测）展示所有软件状态，以**绿色**标识已安装、**青色**标识版本号、**黄色**标识未安装、**亮品红**标识已勾选。使用 `↑`/`↓`（或 `k`/`j`）移动光标、`Space` 勾选/取消、`a` 全选切换、`Enter` 确认（未勾选直接回车即跳过）、`q` 或 `Esc` 退出。
2. **官方下载阶段（Installer / 官网）**：自动阶段完成后重新刷新已安装状态，仅对尚未安装且配置了官方下载项的应用（如 Chrome、VS Code、网易云音乐）提供选择，自动下载启动官方安装包或打开官方下载页。
3. **阶段三：工具配置与系统个性化（逐项勾选，绝不覆盖已有配置）**：将 `$PROFILE.CurrentUserAllHosts`、Git 别名与工作流、PSReadLine 预测与历史、.NET 环境与 HTTPS 证书、编辑器扩展、Windows 开发者偏好逐项列出。本机已存在的配置文件直接标记为 `existing file preserved` 保留不动；仅对缺失项支持通过 `↑`/`↓` + `Space` 单独勾选创建。

## 按参数运行（非交互 / 自动化）

```powershell
.\windows\Setup.ps1 -Action Plan -Profile DotNet,Dev
.\windows\Setup.ps1 -Action Install -Profile DotNet,Dev,Personal
.\windows\Setup.ps1 -Action Install -Profile Personal -AppSource Official
.\windows\Setup.ps1 -Action Install -Only dotnet-sdk,dotnet-ef,node,pnpm -ConfigureShell
.\windows\Setup.ps1 -Action Install -Only git -Personalize git_aliases,git_workflow,git_bc,gitignore_global,ps_readline,ps_history,ps_fzf_aliases,dotnet_env,pnpm_shortcuts
.\windows\Setup.ps1 -Action Check -Profile DotNet,Dev -ConfigureShell
```

- 默认始终包含 `base` 分组；`-Profile` 支持 [catalog/software.json](catalog/software.json) 中的任意分组（内置 `base`、`dotnet`、`ai`、`dev`、`personal`）；`-Only` 可按软件 `id` 精确筛选。
- 自动安装前会先执行 `winget source update` 刷新最新包索引，并对 `.*` 通配包 ID（如 `Microsoft.DotNet.SDK.*`、`ScooterSoftware.BeyondCompare.*`）自动检索并选择最高正式版主版本号安装（禁止在清单中硬编码具体版本或年份）；随后自动检测 `dotnet` 并安装所选的 `.NET Global Tools` 最新稳定版。
- `Install` 使用 `--no-upgrade` 只补装缺失软件，单个包安装失败不会中断后续软件，并在退出时返回非零状态码。

## 如何添加新软件或新分组

编辑 [catalog/software.json](catalog/software.json)，新增一个对象即可（无需改脚本）：

```json
{
  "id": "firefox",
  "name": "Mozilla Firefox",
  "profile": "personal",
  "winget": "Mozilla.Firefox",
  "detectName": "Mozilla Firefox",
  "officialUrl": "https://www.mozilla.org/firefox/new/",
  "desc": "注重隐私保护的现代网页浏览器"
}
```

- `winget` / `dotnetTool`（可选）：分别配置 WinGet 精确包 ID 或 `.NET` 全局工具包名，自动进入第一阶段。
- `installerUrl` / `officialUrl`（可选，至少配置一种安装方式）：配置后进入第二阶段官方下载。若填写 `installerUrl`（HTTPS `.exe`/`.msi`），请同时提供 `officialUrl` 作为失败兜底页面。
- `detectName` / `dotnetSdk`（可选）：分别通过 Windows「已安装应用」注册表正则或 `dotnet --list-sdks` 主版本号识别非 WinGet 渠道手动安装的软件版本。

## 手动恢复与验收

- 登录微软账号、密码管理器与开发工具；恢复 SSH 密钥与应用数据。
- 新开终端让 PATH 生效，运行 `.\windows\Setup.ps1 -Action Check -Profile Dev` 验收。
