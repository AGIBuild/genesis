# UI layer: semantic ANSI color theme, Space + Arrow-Key multi-select TUI, live language switching, and setup wizard.

# Fallback i18n shims when ConsoleUI.ps1 is dot-sourced standalone without I18n.ps1 (e.g. unit tests).
if (-not (Get-Command Get-GenesisText -ErrorAction SilentlyContinue)) {
    function Get-GenesisText {
        param([string]$Key, [string]$Fallback = '', [object[]]$Values = @())
        $msg = $Fallback
        for ($i = 0; $i -lt $Values.Count; $i++) { $msg = $msg.Replace("{$i}", [string]$Values[$i]) }
        return $msg
    }
    function Get-GenesisItemName { param([string]$Id, [string]$Fallback) return $Fallback }
    function Get-GenesisItemDesc { param([string]$Id, [string]$Fallback) return $Fallback }
    function Get-GenesisRoleTitle { param([string]$Id, [string]$Fallback) return $Fallback }
    function Get-GenesisRoleDesc { param([string]$Id, [string]$Fallback) return $Fallback }
    function Get-GenesisConfigDesc { param([string]$Key, [string]$Fallback) return $Fallback }
    function Get-GenesisGroupLabel { param([string]$RawGroup) return $RawGroup }
}

function Get-GenesisTheme {
    $useColor = (-not $env:NO_COLOR) -and (
        ($env:GENESIS_FORCE_COLOR -eq '1') -or (-not [Console]::IsOutputRedirected)
    )
    if ($useColor) {
        $esc = [char]27
        return [pscustomobject]@{
            Reset       = "$esc[0m"
            Bold        = "$esc[1m"
            Dim         = "$esc[2m"
            Green       = "$esc[32m"
            Yellow      = "$esc[33m"
            Cyan        = "$esc[36m"
            BlueBold    = "$esc[1;34m"
            CyanBold    = "$esc[1;36m"
            MagentaBold = "$esc[1;35m"
            Red         = "$esc[31m"
        }
    }
    return [pscustomobject]@{
        Reset = ''; Bold = ''; Dim = ''; Green = ''; Yellow = ''
        Cyan = ''; BlueBold = ''; CyanBold = ''; MagentaBold = ''; Red = ''
    }
}

$script:GenesisLiveBoard = @{
    Active     = $false
    DrawnLines = 0
    ScrollTop  = 0
    Col1       = 26
    Col2       = 30
    SpinIdx    = 0
    ActiveIdx  = 0
    FooterNote = ''
    Items      = @()
}

function Draw-GenesisLiveBoard {
    param([int]$FocusIndex = 0)
    if (-not $script:GenesisLiveBoard.Active) { return }

    $t = Get-GenesisTheme
    $esc = [char]27
    $frames = @('⠋', '⠙', '⠹', '⠸', '⠼', '⠴', '⠦', '⠧', '⠇', '⠏')
    $spin = $frames[$script:GenesisLiveBoard.SpinIdx % $frames.Count]
    $items = $script:GenesisLiveBoard.Items
    $total = $items.Count

    $doneCount = @($items | Where-Object { $_.State -eq 'done' }).Count
    $failCount = @($items | Where-Object { $_.State -eq 'failed' }).Count
    $curItem = $items | Where-Object { $_.State -eq 'running' } | Select-Object -First 1

    $termH = 0
    if ($env:GENESIS_TUI_HEIGHT) { [void][int]::TryParse($env:GENESIS_TUI_HEIGHT, [ref]$termH) }
    else { try { $termH = [Console]::WindowHeight } catch { $termH = 0 } }

    $startRow = 0
    $endRow = $total
    if ($total -gt 0 -and $termH -gt 0 -and ($total + 3) -gt $termH) {
        $budget = [Math]::Max(5, $termH - 4)
        if ($budget -lt $total -and $FocusIndex -ge 0) {
            if ($FocusIndex -lt $script:GenesisLiveBoard.ScrollTop) {
                $script:GenesisLiveBoard.ScrollTop = $FocusIndex
            } elseif ($FocusIndex -ge ($script:GenesisLiveBoard.ScrollTop + $budget)) {
                $script:GenesisLiveBoard.ScrollTop = $FocusIndex - $budget + 1
            }
            if (($script:GenesisLiveBoard.ScrollTop + $budget) -gt $total) {
                $script:GenesisLiveBoard.ScrollTop = $total - $budget
            }
            if ($script:GenesisLiveBoard.ScrollTop -lt 0) { $script:GenesisLiveBoard.ScrollTop = 0 }
            $startRow = $script:GenesisLiveBoard.ScrollTop
            $endRow = $startRow + $budget
        }
    }

    if ($script:GenesisLiveBoard.DrawnLines -gt 0) {
        [Console]::Write("$esc[$($script:GenesisLiveBoard.DrawnLines)A`r")
    }
    $drawn = 0

    if ($startRow -gt 0) {
        [Console]::Write("$esc[2K")
        [Console]::WriteLine("  $($t.Dim)$(Get-GenesisText 'ui.live.earlier' '↑ {0} earlier item(s)' @($startRow))$($t.Reset)")
        $drawn++
    }

    $lblQueued = Get-GenesisText 'ui.badge.queued' 'queued'
    $lblInstalled = Get-GenesisText 'ui.badge.installed' 'installed'
    $lblFailed = Get-GenesisText 'ui.badge.failed' 'failed'
    $lblInstalling = Get-GenesisText 'ui.live.installing' 'installing...'

    for ($i = $startRow; $i -lt $endRow; $i++) {
        $it = $items[$i]
        [Console]::Write("$esc[2K")
        $namePad = ' ' * ([Math]::Max(1, $script:GenesisLiveBoard.Col1 - (Get-GenesisDisplayWidth $it.Name)))

        switch ($it.State) {
            'queued' {
                $icon = "$($t.Dim)[·]$($t.Reset)"
                $nameStr = "$($t.Dim)$($it.Name)$($t.Reset)"
                $plainBadge = $lblQueued
                $badge = "$($t.Dim)$lblQueued$($t.Reset)"
                $right = "$($t.Dim)[$($it.Spec)]$($t.Reset)"
            }
            'running' {
                $icon = "$($t.CyanBold)[$spin]$($t.Reset)"
                $nameStr = "$($t.CyanBold)$($it.Name)$($t.Reset)"
                $plainBadge = if ($it.Detail) { $it.Detail } else { $lblInstalling }
                $badge = "$($t.Yellow)$plainBadge$($t.Reset)"
                $right = "$($t.Cyan)$($it.Elapsed)$($t.Reset) $($t.Dim)[$($it.Spec)]$($t.Reset)"
            }
            'done' {
                $icon = "$($t.Green)[✓]$($t.Reset)"
                $nameStr = "$($t.Green)$($it.Name)$($t.Reset)"
                $plainBadge = "$lblInstalled · $($it.Detail)"
                $badge = "$($t.Green)$lblInstalled$($t.Reset) · $($t.Cyan)$($it.Detail)$($t.Reset)"
                $right = "$($t.Dim)($($it.Elapsed))$($t.Reset)"
            }
            'failed' {
                $icon = "$($t.Red)[✗]$($t.Reset)"
                $nameStr = "$($t.Red)$($it.Name)$($t.Reset)"
                $plainBadge = "$lblFailed · $($it.Detail)"
                $badge = "$($t.Red)$plainBadge$($t.Reset)"
                $right = "$($t.Dim)($($it.Elapsed))$($t.Reset)"
            }
        }
        $badgePad = ' ' * ([Math]::Max(1, $script:GenesisLiveBoard.Col2 - (Get-GenesisDisplayWidth $plainBadge)))
        [Console]::WriteLine("  $icon $nameStr$namePad$badge$badgePad$right")
        $drawn++
    }

    if ($endRow -lt $total) {
        [Console]::Write("$esc[2K")
        [Console]::WriteLine("  $($t.Dim)$(Get-GenesisText 'ui.live.remaining' '↓ {0} remaining item(s)' @($total - $endRow))$($t.Reset)")
        $drawn++
    }

    [Console]::Write("$esc[2K")
    if ($script:GenesisLiveBoard.FooterNote) {
        [Console]::WriteLine("  $($t.BlueBold)$spin $($script:GenesisLiveBoard.FooterNote)$($t.Reset)")
    } elseif ($curItem) {
        $progTxt = Get-GenesisText 'ui.live.progress' 'Progress: {0}/{1} installed' @($doneCount, $total)
        $failTxt = Get-GenesisText 'ui.live.failed_count' '{0} failed' @($failCount)
        $actTxt = Get-GenesisText 'ui.live.active' 'active: {0}' @($curItem.Name)
        [Console]::WriteLine("  $($t.CyanBold)$progTxt$($t.Reset) · $($t.Dim)$failTxt$($t.Reset) · $($t.Cyan)$actTxt$($t.Reset)")
    } else {
        $doneTxt = Get-GenesisText 'ui.live.completed' 'Completed: {0}/{1} installed' @($doneCount, $total)
        $failTxt = Get-GenesisText 'ui.live.failed_count' '{0} failed' @($failCount)
        [Console]::WriteLine("  $($t.Green)$doneTxt$($t.Reset) · $($t.Dim)$failTxt$($t.Reset)")
    }
    $drawn++
    $script:GenesisLiveBoard.DrawnLines = $drawn
}

function Register-GenesisConsolePresenter {
    Set-GenesisPresenter -Handler {
        param([string]$EventName, [hashtable]$Payload)
        $t = Get-GenesisTheme
        $esc = [char]27
        switch ($EventName) {
            'Section' {
                Write-Host "$($t.BlueBold)==> $($Payload.Title)$($t.Reset)"
            }
            'Info' {
                Write-Host $Payload.Message
            }
            'Warning' {
                if (-not $script:GenesisLiveBoard.Active) {
                    Write-Warning $Payload.Message
                }
            }
            'PrereqAutoAdded' {
                Write-Host "$($t.Cyan)$(Get-GenesisText 'ui.presenter.prereq_added' 'Auto-added prerequisite:')$($t.Reset) $($Payload.Name) $($t.Dim)($($Payload.Detail))$($t.Reset)"
            }
            'BootstrapProviderStart' {
                $label = if ($Payload.Name -eq 'winget') { 'WinGet (App Installer)' } else { $Payload.Name }
                Write-Host "`n$($t.BlueBold)==> $(Get-GenesisText 'ui.presenter.bootstrap_start' 'Installing required prerequisite: {0}...' @($label))$($t.Reset)"
            }
            'BootstrapProviderDone' {
                $label = if ($Payload.Name -eq 'winget') { 'WinGet' } else { $Payload.Name }
                Write-Host "  $($t.Green)✓ $(Get-GenesisText 'ui.presenter.bootstrap_done' '{0} is ready.' @($label))$($t.Reset)"
            }
            'BootstrapProviderFailed' {
                $label = if ($Payload.Name -eq 'winget') { 'WinGet' } else { $Payload.Name }
                Write-Warning (Get-GenesisText 'ui.presenter.bootstrap_failed' 'Failed to install required prerequisite: {0}.' @($label))
            }
            'BatchPlanInit' {
                $planItems = @($Payload.Items)
                $canTui = ($planItems.Count -gt 0) -and (-not [Console]::IsOutputRedirected)
                $col1 = 26
                $boardRows = @(foreach ($p in $planItems) {
                    $locName = Get-GenesisItemName -Id $p.Id -Fallback $p.Name
                    $w = (Get-GenesisDisplayWidth $locName) + 2
                    if ($w -gt $col1) { $col1 = [Math]::Min(34, $w) }
                    [pscustomobject]@{
                        Name    = $locName
                        Spec    = "$($p.AutoProvider):$($p.AutoSpec)"
                        State   = 'queued'
                        Detail  = ''
                        Elapsed = '0s'
                    }
                })
                $script:GenesisLiveBoard.Items = $boardRows
                $script:GenesisLiveBoard.DrawnLines = 0
                $script:GenesisLiveBoard.ScrollTop = 0
                $script:GenesisLiveBoard.Col1 = $col1
                $script:GenesisLiveBoard.FooterNote = ''
                $script:GenesisLiveBoard.Active = $canTui
                if ($canTui) {
                    Write-Host "`n$($t.BlueBold)==> $(Get-GenesisText 'ui.live.title' 'Installing {0} selected item(s) — live status' @($boardRows.Count))$($t.Reset)"
                    [Console]::Write("$esc[?25l$esc[?7l")
                    Draw-GenesisLiveBoard -FocusIndex 0
                }
            }
            'BatchPlanFinish' {
                if ($script:GenesisLiveBoard.Active) {
                    $script:GenesisLiveBoard.FooterNote = ''
                    Draw-GenesisLiveBoard -FocusIndex -1
                    [Console]::Write("$esc[?7h$esc[?25h")
                    $script:GenesisLiveBoard.Active = $false
                }
            }
            'SyncIndex' {
                $syncMsg = Get-GenesisText 'ui.presenter.sync_index' 'Syncing {0} index to ensure latest package versions...' @($Payload.Manager)
                if ($script:GenesisLiveBoard.Active) {
                    $script:GenesisLiveBoard.FooterNote = $syncMsg
                    Draw-GenesisLiveBoard -FocusIndex 0
                } else {
                    Write-Host $syncMsg
                }
            }
            'InstallStepStart' {
                $idx = $Payload.Step - 1
                if ($script:GenesisLiveBoard.Active) {
                    $script:GenesisLiveBoard.FooterNote = ''
                    $script:GenesisLiveBoard.ActiveIdx = $idx
                    $script:GenesisLiveBoard.Items[$idx].State = 'running'
                    $script:GenesisLiveBoard.Items[$idx].Detail = Get-GenesisText 'ui.live.starting' 'starting...'
                    $script:GenesisLiveBoard.Items[$idx].Elapsed = '0s'
                    Draw-GenesisLiveBoard -FocusIndex $idx
                } else {
                    $stepTxt = Get-GenesisText 'ui.presenter.installing_step' '[{0}/{1}] Installing {2}' @($Payload.Step, $Payload.Total, $Payload.Name)
                    Write-Host "`n$($t.CyanBold)$stepTxt$($t.Reset) $($t.Dim)($($Payload.Detail))$($t.Reset)"
                }
            }
            'InstallStepTick' {
                if ($script:GenesisLiveBoard.Active) {
                    $idx = $script:GenesisLiveBoard.ActiveIdx
                    $script:GenesisLiveBoard.SpinIdx++
                    $script:GenesisLiveBoard.Items[$idx].Detail = $Payload.Phase
                    $script:GenesisLiveBoard.Items[$idx].Elapsed = $Payload.Elapsed
                    Draw-GenesisLiveBoard -FocusIndex $idx
                }
            }
            'InstallStepDone' {
                $idx = $Payload.Step - 1
                if ($script:GenesisLiveBoard.Active) {
                    $script:GenesisLiveBoard.Items[$idx].State = 'done'
                    $script:GenesisLiveBoard.Items[$idx].Detail = $Payload.Version
                    $script:GenesisLiveBoard.Items[$idx].Elapsed = $Payload.Elapsed
                    Draw-GenesisLiveBoard -FocusIndex $idx
                } else {
                    $doneMsg = Get-GenesisText 'ui.presenter.step_done' '[{0}/{1}] {2} installed ({3}, {4}).' @($Payload.Step, $Payload.Total, $Payload.Name, $Payload.Version, $Payload.Elapsed)
                    Write-Host "$($t.Green)  ✓ $doneMsg$($t.Reset)"
                }
            }
            'InstallStepFailed' {
                $idx = $Payload.Step - 1
                if ($script:GenesisLiveBoard.Active) {
                    $script:GenesisLiveBoard.Items[$idx].State = 'failed'
                    $script:GenesisLiveBoard.Items[$idx].Detail = $Payload.Reason
                    $script:GenesisLiveBoard.Items[$idx].Elapsed = $Payload.Elapsed
                    Draw-GenesisLiveBoard -FocusIndex $idx
                } else {
                    Write-Warning (Get-GenesisText 'ui.presenter.step_failed' '[{0}/{1}] {2} failed ({3}) — continuing with remaining items.' @($Payload.Step, $Payload.Total, $Payload.Name, $Payload.Reason))
                }
            }
            'SoftwareInstalled' {
                $locName = if ($Payload.Id) { Get-GenesisItemName -Id $Payload.Id -Fallback $Payload.Name } else { $Payload.Name }
                $locDesc = if ($Payload.Id) { Get-GenesisItemDesc -Id $Payload.Id -Fallback $Payload.Desc } else { $Payload.Desc }
                $suffix = if ($locDesc) { " $($t.Dim)— $locDesc$($t.Reset)" } else { '' }
                Write-Host "$($t.Green)$(Get-GenesisText 'ui.presenter.installed' 'Installed:')$($t.Reset) $locName ($($t.Cyan)$($Payload.Version)$($t.Reset))$suffix"
            }
            'SoftwareMissing' {
                $locName = if ($Payload.Id) { Get-GenesisItemName -Id $Payload.Id -Fallback $Payload.Name } else { $Payload.Name }
                $locDesc = if ($Payload.Id) { Get-GenesisItemDesc -Id $Payload.Id -Fallback $Payload.Desc } else { $Payload.Desc }
                $suffix = if ($locDesc) { " $($t.Dim)— $locDesc$($t.Reset)" } else { '' }
                Write-Host "$($t.Yellow)$(Get-GenesisText 'ui.presenter.missing' 'Missing:')$($t.Reset)   $locName $($t.Dim)($($Payload.Detail))$($t.Reset)$suffix"
            }
            'InstallerOpened' {
                Write-Host (Get-GenesisText 'ui.presenter.installer_launched' 'Launched installer for {0}: {1}' @($Payload.Name, $Payload.File))
            }
            'WebsiteOpened' {
                Write-Host (Get-GenesisText 'ui.presenter.website_opened' 'Opened official download page for {0}: {1}' @($Payload.Name, $Payload.Url))
            }
            'ConfigStatus' {
                switch ($Payload.Status) {
                    'template'   { Write-Host "$($t.Green)$(Get-GenesisText 'ui.presenter.installed' 'Installed:')$($t.Reset) $($Payload.Label) ($($t.Cyan)$(Get-GenesisText 'ui.badge.template' 'GENESIS template')$($t.Reset))" }
                    'preserved'  { Write-Host "$($t.Green)$(Get-GenesisText 'ui.presenter.installed' 'Installed:')$($t.Reset) $($Payload.Label) ($($t.Cyan)$(Get-GenesisText 'ui.presenter.preserved_note' 'existing file preserved · never overwritten')$($t.Reset))" }
                    'configured' { Write-Host "$($t.Green)$(Get-GenesisText 'ui.presenter.installed' 'Installed:')$($t.Reset) $($Payload.Label) ($($t.Cyan)$($Payload.Note)$($t.Reset))" }
                    'created'    { Write-Host "$($t.Green)$(Get-GenesisText 'ui.presenter.created' 'Created:')$($t.Reset) $($Payload.Label)" }
                    'updated'    { Write-Host "$($t.Green)$(Get-GenesisText 'ui.presenter.updated' 'Updated:')$($t.Reset) $($Payload.Label)" }
                    'skipped'    { Write-Host "$($t.Yellow)$(Get-GenesisText 'ui.presenter.skipped' 'Skipped:')$($t.Reset) $($Payload.Label) $($t.Dim)($($Payload.Note))$($t.Reset)" }
                    'missing'    { Write-Host "$($t.Yellow)$(Get-GenesisText 'ui.presenter.missing' 'Missing:')$($t.Reset) $($Payload.Label) ($($Payload.Note))" }
                    'outdated'   { Write-Host "$($t.Yellow)$(Get-GenesisText 'ui.presenter.outdated' 'Outdated:')$($t.Reset) $($Payload.Label) ($($Payload.Note))" }
                }
            }
        }
    }
}

function Read-GenesisKeyPress {
    $keyInfo = [Console]::ReadKey($true)
    if ($keyInfo.Modifiers -band [ConsoleModifiers]::Control) {
        if ($keyInfo.Key -in @([ConsoleKey]::C, [ConsoleKey]::D)) { return 'QUIT' }
    }
    switch ($keyInfo.Key) {
        ([ConsoleKey]::UpArrow)   { return 'UP' }
        ([ConsoleKey]::DownArrow) { return 'DOWN' }
        ([ConsoleKey]::Spacebar)  { return 'SPACE' }
        ([ConsoleKey]::Enter)     { return 'ENTER' }
        ([ConsoleKey]::Escape)    { return 'QUIT' }
    }
    switch ($keyInfo.KeyChar) {
        { $_ -in @('k', 'K') } { return 'UP' }
        { $_ -in @('j', 'J') } { return 'DOWN' }
        { $_ -in @('g', 'G') } { return 'GROUP' }
        { $_ -in @('a', 'A') } { return 'ALL' }
        { $_ -in @('l', 'L') } { return 'LANG' }
        { $_ -in @('q', 'Q') } { return 'QUIT' }
    }
    return 'OTHER'
}

function Confirm-GenesisPrompt {
    param(
        [Parameter(Mandatory)][string]$Prompt,
        [bool]$DefaultYes = $false
    )

    $suffix = if ($DefaultYes) { '[Y/n]' } else { '[y/N]' }
    while ($true) {
        $answer = Read-Host "$Prompt $suffix"
        if ($null -eq $answer) { throw (Get-GenesisText 'ui.tui.input_ended' 'Input ended; setup stopped.') }
        $norm = $answer.Trim().ToLowerInvariant()
        if ($norm -eq '') { return $DefaultYes }
        if ($norm -in @('y', 'yes')) { return $true }
        if ($norm -in @('n', 'no')) { return $false }
        Write-Host (Get-GenesisText 'ui.tui.enter_yn' 'Please enter y or n.')
    }
}

function Get-GenesisDisplayWidth {
    param([AllowEmptyString()][string]$Text)
    $w = 0
    foreach ($ch in ([string]$Text).ToCharArray()) {
        $cp = [int]$ch
        # CJK Unified Ideographs, Hangul, Kana, CJK Symbols & Fullwidth Forms are double-width;
        # General Punctuation / Arrows / Box Drawing / Dingbats (0x2000..0x27FF) render as single-width.
        $isWide = ($cp -ge 0x1100) -and (-not ($cp -ge 0x2000 -and $cp -le 0x27FF))
        $w += if ($isWide) { 2 } else { 1 }
    }
    return $w
}

function Get-GenesisTruncatedText {
    param(
        [AllowEmptyString()][string]$Text,
        [int]$MaxWidth
    )
    $ellipsis = '…'
    $ellipsisW = Get-GenesisDisplayWidth $ellipsis
    if ($MaxWidth -le $ellipsisW -or (Get-GenesisDisplayWidth $Text) -le $MaxWidth) {
        return $Text
    }
    $limit = $MaxWidth - $ellipsisW
    $sb = [System.Text.StringBuilder]::new()
    $w = 0
    foreach ($ch in ([string]$Text).ToCharArray()) {
        $cw = Get-GenesisDisplayWidth ([string]$ch)
        if (($w + $cw) -gt $limit) { break }
        [void]$sb.Append($ch)
        $w += $cw
    }
    [void]$sb.Append($ellipsis)
    return $sb.ToString()
}

function Invoke-GenesisCheckboxMenu {
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Rows,
        [Parameter(Mandatory)]$Theme,
        [scriptblock]$RefreshRows = $null,
        [string]$HeaderKey = '',
        [string]$HeaderFallback = ''
    )

    $esc = [char]27
    $rowCount = $Rows.Count
    $selectableIndices = [Collections.Generic.List[int]]::new()
    $selectableGroups = [Collections.Generic.List[string]]::new()
    $initialChecked = [Collections.Generic.List[bool]]::new()
    $rowToSel = New-Object int[] $rowCount
    $curGrp = ''

    for ($i = 0; $i -lt $rowCount; $i++) {
        $rowToSel[$i] = -1
        if ($Rows[$i].Type -eq 'group') {
            $curGrp = if ($Rows[$i].PSObject.Properties['RawGroup'] -and $Rows[$i].RawGroup) { [string]$Rows[$i].RawGroup } else { [string]$Rows[$i].Label }
            continue
        }
        if ($Rows[$i].Type -eq 'selectable') {
            $rowToSel[$i] = $selectableIndices.Count
            $selectableIndices.Add($i)
            $selectableGroups.Add($curGrp)
            $initialChecked.Add([bool]($Rows[$i].PSObject.Properties['Preselected'] -and $Rows[$i].Preselected))
        }
    }

    $selCount = $selectableIndices.Count
    $checked = $initialChecked.ToArray()
    $cursor = 0
    $scrollTop = 0
    $linesDrawn = 0
    $col1Target = 26
    $col2Target = 28

    $computeLayout = {
        $c1 = 26
        $c2 = 28
        $lblInst = Get-GenesisText 'ui.badge.installed' 'installed'
        $lblUninst = Get-GenesisText 'ui.badge.not_installed' 'not installed'
        for ($ii = 0; $ii -lt $rowCount; $ii++) {
            if ($Rows[$ii].Type -eq 'group') { continue }
            $lw = (Get-GenesisDisplayWidth $Rows[$ii].Label) + 2
            if ($lw -gt $c1) { $c1 = [Math]::Min(34, $lw) }
            $stTxt = switch ($Rows[$ii].Type) {
                'installed'   { "$lblInst · $($Rows[$ii].Extra)" }
                'unavailable' { Get-GenesisText 'ui.badge.unavailable' 'unavailable: {0}' @($Rows[$ii].Extra) }
                default       { if ($Rows[$ii].Extra) { [string]$Rows[$ii].Extra } else { $lblUninst } }
            }
            $sw = (Get-GenesisDisplayWidth $stTxt) + 2
            if ($sw -gt $c2) { $c2 = [Math]::Min(38, $sw) }
        }
        return @($c1, $c2)
    }

    $dims = & $computeLayout
    $col1Target = $dims[0]
    $col2Target = $dims[1]

    $drawFrame = {
        param([bool]$RedrawHeader = $false)
        $checkedTotal = 0
        for ($k = 0; $k -lt $selCount; $k++) {
            if ($checked[$k]) { $checkedTotal++ }
        }

        $lblInst = Get-GenesisText 'ui.badge.installed' 'installed'
        $lblUninst = Get-GenesisText 'ui.badge.not_installed' 'not installed'
        $lblSel = Get-GenesisText 'ui.badge.selected' 'selected'
        $langBadge = Get-GenesisText 'lang.badge' 'EN'

        $termH = 0
        if ($env:GENESIS_TUI_HEIGHT) {
            [void][int]::TryParse($env:GENESIS_TUI_HEIGHT, [ref]$termH)
        } else {
            try { $termH = [Console]::WindowHeight } catch { $termH = 0 }
        }
        $termW = 0
        if ($env:GENESIS_TUI_WIDTH) {
            [void][int]::TryParse($env:GENESIS_TUI_WIDTH, [ref]$termW)
        } else {
            try { $termW = [Console]::WindowWidth } catch { $termW = 0 }
        }

        $startRow = 0
        $endRow = $rowCount
        $extraChrome = if ($HeaderKey) { 3 } else { 2 }
        if ($selCount -gt 0 -and $termH -gt 0 -and ($rowCount + $extraChrome) -gt $termH) {
            $budget = [Math]::Max(5, $termH - $extraChrome - 2)
            if ($budget -lt $rowCount) {
                $focusRow = $selectableIndices[$cursor]
                $anchorRow = if ($focusRow -gt 0 -and $Rows[$focusRow - 1].Type -eq 'group') { $focusRow - 1 } else { $focusRow }
                if ($anchorRow -lt $scrollTop) {
                    $scrollTop = $anchorRow
                } elseif ($focusRow -ge ($scrollTop + $budget)) {
                    $scrollTop = $focusRow - $budget + 1
                }
                if (($scrollTop + $budget) -gt $rowCount) { $scrollTop = $rowCount - $budget }
                if ($scrollTop -lt 0) { $scrollTop = 0 }
                $startRow = $scrollTop
                $endRow = $scrollTop + $budget
            }
        }

        if ($linesDrawn -gt 0) {
            $upLines = if ($RedrawHeader -and $HeaderKey) { $linesDrawn + 1 } else { $linesDrawn }
            [Console]::Write("$esc[$($upLines)A`r")
        }

        if ($HeaderKey -and ($linesDrawn -eq 0 -or $RedrawHeader)) {
            $hdrText = Get-GenesisText $HeaderKey $HeaderFallback
            [Console]::Write("$esc[2K")
            [Console]::WriteLine("$($Theme.BlueBold)==> $hdrText$($Theme.Reset) $($Theme.Dim)[$langBadge]$($Theme.Reset)")
        }
        $linesDrawn = 0

        if ($startRow -gt 0) {
            [Console]::Write("$esc[2K")
            [Console]::WriteLine("  $($Theme.Dim)$(Get-GenesisText 'ui.tui.more_above' '↑ {0} more above' @($startRow))$($Theme.Reset)")
            $linesDrawn++
        }

        for ($rIdx = $startRow; $rIdx -lt $endRow; $rIdx++) {
            $row = $Rows[$rIdx]
            [Console]::Write("$esc[2K")
            if ($row.Type -eq 'group') {
                [Console]::WriteLine("  $($Theme.BlueBold)[$($row.Label)]$($Theme.Reset)")
                $linesDrawn++
                continue
            }

            $namePadCount = [Math]::Max(1, $col1Target - (Get-GenesisDisplayWidth $row.Label))
            $namePad = ' ' * $namePadCount
            $summaryCol = ''
            if ($row.Source) {
                $descTxt = [string]$row.Source
                if ($termW -ge 40) {
                    $availDescW = $termW - 11 - $col1Target - $col2Target
                    if ($availDescW -ge 8) {
                        $descTxt = Get-GenesisTruncatedText -Text $descTxt -MaxWidth $availDescW
                    }
                }
                $summaryCol = " $($Theme.Dim)— $descTxt$($Theme.Reset)"
            }

            switch ($row.Type) {
                'installed' {
                    $plainStatus = "$lblInst · $($row.Extra)"
                    $statusPad = ' ' * ([Math]::Max(1, $col2Target - (Get-GenesisDisplayWidth $plainStatus)))
                    $badge = "$($Theme.Green)$lblInst$($Theme.Reset) · $($Theme.Cyan)$($row.Extra)$($Theme.Reset)"
                    [Console]::WriteLine("    $($Theme.Green)[✓] $($row.Label)$($Theme.Reset)$namePad$badge$statusPad$summaryCol")
                }
                'unavailable' {
                    $plainStatus = Get-GenesisText 'ui.badge.unavailable' 'unavailable: {0}' @($row.Extra)
                    $statusPad = ' ' * ([Math]::Max(1, $col2Target - (Get-GenesisDisplayWidth $plainStatus)))
                    $badge = "$($Theme.Red)$plainStatus$($Theme.Reset)"
                    [Console]::WriteLine("    $($Theme.Dim)[-] $($row.Label)$($Theme.Reset)$namePad$badge$statusPad$summaryCol")
                }
                'selectable' {
                    $sIdx = $rowToSel[$rIdx]
                    $isCur = ($selCount -gt 0) -and ($sIdx -eq $cursor)
                    $isChk = $checked[$sIdx]
                    if ($isChk) {
                        $box = "$($Theme.MagentaBold)[●]$($Theme.Reset)"
                        $badge = "$($Theme.MagentaBold)$lblSel$($Theme.Reset)"
                        $plainStatus = $lblSel
                    } elseif ($row.Extra) {
                        $box = '[ ]'
                        $badge = "$($Theme.Yellow)$($row.Extra)$($Theme.Reset)"
                        $plainStatus = [string]$row.Extra
                    } else {
                        $box = '[ ]'
                        $badge = "$($Theme.Yellow)$lblUninst$($Theme.Reset)"
                        $plainStatus = $lblUninst
                    }
                    $statusPad = ' ' * ([Math]::Max(1, $col2Target - (Get-GenesisDisplayWidth $plainStatus)))
                    $pointer = if ($isCur) { "$($Theme.CyanBold)❯$($Theme.Reset)" } else { ' ' }
                    $nameColor = if ($isCur) { $Theme.CyanBold } else { $Theme.Bold }
                    [Console]::WriteLine("  $pointer $box $nameColor$($row.Label)$($Theme.Reset)$namePad$badge$statusPad$summaryCol")
                }
            }
            $linesDrawn++
        }

        if ($endRow -lt $rowCount) {
            [Console]::Write("$esc[2K")
            [Console]::WriteLine("  $($Theme.Dim)$(Get-GenesisText 'ui.tui.more_below' '↓ {0} more below' @($rowCount - $endRow))$($Theme.Reset)")
            $linesDrawn++
        }

        if ($selCount -gt 0) {
            [Console]::Write("$esc[2K")
            $selTxt = Get-GenesisText 'ui.tui.selected_count' 'Selected: {0}/{1}' @($checkedTotal, $selCount)
            $hintTxt = Get-GenesisText 'ui.tui.hint_multi' '↑/↓ move · Space toggle · g group · a all · l 中文 · Enter confirm · q quit'
            [Console]::WriteLine("  $($Theme.CyanBold)$selTxt$($Theme.Reset) $($Theme.Dim)($hintTxt)$($Theme.Reset)")
            $linesDrawn++
        }
    }

    if ($selCount -eq 0) {
        $cursor = -1
        . $drawFrame
        Write-Host "  $($Theme.Green)$(Get-GenesisText 'ui.tui.all_installed' 'All available items in this section are already installed.')$($Theme.Reset)"
        return [pscustomobject]@{ Action = 'confirm'; Items = @() }
    }

    [Console]::Write("$esc[?25l$esc[?7l")
    try {
        . $drawFrame
        while ($true) {
            $key = Read-GenesisKeyPress
            switch ($key) {
                'UP' {
                    $cursor = ($cursor - 1 + $selCount) % $selCount
                    . $drawFrame
                }
                'DOWN' {
                    $cursor = ($cursor + 1) % $selCount
                    . $drawFrame
                }
                'SPACE' {
                    $checked[$cursor] = -not $checked[$cursor]
                    . $drawFrame
                }
                'GROUP' {
                    $targetGrp = $selectableGroups[$cursor]
                    $grpAllOn = $true
                    for ($k = 0; $k -lt $selCount; $k++) {
                        if ($selectableGroups[$k] -eq $targetGrp -and -not $checked[$k]) {
                            $grpAllOn = $false
                            break
                        }
                    }
                    for ($k = 0; $k -lt $selCount; $k++) {
                        if ($selectableGroups[$k] -eq $targetGrp) {
                            $checked[$k] = -not $grpAllOn
                        }
                    }
                    . $drawFrame
                }
                'ALL' {
                    $allOn = -not ($checked -contains $false)
                    for ($k = 0; $k -lt $selCount; $k++) { $checked[$k] = -not $allOn }
                    . $drawFrame
                }
                'LANG' {
                    if (Get-Command Switch-GenesisLanguage -ErrorAction SilentlyContinue) {
                        [void](Switch-GenesisLanguage)
                        if ($RefreshRows) {
                            $Rows = @(& $RefreshRows)
                        }
                        $dims = & $computeLayout
                        $col1Target = $dims[0]
                        $col2Target = $dims[1]
                        . $drawFrame $true
                    }
                }
                'ENTER' {
                    $chosen = [Collections.Generic.List[object]]::new()
                    for ($k = 0; $k -lt $selCount; $k++) {
                        if ($checked[$k]) {
                            $rowIdx = $selectableIndices[$k]
                            $chosen.Add($Rows[$rowIdx].Item)
                        }
                    }
                    return [pscustomobject]@{ Action = 'confirm'; Items = $chosen.ToArray() }
                }
                'QUIT' {
                    Write-Host (Get-GenesisText 'ui.tui.setup_stopped' 'Setup stopped.')
                    return [pscustomobject]@{ Action = 'quit'; Items = @() }
                }
            }
        }
    } finally {
        [Console]::Write("$esc[?7h$esc[?25h")
    }
}

function Invoke-GenesisSingleSelectMenu {
    param(
        [Parameter(Mandatory)][object[]]$Options,
        [Parameter(Mandatory)]$Theme,
        [scriptblock]$RefreshOptions = $null,
        [string]$HeaderKey = '',
        [string]$HeaderFallback = ''
    )

    $esc = [char]27
    $count = $Options.Count
    if ($count -eq 0) { return [pscustomobject]@{ Action = 'confirm'; SelectedId = 'custom' } }

    $computeSingleLayout = {
        $c1 = 20
        foreach ($opt in $Options) {
            $w = (Get-GenesisDisplayWidth $opt.Title) + 2
            if ($w -gt $c1) { $c1 = [Math]::Min(32, $w) }
        }
        return $c1
    }

    $col1Target = & $computeSingleLayout
    $cursor = 0
    $linesDrawn = 0

    $drawSingle = {
        param([bool]$RedrawHeader = $false)
        $langBadge = Get-GenesisText 'lang.badge' 'EN'
        $termW = 0
        if ($env:GENESIS_TUI_WIDTH) {
            [void][int]::TryParse($env:GENESIS_TUI_WIDTH, [ref]$termW)
        } else {
            try { $termW = [Console]::WindowWidth } catch { $termW = 0 }
        }

        if ($linesDrawn -gt 0) {
            $upLines = if ($RedrawHeader -and $HeaderKey) { $linesDrawn + 1 } else { $linesDrawn }
            [Console]::Write("$esc[$($upLines)A`r")
        }

        if ($HeaderKey -and ($linesDrawn -eq 0 -or $RedrawHeader)) {
            $hdrText = Get-GenesisText $HeaderKey $HeaderFallback
            [Console]::Write("$esc[2K")
            [Console]::WriteLine("$($Theme.BlueBold)==> $hdrText$($Theme.Reset) $($Theme.Dim)[$langBadge]$($Theme.Reset)")
        }
        $linesDrawn = 0

        for ($i = 0; $i -lt $count; $i++) {
            $opt = $Options[$i]
            [Console]::Write("$esc[2K")
            $pad = ' ' * ([Math]::Max(1, $col1Target - (Get-GenesisDisplayWidth $opt.Title)))
            $descCol = ''
            if ($opt.Desc) {
                $descTxt = [string]$opt.Desc
                if ($termW -ge 40) {
                    $availW = $termW - 11 - $col1Target
                    if ($availW -ge 8) {
                        $descTxt = Get-GenesisTruncatedText -Text $descTxt -MaxWidth $availW
                    }
                }
                $descCol = " $($Theme.Dim)— $descTxt$($Theme.Reset)"
            }
            $pointer = if ($i -eq $cursor) { "$($Theme.CyanBold)❯$($Theme.Reset)" } else { ' ' }
            $radio = if ($i -eq $cursor) { "$($Theme.MagentaBold)(●)$($Theme.Reset)" } else { '( )' }
            $nameColor = if ($i -eq $cursor) { $Theme.CyanBold } else { $Theme.Bold }
            [Console]::WriteLine("  $pointer $radio $nameColor$($opt.Title)$($Theme.Reset)$pad$descCol")
            $linesDrawn++
        }

        [Console]::Write("$esc[2K")
        $roleFooter = Get-GenesisText 'ui.role.footer_label' 'Role preset: {0}' @($Options[$cursor].Id)
        $hintTxt = Get-GenesisText 'ui.tui.hint_single' '↑/↓ move · l 中文 · Enter select · q quit'
        [Console]::WriteLine("  $($Theme.CyanBold)$roleFooter$($Theme.Reset) $($Theme.Dim)($hintTxt)$($Theme.Reset)")
        $linesDrawn++
    }

    [Console]::Write("$esc[?25l$esc[?7l")
    try {
        . $drawSingle
        while ($true) {
            $key = Read-GenesisKeyPress
            switch ($key) {
                'UP' {
                    $cursor = ($cursor - 1 + $count) % $count
                    . $drawSingle
                }
                'DOWN' {
                    $cursor = ($cursor + 1) % $count
                    . $drawSingle
                }
                'LANG' {
                    if (Get-Command Switch-GenesisLanguage -ErrorAction SilentlyContinue) {
                        [void](Switch-GenesisLanguage)
                        if ($RefreshOptions) {
                            $Options = @(& $RefreshOptions)
                        }
                        $col1Target = & $computeSingleLayout
                        . $drawSingle $true
                    }
                }
                { $_ -in @('SPACE', 'ENTER') } {
                    return [pscustomobject]@{ Action = 'confirm'; SelectedId = [string]$Options[$cursor].Id }
                }
                'QUIT' {
                    Write-Host (Get-GenesisText 'ui.tui.setup_stopped' 'Setup stopped.')
                    return [pscustomobject]@{ Action = 'quit'; SelectedId = '' }
                }
            }
        }
    } finally {
        [Console]::Write("$esc[?7h$esc[?25h")
    }
}

function Invoke-GenesisSetupWizard {
    param(
        [Parameter(Mandatory)][object[]]$Catalog,
        [Parameter(Mandatory)][string]$ScriptRoot,
        [AllowEmptyCollection()][object[]]$Roles = @(),
        [AllowEmptyCollection()][string[]]$PreselectProfiles = @(),
        [AllowEmptyCollection()][string[]]$PreselectOnly = @(),
        [AllowEmptyCollection()][string[]]$PreselectPersonalize = @(),
        [bool]$UpgradeSkills = $false
    )

    if ($Host.Name -ne 'ConsoleHost' -or [Console]::IsInputRedirected) {
        throw 'Setup requires an interactive PowerShell console.'
    }

    $theme = Get-GenesisTheme
    $summary = New-GenesisSummary
    $profileNames = Get-GenesisCatalogProfiles -Catalog $Catalog
    $providersByName = @{}
    foreach ($p in @(Get-GenesisProviders)) { $providersByName[$p.Name] = $p }
    $winget = Find-WinGetCommand
    $dotnet = Find-DotNetCommand
    $gitSummary = Get-LocalGitIdentitySummary

    Write-Host "$($theme.BlueBold)============================================================$($theme.Reset)"
    Write-Host "$($theme.Bold)$(Get-GenesisText 'ui.banner.windows' 'GENESIS Windows Interactive Setup')$($theme.Reset)"
    Write-Host "$($theme.BlueBold)============================================================$($theme.Reset)"
    Write-Host "  PowerShell: $($theme.Cyan)$($PSVersionTable.PSVersion)$($theme.Reset)"
    $wingetState = if ($winget) { "$($theme.Green)$(Get-GenesisText 'ui.preflight.ready' 'ready')$($theme.Reset)" } else { "$($theme.Yellow)$(Get-GenesisText 'ui.preflight.not_installed' 'not installed')$($theme.Reset) $($theme.Dim)$(Get-GenesisText 'ui.preflight.will_auto_install' '(will auto-install)')$($theme.Reset)" }
    $gitState = if ($gitSummary) { "$($theme.Cyan)$gitSummary$($theme.Reset)" } else { "$($theme.Yellow)$(Get-GenesisText 'ui.preflight.not_configured' 'not configured')$($theme.Reset)" }
    $langName = Get-GenesisText 'lang.name' 'English'
    Write-Host "  WinGet:     $wingetState"
    Write-Host "  Git user:   $gitState"
    Write-Host "  $(Get-GenesisText 'ui.preflight.lang_label' 'Language:')   $($theme.Cyan)$langName$($theme.Reset) $($theme.Dim)(l · -Lang)$($theme.Reset)"

    if (-not $winget) {
        Write-Host "`n$($theme.BlueBold)==> $(Get-GenesisText 'ui.stage.prereq' '0. Required Prerequisites')$($theme.Reset)"
        Write-Host "  $($theme.Yellow)$(Get-GenesisText 'ui.prereq.winget_required' 'WinGet is required for automatic installation of software and dependent tools.')$($theme.Reset)"
        if (Confirm-GenesisPrompt -Prompt (Get-GenesisText 'ui.prereq.install_winget_prompt' 'Install WinGet now?') -DefaultYes $true) {
            Publish-GenesisEvent -EventName 'BootstrapProviderStart' -Payload @{ Name = 'winget' }
            if (Install-WinGetOfficial) {
                $winget = Find-WinGetCommand
                Publish-GenesisEvent -EventName 'BootstrapProviderDone' -Payload @{ Name = 'winget' }
            } else {
                Publish-GenesisEvent -EventName 'BootstrapProviderFailed' -Payload @{ Name = 'winget' }
                $summary.Failed.Add('WinGet')
            }
        } else {
            Write-Host "  $($theme.Dim)$(Get-GenesisText 'ui.prereq.winget_skipped' 'Skipped WinGet installation (WinGet packages will remain unavailable).')$($theme.Reset)"
        }
    }

    $statusById = Get-GenesisInventorySnapshot -Items $Catalog -WinGetSource $winget -DotNetSource $dotnet

    $preselectedIds = @{}
    $preselectedP13nKeys = [Collections.Generic.List[string]]::new()
    $preselectAllP13n = $false
    $roleActive = $false

    foreach ($rawKey in $PreselectPersonalize) {
        foreach ($part in ($rawKey -split ',' | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ })) {
            if ($part -eq 'all') { $preselectAllP13n = $true }
            elseif (-not $preselectedP13nKeys.Contains($part)) { $preselectedP13nKeys.Add($part) }
        }
    }

    if ($PreselectProfiles.Count -gt 0 -or $PreselectOnly.Count -gt 0) {
        $preItems = if ($PreselectProfiles.Count -gt 0) {
            Select-GenesisCatalogItems -Catalog $Catalog -Profiles $PreselectProfiles -OnlyIds $PreselectOnly -Roles $Roles
        } else {
            Select-GenesisCatalogItems -Catalog $Catalog -OnlyIds $PreselectOnly -Roles $Roles
        }
        foreach ($pi in $preItems) { $preselectedIds[$pi.Id] = $true }
        $roleActive = $true
        if (-not $preselectAllP13n -and $preselectedP13nKeys.Count -eq 0 -and $PreselectProfiles.Count -gt 0) {
            foreach ($rk in (Resolve-GenesisRolePersonalizeKeys -Roles $Roles -SelectedNames $PreselectProfiles)) {
                if ($rk -eq 'all') { $preselectAllP13n = $true }
                elseif (-not $preselectedP13nKeys.Contains($rk)) { $preselectedP13nKeys.Add($rk) }
            }
        }
        $labelParts = @()
        if ($PreselectProfiles.Count -gt 0) { $labelParts += ($PreselectProfiles -join ',') }
        if ($PreselectOnly.Count -gt 0) { $labelParts += ($PreselectOnly -join ',') }
        Write-Host "`n  $($theme.Cyan)$(Get-GenesisText 'ui.role.preselected' 'Role / profile pre-selected:')$($theme.Reset) $($theme.MagentaBold)$($labelParts -join ' + ')$($theme.Reset) $($theme.Dim)$(Get-GenesisText 'ui.role.toggle_hint' '(all items remain visible — toggle freely with Space)')$($theme.Reset)"
    } elseif ($Roles.Count -gt 0) {
        Write-Host ''
        $buildRoleOptions = {
            $opts = [Collections.Generic.List[object]]::new()
            $opts.Add([pscustomobject]@{
                Id    = 'custom'
                Title = Get-GenesisRoleTitle -Id 'custom' -Fallback 'Custom (Manual)'
                Desc  = Get-GenesisRoleDesc -Id 'custom' -Fallback 'No pre-selection; freely pick any software, AI skills, or configs'
            })
            foreach ($r in $Roles) {
                $opts.Add([pscustomobject]@{
                    Id    = $r.Id
                    Title = "$($r.Id) · $($r.Title)"
                    Desc  = Get-GenesisRoleDesc -Id $r.Id -Fallback $r.Desc
                })
            }
            return $opts.ToArray()
        }
        $roleChoice = Invoke-GenesisSingleSelectMenu -Options (& $buildRoleOptions) -Theme $theme `
            -RefreshOptions $buildRoleOptions `
            -HeaderKey 'ui.stage.role_preset' `
            -HeaderFallback 'Role Preset (pre-selects items; you can freely customize every stage)'
        if ($roleChoice.Action -eq 'quit') { return $true }
        if ($roleChoice.SelectedId -and $roleChoice.SelectedId -ne 'custom') {
            $preItems = Select-GenesisCatalogItems -Catalog $Catalog -Profiles @($roleChoice.SelectedId) -Roles $Roles
            foreach ($pi in $preItems) { $preselectedIds[$pi.Id] = $true }
            $roleActive = $true
            if (-not $preselectAllP13n -and $preselectedP13nKeys.Count -eq 0) {
                foreach ($rk in (Resolve-GenesisRolePersonalizeKeys -Roles $Roles -SelectedNames @($roleChoice.SelectedId))) {
                    if ($rk -eq 'all') { $preselectAllP13n = $true }
                    elseif (-not $preselectedP13nKeys.Contains($rk)) { $preselectedP13nKeys.Add($rk) }
                }
            }
        }
    }

    Write-Host ''
    $autoSpecs = [Collections.Generic.List[object]]::new()
    foreach ($profileName in $profileNames) {
        $group = @($Catalog | Where-Object { $_.Profile -eq $profileName -and $_.HasAuto })
        if ($group.Count -eq 0) { continue }
        $autoSpecs.Add([pscustomobject]@{ Type = 'group'; RawGroup = $profileName; Item = $null; Tag = ''; Extra = ''; Preselected = $false })
        foreach ($item in $group) {
            $ver = $statusById[$item.Id]
            $prov = $providersByName[$item.AutoProvider]
            $tag = & $prov.FormatMenuTag $item.AutoSpec
            if ($ver) {
                $autoSpecs.Add([pscustomobject]@{ Type = 'installed'; RawGroup = $profileName; Item = $item; Tag = $tag; Extra = $ver; Preselected = $false })
            } elseif (-not (& $prov.TestAvailable)) {
                $autoSpecs.Add([pscustomobject]@{ Type = 'unavailable'; RawGroup = $profileName; Item = $item; Tag = $tag; Extra = $prov.UnavailableReason; Preselected = $false })
            } else {
                $autoSpecs.Add([pscustomobject]@{ Type = 'selectable'; RawGroup = $profileName; Item = $item; Tag = $tag; Extra = ''; Preselected = [bool]$preselectedIds.ContainsKey($item.Id) })
            }
        }
    }
    $materializeAutoRows = {
        $rows = [Collections.Generic.List[object]]::new()
        foreach ($s in $autoSpecs) {
            if ($s.Type -eq 'group') {
                $rows.Add([pscustomobject]@{ Type = 'group'; RawGroup = $s.RawGroup; Label = (Get-GenesisGroupLabel $s.RawGroup); Source = ''; Extra = ''; Item = $null; Preselected = $false })
            } else {
                $locName = Get-GenesisItemName -Id $s.Item.Id -Fallback $s.Item.Name
                $locDesc = Get-GenesisItemDesc -Id $s.Item.Id -Fallback $s.Item.Desc
                $srcLabel = if ($locDesc) { "$locDesc [$($s.Tag)]" } else { $s.Tag }
                $rows.Add([pscustomobject]@{ Type = $s.Type; RawGroup = $s.RawGroup; Label = $locName; Source = $srcLabel; Extra = $s.Extra; Item = $s.Item; Preselected = $s.Preselected })
            }
        }
        return $rows.ToArray()
    }

    $autoResult = Invoke-GenesisCheckboxMenu -Rows @(& $materializeAutoRows) -Theme $theme `
        -RefreshRows $materializeAutoRows `
        -HeaderKey 'ui.stage.auto.windows' `
        -HeaderFallback '1. Automatic installation (WinGet, .NET Global Tools & AI Skills)'
    if ($autoResult.Action -eq 'quit') { return $true }
    if ($autoResult.Items.Count -gt 0) {
        $expanded = Expand-GenesisPrerequisites -Items $autoResult.Items -Catalog $Catalog
        Write-Host (Get-GenesisText 'ui.wizard.selected_auto' 'Selected for automatic installation:')
        foreach ($item in $autoResult.Items) {
            $locName = Get-GenesisItemName -Id $item.Id -Fallback $item.Name
            Write-Host "  $($theme.MagentaBold)● $locName$($theme.Reset) $($theme.Dim)[$($item.Profile)]$($theme.Reset)"
        }
        if ($expanded.Added.Count -gt 0) {
            Write-Host (Get-GenesisText 'ui.wizard.auto_added_prereqs' 'Auto-added required prerequisites:')
            $reqLbl = Get-GenesisText 'ui.badge.required' 'required'
            foreach ($req in $expanded.Added) {
                $locReqName = Get-GenesisItemName -Id $req.Id -Fallback $req.Name
                Write-Host "  $($theme.Cyan)● $locReqName$($theme.Reset) $($theme.Dim)[$($req.Profile) · $reqLbl]$($theme.Reset)"
            }
        }
        if (Confirm-GenesisPrompt -Prompt (Get-GenesisText 'ui.wizard.confirm_auto' 'Install these {0} item(s) automatically?' @($expanded.Items.Count)) -DefaultYes $true) {
            Invoke-GenesisAutoInstall -Items $expanded.Items -Summary $summary -Catalog $Catalog
            $winget = Find-WinGetCommand
            $dotnet = Find-DotNetCommand
            $statusById = Get-GenesisInventorySnapshot -Items $Catalog -WinGetSource $winget -DotNetSource $dotnet
        }
    }

    Write-Host ''
    $officialSpecs = [Collections.Generic.List[object]]::new()
    foreach ($profileName in $profileNames) {
        $group = @($Catalog | Where-Object { $_.Profile -eq $profileName -and $_.HasOfficial })
        if ($group.Count -eq 0) { continue }
        $officialSpecs.Add([pscustomobject]@{ Type = 'group'; RawGroup = $profileName; Item = $null; MethodKey = ''; Extra = ''; Preselected = $false })
        foreach ($item in $group) {
            $ver = $statusById[$item.Id]
            $methodKey = if ($item.InstallerUrl) { 'installer' } else { 'page' }
            if ($ver) {
                $officialSpecs.Add([pscustomobject]@{ Type = 'installed'; RawGroup = $profileName; Item = $item; MethodKey = $methodKey; Extra = $ver; Preselected = $false })
            } else {
                $officialSpecs.Add([pscustomobject]@{ Type = 'selectable'; RawGroup = $profileName; Item = $item; MethodKey = $methodKey; Extra = ''; Preselected = [bool]$preselectedIds.ContainsKey($item.Id) })
            }
        }
    }
    $materializeOfficialRows = {
        $rows = [Collections.Generic.List[object]]::new()
        foreach ($s in $officialSpecs) {
            if ($s.Type -eq 'group') {
                $rows.Add([pscustomobject]@{ Type = 'group'; RawGroup = $s.RawGroup; Label = (Get-GenesisGroupLabel $s.RawGroup); Source = ''; Extra = ''; Item = $null; Preselected = $false })
            } else {
                $locName = Get-GenesisItemName -Id $s.Item.Id -Fallback $s.Item.Name
                $locDesc = Get-GenesisItemDesc -Id $s.Item.Id -Fallback $s.Item.Desc
                $method = if ($s.MethodKey -eq 'installer') {
                    Get-GenesisText 'ui.method.official_installer' 'Official Installer'
                } else {
                    Get-GenesisText 'ui.method.official_page' 'Official Download Page'
                }
                $offLabel = if ($locDesc) { "$locDesc [$method]" } else { $method }
                $rows.Add([pscustomobject]@{ Type = $s.Type; RawGroup = $s.RawGroup; Label = $locName; Source = $offLabel; Extra = $s.Extra; Item = $s.Item; Preselected = $s.Preselected })
            }
        }
        return $rows.ToArray()
    }

    $officialResult = Invoke-GenesisCheckboxMenu -Rows @(& $materializeOfficialRows) -Theme $theme `
        -RefreshRows $materializeOfficialRows `
        -HeaderKey 'ui.stage.official' `
        -HeaderFallback '2. Official downloads (finish installation yourself)'
    if ($officialResult.Action -eq 'quit') { return $true }
    if ($officialResult.Items.Count -gt 0) {
        Write-Host (Get-GenesisText 'ui.wizard.selected_official' 'Selected official downloads:')
        foreach ($item in $officialResult.Items) {
            $locName = Get-GenesisItemName -Id $item.Id -Fallback $item.Name
            Write-Host "  $($theme.MagentaBold)● $locName$($theme.Reset)"
        }
        if (Confirm-GenesisPrompt -Prompt (Get-GenesisText 'ui.wizard.confirm_official' 'Open official installers or download pages for these {0} item(s)?' @($officialResult.Items.Count)) -DefaultYes $true) {
            Invoke-GenesisOfficialInstall -Items $officialResult.Items -Summary $summary
        }
    }

    Write-Host ''
    $configSpecs = [Collections.Generic.List[object]]::new()
    $allConfigs = @(Get-GenesisConfigTargets)
    $groups = [Collections.Generic.List[string]]::new()
    foreach ($c in $allConfigs) {
        if (-not $groups.Contains($c.Group)) { $groups.Add($c.Group) }
    }
    foreach ($grp in $groups) {
        $configSpecs.Add([pscustomobject]@{ Type = 'group'; RawGroup = $grp; Cfg = $null; ExtraKind = ''; ExtraRaw = ''; Preselected = $false })
        foreach ($cfg in @($allConfigs | Where-Object { $_.Group -eq $grp })) {
            $state = [string](& $cfg.GetState)
            $cfgPre = ($cfg.Key -ne 'git_identity') -and (
                $preselectAllP13n -or
                $preselectedP13nKeys.Contains($cfg.Key) -or
                ($roleActive -and -not $cfg.InteractiveOnly)
            )
            if ($state.StartsWith('unavailable:')) {
                $configSpecs.Add([pscustomobject]@{ Type = 'unavailable'; RawGroup = $grp; Cfg = $cfg; ExtraKind = ''; ExtraRaw = $state.Substring(12); Preselected = $false })
            } elseif ($state -eq 'template') {
                $configSpecs.Add([pscustomobject]@{ Type = 'installed'; RawGroup = $grp; Cfg = $cfg; ExtraKind = 'template'; ExtraRaw = ''; Preselected = $false })
            } elseif ($state -eq 'preserved') {
                $configSpecs.Add([pscustomobject]@{ Type = 'installed'; RawGroup = $grp; Cfg = $cfg; ExtraKind = 'preserved'; ExtraRaw = ''; Preselected = $false })
            } elseif ($state.StartsWith('configured:')) {
                $configSpecs.Add([pscustomobject]@{ Type = 'installed'; RawGroup = $grp; Cfg = $cfg; ExtraKind = ''; ExtraRaw = $state.Substring(11); Preselected = $false })
            } elseif ($state -eq 'outdated' -or $state.StartsWith('outdated:')) {
                $configSpecs.Add([pscustomobject]@{ Type = 'selectable'; RawGroup = $grp; Cfg = $cfg; ExtraKind = 'update_available'; ExtraRaw = ''; Preselected = [bool]$cfgPre })
            } else {
                $configSpecs.Add([pscustomobject]@{ Type = 'selectable'; RawGroup = $grp; Cfg = $cfg; ExtraKind = ''; ExtraRaw = ''; Preselected = [bool]$cfgPre })
            }
        }
    }
    $materializeConfigRows = {
        $rows = [Collections.Generic.List[object]]::new()
        foreach ($s in $configSpecs) {
            if ($s.Type -eq 'group') {
                $rows.Add([pscustomobject]@{ Type = 'group'; RawGroup = $s.RawGroup; Label = (Get-GenesisGroupLabel $s.RawGroup); Source = ''; Extra = ''; Item = $null; Preselected = $false })
            } else {
                $extraTxt = switch ($s.ExtraKind) {
                    'template'         { Get-GenesisText 'ui.badge.template' 'GENESIS template' }
                    'preserved'        { Get-GenesisText 'ui.badge.preserved' 'existing file preserved' }
                    'update_available' { Get-GenesisText 'ui.badge.update_available' 'update available' }
                    default            { $s.ExtraRaw }
                }
                $locDesc = Get-GenesisConfigDesc -Key $s.Cfg.Key -Fallback $s.Cfg.Description
                $rows.Add([pscustomobject]@{ Type = $s.Type; RawGroup = $s.RawGroup; Label = $s.Cfg.Label; Source = $locDesc; Extra = $extraTxt; Item = $s.Cfg; Preselected = $s.Preselected })
            }
        }
        return $rows.ToArray()
    }

    $configResult = Invoke-GenesisCheckboxMenu -Rows @(& $materializeConfigRows) -Theme $theme `
        -RefreshRows $materializeConfigRows `
        -HeaderKey 'ui.stage.personalize.windows' `
        -HeaderFallback '3. Tool & System Personalization (existing files are never overwritten)'
    if ($configResult.Action -eq 'quit') { return $true }
    if ($configResult.Items.Count -gt 0) {
        Write-Host (Get-GenesisText 'ui.wizard.selected_config' 'Selected configuration items:')
        foreach ($cfg in $configResult.Items) {
            Write-Host "  $($theme.MagentaBold)● $($cfg.Label)$($theme.Reset)"
        }
        if (Confirm-GenesisPrompt -Prompt (Get-GenesisText 'ui.wizard.confirm_config_create' 'Create these {0} missing configuration item(s)?' @($configResult.Items.Count)) -DefaultYes $true) {
            $configuredCount = 0
            foreach ($cfg in $configResult.Items) {
                if ($cfg.Key -eq 'git_identity') {
                    $gitName = ([string](Read-Host 'Git user.name')).Trim()
                    $gitEmail = ([string](Read-Host 'Git user.email')).Trim()
                    if ($gitName -and $gitEmail) {
                        if (Set-LocalGitIdentity -Name $gitName -Email $gitEmail) {
                            Write-Host "$($theme.Green)$(Get-GenesisText 'ui.wizard.git_saved' 'Saved local Git identity to ~/.gitconfig.local.')$($theme.Reset)"
                            $configuredCount++
                        } else {
                            $summary.Failed.Add('Git local identity')
                        }
                    } else {
                        Write-Host (Get-GenesisText 'ui.wizard.git_skipped' 'Skipped local Git identity (name or email was empty).')
                    }
                } elseif ($cfg.ApplyIfMissing) {
                    $createdPath = & $cfg.ApplyIfMissing
                    Publish-GenesisEvent -EventName 'ConfigStatus' -Payload @{ Status = 'created'; Label = $createdPath; Note = '' }
                    $configuredCount++
                }
            }
            $summary.Profile = Get-GenesisText 'ui.summary.configured_n' 'configured {0} item(s)' @($configuredCount)
        } else {
            $summary.Profile = Get-GenesisText 'ui.summary.preserved' 'preserved / unchanged'
        }
    } else {
        $summary.Profile = Get-GenesisText 'ui.summary.preserved' 'preserved / unchanged'
    }

    if ($UpgradeSkills) {
        Write-Host "`n$($theme.BlueBold)==> $(Get-GenesisText 'ui.stage.upgrade_skills' 'Upgrading installed global AI Agent Skills')$($theme.Reset)"
        try {
            if (Update-AllGlobalAgentSkills) {
                $summary.Installed.Add('Global AI Skills (upgraded)')
            } else {
                $summary.Failed.Add('Global AI Skills upgrade')
            }
        } catch {
            $summary.Failed.Add("Global AI Skills upgrade ($($_.Exception.Message))")
        }
    }

    Write-Host "`n$($theme.BlueBold)============================================================$($theme.Reset)"
    Write-Host "$($theme.Bold)$(Get-GenesisText 'ui.summary.title' 'Setup Summary')$($theme.Reset)"
    Write-Host "$($theme.BlueBold)============================================================$($theme.Reset)"
    Write-Host "  $(Get-GenesisText 'ui.summary.installed_auto' 'Installed automatically:') $($theme.Green)$($summary.Installed.Count)$($theme.Reset)"
    foreach ($x in $summary.Installed) { Write-Host "    $($theme.Green)✓ $x$($theme.Reset)" }
    Write-Host "  $(Get-GenesisText 'ui.summary.official_opened' 'Official downloads opened:') $($theme.Cyan)$($summary.Manual.Count)$($theme.Reset)"
    foreach ($x in $summary.Manual) { Write-Host "    $($theme.Cyan)→ $x$($theme.Reset)" }
    if ($summary.Manual.Count -gt 0) {
        Write-Host "    $($theme.Dim)$(Get-GenesisText 'ui.summary.official_hint_windows' '(Finish installing opened apps, then run ".\windows\Setup.ps1 -Action Check" to verify.)')$($theme.Reset)"
    }
    Write-Host "  $(Get-GenesisText 'ui.summary.personalization' 'Personalization & config:') $($theme.Cyan)$($summary.Profile)$($theme.Reset)"
    if ($summary.Failed.Count -gt 0) {
        Write-Host "  $($theme.Red)$(Get-GenesisText 'ui.summary.failed' 'Failed items: {0}' @($summary.Failed.Count))$($theme.Reset)"
        foreach ($x in $summary.Failed) { Write-Host "    $($theme.Red)! $x$($theme.Reset)" }
    }

    return ($summary.Failed.Count -eq 0)
}
