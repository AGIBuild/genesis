import hashlib
import os
from pathlib import Path
try:
    import pty
except ImportError:
    pty = None
import shutil
import subprocess
import tempfile
import unittest
import zipfile


def find_pwsh():
    existing = shutil.which("pwsh")
    if existing:
        return existing, None
    cache_dir = Path(tempfile.mkdtemp(prefix="genesis-pwsh-test-"))
    tarball = cache_dir / "pwsh.tgz"
    url = "https://github.com/PowerShell/PowerShell/releases/download/v7.7.0/powershell-7.7.0-osx-arm64.tar.gz"
    subprocess.run(["curl", "-fsSL", "--max-time", "120", url, "-o", str(tarball)], check=True)
    subprocess.run(["tar", "-xzf", str(tarball), "-C", str(cache_dir)], check=True)
    pwsh = cache_dir / "pwsh"
    pwsh.chmod(0o755)
    return str(pwsh), cache_dir


class WindowsSetupTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.pwsh, cls._cleanup_dir = find_pwsh()

    @classmethod
    def tearDownClass(cls):
        if cls._cleanup_dir is not None:
            shutil.rmtree(cls._cleanup_dir, ignore_errors=True)

    def run_ps(self, script, status=0, extra_env=None):
        with tempfile.TemporaryDirectory(prefix="genesis-win-home-") as temp_home:
            env = dict(os.environ, HOME=temp_home, USERPROFILE=temp_home, POWERSHELL_TELEMETRY_OPTOUT="1")
            if extra_env:
                env.update(extra_env)
            if pty is not None:
                master, slave = pty.openpty()
                try:
                    proc = subprocess.run(
                        [self.pwsh, "-NoLogo", "-NoProfile", "-Command", script],
                        cwd=Path(__file__).resolve().parents[2],
                        env=env,
                        stdin=slave,
                        capture_output=True,
                        text=True,
                        timeout=30,
                    )
                    self.assertEqual(proc.returncode, status, proc.stdout + proc.stderr)
                    return proc.stdout + proc.stderr
                finally:
                    os.close(slave)
                    os.close(master)
            proc = subprocess.run(
                [self.pwsh, "-NoLogo", "-NoProfile", "-Command", script],
                cwd=Path(__file__).resolve().parents[2],
                env=env,
                stdin=subprocess.DEVNULL,
                capture_output=True,
                text=True,
                timeout=30,
            )
            self.assertEqual(proc.returncode, status, proc.stdout + proc.stderr)
            return proc.stdout + proc.stderr

    def test_domain_catalog_and_channel_rules(self):
        # 1. Dependency Rule guard: Registry, Domain, and UseCases must contain zero Write-Host or UI Theme calls!
        win_dir = Path(__file__).resolve().parents[1]
        for rel in ("lib/Registry.ps1", "lib/Domain.ps1", "lib/UseCases.ps1"):
            content = (win_dir / rel).read_text()
            self.assertNotIn("Write-Host", content, f"Direct console I/O leaked into {rel}")
            self.assertNotIn("Get-GenesisTheme", content, f"UI Theme dependency leaked into {rel}")

        out = self.run_ps(r'''
$ErrorActionPreference = 'Stop'
. ./windows/lib/Registry.ps1
. ./windows/lib/Domain.ps1
. ./windows/lib/UseCases.ps1
. ./windows/lib/Adapters.ps1
. ./windows/lib/ConsoleUI.ps1
Reset-GenesisRegistries
Register-GenesisConsolePresenter
Register-GenesisDefaultWindowsPlugins -ScriptRoot (Resolve-Path ./windows).Path

$cat = Read-GenesisCatalog -Path ./windows/catalog/software.json
$profiles = Get-GenesisCatalogProfiles -Catalog $cat
if (($profiles -join ',') -ne 'base,dotnet,ai,ai-skills,dev,personal') { throw "Unexpected profiles: $profiles" }
$selected = Select-GenesisCatalogItems -Catalog $cat -OnlyIds @('git,dotnet-sdk,visualstudio,dotnet-ef,copilot-cli,cursor,cursor-cli,deepseek-harness,beyond-compare,ffmpeg,yt-dlp,1password,chrome')
if (($selected.Id -join ',') -ne 'git,dotnet-sdk,visualstudio,dotnet-ef,copilot-cli,cursor,cursor-cli,deepseek-harness,beyond-compare,ffmpeg,yt-dlp,1password,chrome') { throw 'OnlyIds selection failed' }
if ((Resolve-GenesisInstallChannel -Item $selected[3] -AppSource 'Winget') -ne 'dotnet-tool') { throw 'Expected dotnet-tool channel' }
if ((Resolve-GenesisInstallChannel -Item $selected[6] -AppSource 'Winget') -ne 'ps-script') { throw 'Expected ps-script channel for cursor-cli on Windows' }
if ((Resolve-GenesisInstallChannel -Item $selected[6] -AppSource 'Official') -ne 'website') { throw 'Expected website fallback for cursor-cli with Official app source' }
$chrome = $selected[12]
if ((Resolve-GenesisInstallChannel -Item $chrome -AppSource 'Winget') -ne 'winget') { throw 'Expected winget channel' }
if ((Resolve-GenesisInstallChannel -Item $chrome -AppSource 'Official') -ne 'website') { throw 'Expected website channel' }

# Verify Open/Closed Principle: register a custom 'scoop' provider & detector without touching Domain/UseCases/UI!
$scoopInstalled = @{}
Register-GenesisProvider -Name 'scoop' -ItemProperty 'scoop' -Priority 15 `
    -TestAvailable { $true } -UnavailableReason 'Scoop missing' `
    -ValidateSpec { param($Spec, $Id, $Path) if ($Spec -notmatch '^[a-z0-9_-]+$') { throw 'Bad scoop spec' } } `
    -FormatMenuTag { param($Spec) "scoop:$Spec" } `
    -FormatCliDetail { param($Spec) "Scoop: $Spec" } `
    -InstallItem { param($Item) $scoopInstalled[$Item.scoop] = '0.25.0'; return $true }
Register-GenesisDetector -Name 'scoop-det' -Order 25 -DetectVersion {
    param($Item, $Ctx)
    if ($Item.PSObject.Properties['scoop'] -and $scoopInstalled.ContainsKey($Item.scoop)) {
        return $scoopInstalled[$Item.scoop]
    }
    return $null
}
$tmpPluginCat = Join-Path ([IO.Path]::GetTempPath()) ("plugin-cat-" + [Guid]::NewGuid().ToString('N') + ".json")
try {
    '[{"id":"lazygit","name":"Lazygit","profile":"dev","scoop":"lazygit","desc":"Git TUI"}]' | Set-Content -LiteralPath $tmpPluginCat -Encoding UTF8
    $pItems = Read-GenesisCatalog -Path $tmpPluginCat
    if (-not (Invoke-GenesisCliRun -Action 'Install' -Items $pItems -ScriptRoot (Resolve-Path ./windows).Path)) { throw 'Scoop plugin install failed' }
    if (-not (Invoke-GenesisCliRun -Action 'Check' -Items $pItems -ScriptRoot (Resolve-Path ./windows).Path)) { throw 'Scoop plugin check failed' }
} finally {
    Remove-Item -LiteralPath $tmpPluginCat -Force -ErrorAction SilentlyContinue
}

# Verify Domain rejects hardcoded versions in WinGet IDs!
$tmpBad = Join-Path ([IO.Path]::GetTempPath()) ("bad-cat-" + [Guid]::NewGuid().ToString('N') + ".json")
try {
    '[{"id":"bad","name":"Bad","profile":"dev","winget":"Microsoft.DotNet.SDK.10"}]' | Set-Content -LiteralPath $tmpBad -Encoding UTF8
    $threw = $false
    try { Read-GenesisCatalog -Path $tmpBad } catch { $threw = $_.Exception.Message -like '*Hardcoded version*' }
    if (-not $threw) { throw 'Expected hardcoded version WinGet ID to be rejected' }
} finally {
    Remove-Item -LiteralPath $tmpBad -Force -ErrorAction SilentlyContinue
}
Write-Output 'Domain & OCP plugin tests passed'
''')
        self.assertIn("Domain & OCP plugin tests passed", out)

    def test_tui_repaint_rewrites_only_changed_lines(self):
        # Verify diff-only repaint, height-shrink cleanup, horizontal resize repaint, and end-to-end menu/live-board paths.
        out = self.run_ps(r'''
$ErrorActionPreference = 'Stop'
. ./windows/lib/I18n.ps1
. ./windows/lib/ConsoleUI.ps1
Initialize-GenesisI18n -ScriptRoot (Resolve-Path ./windows).Path -Lang 'en'
$theme = Get-GenesisTheme

# 1. Diff-only update, height shrink (CSI J), and horizontal width resize (full repaint)
Reset-GenesisPaint
Write-GenesisFrame -Lines @('aaa', 'bbb', 'ccc') -Width 80 -Height 24
[Console]::Write('|DIFF|')
Write-GenesisFrame -Lines @('aaa', 'BBB', 'ccc') -Width 80 -Height 24
[Console]::Write('|SHRINK|')
Write-GenesisFrame -Lines @('aaa', 'BBB') -Width 80 -Height 24
[Console]::Write('|RESIZE|')
Write-GenesisFrame -Lines @('aaa', 'BBB') -Width 120 -Height 24
[Console]::Write('|MENU|')

# 2. End-to-end Invoke-GenesisCheckboxMenu navigation: static installed row painted once, zero CSI 2K
$env:GENESIS_TUI_HEIGHT = '24'
$env:GENESIS_TUI_WIDTH = '100'
$navKeys = [Collections.Generic.Queue[string]]::new()
foreach ($k in @('DOWN', 'DOWN', 'DOWN', 'UP', 'QUIT')) { $navKeys.Enqueue($k) }
function Read-GenesisKeyPress { return $navKeys.Dequeue() }
$rows = @(
    [pscustomobject]@{ Type = 'group'; RawGroup = 'base'; Label = 'base'; Source = ''; Extra = ''; Item = $null; Preselected = $false },
    [pscustomobject]@{ Type = 'installed'; RawGroup = 'base'; Label = 'StaticGit'; Source = 'VCS'; Extra = '2.47.1'; Item = $null; Preselected = $false },
    [pscustomobject]@{ Type = 'selectable'; RawGroup = 'base'; Label = 'ToolA'; Source = 'Desc A'; Extra = ''; Item = 'a'; Preselected = $false },
    [pscustomobject]@{ Type = 'selectable'; RawGroup = 'base'; Label = 'ToolB'; Source = 'Desc B'; Extra = ''; Item = 'b'; Preselected = $false }
)
[void](Invoke-GenesisCheckboxMenu -Rows $rows -Theme $theme -HeaderKey 'ui.stage.auto.windows' -HeaderFallback 'Auto')
[Console]::Write('|LIVE|')

# 3. End-to-end Draw-GenesisLiveBoard horizontal resize triggers full repaint of unchanged rows
$script:GenesisLiveBoard.Active = $true
$script:GenesisLiveBoard.ScrollTop = 0
$script:GenesisLiveBoard.Col1 = 20
$script:GenesisLiveBoard.Col2 = 24
$script:GenesisLiveBoard.FooterNote = ''
$script:GenesisLiveBoard.SpinIdx = 0
$script:GenesisLiveBoard.Items = @(
    [pscustomobject]@{ Name = 'StaticRow'; Spec = 'winget:a'; State = 'done'; Detail = '1.0'; Elapsed = '1s' },
    [pscustomobject]@{ Name = 'ActiveRow'; Spec = 'winget:b'; State = 'running'; Detail = 'installing...'; Elapsed = '2s' }
)
Reset-GenesisPaint
$env:GENESIS_TUI_WIDTH = '80'
Draw-GenesisLiveBoard -FocusIndex 1
[Console]::Write('|LIVE_WIDER|')
$env:GENESIS_TUI_WIDTH = '120'
Draw-GenesisLiveBoard -FocusIndex 1
[Console]::Write('|END|')
''')
        diff_seg = out.split("|DIFF|")[1].split("|SHRINK|")[0]
        shrink_seg = out.split("|SHRINK|")[1].split("|RESIZE|")[0]
        resize_seg = out.split("|RESIZE|")[1].split("|MENU|")[0]
        menu_seg = out.split("|MENU|")[1].split("|LIVE|")[0]
        live_wider_seg = out.split("|LIVE_WIDER|")[1].split("|END|")[0]

        self.assertIn("BBB", diff_seg)
        self.assertNotIn("aaa", diff_seg)
        self.assertNotIn("ccc", diff_seg)
        self.assertIn("\x1b[J", shrink_seg)
        self.assertIn("aaa", resize_seg)
        self.assertIn("BBB", resize_seg)
        self.assertEqual(menu_seg.count("StaticGit"), 1)
        self.assertIn("StaticRow", live_wider_seg)
        self.assertNotIn("\x1b[2K", out)

    def test_winget_export_versions_arrow_space_tui_colors_and_fault_isolation(self):
        out = self.run_ps(r'''
$ErrorActionPreference = 'Stop'
$env:GENESIS_FORCE_COLOR = '1'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ("genesis-win-test-" + [Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($tempRoot)
try {
    $PROFILE = [pscustomobject]@{ CurrentUserAllHosts = Join-Path $tempRoot 'Profile.ps1' }
    $installed = @{ 'Git.Git' = '2.47.1' }
    $dotnetSdks = [Collections.Generic.List[string]]::new()
    $dotnetTools = @{}
    $calls = [Collections.Generic.List[string]]::new()
    $keys = [Collections.Generic.Queue[string]]::new()
    $answers = [Collections.Generic.Queue[string]]::new()

    function Get-Command {
        param($Name, $CommandType)
        if ($Name -eq 'winget.exe') {
            return [pscustomobject]@{ Source = {
                $verb = $args[0]
                switch ($verb) {
                    'source' {
                        $calls.Add('source:update')
                        $global:LASTEXITCODE = 0
                    }
                    'search' {
                        $baseId = $args[[Array]::IndexOf($args, '--id') + 1]
                        $global:LASTEXITCODE = 0
                        if ($baseId -eq 'Microsoft.DotNet.SDK') {
                            return @(
                                'Name                  Id                            Version',
                                '.NET SDK 10           Microsoft.DotNet.SDK.10       10.0.404',
                                '.NET SDK 11           Microsoft.DotNet.SDK.11       11.0.100',
                                '.NET SDK Preview      Microsoft.DotNet.SDK.Preview  12.0.100-preview.1'
                            )
                        }
                        if ($baseId -eq 'ScooterSoftware.BeyondCompare') {
                            return @(
                                'Beyond Compare 4  ScooterSoftware.BeyondCompare.4  4.4.7',
                                'Beyond Compare 5  ScooterSoftware.BeyondCompare.5  5.2.8'
                            )
                        }
                        return @()
                    }
                    'export' {
                        $outIdx = [Array]::IndexOf($args, '--output') + 1
                        $outFile = $args[$outIdx]
                        $pkgs = @(foreach ($k in $installed.Keys) {
                            @{ PackageIdentifier = $k; Version = $installed[$k] }
                        })
                        @{ Sources = @(@{ Packages = $pkgs }) } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $outFile -Encoding UTF8
                        $global:LASTEXITCODE = 0
                    }
                    'install' {
                        $id = $args[[Array]::IndexOf($args, '--id') + 1]
                        $calls.Add("install:$id")
                        if ($id -eq 'BurntSushi.ripgrep.MSVC' -and $failRipgrep) {
                            $global:LASTEXITCODE = 1
                        } else {
                            $installed[$id] = '131.0.1'
                            if ($id -eq 'Microsoft.DotNet.SDK.11') {
                                $dotnetSdks.Add('11.0.100 [C:\Program Files\dotnet\sdk]')
                            }
                            $global:LASTEXITCODE = 0
                        }
                    }
                    default { throw "Unexpected winget verb: $verb" }
                }
            } }
        }
        if ($Name -in @('dotnet.exe', 'dotnet') -and $dotnetSdks.Count -gt 0) {
            return [pscustomobject]@{ Source = {
                if ($args[0] -eq '--list-sdks') {
                    $global:LASTEXITCODE = 0
                    return $dotnetSdks.ToArray()
                }
                if (($args -join ' ') -eq 'tool list --global') {
                    $global:LASTEXITCODE = 0
                    $lines = @('包 ID      版本      命令', '-----------------------------------')
                    foreach ($tk in $dotnetTools.Keys) {
                        $lines += "$tk    $($dotnetTools[$tk])    $tk"
                    }
                    return $lines
                }
                if ($args[0] -eq 'tool' -and $args[1] -eq 'install' -and $args[2] -eq '--global') {
                    $tid = $args[3]
                    $calls.Add("dotnet-tool:$tid")
                    $dotnetTools[$tid] = '10.0.1'
                    $global:LASTEXITCODE = 0
                    return
                }
                throw "Unexpected dotnet args: $args"
            } }
        }
        return $null
    }
    function Start-Process {
        param($FilePath)
        $calls.Add("open:$FilePath")
    }
    function Read-Host {
        param($Prompt)
        if ($answers.Count -eq 0) { throw "No answer queued for prompt: $Prompt" }
        return $answers.Dequeue()
    }

    # 1. Fault isolation during CLI Install: ripgrep fails, vscode still installs!
    $failRipgrep = $true
    & ./windows/Setup.ps1 -Action Install -Only ripgrep,vscode
    if ($LASTEXITCODE -ne 1) { throw 'Expected exit code 1 on partial failure' }
    if (-not $installed.ContainsKey('Microsoft.VisualStudioCode')) { throw 'Fault isolation failed: vscode was not installed' }

    # 1.5. Single-pass install of .NET SDK (.*) + Beyond Compare (.*) + dotnet-ef dynamically picks latest major (SDK.11 & BC.5, ignoring Preview)!
    $failRipgrep = $false
    $calls.Clear()
    & ./windows/Setup.ps1 -Action Install -Only dotnet-sdk,beyond-compare,dotnet-ef
    if ($LASTEXITCODE -ne 0) { throw 'Expected single-pass dynamic latest install to succeed' }
    if ($calls -notcontains 'source:update') { throw 'Expected winget source update before install' }
    if ($calls -notcontains 'install:Microsoft.DotNet.SDK.11') { throw "Expected dynamic resolution to Microsoft.DotNet.SDK.11: $calls" }
    if ($calls -notcontains 'install:ScooterSoftware.BeyondCompare.5') { throw "Expected dynamic resolution to ScooterSoftware.BeyondCompare.5: $calls" }
    if (-not $dotnetTools.ContainsKey('dotnet-ef')) { throw 'dotnet-ef was not installed after SDK' }

    # 2. Interactive Arrow + Space TUI Setup wizard (with compact test catalog slice):
    $calls.Clear()
    . ./windows/lib/Registry.ps1
    . ./windows/lib/Domain.ps1
    . ./windows/lib/UseCases.ps1
    . ./windows/lib/Adapters.ps1
    . ./windows/lib/ConsoleUI.ps1
    Reset-GenesisRegistries
    Register-GenesisConsolePresenter
    Register-GenesisDefaultWindowsPlugins -ScriptRoot (Resolve-Path ./windows).Path

    function Read-GenesisKeyPress {
        if ($keys.Count -eq 0) { throw 'No key queued' }
        return $keys.Dequeue()
    }

    foreach ($k in @(
        'UP', 'SPACE', 'ENTER',
        'UP', 'SPACE', 'ENTER',
        'SPACE', 'ENTER'
    )) {
        $keys.Enqueue($k)
    }
    foreach ($a in @('', 'y', '')) {
        $answers.Enqueue($a)
    }

    # UP from index 0 wraps to the last selectable item: NetEase Music (winget) in Phase 1, Google Chrome in Phase 2!
    $cat = Read-GenesisCatalog -Path ./windows/catalog/software.json
    $ok = Invoke-GenesisSetupWizard -Catalog $cat -ScriptRoot (Resolve-Path ./windows).Path
    if (-not $ok) { throw 'Wizard reported unexpected failure' }
    if ($calls -notcontains 'install:NetEase.CloudMusic') { throw "Missing NetEase Music winget install: $calls" }
    if ($calls -notcontains 'open:https://www.google.com/chrome/') { throw "Missing Chrome website open: $calls" }
    if (-not (Test-Path -LiteralPath $PROFILE.CurrentUserAllHosts)) { throw 'Profile was not created' }

    # 3. Existing custom profile is preserved on rerun, and Windows Personalization modules work non-destructively:
    Set-Content -LiteralPath $PROFILE.CurrentUserAllHosts -Value '# Custom user profile'
    $global:LASTEXITCODE = 0
    & ./windows/Setup.ps1 -Action Install -Only git -ConfigureShell -Personalize ps_readline,ps_history,ps_fzf_aliases,dotnet_env,pnpm_shortcuts
    if ($LASTEXITCODE -ne 0) { throw 'Expected Windows personalization install to succeed' }
    $profContent = Get-Content -LiteralPath $PROFILE.CurrentUserAllHosts -Raw
    if (-not $profContent.StartsWith('# Custom user profile')) {
        throw 'Custom profile prefix was overwritten'
    }
    $pwshModDir = Join-Path $HOME '.config\genesis\pwsh.d'
    foreach ($modFile in @('10-psreadline.ps1', '15-history.ps1', '20-fzf-aliases.ps1', '30-dotnet-env.ps1', '40-pnpm.ps1')) {
        if (-not (Test-Path -LiteralPath (Join-Path $pwshModDir $modFile) -PathType Leaf)) {
            throw "Missing generated PowerShell personalization module: $modFile"
        }
    }
    & ./windows/Setup.ps1 -Action Check -Only git -Personalize ps_readline,ps_history,ps_fzf_aliases,dotnet_env,pnpm_shortcuts
    if ($LASTEXITCODE -ne 0) { throw 'Expected Windows personalization check to pass' }
    Write-Output 'Windows Clean Architecture TUI tests passed'
} finally {
    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}
''')
        self.assertIn("Windows Clean Architecture TUI tests passed", out)
        # Verify distinct ANSI colors: green installed, cyan version, yellow not installed, bold magenta selected
        self.assertIn("\x1b[32minstalled\x1b[0m", out)
        self.assertIn("\x1b[36m2.47.1\x1b[0m", out)
        self.assertIn("\x1b[33mnot installed\x1b[0m", out)
        self.assertIn("\x1b[1;35m[●]\x1b[0m", out)
        self.assertIn("Google Chrome", out)

    def test_zero_git_windows_one_line_installer(self):
        repo_root = Path(__file__).resolve().parents[2]
        with tempfile.TemporaryDirectory(prefix="genesis-win-installer-") as tmp:
            tmp_path = Path(tmp)
            zip_path = tmp_path / "genesis-windows.zip"
            with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
                zf.write(repo_root / "install.ps1", "install.ps1")
                for sub in ("windows", "locales"):
                    sub_dir = repo_root / sub
                    for path in sorted(sub_dir.rglob("*")):
                        if not path.is_file():
                            continue
                        rel = path.relative_to(repo_root)
                        if "tests" in rel.parts or "__pycache__" in rel.parts:
                            continue
                        zf.write(path, rel.as_posix())

            expected_sha = hashlib.sha256(zip_path.read_bytes()).hexdigest()
            sums_path = tmp_path / "SHA256SUMS"
            sums_path.write_text(f"{expected_sha}  genesis-windows.zip\n", encoding="utf-8")

            bad_sums_path = tmp_path / "SHA256SUMS.bad"
            bad_sums_path.write_text(f"{'0' * 64}  genesis-windows.zip\n", encoding="utf-8")

            install_dir = tmp_path / "installed-app"
            bin_dir = tmp_path / "installed-bin"

            out = self.run_ps(
                r'''
$ErrorActionPreference = 'Stop'
# 1. Verify zero syntax errors in install.ps1
$tokens = $null
$errors = $null
[void][System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path ./install.ps1).Path, [ref]$tokens, [ref]$errors)
if ($errors -and $errors.Count -gt 0) {
    throw "Parse errors in install.ps1: $($errors | Out-String)"
}

# 2. Simulate `irm ... | iex` with GENESIS_SKIP_RUN=1 and verify SHA256 + shim creation
$env:GENESIS_SKIP_RUN = '1'
$env:GENESIS_NO_MODIFY_PATH = '1'
$scriptText = Get-Content -LiteralPath ./install.ps1 -Raw -Encoding UTF8
Invoke-Expression $scriptText

if (-not (Test-Path -LiteralPath (Join-Path $env:GENESIS_INSTALL_DIR 'windows/Setup.ps1') -PathType Leaf)) {
    throw 'Missing extracted windows/Setup.ps1'
}
if (-not (Test-Path -LiteralPath (Join-Path $env:GENESIS_BIN_DIR 'genesis.ps1') -PathType Leaf)) {
    throw 'Missing generated genesis.ps1 shim'
}
if (-not (Test-Path -LiteralPath (Join-Path $env:GENESIS_BIN_DIR 'genesis.cmd') -PathType Leaf)) {
    throw 'Missing generated genesis.cmd shim'
}

# 3. Verify `genesis.ps1` shim forwards parameters cleanly
& (Join-Path $env:GENESIS_BIN_DIR 'genesis.ps1') -Action Plan -Only git,ripgrep

# 4. Simulate parameterized one-liner: `& ([scriptblock]::Create((irm ...))) -Action Plan -Only git`
Remove-Item Env:GENESIS_SKIP_RUN -ErrorAction SilentlyContinue
& ([scriptblock]::Create($scriptText)) -Action Plan -Only git

# 5. Verify SHA256 mismatch is rejected
$env:GENESIS_CHECKSUMS_URL = $env:GENESIS_BAD_CHECKSUMS_URL
$env:GENESIS_SKIP_RUN = '1'
$threw = $false
try {
    Invoke-Expression $scriptText
} catch {
    $threw = $_.Exception.Message -like '*SHA256 mismatch*'
}
if (-not $threw) {
    throw 'Expected SHA256 mismatch to throw'
}
Write-Output 'Windows zero-Git installer tests passed'
''',
                extra_env={
                    "GENESIS_ARCHIVE_URL": zip_path.as_uri(),
                    "GENESIS_CHECKSUMS_URL": sums_path.as_uri(),
                    "GENESIS_BAD_CHECKSUMS_URL": bad_sums_path.as_uri(),
                    "GENESIS_INSTALL_DIR": str(install_dir),
                    "GENESIS_BIN_DIR": str(bin_dir),
                },
            )
            self.assertIn("Verified SHA256 checksum for genesis-windows.zip", out)
            self.assertIn("Windows zero-Git installer tests passed", out)

    def test_auto_installs_missing_winget_dotnet_prereq_and_script_provider(self):
        out = self.run_ps(r'''
$ErrorActionPreference = 'Stop'
. ./windows/lib/Registry.ps1
. ./windows/lib/Domain.ps1
. ./windows/lib/UseCases.ps1
. ./windows/lib/Adapters.ps1
. ./windows/lib/ConsoleUI.ps1

Reset-GenesisRegistries
Register-GenesisConsolePresenter
Register-GenesisDefaultWindowsPlugins -ScriptRoot (Resolve-Path ./windows).Path

$catalog = Read-GenesisCatalog -Path ./windows/catalog/software.json
# 1. Verify 100% of Windows catalog items now support automatic installation (including NetEase Music & Cursor CLI)!
$manualOnly = @($catalog | Where-Object { -not $_.HasAuto })
if ($manualOnly.Count -gt 0) {
    throw "Expected all Windows catalog items to have automatic installation, found manual-only: $(($manualOnly | ForEach-Object { $_.Id }) -join ', ')"
}

$script:events = [Collections.Generic.List[string]]::new()
$script:wingetReady = $false
$script:sdkReady = $false
$script:dotnetTools = @{}

function Find-WinGetCommand {
    if (-not $script:wingetReady) { return $null }
    return {
        param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Args)
        $cmd = $Args[0]
        if ($cmd -eq 'source') { $script:events.Add('winget:source'); $global:LASTEXITCODE = 0; return }
        if ($cmd -eq 'export') {
            $outPath = $Args[[Array]::IndexOf($Args, '--output') + 1]
            Set-Content -LiteralPath $outPath -Value '{"Sources":[{"Packages":[]}]}' -Encoding UTF8
            $global:LASTEXITCODE = 0
            return
        }
        if ($cmd -eq 'search') {
            Write-Output 'Microsoft .NET SDK 11  Microsoft.DotNet.SDK.11  11.0.100  winget'
            $global:LASTEXITCODE = 0
            return
        }
        if ($cmd -eq 'install') {
            $id = $Args[[Array]::IndexOf($Args, '--id') + 1]
            $script:events.Add("winget:install:$id")
            if ($id -like 'Microsoft.DotNet.SDK.*') { $script:sdkReady = $true }
            $global:LASTEXITCODE = 0
            return
        }
    }
}

function Find-DotNetCommand {
    if (-not $script:sdkReady) { return $null }
    return {
        param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Args)
        if ($Args[0] -eq '--list-sdks') {
            Write-Output '11.0.100 [C:\Program Files\dotnet\sdk]'
            $global:LASTEXITCODE = 0
            return
        }
        if ($Args[0] -eq 'tool' -and $Args[1] -eq 'list') {
            foreach ($k in $script:dotnetTools.Keys) { Write-Output "$k  10.0.1  $k" }
            $global:LASTEXITCODE = 0
            return
        }
        if ($Args[0] -eq 'tool' -and $Args[1] -eq 'install') {
            $pkg = $Args[3]
            $script:events.Add("dotnet:tool:$pkg")
            $script:dotnetTools[$pkg] = '10.0.1'
            $global:LASTEXITCODE = 0
            return
        }
    }
}

function Install-WinGetOfficial {
    $script:events.Add('winget:bootstrap')
    $script:wingetReady = $true
    return $true
}

function Install-OfficialPowerShellScript {
    param([Parameter(Mandatory)][string]$ScriptUrl)
    $script:events.Add("script:$ScriptUrl")
    return $true
}

# 2. Plan must stay read-only when WinGet is missing.
$selected = Select-GenesisCatalogItems -Catalog $catalog -OnlyIds @('dotnet-ef', 'cursor-cli')
$planOk = Invoke-GenesisCliRun -Action Plan -Items $selected -Catalog $catalog -ScriptRoot (Resolve-Path ./windows).Path
if (-not $planOk) { throw 'Plan failed' }
if ($script:events.Count -ne 0) { throw "Plan should be read-only, got: $($script:events -join ', ')" }

# 3. Install with --only dotnet-ef,cursor-cli on a fresh Windows box (no WinGet, no .NET SDK):
#    auto-adds dotnet-sdk -> bootstraps WinGet -> installs dotnet-sdk -> installs dotnet-ef -> runs cursor-cli script!
$installOk = Invoke-GenesisCliRun -Action Install -Items $selected -Catalog $catalog -ScriptRoot (Resolve-Path ./windows).Path
if (-not $installOk) { throw 'Install failed' }
$ev = $script:events.ToArray()
if ($ev -notcontains 'winget:bootstrap') { throw "Missing winget bootstrap: $($ev -join ', ')" }
if ($ev -notcontains 'winget:install:Microsoft.DotNet.SDK.11') { throw "Missing auto-added dotnet-sdk: $($ev -join ', ')" }
if ($ev -notcontains 'dotnet:tool:dotnet-ef') { throw "Missing dotnet-ef: $($ev -join ', ')" }
if ($ev -notcontains 'script:https://cursor.com/install?win32=true') { throw "Missing cursor-cli script install: $($ev -join ', ')" }
if ([Array]::IndexOf($ev, 'winget:bootstrap') -ge [Array]::IndexOf($ev, 'winget:install:Microsoft.DotNet.SDK.11')) {
    throw "Expected winget bootstrap before dotnet-sdk install: $($ev -join ', ')"
}
if ([Array]::IndexOf($ev, 'winget:install:Microsoft.DotNet.SDK.11') -ge [Array]::IndexOf($ev, 'dotnet:tool:dotnet-ef')) {
    throw "Expected dotnet-sdk before dotnet-ef: $($ev -join ', ')"
}
Write-Output 'Windows auto-prereq & script-provider tests passed'
''')
        self.assertIn("Windows auto-prereq & script-provider tests passed", out)

    def test_global_agent_skills_install_untracked_upgrade_and_check(self):
        out = self.run_ps(r'''
$ErrorActionPreference = 'Stop'

# 1. Verify root `.\install.ps1` inside local clone runs directly without downloading a release zip!
$env:GENESIS_NO_MODIFY_PATH = '1'
$localOut = (& ./install.ps1 -Action Plan -Only ambitious-ai | Out-String)
if ($LASTEXITCODE -ne 0) { throw "Local install.ps1 Plan failed: $localOut" }
if ($localOut -notlike '*Using local repository checkout*skipping release download*') {
    throw "Expected local checkout dispatch message, got: $localOut"
}

# 2. Verify first-class npx-skill provider auto-expands `node` + `ffmpeg` prerequisites, installs skills,
#    detects short SHA on Check, and supports `-UpgradeSkills`!
. ./windows/lib/Registry.ps1
. ./windows/lib/Domain.ps1
. ./windows/lib/UseCases.ps1
. ./windows/lib/Adapters.ps1
. ./windows/lib/Personalization.ps1
. ./windows/lib/ConsoleUI.ps1

Reset-GenesisRegistries
Register-GenesisConsolePresenter
Register-GenesisDefaultWindowsPlugins -ScriptRoot (Resolve-Path ./windows).Path
Register-GenesisPersonalizationPlugins -ScriptRoot (Resolve-Path ./windows).Path

$catalog = Read-GenesisCatalog -Path ./windows/catalog/software.json
$roles = Read-GenesisRoles -Path ./windows/catalog/roles.json

$events = [Collections.Generic.List[string]]::new()
$wingetPkgs = @{ 'Git.Git' = '2.47.1' }
$npxReady = $false
$ffmpegReady = $false

function Find-WinGetCommand {
    return {
        param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Args)
        $verb = $Args[0]
        if ($verb -eq 'source') { $global:LASTEXITCODE = 0; return }
        if ($verb -eq 'export') {
            $outPath = $Args[[Array]::IndexOf($Args, '--output') + 1]
            $pkgs = @(foreach ($k in $wingetPkgs.Keys) { @{ PackageIdentifier = $k; Version = $wingetPkgs[$k] } })
            (@{ Sources = @(@{ Packages = $pkgs }) } | ConvertTo-Json -Depth 6) | Set-Content -LiteralPath $outPath -Encoding UTF8
            $global:LASTEXITCODE = 0
            return
        }
        if ($verb -eq 'install') {
            $id = $Args[[Array]::IndexOf($Args, '--id') + 1]
            $events.Add("winget:$id")
            $wingetPkgs[$id] = '1.0.0'
            if ($id -eq 'OpenJS.NodeJS') { $script:npxReady = $true }
            if ($id -eq 'Gyan.FFmpeg') { $script:ffmpegReady = $true }
            $global:LASTEXITCODE = 0
            return
        }
    }
}

function Get-CommandToolVersion {
    param([Parameter(Mandatory)][string]$CommandName)
    if ($CommandName -eq 'ffmpeg') {
        if ($script:ffmpegReady) { return '8.0' }
        return $null
    }
    return $null
}

function Find-WindowsNpxCli {
    if (-not $script:npxReady) { return $null }
    return {
        param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Args)
        $events.Add("npx:$($Args -join ' ')")
        $global:LASTEXITCODE = 0
        if ($Args.Count -ge 3 -and $Args[1] -eq 'skills' -and $Args[2] -eq 'add') {
            $src = $Args[3]
            $sIdx = [Array]::IndexOf($Args, '-s')
            $skill = $Args[$sIdx + 1]
            $segs = $src -split '/'
            $repo = "$($segs[0])/$($segs[1])"
            $subpath = if ($segs.Length -gt 2) { ($segs[2..($segs.Length - 1)] -join '/') } else { '' }
            $names = if ($skill -eq '*') { @('csharp-expert', 'csharp-refactoring', 'msbuild') } else { @($skill) }
            $lockPath = Join-Path (Join-Path $HOME '.agents') '.skill-lock.json'
            $lockObj = if (Test-Path -LiteralPath $lockPath -PathType Leaf) {
                ConvertFrom-Json -InputObject ([string](Get-Content -LiteralPath $lockPath -Raw -Encoding UTF8))
            } else {
                [pscustomobject]@{ version = 3; skills = [pscustomobject]@{} }
            }
            foreach ($name in $names) {
                $skillDir = Join-Path (Join-Path (Join-Path $HOME '.agents') 'skills') $name
                [void][IO.Directory]::CreateDirectory($skillDir)
                Set-Content -LiteralPath (Join-Path $skillDir 'SKILL.md') -Value "---`nname: $name`n---" -Encoding UTF8
                $entry = [ordered]@{ source = $repo; sourceType = 'github'; commit = 'a579e350000' }
                if ($subpath) { $entry['skillPath'] = "$subpath/skills/$name/SKILL.md" }
                $lockObj.skills | Add-Member -NotePropertyName $name -NotePropertyValue ([pscustomobject]$entry) -Force
            }
            ($lockObj | ConvertTo-Json -Depth 6) | Set-Content -LiteralPath $lockPath -Encoding UTF8
        }
    }
}

$selectedSkills = Select-GenesisCatalogItems -Catalog $catalog -OnlyIds @('ffmpeg-skill', 'ambitious-ai') -Roles $roles
$okInstall = Invoke-GenesisCliRun -Action Install -Items $selectedSkills -Catalog $catalog -ScriptRoot (Resolve-Path ./windows).Path
if (-not $okInstall) { throw 'Expected skill install with auto-prerequisites to succeed' }
$ev = $events.ToArray()
if ($ev -notcontains 'winget:OpenJS.NodeJS') { throw "Missing auto-added Node.js: $($ev -join ' | ')" }
if ($ev -notcontains 'winget:Gyan.FFmpeg') { throw "Missing auto-added FFmpeg: $($ev -join ' | ')" }
if ($ev -notcontains 'npx:--yes skills add AGIBuild/ambitious-ai -g -s ambitious-ai -a codex cursor github-copilot -y') {
    throw "Missing ambitious-ai install: $($ev -join ' | ')"
}
if ([Array]::IndexOf($ev, 'winget:OpenJS.NodeJS') -ge [Array]::IndexOf($ev, 'npx:--yes skills add AGIBuild/ambitious-ai -g -s ambitious-ai -a codex cursor github-copilot -y')) {
    throw "Expected Node.js to install before npx skills: $($ev -join ' | ')"
}

$okCheck = Invoke-GenesisCliRun -Action Check -Items $selectedSkills -Catalog $catalog -ScriptRoot (Resolve-Path ./windows).Path
if (-not $okCheck) { throw 'Expected Check to pass for tracked skills' }

# 3. Untracked skill on disk fails Check, and -UpgradeSkills re-tracks + runs `skills update -g -y`!
$lockPath = Join-Path (Join-Path $HOME '.agents') '.skill-lock.json'
$lockObj = ConvertFrom-Json -InputObject ([string](Get-Content -LiteralPath $lockPath -Raw -Encoding UTF8))
$lockObj.skills.PSObject.Properties.Remove('ambitious-ai')
($lockObj | ConvertTo-Json -Depth 6) | Set-Content -LiteralPath $lockPath -Encoding UTF8
$events.Clear()

$ambitiousOnly = Select-GenesisCatalogItems -Catalog $catalog -OnlyIds @('ambitious-ai')
if (Invoke-GenesisCliRun -Action Check -Items $ambitiousOnly -Catalog $catalog -ScriptRoot (Resolve-Path ./windows).Path) {
    throw 'Expected Check to fail when ambitious-ai is untracked'
}
if (-not (Invoke-GenesisCliRun -Action Install -Items $ambitiousOnly -Catalog $catalog -ScriptRoot (Resolve-Path ./windows).Path -UpgradeSkills $true)) {
    throw 'Expected Install -UpgradeSkills to succeed'
}
if ($events.Count -ne 2 -or
    $events[0] -ne 'npx:--yes skills add AGIBuild/ambitious-ai -g -s ambitious-ai -a codex cursor github-copilot -y' -or
    $events[1] -ne 'npx:--yes skills update -g -y') {
    throw "Unexpected upgrade events: $($events -join ' | ')"
}

# 3b. Subpath wildcard skill pack (`dotnet-skills` -> `dotnet/skills/plugins/dotnet#*`):
#     Sibling plugin `plugins/dotnet-maui/...` must NOT match `plugins/dotnet#*`,
#     Install runs `skills add dotnet/skills/plugins/dotnet -g -s *`, and Check passes!
$mauiDir = Join-Path (Join-Path (Join-Path $HOME '.agents') 'skills') 'maui-theming'
[void][IO.Directory]::CreateDirectory($mauiDir)
Set-Content -LiteralPath (Join-Path $mauiDir 'SKILL.md') -Value "---`nname: maui-theming`n---" -Encoding UTF8
$lockObj = ConvertFrom-Json -InputObject ([string](Get-Content -LiteralPath $lockPath -Raw -Encoding UTF8))
$lockObj.skills | Add-Member -NotePropertyName 'maui-theming' -NotePropertyValue ([pscustomobject]@{
    source     = 'dotnet/skills'
    sourceType = 'github'
    commit     = '7d18ed30000'
    skillPath  = 'plugins/dotnet-maui/skills/maui-theming/SKILL.md'
}) -Force
($lockObj | ConvertTo-Json -Depth 6) | Set-Content -LiteralPath $lockPath -Encoding UTF8
$events.Clear()

$dotnetSkillOnly = Select-GenesisCatalogItems -Catalog $catalog -OnlyIds @('dotnet-skills')
if (Invoke-GenesisCliRun -Action Check -Items $dotnetSkillOnly -Catalog $catalog -ScriptRoot (Resolve-Path ./windows).Path) {
    throw 'Expected Check to fail when only sibling plugin plugins/dotnet-maui is installed'
}
if (-not (Invoke-GenesisCliRun -Action Install -Items $dotnetSkillOnly -Catalog $catalog -ScriptRoot (Resolve-Path ./windows).Path)) {
    throw 'Expected dotnet-skills pack install to succeed'
}
if ($events.ToArray() -notcontains 'npx:--yes skills add dotnet/skills/plugins/dotnet -g -s * -a codex cursor github-copilot -y') {
    throw "Missing dotnet-skills install command: $($events -join ' | ')"
}
if (-not (Invoke-GenesisCliRun -Action Check -Items $dotnetSkillOnly -Catalog $catalog -ScriptRoot (Resolve-Path ./windows).Path)) {
    throw 'Expected Check to pass for tracked dotnet-skills pack'
}
$dotnetRoleItems = Select-GenesisCatalogItems -Catalog $catalog -Profiles @('dotnet') -Roles $roles
if ($dotnetRoleItems.Id -notcontains 'dotnet-skills') {
    throw 'Expected dotnet role preset to include dotnet-skills'
}
# Reject path traversal in npxSkill spec
$tmpBadSkill = Join-Path ([IO.Path]::GetTempPath()) ("bad-skill-" + [Guid]::NewGuid().ToString('N') + ".json")
try {
    '[{"id":"bad-skill","name":"Bad","profile":"ai-skills","npxSkill":"dotnet/skills/../evil#*","desc":"bad"}]' | Set-Content -LiteralPath $tmpBadSkill -Encoding UTF8
    $badThrew = $false
    try { Read-GenesisCatalog -Path $tmpBadSkill } catch { $badThrew = $true }
    if (-not $badThrew) { throw 'Expected path traversal in npxSkill spec to be rejected' }
} finally {
    Remove-Item -LiteralPath $tmpBadSkill -Force -ErrorAction SilentlyContinue
}

# 4. Role preset resolution + Interactive TUI pre-selection with user override:
#    Slice a compact catalog (`git` installed, `ripgrep`, `jq`, `ambitious-ai` uninstalled).
#    `minimal` role pre-selects `ripgrep` & `jq`, while `ambitious-ai` starts unchecked.
#    User unchecks `ripgrep` (SPACE on index 0), moves DOWN to `ambitious-ai` (index 1 -> 2 is jq, wait: order in catalog is base -> ai-skills -> dev,
#    so selectable order is: [0]=ripgrep (prechecked), [1]=ambitious-ai (unchecked, wait already installed above so remove it first!), [2]=jq (prechecked))!
Remove-Item -LiteralPath (Join-Path $HOME '.agents') -Recurse -Force -ErrorAction SilentlyContinue
$events.Clear()
$miniCatalog = @($catalog | Where-Object { $_.Id -in @('git', 'ripgrep', 'ambitious-ai', 'jq') })
$PROFILE = [pscustomobject]@{ CurrentUserAllHosts = Join-Path $HOME 'Profile.ps1' }
$keys = [Collections.Generic.Queue[string]]::new()
$answers = [Collections.Generic.Queue[string]]::new()
function Read-GenesisKeyPress {
    if ($keys.Count -eq 0) { throw 'No key queued' }
    return $keys.Dequeue()
}
function Read-Host {
    param($Prompt)
    if ($answers.Count -eq 0) { return '' }
    return $answers.Dequeue()
}
function Find-WindowsVSCodeCli { return $null }
function Find-WindowsCursorCli { return $null }
# Selectable in Stage 1: [0]=ripgrep (minimal -> prechecked), [1]=ambitious-ai (unchecked), [2]=jq (minimal -> prechecked)
# User presses SPACE (unchecks ripgrep), DOWN, SPACE (checks ambitious-ai!), ENTER -> installs ambitious-ai + jq (NOT ripgrep!), then QUIT!
foreach ($k in @('SPACE', 'DOWN', 'SPACE', 'ENTER', 'QUIT')) { $keys.Enqueue($k) }
$answers.Enqueue('y')
$wizOk = Invoke-GenesisSetupWizard -Catalog $miniCatalog -ScriptRoot (Resolve-Path ./windows).Path -Roles $roles -PreselectProfiles @('minimal')
if (-not $wizOk) { throw 'Role pre-selected wizard failed' }
$wizEv = $events.ToArray()
if ($wizEv -contains 'winget:BurntSushi.ripgrep.MSVC') { throw "ripgrep should have been unchecked by user: $($wizEv -join ' | ')" }
if ($wizEv -notcontains 'winget:jqlang.jq') { throw "jq from minimal role should have remained selected: $($wizEv -join ' | ')" }
if ($wizEv -notcontains 'npx:--yes skills add AGIBuild/ambitious-ai -g -s ambitious-ai -a codex cursor github-copilot -y') {
    throw "ambitious-ai toggled on by user should have installed: $($wizEv -join ' | ')"
}
Write-Output 'Windows global agent skills & role preset tests passed'
''')
        self.assertIn("Windows global agent skills & role preset tests passed", out)

    def test_windows_i18n_precedence_live_switch_persistence_and_truncation(self):
        out = self.run_ps(r'''
$ErrorActionPreference = 'Stop'
. ./windows/lib/Registry.ps1
. ./windows/lib/Domain.ps1
. ./windows/lib/UseCases.ps1
. ./windows/lib/Adapters.ps1
. ./windows/lib/Personalization.ps1
. ./windows/lib/I18n.ps1
. ./windows/lib/ConsoleUI.ps1

$winRoot = (Resolve-Path ./windows).Path

# 1. C / GBK locale fallback to English, UTF-8 Chinese auto-detection, -Lang override, invalid -Lang rejection
$env:LC_ALL = 'C'
$env:GENESIS_LANG = ''
Initialize-GenesisI18n -ScriptRoot $winRoot
if ((Get-GenesisCurrentLang) -ne 'en') { throw "Expected en for C locale, got $(Get-GenesisCurrentLang)" }

$env:LC_ALL = 'zh_CN.GBK'
Initialize-GenesisI18n -ScriptRoot $winRoot
if ((Get-GenesisCurrentLang) -ne 'en') { throw "Expected en for GBK locale, got $(Get-GenesisCurrentLang)" }

$env:LC_ALL = 'zh_CN.UTF-8'
Initialize-GenesisI18n -ScriptRoot $winRoot
if ((Get-GenesisCurrentLang) -ne 'zh-CN') { throw "Expected zh-CN for zh_CN.UTF-8, got $(Get-GenesisCurrentLang)" }
if ((Get-GenesisItemName -Id 'netease-music' -Fallback 'x') -ne '网易云音乐') { throw 'Expected zh-CN NetEase Music name' }

Initialize-GenesisI18n -ScriptRoot $winRoot -Lang 'zh-TW'
if ((Get-GenesisCurrentLang) -ne 'zh-TW') { throw "Expected zh-TW override, got $(Get-GenesisCurrentLang)" }
if ((Get-GenesisItemName -Id 'netease-music' -Fallback 'x') -ne '網易雲音樂') { throw 'Expected zh-TW NetEase Music name' }

$threwBad = $false
try { Initialize-GenesisI18n -ScriptRoot $winRoot -Lang 'xx-BAD' } catch { $threwBad = $true }
if (-not $threwBad) { throw 'Expected invalid -Lang to throw' }

# 2. Verify Setup.ps1 -Action Plan -Lang zh-CN & -Lang en end-to-end
$planEn = (& ./windows/Setup.ps1 -Action Plan -Only netease-music -Lang en 6>&1 | Out-String)
if ($planEn -notlike '*NetEase Cloud Music*' -or $planEn -notlike '*Online music streaming*') {
    throw "Expected English plan output: $planEn"
}
$planTw = (& ./windows/Setup.ps1 -Action Plan -Only netease-music -Lang zh-TW 6>&1 | Out-String)
if ($planTw -notlike '*網易雲音樂*' -or $planTw -notlike '*未安裝:*') {
    throw "Expected zh-TW plan output: $planTw"
}

# 3. Live 'l'-key hot-switching inside Invoke-GenesisSetupWizard preserves selections & persists ~/.config/genesis/lang!
$env:LC_ALL = 'en_US.UTF-8'
$env:GENESIS_LANG = ''
$env:GENESIS_TUI_WIDTH = '76'
Initialize-GenesisI18n -ScriptRoot $winRoot -Lang 'en'
Reset-GenesisRegistries
Register-GenesisConsolePresenter
Register-GenesisDefaultWindowsPlugins -ScriptRoot $winRoot
Register-GenesisPersonalizationPlugins -ScriptRoot $winRoot

$catalog = Read-GenesisCatalog -Path ./windows/catalog/software.json
$roles = Read-GenesisRoles -Path ./windows/catalog/roles.json
$mini = @($catalog | Where-Object { $_.Id -in @('git', 'ripgrep', 'netease-music') })
$PROFILE = [pscustomobject]@{ CurrentUserAllHosts = Join-Path $HOME 'Profile.ps1' }

function Find-WinGetCommand { return { param([Parameter(ValueFromRemainingArguments = $true)][string[]]$A) $global:LASTEXITCODE = 0; if ($A[0] -eq 'export') { Set-Content -LiteralPath $A[[Array]::IndexOf($A, '--output') + 1] -Value '{"Sources":[{"Packages":[{"PackageIdentifier":"Git.Git","Version":"2.47.1"}]}]}' -Encoding UTF8 } } }
function Find-DotNetCommand { return $null }
function Get-WindowsRegistryAppMap { return @() }
function Get-AgentSkillInventory { return @{} }

$keys = [Collections.Generic.Queue[string]]::new()
# Role menu: press LANG (en -> zh-CN), then ENTER (select custom)
# Auto menu: press SPACE (select ripgrep), press LANG (zh-CN -> zh-TW), press LANG (zh-TW -> en), press LANG (en -> zh-CN), then QUIT!
foreach ($k in @('LANG', 'ENTER', 'SPACE', 'LANG', 'LANG', 'LANG', 'QUIT')) { $keys.Enqueue($k) }
function Read-GenesisKeyPress {
    if ($keys.Count -eq 0) { throw 'No key queued' }
    return $keys.Dequeue()
}

$ok = Invoke-GenesisSetupWizard -Catalog $mini -ScriptRoot $winRoot -Roles $roles
if (-not $ok) { throw 'Wizard returned false on live language switch test' }
if ((Get-GenesisCurrentLang) -ne 'zh-CN') { throw "Expected final cycled lang zh-CN, got $(Get-GenesisCurrentLang)" }
$prefFile = Join-Path (Join-Path (Join-Path $HOME '.config') 'genesis') 'lang'
if (-not (Test-Path -LiteralPath $prefFile -PathType Leaf)) { throw 'Missing persisted ~/.config/genesis/lang' }
$saved = (Get-Content -LiteralPath $prefFile -Encoding UTF8 | Select-Object -First 1).Trim()
if ($saved -ne 'zh-CN') { throw "Expected persisted lang zh-CN, got '$saved'" }

# 4. Verify narrow width truncation helper handles CJK cleanly
$trunc = Get-GenesisTruncatedText -Text '跨平台密码、Passkey 与 SSH 密钥安全管理器' -MaxWidth 14
if (-not $trunc.EndsWith('…') -or (Get-GenesisDisplayWidth $trunc) -gt 14) {
    throw "Bad CJK truncation: '$trunc' (width=$(Get-GenesisDisplayWidth $trunc))"
}

Write-Output 'Windows i18n live-switch & persistence tests passed'
''')
        self.assertIn("Windows i18n live-switch & persistence tests passed", out)
        self.assertIn("1. 自动安装", out)
        self.assertIn("1. 自動安裝", out)
        self.assertIn("1. Automatic installation", out)
        self.assertIn("已选: 1/2", out)
        self.assertIn("已選: 1/2", out)
        self.assertIn("Selected: 1/2", out)
        self.assertIn("…", out)


if __name__ == "__main__":
    unittest.main()
