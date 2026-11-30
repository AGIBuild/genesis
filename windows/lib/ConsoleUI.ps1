# UI layer: semantic ANSI color theme, Space + Arrow-Key multi-select TUI, and setup wizard.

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
        [Console]::WriteLine("  $($t.Dim)↑ $startRow earlier item(s)$($t.Reset)")
        $drawn++
    }

    for ($i = $startRow; $i -lt $endRow; $i++) {
        $it = $items[$i]
        [Console]::Write("$esc[2K")
        $namePad = ' ' * ([Math]::Max(1, $script:GenesisLiveBoard.Col1 - (Get-GenesisDisplayWidth $it.Name)))

        switch ($it.State) {
            'queued' {
                $icon = "$($t.Dim)[·]$($t.Reset)"
                $nameStr = "$($t.Dim)$($it.Name)$($t.Reset)"
                $plainBadge = 'queued'
                $badge = "$($t.Dim)queued$($t.Reset)"
                $right = "$($t.Dim)[$($it.Spec)]$($t.Reset)"
            }
            'running' {
                $icon = "$($t.CyanBold)[$spin]$($t.Reset)"
                $nameStr = "$($t.CyanBold)$($it.Name)$($t.Reset)"
                $plainBadge = if ($it.Detail) { $it.Detail } else { 'installing...' }
                $badge = "$($t.Yellow)$plainBadge$($t.Reset)"
                $right = "$($t.Cyan)$($it.Elapsed)$($t.Reset) $($t.Dim)[$($it.Spec)]$($t.Reset)"
            }
            'done' {
                $icon = "$($t.Green)[✓]$($t.Reset)"
                $nameStr = "$($t.Green)$($it.Name)$($t.Reset)"
                $plainBadge = "installed · $($it.Detail)"
                $badge = "$($t.Green)installed$($t.Reset) · $($t.Cyan)$($it.Detail)$($t.Reset)"
                $right = "$($t.Dim)($($it.Elapsed))$($t.Reset)"
            }
            'failed' {
                $icon = "$($t.Red)[✗]$($t.Reset)"
                $nameStr = "$($t.Red)$($it.Name)$($t.Reset)"
                $plainBadge = "failed · $($it.Detail)"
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
        [Console]::WriteLine("  $($t.Dim)↓ $($total - $endRow) remaining item(s)$($t.Reset)")
        $drawn++
    }

    [Console]::Write("$esc[2K")
    if ($script:GenesisLiveBoard.FooterNote) {
        [Console]::WriteLine("  $($t.BlueBold)$spin $($script:GenesisLiveBoard.FooterNote)$($t.Reset)")
    } elseif ($curItem) {
        [Console]::WriteLine("  $($t.CyanBold)Progress: $doneCount/$total installed$($t.Reset) · $($t.Dim)$failCount failed$($t.Reset) · $($t.Cyan)active: $($curItem.Name)$($t.Reset)")
    } else {
        [Console]::WriteLine("  $($t.Green)Completed: $doneCount/$total installed$($t.Reset) · $($t.Dim)$failCount failed$($t.Reset)")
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
                Write-Host "$($t.Cyan)Auto-added prerequisite:$($t.Reset) $($Payload.Name) $($t.Dim)($($Payload.Detail))$($t.Reset)"
            }
            'BootstrapProviderStart' {
                $label = if ($Payload.Name -eq 'winget') { 'WinGet (App Installer)' } else { $Payload.Name }
                Write-Host "`n$($t.BlueBold)==> Installing required prerequisite: $label...$($t.Reset)"
            }
            'BootstrapProviderDone' {
                $label = if ($Payload.Name -eq 'winget') { 'WinGet' } else { $Payload.Name }
                Write-Host "  $($t.Green)✓ $label is ready.$($t.Reset)"
            }
            'BootstrapProviderFailed' {
                $label = if ($Payload.Name -eq 'winget') { 'WinGet' } else { $Payload.Name }
                Write-Warning "Failed to install required prerequisite: $label."
            }
            'BatchPlanInit' {
                $planItems = @($Payload.Items)
                $canTui = ($planItems.Count -gt 0) -and (-not [Console]::IsOutputRedirected)
                $col1 = 26
                $boardRows = @(foreach ($p in $planItems) {
                    $w = (Get-GenesisDisplayWidth $p.Name) + 2
                    if ($w -gt $col1) { $col1 = [Math]::Min(34, $w) }
                    [pscustomobject]@{
                        Name    = $p.Name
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
                    Write-Host "`n$($t.BlueBold)==> Installing $($boardRows.Count) selected item(s) — live status$($t.Reset)"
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
                if ($script:GenesisLiveBoard.Active) {
                    $script:GenesisLiveBoard.FooterNote = "Syncing $($Payload.Manager) package index to ensure latest versions..."
                    Draw-GenesisLiveBoard -FocusIndex 0
                } else {
                    Write-Host "Syncing $($Payload.Manager) package index to ensure latest versions..."
                }
            }
            'InstallStepStart' {
                $idx = $Payload.Step - 1
                if ($script:GenesisLiveBoard.Active) {
                    $script:GenesisLiveBoard.FooterNote = ''
                    $script:GenesisLiveBoard.ActiveIdx = $idx
                    $script:GenesisLiveBoard.Items[$idx].State = 'running'
                    $script:GenesisLiveBoard.Items[$idx].Detail = 'starting...'
                    $script:GenesisLiveBoard.Items[$idx].Elapsed = '0s'
                    Draw-GenesisLiveBoard -FocusIndex $idx
                } else {
                    Write-Host "`n$($t.CyanBold)[$($Payload.Step)/$($Payload.Total)] Installing $($Payload.Name)$($t.Reset) $($t.Dim)($($Payload.Detail))$($t.Reset)"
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
                    Write-Host "$($t.Green)  ✓ [$($Payload.Step)/$($Payload.Total)] $($Payload.Name) installed ($($Payload.Version), $($Payload.Elapsed)).$($t.Reset)"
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
                    Write-Warning "[$($Payload.Step)/$($Payload.Total)] $($Payload.Name) failed ($($Payload.Reason))."
                }
            }
            'SoftwareInstalled' {
                $suffix = if ($Payload.Desc) { " $($t.Dim)— $($Payload.Desc)$($t.Reset)" } else { '' }
                Write-Host "$($t.Green)Installed:$($t.Reset) $($Payload.Name) ($($t.Cyan)$($Payload.Version)$($t.Reset))$suffix"
            }
            'SoftwareMissing' {
                $suffix = if ($Payload.Desc) { " $($t.Dim)— $($Payload.Desc)$($t.Reset)" } else { '' }
                Write-Host "$($t.Yellow)Missing:$($t.Reset)   $($Payload.Name) $($t.Dim)($($Payload.Detail))$($t.Reset)$suffix"
            }
            'InstallerOpened' {
                Write-Host "Launched installer for $($Payload.Name): $($Payload.File)"
            }
            'WebsiteOpened' {
                Write-Host "Opened official download page for $($Payload.Name): $($Payload.Url)"
            }
            'ConfigStatus' {
                switch ($Payload.Status) {
                    'template'   { Write-Host "$($t.Green)Installed:$($t.Reset) $($Payload.Label) ($($t.Cyan)GENESIS template$($t.Reset))" }
                    'preserved'  { Write-Host "$($t.Green)Installed:$($t.Reset) $($Payload.Label) ($($t.Cyan)existing file preserved · never overwritten$($t.Reset))" }
                    'configured' { Write-Host "$($t.Green)Installed:$($t.Reset) $($Payload.Label) ($($t.Cyan)$($Payload.Note)$($t.Reset))" }
                    'created'    { Write-Host "$($t.Green)Created:$($t.Reset) $($Payload.Label)" }
                    'updated'    { Write-Host "$($t.Green)Updated:$($t.Reset) $($Payload.Label)" }
                    'skipped'    { Write-Host "$($t.Yellow)Skipped:$($t.Reset) $($Payload.Label) $($t.Dim)($($Payload.Note))$($t.Reset)" }
                    'missing'    { Write-Host "$($t.Yellow)Missing:$($t.Reset) $($Payload.Label) ($($Payload.Note))" }
                    'outdated'   { Write-Host "$($t.Yellow)Outdated:$($t.Reset) $($Payload.Label) ($($Payload.Note))" }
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
        if ($null -eq $answer) { throw 'Input ended; setup stopped.' }
        $norm = $answer.Trim().ToLowerInvariant()
        if ($norm -eq '') { return $DefaultYes }
        if ($norm -in @('y', 'yes')) { return $true }
        if ($norm -in @('n', 'no')) { return $false }
        Write-Host 'Please enter y or n.'
    }
}

function Get-GenesisDisplayWidth {
    param([AllowEmptyString()][string]$Text)
    $w = 0
    foreach ($ch in ([string]$Text).ToCharArray()) {
        $w += if ([int]$ch -ge 0x1100) { 2 } else { 1 }
    }
    return $w
}

function Invoke-GenesisCheckboxMenu {
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Rows,
        [Parameter(Mandatory)]$Theme
    )

    $esc = [char]27
    $rowCount = $Rows.Count
    $selectableIndices = [Collections.Generic.List[int]]::new()
    $selectableGroups = [Collections.Generic.List[string]]::new()
    $initialChecked = [Collections.Generic.List[bool]]::new()
    $rowToSel = New-Object int[] $rowCount
    $col1Target = 26
    $col2Target = 28
    $curGrp = ''

    for ($i = 0; $i -lt $rowCount; $i++) {
        $rowToSel[$i] = -1
        if ($Rows[$i].Type -eq 'group') {
            $curGrp = [string]$Rows[$i].Label
            continue
        }

        $lw = (Get-GenesisDisplayWidth $Rows[$i].Label) + 2
        if ($lw -gt $col1Target) { $col1Target = [Math]::Min(34, $lw) }

        $stTxt = switch ($Rows[$i].Type) {
            'installed'   { "installed · $($Rows[$i].Extra)" }
            'unavailable' { "unavailable: $($Rows[$i].Extra)" }
            default {
                $rowToSel[$i] = $selectableIndices.Count
                $selectableIndices.Add($i)
                $selectableGroups.Add($curGrp)
                $initialChecked.Add([bool]($Rows[$i].PSObject.Properties['Preselected'] -and $Rows[$i].Preselected))
                if ($Rows[$i].Extra) { [string]$Rows[$i].Extra } else { 'not installed' }
            }
        }
        $sw = (Get-GenesisDisplayWidth $stTxt) + 2
        if ($sw -gt $col2Target) { $col2Target = [Math]::Min(38, $sw) }
    }

    $selCount = $selectableIndices.Count
    $checked = $initialChecked.ToArray()
    $cursor = 0
    $scrollTop = 0
    $linesDrawn = 0

    $drawFrame = {
        $checkedTotal = 0
        for ($k = 0; $k -lt $selCount; $k++) {
            if ($checked[$k]) { $checkedTotal++ }
        }

        $termH = 0
        if ($env:GENESIS_TUI_HEIGHT) {
            [void][int]::TryParse($env:GENESIS_TUI_HEIGHT, [ref]$termH)
        } else {
            try { $termH = [Console]::WindowHeight } catch { $termH = 0 }
        }

        $startRow = 0
        $endRow = $rowCount
        if ($selCount -gt 0 -and $termH -gt 0 -and ($rowCount + 2) -gt $termH) {
            $budget = [Math]::Max(5, $termH - 4)
            if ($budget -lt $rowCount) {
                $focusRow = $selectableIndices[$cursor]
                $anchorRow = if ($focusRow -gt 0 -and $Rows[$focusRow - 1].Type -eq 'group') { $focusRow - 1 } else { $focusRow }
                if ($anchorRow -lt $scrollTop) {
                    $script:scrollTop = $anchorRow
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
            [Console]::Write("$esc[$($linesDrawn)A`r")
        }
        $linesDrawn = 0

        if ($startRow -gt 0) {
            [Console]::Write("$esc[2K")
            [Console]::WriteLine("  $($Theme.Dim)↑ $startRow more above$($Theme.Reset)")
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
            $summaryCol = if ($row.Source) { " $($Theme.Dim)— $($row.Source)$($Theme.Reset)" } else { '' }

            switch ($row.Type) {
                'installed' {
                    $plainStatus = "installed · $($row.Extra)"
                    $statusPad = ' ' * ([Math]::Max(1, $col2Target - (Get-GenesisDisplayWidth $plainStatus)))
                    $badge = "$($Theme.Green)installed$($Theme.Reset) · $($Theme.Cyan)$($row.Extra)$($Theme.Reset)"
                    [Console]::WriteLine("    $($Theme.Green)[✓] $($row.Label)$($Theme.Reset)$namePad$badge$statusPad$summaryCol")
                }
                'unavailable' {
                    $plainStatus = "unavailable: $($row.Extra)"
                    $statusPad = ' ' * ([Math]::Max(1, $col2Target - (Get-GenesisDisplayWidth $plainStatus)))
                    $badge = "$($Theme.Red)unavailable: $($row.Extra)$($Theme.Reset)"
                    [Console]::WriteLine("    $($Theme.Dim)[-] $($row.Label)$($Theme.Reset)$namePad$badge$statusPad$summaryCol")
                }
                'selectable' {
                    $sIdx = $rowToSel[$rIdx]
                    $isCur = ($selCount -gt 0) -and ($sIdx -eq $cursor)
                    $isChk = $checked[$sIdx]
                    if ($isChk) {
                        $box = "$($Theme.MagentaBold)[●]$($Theme.Reset)"
                        $badge = "$($Theme.MagentaBold)selected$($Theme.Reset)"
                        $plainStatus = 'selected'
                    } elseif ($row.Extra) {
                        $box = '[ ]'
                        $badge = "$($Theme.Yellow)$($row.Extra)$($Theme.Reset)"
                        $plainStatus = [string]$row.Extra
                    } else {
                        $box = '[ ]'
                        $badge = "$($Theme.Yellow)not installed$($Theme.Reset)"
                        $plainStatus = 'not installed'
                    }
                    $statusPad = ' ' * ([Math]::Max(1, $col2Target - $plainStatus.Length))
                    $pointer = if ($isCur) { "$($Theme.CyanBold)❯$($Theme.Reset)" } else { ' ' }
                    $nameColor = if ($isCur) { $Theme.CyanBold } else { $Theme.Bold }
                    [Console]::WriteLine("  $pointer $box $nameColor$($row.Label)$($Theme.Reset)$namePad$badge$statusPad$summaryCol")
                }
            }
            $linesDrawn++
        }

        if ($endRow -lt $rowCount) {
            [Console]::Write("$esc[2K")
            [Console]::WriteLine("  $($Theme.Dim)↓ $($rowCount - $endRow) more below$($Theme.Reset)")
            $linesDrawn++
        }

        if ($selCount -gt 0) {
            [Console]::Write("$esc[2K")
            [Console]::WriteLine("  $($Theme.CyanBold)Selected: $checkedTotal/$selCount$($Theme.Reset) $($Theme.Dim)(↑/↓ move · Space toggle · g group · a all · Enter confirm · q quit)$($Theme.Reset)")
            $linesDrawn++
        }
    }

    if ($selCount -eq 0) {
        $cursor = -1
        & $drawFrame
        Write-Host "  $($Theme.Green)All available items in this section are already installed.$($Theme.Reset)"
        return [pscustomobject]@{ Action = 'confirm'; Items = @() }
    }

    [Console]::Write("$esc[?25l$esc[?7l")
    try {
        & $drawFrame
        while ($true) {
            $key = Read-GenesisKeyPress
            switch ($key) {
                'UP' {
                    $cursor = ($cursor - 1 + $selCount) % $selCount
                    & $drawFrame
                }
                'DOWN' {
                    $cursor = ($cursor + 1) % $selCount
                    & $drawFrame
                }
                'SPACE' {
                    $checked[$cursor] = -not $checked[$cursor]
                    & $drawFrame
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
                    & $drawFrame
                }
                'ALL' {
                    $allOn = -not ($checked -contains $false)
                    for ($k = 0; $k -lt $selCount; $k++) { $checked[$k] = -not $allOn }
                    & $drawFrame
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
                    Write-Host 'Setup stopped.'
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
        [Parameter(Mandatory)]$Theme
    )

    $esc = [char]27
    $count = $Options.Count
    if ($count -eq 0) { return [pscustomobject]@{ Action = 'confirm'; SelectedId = 'custom' } }

    $col1Target = 20
    foreach ($opt in $Options) {
        $w = (Get-GenesisDisplayWidth $opt.Title) + 2
        if ($w -gt $col1Target) { $col1Target = [Math]::Min(32, $w) }
    }

    $cursor = 0
    $linesDrawn = 0

    $drawSingle = {
        if ($linesDrawn -gt 0) {
            [Console]::Write("$esc[$($linesDrawn)A`r")
        }
        $linesDrawn = 0

        for ($i = 0; $i -lt $count; $i++) {
            $opt = $Options[$i]
            [Console]::Write("$esc[2K")
            $pad = ' ' * ([Math]::Max(1, $col1Target - (Get-GenesisDisplayWidth $opt.Title)))
            $descCol = if ($opt.Desc) { " $($Theme.Dim)— $($opt.Desc)$($Theme.Reset)" } else { '' }
            $pointer = if ($i -eq $cursor) { "$($Theme.CyanBold)❯$($Theme.Reset)" } else { ' ' }
            $radio = if ($i -eq $cursor) { "$($Theme.MagentaBold)(●)$($Theme.Reset)" } else { '( )' }
            $nameColor = if ($i -eq $cursor) { $Theme.CyanBold } else { $Theme.Bold }
            [Console]::WriteLine("  $pointer $radio $nameColor$($opt.Title)$($Theme.Reset)$pad$descCol")
            $linesDrawn++
        }

        [Console]::Write("$esc[2K")
        [Console]::WriteLine("  $($Theme.CyanBold)Role preset: $($Options[$cursor].Id)$($Theme.Reset) $($Theme.Dim)(↑/↓ move · Enter select · q quit)$($Theme.Reset)")
        $linesDrawn++
    }

    [Console]::Write("$esc[?25l$esc[?7l")
    try {
        & $drawSingle
        while ($true) {
            $key = Read-GenesisKeyPress
            switch ($key) {
                'UP' {
                    $cursor = ($cursor - 1 + $count) % $count
                    & $drawSingle
                }
                'DOWN' {
                    $cursor = ($cursor + 1) % $count
                    & $drawSingle
                }
                { $_ -in @('SPACE', 'ENTER') } {
                    return [pscustomobject]@{ Action = 'confirm'; SelectedId = [string]$Options[$cursor].Id }
                }
                'QUIT' {
                    Write-Host 'Setup stopped.'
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
    Write-Host "$($theme.Bold)GENESIS Windows Interactive Setup$($theme.Reset)"
    Write-Host "$($theme.BlueBold)============================================================$($theme.Reset)"
    Write-Host "  PowerShell: $($theme.Cyan)$($PSVersionTable.PSVersion)$($theme.Reset)"
    $wingetState = if ($winget) { "$($theme.Green)ready$($theme.Reset)" } else { "$($theme.Yellow)not installed$($theme.Reset) $($theme.Dim)(will auto-install)$($theme.Reset)" }
    $gitState = if ($gitSummary) { "$($theme.Cyan)$gitSummary$($theme.Reset)" } else { "$($theme.Yellow)not configured$($theme.Reset)" }
    Write-Host "  WinGet:     $wingetState"
    Write-Host "  Git user:   $gitState"

    if (-not $winget) {
        Write-Host "`n$($theme.BlueBold)==> 0. Required Prerequisites$($theme.Reset)"
        Write-Host "  $($theme.Yellow)WinGet is required for automatic installation of software and dependent tools.$($theme.Reset)"
        if (Confirm-GenesisPrompt -Prompt 'Install WinGet now?' -DefaultYes $true) {
            Publish-GenesisEvent -EventName 'BootstrapProviderStart' -Payload @{ Name = 'winget' }
            if (Install-WinGetOfficial) {
                $winget = Find-WinGetCommand
                Publish-GenesisEvent -EventName 'BootstrapProviderDone' -Payload @{ Name = 'winget' }
            } else {
                Publish-GenesisEvent -EventName 'BootstrapProviderFailed' -Payload @{ Name = 'winget' }
                $summary.Failed.Add('WinGet')
            }
        } else {
            Write-Host "  $($theme.Dim)Skipped WinGet installation (WinGet packages will remain unavailable).$($theme.Reset)"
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
        Write-Host "`n  $($theme.Cyan)Role / profile pre-selected:$($theme.Reset) $($theme.MagentaBold)$($labelParts -join ' + ')$($theme.Reset) $($theme.Dim)(all items remain visible — toggle freely with Space)$($theme.Reset)"
    } elseif ($Roles.Count -gt 0) {
        Write-Host "`n$($theme.BlueBold)==> Role Preset (pre-selects items; you can freely customize every stage)$($theme.Reset)"
        $roleOptions = [Collections.Generic.List[object]]::new()
        $roleOptions.Add([pscustomobject]@{
            Id    = 'custom'
            Title = 'Custom (Manual)'
            Desc  = '不预勾选，在完整软件与 AI Skills 列表中按需自由选择'
        })
        foreach ($r in $Roles) {
            $roleOptions.Add([pscustomobject]@{
                Id    = $r.Id
                Title = "$($r.Id) · $($r.Title)"
                Desc  = $r.Desc
            })
        }
        $roleChoice = Invoke-GenesisSingleSelectMenu -Options $roleOptions.ToArray() -Theme $theme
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

    Write-Host "`n$($theme.BlueBold)==> 1. Automatic installation (WinGet, .NET Global Tools & AI Skills)$($theme.Reset)"
    $autoRows = [Collections.Generic.List[object]]::new()
    foreach ($profileName in $profileNames) {
        $group = @($Catalog | Where-Object { $_.Profile -eq $profileName -and $_.HasAuto })
        if ($group.Count -eq 0) { continue }
        $autoRows.Add([pscustomobject]@{ Type = 'group'; Label = $profileName; Source = ''; Extra = ''; Item = $null; Preselected = $false })
        foreach ($item in $group) {
            $ver = $statusById[$item.Id]
            $prov = $providersByName[$item.AutoProvider]
            $tag = & $prov.FormatMenuTag $item.AutoSpec
            $srcLabel = if ($item.Desc) { "$($item.Desc) [$tag]" } else { $tag }
            if ($ver) {
                $autoRows.Add([pscustomobject]@{ Type = 'installed'; Label = $item.Name; Source = $srcLabel; Extra = $ver; Item = $item; Preselected = $false })
            } elseif (-not (& $prov.TestAvailable)) {
                $autoRows.Add([pscustomobject]@{ Type = 'unavailable'; Label = $item.Name; Source = $srcLabel; Extra = $prov.UnavailableReason; Item = $item; Preselected = $false })
            } else {
                $autoRows.Add([pscustomobject]@{ Type = 'selectable'; Label = $item.Name; Source = $srcLabel; Extra = ''; Item = $item; Preselected = [bool]$preselectedIds.ContainsKey($item.Id) })
            }
        }
    }

    $autoResult = Invoke-GenesisCheckboxMenu -Rows $autoRows.ToArray() -Theme $theme
    if ($autoResult.Action -eq 'quit') { return $true }
    if ($autoResult.Items.Count -gt 0) {
        $expanded = Expand-GenesisPrerequisites -Items $autoResult.Items -Catalog $Catalog
        Write-Host 'Selected for automatic installation:'
        foreach ($item in $autoResult.Items) {
            Write-Host "  $($theme.MagentaBold)● $($item.Name)$($theme.Reset) $($theme.Dim)[$($item.Profile)]$($theme.Reset)"
        }
        if ($expanded.Added.Count -gt 0) {
            Write-Host 'Auto-added required prerequisites:'
            foreach ($req in $expanded.Added) {
                Write-Host "  $($theme.Cyan)● $($req.Name)$($theme.Reset) $($theme.Dim)[$($req.Profile) · required]$($theme.Reset)"
            }
        }
        if (Confirm-GenesisPrompt -Prompt "Install these $($expanded.Items.Count) item(s) automatically?" -DefaultYes $true) {
            Invoke-GenesisAutoInstall -Items $expanded.Items -Summary $summary -Catalog $Catalog
            $winget = Find-WinGetCommand
            $dotnet = Find-DotNetCommand
            $statusById = Get-GenesisInventorySnapshot -Items $Catalog -WinGetSource $winget -DotNetSource $dotnet
        }
    }

    Write-Host "`n$($theme.BlueBold)==> 2. Official downloads (finish installation yourself)$($theme.Reset)"
    $officialRows = [Collections.Generic.List[object]]::new()
    foreach ($profileName in $profileNames) {
        $group = @($Catalog | Where-Object { $_.Profile -eq $profileName -and $_.HasOfficial })
        if ($group.Count -eq 0) { continue }
        $officialRows.Add([pscustomobject]@{ Type = 'group'; Label = $profileName; Source = ''; Extra = ''; Item = $null })
        foreach ($item in $group) {
            $ver = $statusById[$item.Id]
            $method = if ($item.InstallerUrl) { '官方安装包' } else { '官方下载页' }
            $offLabel = if ($item.Desc) { "$($item.Desc) [$method]" } else { $method }
            if ($ver) {
                $officialRows.Add([pscustomobject]@{ Type = 'installed'; Label = $item.Name; Source = $offLabel; Extra = $ver; Item = $item; Preselected = $false })
            } else {
                $officialRows.Add([pscustomobject]@{ Type = 'selectable'; Label = $item.Name; Source = $offLabel; Extra = ''; Item = $item; Preselected = [bool]$preselectedIds.ContainsKey($item.Id) })
            }
        }
    }

    $officialResult = Invoke-GenesisCheckboxMenu -Rows $officialRows.ToArray() -Theme $theme
    if ($officialResult.Action -eq 'quit') { return $true }
    if ($officialResult.Items.Count -gt 0) {
        Write-Host 'Selected official downloads:'
        foreach ($item in $officialResult.Items) {
            Write-Host "  $($theme.MagentaBold)● $($item.Name)$($theme.Reset)"
        }
        if (Confirm-GenesisPrompt -Prompt "Open official installers or download pages for these $($officialResult.Items.Count) item(s)?" -DefaultYes $true) {
            Invoke-GenesisOfficialInstall -Items $officialResult.Items -Summary $summary
        }
    }

    Write-Host "`n$($theme.BlueBold)==> 3. Tool & System Personalization (existing files are never overwritten)$($theme.Reset)"
    $configRows = [Collections.Generic.List[object]]::new()
    $allConfigs = @(Get-GenesisConfigTargets)
    $groups = [Collections.Generic.List[string]]::new()
    foreach ($c in $allConfigs) {
        if (-not $groups.Contains($c.Group)) { $groups.Add($c.Group) }
    }
    foreach ($grp in $groups) {
        $configRows.Add([pscustomobject]@{ Type = 'group'; Label = $grp; Source = ''; Extra = ''; Item = $null })
        foreach ($cfg in @($allConfigs | Where-Object { $_.Group -eq $grp })) {
            $state = [string](& $cfg.GetState)
            $cfgPre = ($cfg.Key -ne 'git_identity') -and (
                $preselectAllP13n -or
                $preselectedP13nKeys.Contains($cfg.Key) -or
                ($roleActive -and -not $cfg.InteractiveOnly)
            )
            if ($state.StartsWith('unavailable:')) {
                $configRows.Add([pscustomobject]@{ Type = 'unavailable'; Label = $cfg.Label; Source = $cfg.Description; Extra = $state.Substring(12); Item = $cfg; Preselected = $false })
            } elseif ($state -eq 'template') {
                $configRows.Add([pscustomobject]@{ Type = 'installed'; Label = $cfg.Label; Source = $cfg.Description; Extra = 'GENESIS template'; Item = $cfg; Preselected = $false })
            } elseif ($state -eq 'preserved') {
                $configRows.Add([pscustomobject]@{ Type = 'installed'; Label = $cfg.Label; Source = $cfg.Description; Extra = 'existing file preserved'; Item = $cfg; Preselected = $false })
            } elseif ($state.StartsWith('configured:')) {
                $configRows.Add([pscustomobject]@{ Type = 'installed'; Label = $cfg.Label; Source = $cfg.Description; Extra = $state.Substring(11); Item = $cfg; Preselected = $false })
            } elseif ($state -eq 'outdated' -or $state.StartsWith('outdated:')) {
                $configRows.Add([pscustomobject]@{ Type = 'selectable'; Label = $cfg.Label; Source = $cfg.Description; Extra = 'update available'; Item = $cfg; Preselected = [bool]$cfgPre })
            } else {
                $configRows.Add([pscustomobject]@{ Type = 'selectable'; Label = $cfg.Label; Source = $cfg.Description; Extra = ''; Item = $cfg; Preselected = [bool]$cfgPre })
            }
        }
    }

    $configResult = Invoke-GenesisCheckboxMenu -Rows $configRows.ToArray() -Theme $theme
    if ($configResult.Action -eq 'quit') { return $true }
    if ($configResult.Items.Count -gt 0) {
        Write-Host 'Selected configuration items:'
        foreach ($cfg in $configResult.Items) {
            Write-Host "  $($theme.MagentaBold)● $($cfg.Label)$($theme.Reset)"
        }
        if (Confirm-GenesisPrompt -Prompt "Create these $($configResult.Items.Count) missing configuration item(s)?" -DefaultYes $true) {
            $configuredCount = 0
            foreach ($cfg in $configResult.Items) {
                if ($cfg.Key -eq 'git_identity') {
                    $gitName = ([string](Read-Host 'Git user.name')).Trim()
                    $gitEmail = ([string](Read-Host 'Git user.email')).Trim()
                    if ($gitName -and $gitEmail) {
                        if (Set-LocalGitIdentity -Name $gitName -Email $gitEmail) {
                            Write-Host "$($theme.Green)Saved local Git identity to ~/.gitconfig.local.$($theme.Reset)"
                            $configuredCount++
                        } else {
                            $summary.Failed.Add('Git local identity')
                        }
                    } else {
                        Write-Host 'Skipped local Git identity (name or email was empty).'
                    }
                } elseif ($cfg.ApplyIfMissing) {
                    $createdPath = & $cfg.ApplyIfMissing
                    Publish-GenesisEvent -EventName 'ConfigStatus' -Payload @{ Status = 'created'; Label = $createdPath; Note = '' }
                    $configuredCount++
                }
            }
            $summary.Profile = "configured $configuredCount item(s)"
        } else {
            $summary.Profile = 'preserved / unchanged'
        }
    } else {
        $summary.Profile = 'preserved / unchanged'
    }

    if ($UpgradeSkills) {
        Write-Host "`n$($theme.BlueBold)==> Upgrading installed global AI Agent Skills$($theme.Reset)"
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
    Write-Host "$($theme.Bold)Setup Summary$($theme.Reset)"
    Write-Host "$($theme.BlueBold)============================================================$($theme.Reset)"
    Write-Host "  Installed automatically: $($theme.Green)$($summary.Installed.Count)$($theme.Reset)"
    foreach ($x in $summary.Installed) { Write-Host "    $($theme.Green)✓ $x$($theme.Reset)" }
    Write-Host "  Official downloads opened: $($theme.Cyan)$($summary.Manual.Count)$($theme.Reset)"
    foreach ($x in $summary.Manual) { Write-Host "    $($theme.Cyan)→ $x$($theme.Reset)" }
    Write-Host "  Personalization & config: $($theme.Cyan)$($summary.Profile)$($theme.Reset)"
    if ($summary.Failed.Count -gt 0) {
        Write-Host "  $($theme.Red)Failed items: $($summary.Failed.Count)$($theme.Reset)"
        foreach ($x in $summary.Failed) { Write-Host "    $($theme.Red)! $x$($theme.Reset)" }
    }

    return ($summary.Failed.Count -eq 0)
}
