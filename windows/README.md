# Windows 使用说明

## 前置准备

1. 确认终端可运行 `winget --version`（若缺失，参照 [微软 WinGet 指南](https://learn.microsoft.com/windows/package-manager/winget/) 更新 App Installer）。首次使用如需接受源协议，先运行一次 `winget list --source winget`。
2. 打开 Windows PowerShell 5.1 或 PowerShell 7 进入仓库根目录。

## 交互式安装（推荐）

```powershell
.\windows\Setup.ps1 -Action Setup
```

向导分三步引导完成装机：
1. **自动安装软件**：列出内置分组（`base`、`dotnet`、`ai`、`dev`、`personal`）及本机已装版本号；使用 `↑`/`↓` 移动、`Space` 单选、`g` 整组切换、`a` 全选、`Enter` 开始安装，实时刷新状态看板。
2. **官方下载引导**：对尚未安装的应用，可勾选启动官方安装包或打开官方下载页。
3. **工具配置与系统个性化**：按需勾选 PowerShell Profile、Git 别名与分支策略、`PSReadLine` 预测补全与历史隐私过滤、`.NET` 环境与 HTTPS 证书、VS Code / Cursor 扩展及 Windows 开发者系统偏好。本机已有配置文件一律保留不覆盖。

## 命令行模式

```powershell
# 预览缺失软件与个性化项（只读）
.\windows\Setup.ps1 -Action Plan -Profile DotNet,AI,Dev -Personalize all

# 按分组或软件 ID 安装
.\windows\Setup.ps1 -Action Install -Profile DotNet,Dev
.\windows\Setup.ps1 -Action Install -Only dotnet-sdk,dotnet-ef,node,pnpm -ConfigureShell

# 指定执行个性化配置项
.\windows\Setup.ps1 -Action Install -Only git -Personalize git_aliases,git_workflow,git_bc,gitignore_global,ps_readline

# 验收检查
.\windows\Setup.ps1 -Action Check -Profile DotNet,Dev -ConfigureShell
```

常用参数：
- `-Profile <分组,...>`：叠加软件分组（默认始终包含 `base`）
- `-Only <id,...>`：仅处理指定的软件 ID
- `-AppSource Official`：优先使用官方安装包或官方下载页
- `-ConfigureShell`：包含当前 PowerShell 版本的 `$PROFILE.CurrentUserAllHosts`
- `-Personalize <key,...|all>`：指定运行配置/个性化项

## 添加或修改软件

编辑 [catalog/software.json](./catalog/software.json)，新增对象即可（请勿写死具体版本号；按大版本拆分的 WinGet 包可使用 `.*` 通配自动安装最新正式大版本）：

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

本机私有配置可写在 PowerShell Profile 同目录的 `Profile.local.ps1` 与 `~/.gitconfig.local`，不会进入仓库。
