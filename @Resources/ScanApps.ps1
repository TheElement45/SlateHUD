[CmdletBinding()]
param(
    [string]$IconCacheDir = '',
    [string]$UserDesktop = '',
    [string]$PublicDesktop = '',
    [string]$Destination = '',
    [string]$LedgerPath = '',
    [string]$ConfigRoot = '',
    [string[]]$NoProbeRoots = @()
)
$ErrorActionPreference = 'Stop'
$suite = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'AppDiscovery.ps1')
. (Join-Path $PSScriptRoot 'AppImport.ps1')
$appsFolder = Join-Path $suite 'Apps'
$legacyIconFolder = Join-Path $PSScriptRoot 'Cache\AppIcons'
$iconFolder = if ($IconCacheDir) {
    $IconCacheDir
} elseif ($env:LOCALAPPDATA) {
    Join-Path $env:LOCALAPPDATA 'SlateHUD\Cache\AppIcons'
} else {
    $legacyIconFolder
}
[IO.Directory]::CreateDirectory($iconFolder) | Out-Null
[IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot 'Cache')) | Out-Null
function Ensure-AppIconExport {
    if ('IconExport' -as [type]) { return }
    Add-Type -AssemblyName System.Drawing
    $iconCs = Join-Path $PSScriptRoot 'IconExport.cs'
    if (-not [IO.File]::Exists($iconCs)) { $iconCs = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) '@Resources\IconExport.cs' }
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition ([IO.File]::ReadAllText($iconCs))
}

$scanLock = $null
$sha = $null
$shell = $null
$shellApp = $null
$createdIcons = [Collections.Generic.List[string]]::new()
$published = $false
try {
    # Hold the lock through publication so two widgets / manual scans cannot race.
    $scanLock = [IO.File]::Open((Join-Path $PSScriptRoot 'Cache\AppScan.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    $fallback = Join-Path $iconFolder 'fallback.png'
    if (-not [IO.File]::Exists($fallback)) {
        Ensure-AppIconExport
        $fallbackTmp = $fallback + '.tmp'
        try {
            [IconExport]::SaveFallback($fallbackTmp)
            if ([IO.File]::Exists($fallback)) { [IO.File]::Delete($fallbackTmp) }
            else { [IO.File]::Move($fallbackTmp, $fallback) }
        } finally {
            if ([IO.File]::Exists($fallbackTmp)) { [IO.File]::Delete($fallbackTmp) }
        }
    }
    $sha = [Security.Cryptography.SHA256]::Create()
    $output = Join-Path $appsFolder 'Catalog.inc'
    $previous = if (Test-Path -LiteralPath $output) { [IO.File]::ReadAllText($output) } else { '' }
    $effectiveConfigRoot = if ($ConfigRoot) { $ConfigRoot } else { $PSScriptRoot }
    $settings = Read-AppScanSettings $effectiveConfigRoot
    $desktop = if ($PSBoundParameters.ContainsKey('UserDesktop')) { $UserDesktop } else { [Environment]::GetFolderPath('Desktop') }
    $publicDesktop = if ($PSBoundParameters.ContainsKey('PublicDesktop')) { $PublicDesktop } else { [Environment]::GetFolderPath('CommonDesktopDirectory') }
    $shortcutFolder = if ($Destination) { $Destination } else { Join-Path $desktop 'Apps' }
    $effectiveLedger = if ($LedgerPath) {
        $LedgerPath
    } elseif ($env:LOCALAPPDATA) {
        Join-Path $env:LOCALAPPDATA 'SlateHUD\Cache\apps-import.txt'
    } else {
        Join-Path $PSScriptRoot 'Cache\apps-import.txt'
    }
    $warnings = 0
    if ($settings['AppsAutoImport'] -eq '1') {
        try {
            $warnings += (Invoke-AppAutoImport -UserDesktop $desktop -PublicDesktop $publicDesktop -Destination $shortcutFolder -LedgerPath $effectiveLedger -Settings $settings -NoProbeRoots $NoProbeRoots)
        } catch {
            $warnings++
        }
    }
    $null = Get-LaunchAction $shortcutFolder
    # The Apps folder takes precedence; desktop roots remain a configured fallback.
    $indexFolders = @($publicDesktop, $desktop, $shortcutFolder | Where-Object { $_ })
    $links = Get-AppShortcutIndex -Folders $indexFolders
    $configured = @(Import-Csv -LiteralPath (Join-Path $appsFolder 'Shortcuts.csv'))
    $rows = @(Get-AppRows -Links $links -ConfiguredRows $configured -DiscoveryFolder $shortcutFolder)
    $validCats = Get-AppCategories
    $shell = New-Object -ComObject WScript.Shell
    $shellApp = New-Object -ComObject Shell.Application
    $records = [Collections.Generic.List[object]]::new()
    foreach ($row in $rows) {
        if (-not $links.ContainsKey($row.Shortcut)) { continue }
        if ($row.Category -notin $validCats) { throw 'Unknown app category in Shortcuts.csv.' }
        $path = $links[$row.Shortcut]
        $action = Get-LaunchAction $path
        $id = 'App{0:D2}' -f ($records.Count + 1)
        $icon = $fallback
        try {
            $source = ''; $iconIndex = 0
            if ([IO.Path]::GetExtension($path) -eq '.lnk') {
                $shortcut = $shell.CreateShortcut($path)
                if ($shortcut.IconLocation -match '^(.*),(-?\d+)$') {
                    $source = [Environment]::ExpandEnvironmentVariables($Matches[1].Trim('"'))
                    $iconIndex = [int]$Matches[2]
                }
                if (-not $source) { $source = $shortcut.TargetPath }
                if (-not $source) {
                    $item = $shellApp.NameSpace([IO.Path]::GetDirectoryName($path)).ParseName([IO.Path]::GetFileName($path))
                    $appId = [string]$item.ExtendedProperty('System.Link.TargetParsingPath')
                    if ($appId -match '^[\w.-]+![\w.-]+$') { $source = 'shell:AppsFolder\' + $appId }
                }
            } else {
                $urlText = [IO.File]::ReadAllText($path)
                if ($urlText -match '(?m)^IconFile=(.+)') { $source = [Environment]::ExpandEnvironmentVariables($Matches[1].Trim().Trim('"')) }
                if ($urlText -match '(?m)^IconIndex=(-?\d+)') { $iconIndex = [int]$Matches[1] }
            }
            $stamp = 0
            if ($source -and [IO.File]::Exists($source)) { $stamp = ([IO.File]::GetLastWriteTimeUtc($source)).Ticks }
            elseif ($path -and [IO.File]::Exists($path)) { $stamp = ([IO.File]::GetLastWriteTimeUtc($path)).Ticks }
            $hashKey = "$path|$source|$iconIndex|$stamp"
            $hash = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($hashKey))).Replace('-','').ToLowerInvariant()
            $candidate = Join-Path $iconFolder ($hash + '.png')
            if ([IO.File]::Exists($candidate)) {
                $icon = $candidate
            } else {
                Ensure-AppIconExport
                $tmp = $candidate + '.tmp'
                try {
                    if (-not [IconExport]::Save($path,$source,$iconIndex,$tmp)) { throw 'Icon unavailable' }
                    if (-not [IO.File]::Exists($candidate)) {
                        [IO.File]::Move($tmp,$candidate)
                        $createdIcons.Add($candidate)
                    }
                    $icon = $candidate
                } finally {
                    if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) }
                }
            }
        } catch {
            # A malformed shortcut or missing icon must not block other apps.
            $icon = $fallback
            $warnings++
        }
        $secondary = ''
        $secondaryLabel = ''
        if ($row.Secondary -and $links.ContainsKey($row.Secondary)) {
            $secondary = Get-LaunchAction $links[$row.Secondary]
            $secondaryLabel = Convert-IniText $row.Secondary
        }
        $records.Add([pscustomobject]@{
            Id=$id; Key=(Get-AppShortcutKey $row.Shortcut $sha); Name=(Convert-IniText $row.Shortcut)
            Label=(Convert-IniText $row.Label); Path=$path; Category=$row.Category
            Favorite=$row.Favorite; Icon=$icon; Action=$action; SecondaryAction=$secondary; SecondaryLabel=$secondaryLabel
        })
    }
    $text = New-AppCatalogText -Records $records.ToArray() -ShortcutFolder $shortcutFolder -Warnings $warnings
    $catalogChanged = ($text -cne $previous)
    if ($catalogChanged) {
        $temporary = $output + '.tmp'
        [IO.File]::WriteAllText($temporary,$text,[Text.UTF8Encoding]::new($true))
        # Failed refreshes cannot overwrite icons or catalog used by the last successful scan.
        if (Test-Path -LiteralPath $output) { [IO.File]::Replace($temporary,$output,$output+'.bak') }
        else { [IO.File]::Move($temporary,$output) }
    }
    $published = $true

    if ($catalogChanged -or $createdIcons.Count -gt 0) {
        # Keep fallback.png, icons referenced by current/previous catalogs, and recent files.
    $keepFiles = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    [void]$keepFiles.Add('fallback.png')
    foreach ($catalogText in @($text, $previous)) {
        if (-not $catalogText) { continue }
        foreach ($match in [regex]::Matches($catalogText,'([a-f0-9]{64}\.png)',[Text.RegularExpressions.RegexOptions]::IgnoreCase)) {
            [void]$keepFiles.Add($match.Groups[1].Value)
        }
    }
    $keepDirs = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($match in [regex]::Matches($previous,'[\\/]([a-f0-9]{32})[\\/]App\d+\.png')) {
        [void]$keepDirs.Add($match.Groups[1].Value)
    }
    $cutoff = [DateTime]::UtcNow.AddMinutes(-5)
    try {
        foreach ($file in Get-ChildItem -LiteralPath $iconFolder -File) {
            if ($file.Name -notmatch '^[a-f0-9]{64}\.png$' -or $keepFiles.Contains($file.Name) -or $file.LastWriteTimeUtc -gt $cutoff) { continue }
            Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop
        }
        $cleanRoots = @([IO.Path]::GetFullPath($iconFolder).TrimEnd('\'))
        $resolvedLegacy = [IO.Path]::GetFullPath($legacyIconFolder).TrimEnd('\')
        if (($resolvedLegacy -ne $cleanRoots[0]) -and (Test-Path -LiteralPath $resolvedLegacy -PathType Container)) {
            $cleanRoots += $resolvedLegacy
        }
        foreach ($rootDir in $cleanRoots) {
            foreach ($folder in Get-ChildItem -LiteralPath $rootDir -Directory) {
                if ($folder.Name -notmatch '^[a-f0-9]{32}$' -or $keepDirs.Contains($folder.Name) -or $folder.LastWriteTimeUtc -gt $cutoff) { continue }
                $candidate = [IO.Path]::GetFullPath($folder.FullName)
                if ([IO.Path]::GetDirectoryName($candidate) -eq $rootDir -and -not ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                    Remove-Item -LiteralPath $candidate -Recurse -Force -ErrorAction Stop
                }
            }
        }
        if (($resolvedLegacy -ne $cleanRoots[0]) -and (Test-Path -LiteralPath $resolvedLegacy -PathType Container)) {
            if (@(Get-ChildItem -LiteralPath $resolvedLegacy -Force).Count -eq 0) {
                Remove-Item -LiteralPath $resolvedLegacy -Force -ErrorAction SilentlyContinue
            }
        }
    } catch { } # Cache cleanup must not turn a successful publication into a failure.
    }
    Write-Output ('APPS:PUBLISHED ' + $records.Count + ' WARNINGS ' + $warnings)
} catch {
    Write-Output ('APPS:FAILED ' + $_.Exception.Message)
    exit 1
} finally {
    if ($sha) { $sha.Dispose() }
    if ($null -ne $shellApp) { try { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($shellApp) } catch { } }
    if ($null -ne $shell) { try { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($shell) } catch { } }
    if ($scanLock) { $scanLock.Dispose() }
    if (-not $published) {
        foreach ($created in $createdIcons) {
            if ([IO.File]::Exists($created)) { [IO.File]::Delete($created) }
        }
    }
}
