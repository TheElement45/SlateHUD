# Opt-in copy-only desktop shortcut importer for ScanApps.ps1.
# Never deletes or modifies desktop originals.

function Read-AppScanSettings {
    param([string]$ConfigRoot)
    $settings = @{}
    if (-not $ConfigRoot) { return $settings }
    foreach ($configName in @('Variables.inc', 'UserSettings.inc')) {
        $configPath = Join-Path $ConfigRoot $configName
        if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) { continue }
        foreach ($line in Get-Content -LiteralPath $configPath -Encoding UTF8 -ErrorAction Stop) {
            if ($line -match '^\s*([^;=\[]+?)\s*=\s*(.*?)\s*$') {
                $settings[$Matches[1]] = [Environment]::ExpandEnvironmentVariables($Matches[2].Trim('"')).Trim()
            }
        }
    }
    return $settings
}

function Get-AppGameRoots {
    param([string]$Primary, [string]$Additional)
    $list = [Collections.Generic.List[string]]::new()
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $candidates = @()
    if ($Primary -and $Primary.Trim()) { $candidates += $Primary.Trim().Trim('"') }
    if ($Additional) {
        foreach ($part in ($Additional -split '\|')) {
            $trimmed = $part.Trim().Trim('"')
            if ($trimmed) { $candidates += $trimmed }
        }
    }
    foreach ($raw in $candidates) {
        try {
            $full = [IO.Path]::GetFullPath($raw)
            if ($full.Length -gt 3) { $full = $full.TrimEnd('\') }
            if ($seen.Add($full)) { $list.Add($full) }
        } catch { }
    }
    return $list.ToArray()
}

function Normalize-AppImportDir([string]$Path) {
    if (-not $Path) { return '' }
    try {
        $full = [IO.Path]::GetFullPath($Path)
        if ($full.Length -gt 3) { $full = $full.TrimEnd('\') }
        return $full
    } catch {
        return ''
    }
}

function Read-UrlShortcutTarget([string]$UrlPath) {
    $inSection = $false
    foreach ($line in [IO.File]::ReadAllLines($UrlPath)) {
        $trimmed = $line.Trim()
        if ($trimmed -match '^\[([^\]]+)\]$') {
            $inSection = ($Matches[1] -ieq 'InternetShortcut')
            continue
        }
        if ($inSection -and $trimmed -match '(?i)^URL\s*=\s*(.*)$') {
            return $Matches[1].Trim()
        }
    }
    return ''
}

function Test-GameMarkerInParent([string]$ParentDir, [Collections.Generic.HashSet[string]]$NoProbeExact, [string]$WinDirNorm) {
    if (-not $ParentDir) { return $false }
    if ($ParentDir -match '^[A-Za-z]:\\?$') { return $false }
    if ($NoProbeExact.Contains($ParentDir)) { return $false }
    if ($WinDirNorm) {
        if ($ParentDir.Equals($WinDirNorm, [StringComparison]::OrdinalIgnoreCase) -or
            $ParentDir.StartsWith($WinDirNorm + '\', [StringComparison]::OrdinalIgnoreCase)) {
            return $false
        }
    }
    if (-not [IO.Directory]::Exists($ParentDir)) { return $false }
    try {
        if ([IO.File]::Exists((Join-Path $ParentDir 'steam_appid.txt'))) { return $true }
        foreach ($d in [IO.Directory]::EnumerateDirectories($ParentDir, '*_Data')) { return $true }
        foreach ($f in [IO.Directory]::EnumerateFiles($ParentDir, '*-Win64-Shipping.exe')) { return $true }
    } catch { }
    return $false
}

function Invoke-AppAutoImport {
    [CmdletBinding()]
    param(
        [string]$UserDesktop,
        [string]$PublicDesktop = '',
        [string]$Destination,
        [string]$LedgerPath,
        [hashtable]$Settings = @{},
        [string[]]$NoProbeRoots = @()
    )

    $warnings = 0
    if (-not $Destination -or -not $LedgerPath) { return 0 }

    $destFull = Normalize-AppImportDir $Destination
    if (-not $destFull) { return 0 }

    $desktopTidyOn = ($Settings['DesktopTidy'] -eq '1')
    $gamesFolder = if ($Settings['GamesFolder']) { [string]$Settings['GamesFolder'] } else { 'C:\Games' }
    $gameRoots = @(Get-AppGameRoots $gamesFolder ([string]$Settings['GamesFolders']))

    $excludedDrives = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    if ($Settings['GamesExcludedDrives']) {
        foreach ($entry in ([string]$Settings['GamesExcludedDrives'] -split '[,;\s]+')) {
            if ($entry -match '^([a-zA-Z]):?$') {
                [void]$excludedDrives.Add($Matches[1].ToUpperInvariant())
            }
        }
    }

    $xxmiPath = ''
    if ($Settings['XXMILauncher']) {
        $xxmiPath = Normalize-AppImportDir ([string]$Settings['XXMILauncher'])
    }

    $noProbeExact = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($candidate in @(
        $env:ProgramFiles,
        ${env:ProgramFiles(x86)},
        $env:LOCALAPPDATA,
        $env:USERPROFILE,
        $UserDesktop,
        $PublicDesktop,
        [Environment]::GetFolderPath('Desktop'),
        [Environment]::GetFolderPath('CommonDesktopDirectory')
    )) {
        $norm = Normalize-AppImportDir $candidate
        if ($norm) { [void]$noProbeExact.Add($norm) }
    }
    foreach ($extra in $NoProbeRoots) {
        $norm = Normalize-AppImportDir $extra
        if ($norm) { [void]$noProbeExact.Add($norm) }
    }
    $winDirNorm = Normalize-AppImportDir $env:WINDIR

    $ledger = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::OrdinalIgnoreCase)
    if ([IO.File]::Exists($LedgerPath)) {
        foreach ($line in [IO.File]::ReadAllLines($LedgerPath)) {
            if (-not $line -or -not $line.Trim()) { continue }
            $parts = $line -split '\|', 2
            if ($parts.Count -eq 2 -and $parts[0]) {
                $ledger[$parts[0]] = $parts[1].Trim()
            }
        }
    }
    $ledgerDirty = $false

    $seenBaseNames = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $candidates = [Collections.Generic.List[IO.FileInfo]]::new()
    foreach ($sourceDir in @($UserDesktop, $PublicDesktop)) {
        if (-not $sourceDir) { continue }
        $sourceNorm = Normalize-AppImportDir $sourceDir
        if (-not $sourceNorm -or -not [IO.Directory]::Exists($sourceNorm)) { continue }
        if ($sourceNorm.Equals($destFull, [StringComparison]::OrdinalIgnoreCase)) { continue }
        foreach ($file in (Get-ChildItem -LiteralPath $sourceNorm -File | Sort-Object Name)) {
            $ext = $file.Extension.ToLowerInvariant()
            if ($ext -ne '.lnk' -and $ext -ne '.url') { continue }
            if (-not $seenBaseNames.Add($file.BaseName)) { continue }
            $candidates.Add($file)
        }
    }

    if ($candidates.Count -eq 0) { return 0 }

    $shell = $null
    $shellApp = $null
    try {
        foreach ($file in $candidates) {
            $destTmp = ''
            try {
                $destPath = Join-Path $destFull $file.Name
                if ($file.FullName.Equals($destPath, [StringComparison]::OrdinalIgnoreCase)) { continue }

                # 1. Rainmeter-unsafe characters in name or destination path.
                if ($file.BaseName -match '[\[\]#"\r\n]' -or $destPath -match '[\[\]#"\r\n]') { continue }

                # 2. Anchored noise name filter (Revo Uninstaller remains allowed).
                if ($file.BaseName -match '(?i)^(unins\d*|uninstall|setup|installer|wizard|readme|help|website)\b') { continue }

                # 3. Platform launcher shortcut names.
                if ($file.BaseName -match '(?i)^(Steam|HoYoPlay)$' -or $file.BaseName -match '(?i)^(Epic Games|XXMI)') { continue }

                # 4. Destination collision only (.lnk or .url with same BaseName).
                if ([IO.File]::Exists((Join-Path $destFull ($file.BaseName + '.lnk'))) -or
                    [IO.File]::Exists((Join-Path $destFull ($file.BaseName + '.url')))) { continue }

                # 5. Ledger deduplication and non-empty check.
                if ($file.Length -le 0) { continue }
                $sig = $file.Length.ToString() + '|' + $file.LastWriteTimeUtc.Ticks.ToString()
                if ($ledger.ContainsKey($file.FullName) -and $ledger[$file.FullName] -eq $sig) { continue }

                $eligible = $false
                $fileExt = $file.Extension.ToLowerInvariant()
                if ($fileExt -eq '.lnk') {
                    if ($null -eq $shell) { $shell = New-Object -ComObject WScript.Shell }
                    $sc = $null
                    $rawTarget = ''
                    $rawArgs = ''
                    try {
                        $sc = $shell.CreateShortcut($file.FullName)
                        $rawTarget = [string]$sc.TargetPath
                        $rawArgs = [string]$sc.Arguments
                    } finally {
                        if ($null -ne $sc) { try { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($sc) } catch { } }
                    }

                    $target = if ($rawTarget) { [Environment]::ExpandEnvironmentVariables($rawTarget.Trim().Trim('"')) } else { '' }
                    if (-not $target) {
                        if ($null -eq $shellApp) { $shellApp = New-Object -ComObject Shell.Application }
                        $ns = $null
                        $item = $null
                        $appId = ''
                        try {
                            $ns = $shellApp.NameSpace([IO.Path]::GetDirectoryName($file.FullName))
                            if ($null -ne $ns) {
                                $item = $ns.ParseName($file.Name)
                                if ($null -ne $item) {
                                    $appId = [string]$item.ExtendedProperty('System.Link.TargetParsingPath')
                                }
                            }
                        } finally {
                            if ($null -ne $item) { try { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($item) } catch { } }
                            if ($null -ne $ns) { try { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($ns) } catch { } }
                        }
                        if ($appId -match '(?i)^shell:AppsFolder\\' -or $appId -match '^[\w.-]+![\w.-]+$') {
                            $eligible = $true
                        }
                    } elseif ($target -match '(?i)^shell:AppsFolder\\') {
                        $eligible = $true
                    } elseif ([IO.Path]::GetFileName($target) -ieq 'explorer.exe') {
                        if ($rawArgs.Trim() -match '(?i)^"?shell:AppsFolder\\') {
                            $eligible = $true
                        }
                    } else {
                        # Check UNC and excluded drives BEFORE any filesystem probe.
                        if ($target.StartsWith('\\')) { continue }
                        if ($target -match '^([A-Za-z]):' -and $excludedDrives.Contains($Matches[1].ToUpperInvariant())) { continue }

                        $fullTarget = ''
                        try { $fullTarget = [IO.Path]::GetFullPath($target) } catch { continue }

                        # Check directory BEFORE extension so dotted folder names are skipped.
                        if ([IO.Directory]::Exists($fullTarget)) { continue }

                        $targetExt = [IO.Path]::GetExtension($fullTarget).ToLowerInvariant()
                        if ($targetExt -notin @('.exe', '.bat', '.cmd', '.msc')) { continue }

                        $exeName = [IO.Path]::GetFileName($fullTarget)
                        if ($exeName -match '(?i)^(unins\d*|uninst|uninstall)\.exe$') { continue }
                        if ($exeName -match '(?i)^(steam|epicgameslauncher)\.exe$') { continue }
                        if ($fullTarget -match '(?i)[\\/]HoYoPlay[\\/]launcher\.exe$') { continue }
                        if ($exeName -match '(?i)^xxmi.*\.exe$') { continue }
                        if ($xxmiPath -and $fullTarget.Equals($xxmiPath, [StringComparison]::OrdinalIgnoreCase)) { continue }
                        if ($exeName -match '(?i)-Win64-Shipping\.exe$') { continue }

                        $inGameRoot = $false
                        foreach ($root in $gameRoots) {
                            $prefix = if ($root.EndsWith('\')) { $root } else { $root + '\' }
                            if ($fullTarget.Equals($root, [StringComparison]::OrdinalIgnoreCase) -or
                                $fullTarget.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
                                $inGameRoot = $true
                                break
                            }
                        }
                        if ($inGameRoot) { continue }

                        $parentNorm = Normalize-AppImportDir ([IO.Path]::GetDirectoryName($fullTarget))
                        if (Test-GameMarkerInParent $parentNorm $noProbeExact $winDirNorm) { continue }

                        $eligible = $true
                    }
                } elseif ($fileExt -eq '.url') {
                    $urlVal = Read-UrlShortcutTarget $file.FullName
                    if ($urlVal -match '(?i)^(shell:AppsFolder\\|ms-settings:)') {
                        $eligible = $true
                    }
                }

                if (-not $eligible) { continue }

                # Lazy destination creation.
                if (-not [IO.Directory]::Exists($destFull)) {
                    [void][IO.Directory]::CreateDirectory($destFull)
                    if ($desktopTidyOn) {
                        $mask = [IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System
                        $attrs = [IO.File]::GetAttributes($destFull)
                        [IO.File]::SetAttributes($destFull, ($attrs -bor $mask))
                    }
                }

                # Safe copy: FileShare.Read, verify non-empty length, move into place without overwriting.
                $destTmp = $destPath + '.tmp'
                $expectedLen = 0L
                $srcMtime = [DateTime]::MinValue
                $srcStream = $null
                $dstStream = $null
                try {
                    $srcStream = [IO.File]::Open($file.FullName, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
                    if ($srcStream.Length -le 0) { continue }
                    $expectedLen = $srcStream.Length
                    $srcMtime = [IO.File]::GetLastWriteTimeUtc($file.FullName)
                    $dstStream = [IO.File]::Open($destTmp, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::None)
                    $srcStream.CopyTo($dstStream)
                    $dstStream.Flush($true)
                } finally {
                    if ($null -ne $dstStream) { $dstStream.Dispose() }
                    if ($null -ne $srcStream) { $srcStream.Dispose() }
                }

                $tmpInfo = [IO.FileInfo]::new($destTmp)
                if ($tmpInfo.Length -ne $expectedLen) {
                    throw 'Copied shortcut size mismatch.'
                }
                [IO.File]::SetLastWriteTimeUtc($destTmp, $srcMtime)
                [IO.File]::Move($destTmp, $destPath)
                $destTmp = ''

                $ledger[$file.FullName] = $expectedLen.ToString() + '|' + $srcMtime.Ticks.ToString()
                $ledgerDirty = $true
            } catch {
                $warnings++
            } finally {
                if ($destTmp -and [IO.File]::Exists($destTmp)) {
                    try { [IO.File]::Delete($destTmp) } catch { }
                }
            }
        }
    } finally {
        if ($null -ne $shellApp) { try { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($shellApp) } catch { } }
        if ($null -ne $shell) { try { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($shell) } catch { } }
    }

    if ($ledgerDirty) {
        $ledgerDir = [IO.Path]::GetDirectoryName($LedgerPath)
        if ($ledgerDir) { [void][IO.Directory]::CreateDirectory($ledgerDir) }
        $sortedKeys = @($ledger.Keys | Sort-Object)
        $outLines = [Collections.Generic.List[string]]::new()
        foreach ($k in $sortedKeys) {
            $outLines.Add($k + '|' + $ledger[$k])
        }
        $ledgerTmp = $LedgerPath + '.tmp'
        try {
            [IO.File]::WriteAllText($ledgerTmp, ($outLines -join "`r`n") + "`r`n", [Text.UTF8Encoding]::new($false))
            if ([IO.File]::Exists($LedgerPath)) {
                [IO.File]::Replace($ledgerTmp, $LedgerPath, $null)
            } else {
                [IO.File]::Move($ledgerTmp, $LedgerPath)
            }
        } finally {
            if ([IO.File]::Exists($ledgerTmp)) {
                try { [IO.File]::Delete($ledgerTmp) } catch { }
            }
        }
    }

    return $warnings
}
