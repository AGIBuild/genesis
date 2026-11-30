# Adapter layer: non-destructive Windows tool configurations, PowerShell modules, editor extensions, and OS developer preferences.

function Test-GenesisGitInclude {
    param([Parameter(Mandatory)][string]$IncludePath)
    $gitCmd = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $gitCmd) { return $false }
    $gitconfig = Join-Path $HOME '.gitconfig'
    if (-not (Test-Path -LiteralPath $gitconfig -PathType Leaf)) { return $false }
    $PSNativeCommandUseErrorActionPreference = $false
    $all = @(& $gitCmd.Source config --file $gitconfig --get-all include.path 2>$null)
    return ($all -contains $IncludePath)
}

function Add-GenesisGitInclude {
    param([Parameter(Mandatory)][string]$IncludePath)
    $gitCmd = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $gitCmd) { return $false }
    $gitconfig = Join-Path $HOME '.gitconfig'
    if (Test-GenesisGitInclude -IncludePath $IncludePath) { return $true }
    $PSNativeCommandUseErrorActionPreference = $false
    & $gitCmd.Source config --file $gitconfig --add include.path $IncludePath
    return ($LASTEXITCODE -eq 0)
}

function Ensure-GenesisPowerShellModuleLoader {
    $modDir = Join-Path (Join-Path (Join-Path $HOME '.config') 'genesis') 'pwsh.d'
    [void][IO.Directory]::CreateDirectory($modDir)
    if (-not $PROFILE.CurrentUserAllHosts) { return $modDir }

    $target = $PROFILE.CurrentUserAllHosts
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $target))
    if ((Test-Path -LiteralPath $target -PathType Leaf) -and
        ([string](Get-Content -LiteralPath $target -Raw) -like '*.config*genesis*pwsh.d*')) {
        return $modDir
    }

    $hook = @"

# >>> GENESIS modular PowerShell config >>>
`$genesisPwshDir = Join-Path `$HOME '.config\genesis\pwsh.d'
if (Test-Path -LiteralPath `$genesisPwshDir -PathType Container) {
    Get-ChildItem -LiteralPath `$genesisPwshDir -Filter '*.ps1' | Sort-Object Name | ForEach-Object { . `$_.FullName }
}
Remove-Variable genesisPwshDir -ErrorAction SilentlyContinue
# <<< GENESIS modular PowerShell config <<<
"@
    Add-Content -LiteralPath $target -Value $hook -Encoding UTF8
    return $modDir
}

function Test-GenesisPowerShellModuleLoader {
    if (-not $PROFILE.CurrentUserAllHosts) { return $true }
    $target = $PROFILE.CurrentUserAllHosts
    if (-not (Test-Path -LiteralPath $target -PathType Leaf)) { return $false }
    return ([string](Get-Content -LiteralPath $target -Raw) -like '*.config*genesis*pwsh.d*')
}

function Test-GenesisManagedFileMatches {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$ExpectedContent
    )
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    $actual = ([string](Get-Content -LiteralPath $Path -Raw -Encoding UTF8)).Replace("`r`n", "`n").TrimEnd()
    $expected = $ExpectedContent.Replace("`r`n", "`n").TrimEnd()
    return ($actual -ceq $expected)
}

function Get-GenesisManagedGitIncState {
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter(Mandatory)][string]$IncludePath,
        [Parameter(Mandatory)][string]$ExpectedContent,
        [Parameter(Mandatory)][string]$ConfiguredNote
    )
    if (-not (Get-Command git -CommandType Application -ErrorAction SilentlyContinue)) { return 'unavailable:git not available' }
    $hasInclude = Test-GenesisGitInclude -IncludePath $IncludePath
    if (-not (Test-Path -LiteralPath $FilePath -PathType Leaf) -and -not $hasInclude) {
        return 'missing'
    }
    if ((Test-GenesisManagedFileMatches -Path $FilePath -ExpectedContent $ExpectedContent) -and $hasInclude) {
        return "configured:$ConfiguredNote"
    }
    return "outdated:$ConfiguredNote"
}

function Get-GenesisManagedPwshModState {
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter(Mandatory)][string]$ExpectedContent,
        [Parameter(Mandatory)][string]$ConfiguredNote
    )
    if (-not (Test-Path -LiteralPath $FilePath -PathType Leaf)) { return 'missing' }
    if ((Test-GenesisManagedFileMatches -Path $FilePath -ExpectedContent $ExpectedContent) -and (Test-GenesisPowerShellModuleLoader)) {
        return "configured:$ConfiguredNote"
    }
    return "outdated:$ConfiguredNote"
}

function Find-WindowsVSCodeCli {
    $cmd = Get-Command code.cmd -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $cmd) { $cmd = Get-Command code -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1 }
    if ($cmd) { return $cmd.Source }
    if ($env:LOCALAPPDATA) {
        $p = Join-Path $env:LOCALAPPDATA 'Programs\Microsoft VS Code\bin\code.cmd'
        if (Test-Path -LiteralPath $p -PathType Leaf) { return $p }
    }
    return $null
}

function Find-WindowsCursorCli {
    $cmd = Get-Command cursor.cmd -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $cmd) { $cmd = Get-Command cursor -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1 }
    if ($cmd) { return $cmd.Source }
    if ($env:LOCALAPPDATA) {
        $p = Join-Path $env:LOCALAPPDATA 'Programs\cursor\resources\app\bin\cursor.cmd'
        if (Test-Path -LiteralPath $p -PathType Leaf) { return $p }
    }
    return $null
}

function Register-GenesisPersonalizationPlugins {
    param([Parameter(Mandatory)][string]$ScriptRoot)

    $script:GenesisWindowsRoot = $ScriptRoot
    $script:GenesisP13nContent = @{}

    # --- #5: Global ~/.gitignore_global ---
    Register-GenesisConfigTarget -Key 'gitignore_global' -Group 'dotfiles' `
        -Label '~/.gitignore_global' -Description '全局忽略 Thumbs.db、.DS_Store、.vs/.idea 与本地环境文件' `
        -InteractiveOnly $true `
        -GetState {
            $gitCmd = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
            if (-not $gitCmd) { return 'unavailable:git not available' }
            $gitconfig = Join-Path $HOME '.gitconfig'
            $ignoreFile = Join-Path $HOME '.gitignore_global'
            $PSNativeCommandUseErrorActionPreference = $false
            $cur = (& $gitCmd.Source config --file $gitconfig --get core.excludesfile 2>$null | Select-Object -First 1)
            if ((Test-Path -LiteralPath $ignoreFile -PathType Leaf) -and $cur) { return "configured:$cur" }
            return 'missing'
        } `
        -ApplyIfMissing {
            $gitCmd = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
            if (-not $gitCmd) { throw 'git is required.' }
            $src = Join-Path (Join-Path $script:GenesisWindowsRoot 'config') 'gitignore_global'
            $dst = Join-Path $HOME '.gitignore_global'
            if (-not (Test-Path -LiteralPath $dst)) { [IO.File]::Copy($src, $dst, $false) }
            $gitconfig = Join-Path $HOME '.gitconfig'
            $PSNativeCommandUseErrorActionPreference = $false
            $cur = (& $gitCmd.Source config --file $gitconfig --get core.excludesfile 2>$null | Select-Object -First 1)
            if (-not $cur) { & $gitCmd.Source config --file $gitconfig core.excludesfile '~/.gitignore_global' }
            return '~/.gitignore_global'
        }

    # --- #1: Git Aliases (Pro Git Book + workflow extensions) ---
    $script:GenesisP13nContent['git_aliases'] = @"
# Managed by GENESIS — canonical Pro Git Book aliases (https://git-scm.com/book/ms/v2/Git-Basics-Git-Aliases) + extensions
[alias]
    co = checkout
    br = branch
    ci = commit
    st = status
    unstage = reset HEAD --
    last = log -1 HEAD
    visual = !gitk
    p = pull
    sw = switch
    cob = switch -c
    cm = commit -m
    ca = commit --amend --no-edit
    undo = reset --soft HEAD~1
    lg = log --graph --abbrev-commit --decorate --format=format:%C(auto)%h%d %s %C(dim)(%cr, %an) --all
"@
    Register-GenesisConfigTarget -Key 'git_aliases' -Group 'git' `
        -Label 'Git Aliases' -Description '配置 Pro Git 官方经典别名 (co/br/ci/st/unstage/last) 与扩展短命令' `
        -InteractiveOnly $true `
        -GetState {
            $inc = Join-Path (Join-Path (Join-Path $HOME '.config') 'genesis') 'git-aliases.inc'
            return (Get-GenesisManagedGitIncState -FilePath $inc -IncludePath '~/.config/genesis/git-aliases.inc' `
                -ExpectedContent $script:GenesisP13nContent['git_aliases'] -ConfiguredNote 'Pro Git + workflow aliases')
        } `
        -ApplyIfMissing {
            $dir = Join-Path (Join-Path $HOME '.config') 'genesis'
            [void][IO.Directory]::CreateDirectory($dir)
            $inc = Join-Path $dir 'git-aliases.inc'
            $script:GenesisP13nContent['git_aliases'] | Set-Content -LiteralPath $inc -Encoding UTF8
            if (-not (Add-GenesisGitInclude -IncludePath '~/.config/genesis/git-aliases.inc')) { throw 'Failed to register git-aliases.inc' }
            return 'Git Aliases'
        }

    # --- #2: Git Workflow ---
    $script:GenesisP13nContent['git_workflow'] = @"
[init]
    defaultBranch = main
[pull]
    rebase = true
[rebase]
    autoStash = true
[push]
    autoSetupRemote = true
[fetch]
    prune = true
"@
    Register-GenesisConfigTarget -Key 'git_workflow' -Group 'git' `
        -Label 'Git Workflow' -Description '默认 main 分支、pull 自动变基暂存与 push 自动关联远程分支' `
        -InteractiveOnly $true `
        -GetState {
            $inc = Join-Path (Join-Path (Join-Path $HOME '.config') 'genesis') 'git-workflow.inc'
            return (Get-GenesisManagedGitIncState -FilePath $inc -IncludePath '~/.config/genesis/git-workflow.inc' `
                -ExpectedContent $script:GenesisP13nContent['git_workflow'] -ConfiguredNote 'rebase + autoStash + autoSetupRemote')
        } `
        -ApplyIfMissing {
            $dir = Join-Path (Join-Path $HOME '.config') 'genesis'
            [void][IO.Directory]::CreateDirectory($dir)
            $inc = Join-Path $dir 'git-workflow.inc'
            $script:GenesisP13nContent['git_workflow'] | Set-Content -LiteralPath $inc -Encoding UTF8
            if (-not (Add-GenesisGitInclude -IncludePath '~/.config/genesis/git-workflow.inc')) { throw 'Failed to register git-workflow.inc' }
            return 'Git Workflow'
        }

    # --- #4: Git Beyond Compare Integration ---
    $script:GenesisP13nContent['get_git_bc'] = {
        $bcPathLine = ''
        if ($env:ProgramFiles) {
            $bcCandidates = @(Get-ChildItem -LiteralPath $env:ProgramFiles -Filter 'Beyond Compare*' -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
            foreach ($c in $bcCandidates) {
                $exe = Join-Path $c.FullName 'BComp.exe'
                if (Test-Path -LiteralPath $exe -PathType Leaf) {
                    $escaped = $exe.Replace('\', '/')
                    $bcPathLine = "    path = `"$escaped`""
                    break
                }
            }
        }
        @"
[diff]
    tool = bc
[difftool]
    prompt = false
[difftool "bc"]
    trustExitCode = true
$bcPathLine
[merge]
    tool = bc
[mergetool]
    prompt = false
    keepBackup = false
[mergetool "bc"]
    trustExitCode = true
$bcPathLine
"@
    }
    Register-GenesisConfigTarget -Key 'git_bc' -Group 'git' `
        -Label 'Git Beyond Compare' -Description '将 Beyond Compare 配置为 Git 默认图形化 Diff / Merge 工具' `
        -InteractiveOnly $true `
        -GetState {
            $inc = Join-Path (Join-Path (Join-Path $HOME '.config') 'genesis') 'git-bc.inc'
            return (Get-GenesisManagedGitIncState -FilePath $inc -IncludePath '~/.config/genesis/git-bc.inc' `
                -ExpectedContent (& $script:GenesisP13nContent['get_git_bc']) -ConfiguredNote 'diff.tool & merge.tool = bc')
        } `
        -ApplyIfMissing {
            $dir = Join-Path (Join-Path $HOME '.config') 'genesis'
            [void][IO.Directory]::CreateDirectory($dir)
            $inc = Join-Path $dir 'git-bc.inc'
            (& $script:GenesisP13nContent['get_git_bc']) | Set-Content -LiteralPath $inc -Encoding UTF8
            if (-not (Add-GenesisGitInclude -IncludePath '~/.config/genesis/git-bc.inc')) { throw 'Failed to register git-bc.inc' }
            return 'Git Beyond Compare'
        }

    # --- #9: PowerShell PSReadLine Prediction & Keybindings ---
    $script:GenesisP13nContent['ps_readline'] = @'
if (Get-Module -ListAvailable -Name PSReadLine) {
    try { Set-PSReadLineOption -PredictionSource HistoryAndPlugin -ErrorAction Stop } catch {}
    Set-PSReadLineKeyHandler -Key UpArrow -Function HistorySearchBackward
    Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward
    Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
}
'@
    Register-GenesisConfigTarget -Key 'ps_readline' -Group 'shell & runtime' `
        -Label 'PSReadLine Prediction' -Description '开启历史预测补全、上下键前缀搜索与 Tab 可视化菜单补全' `
        -InteractiveOnly $true `
        -GetState {
            $mod = Join-Path (Join-Path (Join-Path (Join-Path $HOME '.config') 'genesis') 'pwsh.d') '10-psreadline.ps1'
            return (Get-GenesisManagedPwshModState -FilePath $mod -ExpectedContent $script:GenesisP13nContent['ps_readline'] -ConfiguredNote 'HistoryAndPlugin + MenuComplete')
        } `
        -ApplyIfMissing {
            $modDir = Ensure-GenesisPowerShellModuleLoader
            $mod = Join-Path $modDir '10-psreadline.ps1'
            $script:GenesisP13nContent['ps_readline'] | Set-Content -LiteralPath $mod -Encoding UTF8
            return 'PSReadLine Prediction'
        }

    # --- #11: PowerShell Large History & Space-Prefix Privacy ---
    $script:GenesisP13nContent['ps_history'] = @'
if (Get-Module -ListAvailable -Name PSReadLine) {
    Set-PSReadLineOption -MaximumHistoryCount 50000 -HistoryNoDuplicates
    Set-PSReadLineOption -AddToHistoryHandler {
        param([string]$line)
        return (-not $line.StartsWith(' '))
    }
}
'@
    Register-GenesisConfigTarget -Key 'ps_history' -Group 'shell & runtime' `
        -Label 'PowerShell History' -Description '50,000 条去重历史 + 空格开头敏感命令自动不记入历史' `
        -InteractiveOnly $true `
        -GetState {
            $mod = Join-Path (Join-Path (Join-Path (Join-Path $HOME '.config') 'genesis') 'pwsh.d') '15-history.ps1'
            return (Get-GenesisManagedPwshModState -FilePath $mod -ExpectedContent $script:GenesisP13nContent['ps_history'] -ConfiguredNote '50k dedup + space-prefix filter')
        } `
        -ApplyIfMissing {
            $modDir = Ensure-GenesisPowerShellModuleLoader
            $mod = Join-Path $modDir '15-history.ps1'
            $script:GenesisP13nContent['ps_history'] | Set-Content -LiteralPath $mod -Encoding UTF8
            return 'PowerShell History'
        }

    # --- #10: fzf + bat + fd Shell Integration & Aliases ---
    $script:GenesisP13nContent['ps_fzf_aliases'] = @'
if (Get-Command fd -CommandType Application -ErrorAction SilentlyContinue) {
    $env:FZF_DEFAULT_COMMAND = 'fd --type f --hidden --follow --exclude .git'
    $env:FZF_CTRL_T_COMMAND = $env:FZF_DEFAULT_COMMAND
}
if (Get-Command bat -CommandType Application -ErrorAction SilentlyContinue) {
    $env:FZF_CTRL_T_OPTS = '--preview "bat --style=numbers --color=always --line-range :300 {}"'
}
function ll { Get-ChildItem -Force @args }
function la { Get-ChildItem -Force @args }
function .. { Set-Location .. }
function ... { Set-Location ..\.. }
'@
    Register-GenesisConfigTarget -Key 'ps_fzf_aliases' -Group 'shell & runtime' `
        -Label 'fzf + bat + fd Shell' -Description '配置 fd 极速检索、bat 语法高亮预览与 ll/la/../... 快捷函数' `
        -InteractiveOnly $true `
        -GetState {
            $mod = Join-Path (Join-Path (Join-Path (Join-Path $HOME '.config') 'genesis') 'pwsh.d') '20-fzf-aliases.ps1'
            return (Get-GenesisManagedPwshModState -FilePath $mod -ExpectedContent $script:GenesisP13nContent['ps_fzf_aliases'] -ConfiguredNote 'fd + bat preview + navigation')
        } `
        -ApplyIfMissing {
            $modDir = Ensure-GenesisPowerShellModuleLoader
            $mod = Join-Path $modDir '20-fzf-aliases.ps1'
            $script:GenesisP13nContent['ps_fzf_aliases'] | Set-Content -LiteralPath $mod -Encoding UTF8
            return 'fzf + bat + fd Shell'
        }

    # --- #13: .NET CLI Telemetry Opt-Out, NoLogo & Tools PATH ---
    $script:GenesisP13nContent['dotnet_env'] = @'
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
$env:DOTNET_NOLOGO = '1'
$dotnetTools = Join-Path $HOME '.dotnet\tools'
if ((Test-Path -LiteralPath $dotnetTools -PathType Container) -and
    (($env:PATH -split [IO.Path]::PathSeparator) -notcontains $dotnetTools)) {
    $env:PATH = "$env:PATH$([IO.Path]::PathSeparator)$dotnetTools"
}
Remove-Variable dotnetTools -ErrorAction SilentlyContinue
'@
    Register-GenesisConfigTarget -Key 'dotnet_env' -Group 'shell & runtime' `
        -Label '.NET CLI Environment' -Description '默认关闭 .NET 遥测与启动横幅，自动挂载全局工具 PATH' `
        -InteractiveOnly $true `
        -GetState {
            $mod = Join-Path (Join-Path (Join-Path (Join-Path $HOME '.config') 'genesis') 'pwsh.d') '30-dotnet-env.ps1'
            return (Get-GenesisManagedPwshModState -FilePath $mod -ExpectedContent $script:GenesisP13nContent['dotnet_env'] -ConfiguredNote 'Telemetry Opt-Out + NoLogo + PATH')
        } `
        -ApplyIfMissing {
            $modDir = Ensure-GenesisPowerShellModuleLoader
            $mod = Join-Path $modDir '30-dotnet-env.ps1'
            $script:GenesisP13nContent['dotnet_env'] | Set-Content -LiteralPath $mod -Encoding UTF8
            if ($env:OS -eq 'Windows_NT') {
                [Environment]::SetEnvironmentVariable('DOTNET_CLI_TELEMETRY_OPTOUT', '1', 'User')
                [Environment]::SetEnvironmentVariable('DOTNET_NOLOGO', '1', 'User')
            }
            return '.NET CLI Environment'
        }

    # --- #14: ASP.NET Core HTTPS Dev Certificate ---
    Register-GenesisConfigTarget -Key 'dotnet_dev_certs' -Group 'shell & runtime' `
        -Label 'ASP.NET HTTPS Cert' -Description '一键生成并信任本地 ASP.NET Core HTTPS 开发证书' `
        -InteractiveOnly $true `
        -GetState {
            $dn = Find-DotNetCommand
            if (-not $dn) { return 'unavailable:.NET SDK not installed' }
            $PSNativeCommandUseErrorActionPreference = $false
            $null = & $dn dev-certs https --check --trust 2>$null
            if ($LASTEXITCODE -eq 0) { return 'configured:HTTPS dev cert trusted' }
            return 'missing'
        } `
        -ApplyIfMissing {
            $dn = Find-DotNetCommand
            if (-not $dn) { throw '.NET SDK is required.' }
            $PSNativeCommandUseErrorActionPreference = $false
            & $dn dev-certs https --trust
            if ($LASTEXITCODE -ne 0) { throw 'Failed to trust ASP.NET Core HTTPS certificate.' }
            return 'ASP.NET HTTPS Cert'
        }

    # --- #15: pnpm Shortcuts ---
    $script:GenesisP13nContent['pnpm_shortcuts'] = @'
function pn { pnpm @args }
function pnx { pnpm dlx @args }
'@
    Register-GenesisConfigTarget -Key 'pnpm_shortcuts' -Group 'shell & runtime' `
        -Label 'pnpm Shortcuts' -Description '配置 pn 与 pnx 现代前端包管理快捷函数' `
        -InteractiveOnly $true `
        -GetState {
            $mod = Join-Path (Join-Path (Join-Path (Join-Path $HOME '.config') 'genesis') 'pwsh.d') '40-pnpm.ps1'
            return (Get-GenesisManagedPwshModState -FilePath $mod -ExpectedContent $script:GenesisP13nContent['pnpm_shortcuts'] -ConfiguredNote 'pn + pnx')
        } `
        -ApplyIfMissing {
            $modDir = Ensure-GenesisPowerShellModuleLoader
            $mod = Join-Path $modDir '40-pnpm.ps1'
            $script:GenesisP13nContent['pnpm_shortcuts'] | Set-Content -LiteralPath $mod -Encoding UTF8
            return 'pnpm Shortcuts'
        }

    # --- #16: VS Code / Cursor Core Full-Stack Extensions ---
    Register-GenesisConfigTarget -Key 'editor_exts' -Group 'editor & system' `
        -Label 'VS Code / Cursor Exts' -Description '一键补齐 C# Dev Kit、ESLint、Prettier、GitLens 等核心扩展' `
        -InteractiveOnly $true `
        -GetState {
            $codeCli = Find-WindowsVSCodeCli
            $cursorCli = Find-WindowsCursorCli
            if (-not $codeCli -and -not $cursorCli) { return 'unavailable:VS Code / Cursor not installed' }
            $extPath = Join-Path (Join-Path $script:GenesisWindowsRoot 'catalog') 'editor-extensions.json'
            $specs = @(ConvertFrom-Json -InputObject ([string](Get-Content -LiteralPath $extPath -Raw -Encoding UTF8)))
            $PSNativeCommandUseErrorActionPreference = $false
            $codeInstalled = if ($codeCli) { try { @(& $codeCli --list-extensions 2>$null | ForEach-Object { ([string]$_).ToLowerInvariant() }) } catch { @() } } else { @() }
            $cursorInstalled = if ($cursorCli) { try { @(& $cursorCli --list-extensions 2>$null | ForEach-Object { ([string]$_).ToLowerInvariant() }) } catch { @() } } else { @() }
            foreach ($s in $specs) {
                $idLower = ([string]$s.id).ToLowerInvariant()
                if ($codeCli -and ($codeInstalled -notcontains $idLower)) { return 'missing' }
                if ($cursorCli -and $s.editors -eq 'all' -and ($cursorInstalled -notcontains $idLower)) { return 'missing' }
            }
            return 'configured:all core extensions installed'
        } `
        -ApplyIfMissing {
            $codeCli = Find-WindowsVSCodeCli
            $cursorCli = Find-WindowsCursorCli
            if (-not $codeCli -and -not $cursorCli) { throw 'VS Code or Cursor CLI not found.' }
            $extPath = Join-Path (Join-Path $script:GenesisWindowsRoot 'catalog') 'editor-extensions.json'
            $specs = @(ConvertFrom-Json -InputObject ([string](Get-Content -LiteralPath $extPath -Raw -Encoding UTF8)))
            $PSNativeCommandUseErrorActionPreference = $false
            $codeInstalled = if ($codeCli) { @(& $codeCli --list-extensions 2>$null | ForEach-Object { ([string]$_).ToLowerInvariant() }) } else { @() }
            $cursorInstalled = if ($cursorCli) { @(& $cursorCli --list-extensions 2>$null | ForEach-Object { ([string]$_).ToLowerInvariant() }) } else { @() }
            foreach ($s in $specs) {
                $idLower = ([string]$s.id).ToLowerInvariant()
                if ($codeCli -and ($codeInstalled -notcontains $idLower)) {
                    & $codeCli --install-extension $s.id --force
                }
                if ($cursorCli -and $s.editors -eq 'all' -and ($cursorInstalled -notcontains $idLower)) {
                    & $cursorCli --install-extension $s.id --force
                }
            }
            return 'VS Code / Cursor Exts'
        }

    # --- #18: Windows Developer Preferences (Explorer extensions/hidden, LongPaths, Developer Mode) ---
    Register-GenesisConfigTarget -Key 'windows_dev_prefs' -Group 'editor & system' `
        -Label 'Windows Dev Defaults' -Description '显示扩展名/隐藏文件、开启长路径支持 (>260 字符) 与开发者模式引导' `
        -InteractiveOnly $true `
        -GetState {
            if ($env:OS -ne 'Windows_NT') { return 'unavailable:Windows only' }
            $adv = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -ErrorAction SilentlyContinue
            $lp = Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' -Name 'LongPathsEnabled' -ErrorAction SilentlyContinue
            if ($adv -and $adv.HideFileExt -eq 0 -and $adv.Hidden -eq 1 -and $lp -and $lp.LongPathsEnabled -eq 1) {
                return 'configured:Explorer + LongPaths enabled'
            }
            return 'missing'
        } `
        -ApplyIfMissing {
            if ($env:OS -ne 'Windows_NT') { throw 'Windows only.' }
            $advPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
            Set-ItemProperty -Path $advPath -Name 'HideFileExt' -Value 0 -Type DWord
            Set-ItemProperty -Path $advPath -Name 'Hidden' -Value 1 -Type DWord
            try {
                Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' -Name 'LongPathsEnabled' -Value 1 -Type DWord -ErrorAction Stop
            } catch {
                Publish-GenesisEvent -EventName 'Warning' -Payload @{
                    Message = 'LongPathsEnabled requires Administrator privileges; re-run elevated or enable Long Paths & Developer Mode in Windows Settings.'
                }
                try { Start-Process -FilePath 'ms-settings:developers' } catch {}
            }
            return 'Windows Dev Defaults'
        }
}
