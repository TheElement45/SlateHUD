$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$scriptPath = Join-Path $root '@Resources\DesktopTidy.ps1'
$powershell = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'

$runId = [Guid]::NewGuid().ToString('N')
$scratch = Join-Path $PSScriptRoot ('.scratch-desktop-tidy-' + $runId)
$regBase = 'HKCU:\Software\SlateHUDTest'
$regRoot = Join-Path $regBase $runId

$thisPcGuid = '{20D04FE0-3AEA-1069-A2D8-08002B30309D}'
$recycleGuid = '{645FF040-5081-101B-9F08-00AA002F954E}'

function Assert-Tidy($cond, [string]$msg) {
    if (-not $cond) { throw "FAIL: $msg" }
}

function Get-RegVal([string]$sub, [string]$guid) {
    $subPath = Join-Path $regRoot $sub
    if (-not (Test-Path -LiteralPath $subPath)) { return $null }
    $p = Get-ItemProperty -LiteralPath $subPath -Name $guid -ErrorAction SilentlyContinue
    if ($null -eq $p) { return $null }
    return $p.$guid
}

function Invoke-Tidy([string[]]$extraArgs) {
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $out = & $powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $scriptPath @extraArgs 2>&1
        $code = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prevEap
    }
    $stdoutLines = @($out | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] } | ForEach-Object { [string]$_ })
    return [pscustomobject]@{
        Code = $code
        Lines = @($out | ForEach-Object { [string]$_ })
        LastLine = if ($stdoutLines.Count -gt 0) { $stdoutLines[-1] } else { '' }
    }
}

try {
    [void][IO.Directory]::CreateDirectory($scratch)
    $desktop = Join-Path $scratch 'Desktop'
    $appsDir = Join-Path $desktop 'Apps'
    $gamesDir = Join-Path $desktop 'Games'
    [void][IO.Directory]::CreateDirectory($appsDir)
    [void][IO.Directory]::CreateDirectory($gamesDir)

    $childLnk = Join-Path $appsDir 'Child.lnk'
    [IO.File]::WriteAllText($childLnk, 'fixture')
    [IO.File]::SetAttributes($childLnk, [IO.FileAttributes]::Archive)
    $childOrigAttrs = [IO.File]::GetAttributes($childLnk)

    # Preserve extra folder attribute across Hide and Show.
    $appsOrig = [IO.File]::GetAttributes($appsDir)
    [IO.File]::SetAttributes($appsDir, ($appsOrig -bor [IO.FileAttributes]::ReadOnly))
    $appsExpectedBefore = [IO.File]::GetAttributes($appsDir)

    # 1. Missing subkeys + missing StatePath parent dir created on Hide.
    $nestedState = Join-Path $scratch 'deep\nested\desktop-tidy-state.txt'
    $res = Invoke-Tidy @('-Mode', 'Hide', '-DesktopPath', $desktop, '-RegistryPath', $regRoot, '-StatePath', $nestedState, '-NoNotify')
    Assert-Tidy ($res.Code -eq 0 -and $res.LastLine -eq 'TIDY:OK') "Hide with missing subkeys failed: $($res.Code) $($res.Lines -join ' | ')"
    Assert-Tidy (Test-Path -LiteralPath (Join-Path $regRoot 'NewStartPanel')) 'NewStartPanel subkey was not created'
    Assert-Tidy (Test-Path -LiteralPath (Join-Path $regRoot 'ClassicStartMenu')) 'ClassicStartMenu subkey was not created'
    Assert-Tidy ([IO.File]::Exists($nestedState)) 'Missing StatePath parent directory or snapshot file was not created'
    Assert-Tidy ((Get-RegVal 'NewStartPanel' $thisPcGuid) -eq 1) 'Hide did not set NewStartPanel This PC to 1'
    Assert-Tidy ((Get-RegVal 'NewStartPanel' $recycleGuid) -eq 1) 'Hide did not set NewStartPanel Recycle Bin to 1'
    Assert-Tidy ((Get-RegVal 'ClassicStartMenu' $thisPcGuid) -eq 1) 'Hide did not set ClassicStartMenu This PC to 1'
    Assert-Tidy ((Get-RegVal 'ClassicStartMenu' $recycleGuid) -eq 1) 'Hide did not set ClassicStartMenu Recycle Bin to 1'

    # 2. Only folders get Hidden|System; child .lnk and extra folder attribute are preserved.
    $appsAfterHide = [IO.File]::GetAttributes($appsDir)
    $gamesAfterHide = [IO.File]::GetAttributes($gamesDir)
    Assert-Tidy (($appsAfterHide -band [IO.FileAttributes]::Hidden) -and ($appsAfterHide -band [IO.FileAttributes]::System)) 'Apps folder missing Hidden|System'
    Assert-Tidy (($appsAfterHide -band [IO.FileAttributes]::ReadOnly) -ne 0) 'Apps folder lost ReadOnly attribute on Hide'
    Assert-Tidy (($gamesAfterHide -band [IO.FileAttributes]::Hidden) -and ($gamesAfterHide -band [IO.FileAttributes]::System)) 'Games folder missing Hidden|System'
    Assert-Tidy ([IO.File]::GetAttributes($childLnk) -eq $childOrigAttrs) 'Child .lnk attributes were modified'

    # 3. Second Hide preserves original snapshot (all absent).
    $snap1 = [IO.File]::ReadAllText($nestedState)
    Assert-Tidy ($snap1.Contains('NewStartPanel|' + $thisPcGuid + '=absent')) 'Snapshot did not record absent value'
    $res = Invoke-Tidy @('-Mode', 'Hide', '-DesktopPath', $desktop, '-RegistryPath', $regRoot, '-StatePath', $nestedState, '-NoNotify')
    Assert-Tidy ($res.Code -eq 0 -and $res.LastLine -eq 'TIDY:OK') 'Second Hide failed'
    Assert-Tidy ([IO.File]::ReadAllText($nestedState) -eq $snap1) 'Second Hide overwrote original snapshot'

    # 4. Show restores exact original absent state, removes snapshot, removes Hidden|System while keeping ReadOnly.
    $res = Invoke-Tidy @('-Mode', 'Show', '-DesktopPath', $desktop, '-RegistryPath', $regRoot, '-StatePath', $nestedState, '-NoNotify')
    Assert-Tidy ($res.Code -eq 0 -and $res.LastLine -eq 'TIDY:OK') 'Show failed'
    Assert-Tidy (-not [IO.File]::Exists($nestedState)) 'Show did not remove snapshot file'
    Assert-Tidy ($null -eq (Get-RegVal 'NewStartPanel' $thisPcGuid)) 'Show did not delete previously absent NewStartPanel This PC'
    Assert-Tidy ($null -eq (Get-RegVal 'NewStartPanel' $recycleGuid)) 'Show did not delete previously absent NewStartPanel Recycle Bin'
    Assert-Tidy ($null -eq (Get-RegVal 'ClassicStartMenu' $thisPcGuid)) 'Show did not delete previously absent ClassicStartMenu This PC'
    Assert-Tidy ($null -eq (Get-RegVal 'ClassicStartMenu' $recycleGuid)) 'Show did not delete previously absent ClassicStartMenu Recycle Bin'
    $appsAfterShow = [IO.File]::GetAttributes($appsDir)
    Assert-Tidy ($appsAfterShow -eq $appsExpectedBefore) "Apps folder attributes were not restored exactly (got $appsAfterShow, expected $appsExpectedBefore)"
    $gamesAfterShow = [IO.File]::GetAttributes($gamesDir)
    Assert-Tidy (-not ($gamesAfterShow -band [IO.FileAttributes]::Hidden) -and -not ($gamesAfterShow -band [IO.FileAttributes]::System)) 'Games folder still has Hidden|System after Show'
    Assert-Tidy ([IO.File]::GetAttributes($childLnk) -eq $childOrigAttrs) 'Child .lnk attributes changed after Show'

    # 5. Second Show is a clean no-op (when values are already absent; with no snapshot sets 0).
    $mixedState = Join-Path $scratch 'mixed-state.txt'
    $newSub = Join-Path $regRoot 'NewStartPanel'
    $clsSub = Join-Path $regRoot 'ClassicStartMenu'
    New-ItemProperty -LiteralPath $newSub -Name $recycleGuid -Value 0 -PropertyType DWord -Force | Out-Null
    New-ItemProperty -LiteralPath $clsSub -Name $thisPcGuid -Value 1 -PropertyType DWord -Force | Out-Null
    $res = Invoke-Tidy @('-Mode', 'Hide', '-DesktopPath', $desktop, '-RegistryPath', $regRoot, '-StatePath', $mixedState, '-NoNotify')
    Assert-Tidy ($res.Code -eq 0 -and $res.LastLine -eq 'TIDY:OK') 'Mixed Hide failed'
    $res = Invoke-Tidy @('-Mode', 'Show', '-DesktopPath', $desktop, '-RegistryPath', $regRoot, '-StatePath', $mixedState, '-NoNotify')
    Assert-Tidy ($res.Code -eq 0 -and $res.LastLine -eq 'TIDY:OK') 'Mixed Show failed'
    Assert-Tidy ($null -eq (Get-RegVal 'NewStartPanel' $thisPcGuid)) 'Mixed Show did not restore absent NewStartPanel This PC'
    Assert-Tidy ((Get-RegVal 'NewStartPanel' $recycleGuid) -eq 0) 'Mixed Show did not restore NewStartPanel Recycle Bin=0'
    Assert-Tidy ((Get-RegVal 'ClassicStartMenu' $thisPcGuid) -eq 1) 'Mixed Show did not restore ClassicStartMenu This PC=1'
    Assert-Tidy ($null -eq (Get-RegVal 'ClassicStartMenu' $recycleGuid)) 'Mixed Show did not restore absent ClassicStartMenu Recycle Bin'

    # Repeated Show with snapshot of all-absent values is a no-op (no errors).
    $absentSnap = @(
        "NewStartPanel|$thisPcGuid=absent",
        "NewStartPanel|$recycleGuid=absent",
        "ClassicStartMenu|$thisPcGuid=absent",
        "ClassicStartMenu|$recycleGuid=absent"
    ) -join "`r`n"
    [IO.File]::WriteAllText($mixedState, $absentSnap, [Text.UTF8Encoding]::new($false))
    $res = Invoke-Tidy @('-Mode', 'Show', '-DesktopPath', $desktop, '-RegistryPath', $regRoot, '-StatePath', $mixedState, '-NoNotify')
    Assert-Tidy ($res.Code -eq 0 -and $res.LastLine -eq 'TIDY:OK') 'Repeated Show with already-absent values failed'
    Assert-Tidy ($null -eq (Get-RegVal 'ClassicStartMenu' $recycleGuid)) 'Already-absent value reappeared'

    # 6. Show with no snapshot sets all 4 DWORDs to 0.
    $noSnap = Join-Path $scratch 'no-such-state.txt'
    $res = Invoke-Tidy @('-Mode', 'Show', '-DesktopPath', $desktop, '-RegistryPath', $regRoot, '-StatePath', $noSnap, '-NoNotify')
    Assert-Tidy ($res.Code -eq 0 -and $res.LastLine -eq 'TIDY:OK') 'Show without snapshot failed'
    Assert-Tidy ((Get-RegVal 'NewStartPanel' $thisPcGuid) -eq 0) 'Fallback Show did not set NewStartPanel This PC to 0'
    Assert-Tidy ((Get-RegVal 'NewStartPanel' $recycleGuid) -eq 0) 'Fallback Show did not set NewStartPanel Recycle Bin to 0'
    Assert-Tidy ((Get-RegVal 'ClassicStartMenu' $thisPcGuid) -eq 0) 'Fallback Show did not set ClassicStartMenu This PC to 0'
    Assert-Tidy ((Get-RegVal 'ClassicStartMenu' $recycleGuid) -eq 0) 'Fallback Show did not set ClassicStartMenu Recycle Bin to 0'

    # 7. Missing Desktop\Apps and Desktop\Games folders are skipped cleanly.
    $emptyDesktop = Join-Path $scratch 'EmptyDesktop'
    [void][IO.Directory]::CreateDirectory($emptyDesktop)
    $res = Invoke-Tidy @('-Mode', 'Hide', '-DesktopPath', $emptyDesktop, '-RegistryPath', $regRoot, '-StatePath', $noSnap, '-NoNotify')
    Assert-Tidy ($res.Code -eq 0 -and $res.LastLine -eq 'TIDY:OK') 'Hide with missing folders failed'
    $res = Invoke-Tidy @('-Mode', 'Show', '-DesktopPath', $emptyDesktop, '-RegistryPath', $regRoot, '-StatePath', $noSnap, '-NoNotify')
    Assert-Tidy ($res.Code -eq 0 -and $res.LastLine -eq 'TIDY:OK') 'Show with missing folders failed'

    # 8. Failure output contract: invalid mode emits TIDY:FAILED and exit 1.
    $res = Invoke-Tidy @('-Mode', 'InvalidMode', '-DesktopPath', $emptyDesktop, '-RegistryPath', $regRoot, '-StatePath', $noSnap, '-NoNotify')
    Assert-Tidy ($res.Code -eq 1 -and $res.LastLine.StartsWith('TIDY:FAILED ')) "Invalid mode did not emit TIDY:FAILED: $($res.Code) $($res.LastLine)"

    # Failure output contract: unwritable StatePath (parent is a file).
    $blockingFile = Join-Path $scratch 'blocking-file'
    [IO.File]::WriteAllText($blockingFile, 'x')
    $badState = Join-Path $blockingFile 'state.txt'
    $res = Invoke-Tidy @('-Mode', 'Hide', '-DesktopPath', $emptyDesktop, '-RegistryPath', $regRoot, '-StatePath', $badState, '-NoNotify')
    Assert-Tidy ($res.Code -eq 1 -and $res.LastLine.StartsWith('TIDY:FAILED ')) "Unwritable state path did not emit TIDY:FAILED: $($res.Code) $($res.LastLine)"

    Write-Output 'PASS: DesktopTidy snapshot/restore, idempotency, folder attributes, missing folders and output contract'
} finally {
    try {
        if (Test-Path -LiteralPath $regRoot) {
            Remove-Item -LiteralPath $regRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
        if ((Test-Path -LiteralPath $regBase) -and @(Get-ChildItem -LiteralPath $regBase -ErrorAction SilentlyContinue).Count -eq 0) {
            Remove-Item -LiteralPath $regBase -Force -ErrorAction SilentlyContinue
        }
    } catch { }
    $resolved = [IO.Path]::GetFullPath($scratch)
    $testRoot = [IO.Path]::GetFullPath($PSScriptRoot)
    if ([IO.Path]::GetDirectoryName($resolved) -eq $testRoot -and [IO.Path]::GetFileName($resolved) -like '.scratch-desktop-tidy-*') {
        if (Test-Path -LiteralPath $resolved) {
            Remove-Item -LiteralPath $resolved -Recurse -Force
        }
    }
}
