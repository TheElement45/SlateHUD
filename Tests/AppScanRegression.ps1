$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$scratch = Join-Path $PSScriptRoot ('.scratch-app-scan-' + [Guid]::NewGuid().ToString('N'))
function Assert-Scan($value,[string]$message) { if (-not $value) { throw $message } }
try {
    $resources = Join-Path $scratch '@Resources'
    $apps = Join-Path $scratch 'Apps'
    $links = Join-Path $resources 'Links'
    foreach ($folder in $resources,$apps,$links) { [IO.Directory]::CreateDirectory($folder) | Out-Null }
    Copy-Item -LiteralPath (Join-Path $root '@Resources\ScanApps.ps1') -Destination $resources
    Copy-Item -LiteralPath (Join-Path $root '@Resources\AppImport.ps1') -Destination $resources
    Copy-Item -LiteralPath (Join-Path $root '@Resources\IconExport.cs') -Destination $resources
    $discovery = [IO.File]::ReadAllText((Join-Path $root '@Resources\AppDiscovery.ps1'))
    # Only fixture shortcuts can enter this scanner process. No real desktop data
    # or live catalog is read or changed by these failure scenarios.
    $fixtureIndex = @'

function Get-AppShortcutIndex {
    param([string[]]$Folders)
    return @{
        Good = (Join-Path $PSScriptRoot 'Links\Good.url')
        Missing = (Join-Path $PSScriptRoot 'Links\Missing.url')
        Bad = (Join-Path $PSScriptRoot 'Links\Bad#Name.url')
    }
}
'@
    [IO.File]::WriteAllText((Join-Path $resources 'AppDiscovery.ps1'),$discovery + $fixtureIndex,[Text.UTF8Encoding]::new($true))
    [IO.File]::WriteAllText((Join-Path $links 'Good.url'),"[InternetShortcut]`r`nURL=https://example.invalid`r`nIconFile=$env:WINDIR\System32\shell32.dll`r`nIconIndex=3`r`n")
    $csv = Join-Path $apps 'Shortcuts.csv'
    [IO.File]::WriteAllText($csv,"Shortcut,Label,Category,Favorite,Secondary`r`nGood,Good app,Utilities,1,`r`nMissing,Missing icon,Utilities,0,`r`n")
    $catalog = Join-Path $apps 'Catalog.inc'
    [IO.File]::WriteAllText($catalog,'previous successful catalog')
    $scanner = Join-Path $resources 'ScanApps.ps1'
    $iconRoot = Join-Path $resources 'Cache\AppIcons'
    $powershell = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $result = & $powershell -NoProfile -ExecutionPolicy Bypass -File $scanner -IconCacheDir $iconRoot
    Assert-Scan ($LASTEXITCODE -eq 0 -and ($result -join ' ').Contains('APPS:PUBLISHED 2 WARNINGS 1')) 'One unavailable icon blocked the scan or lacked a warning'
    $published = [IO.File]::ReadAllText($catalog)
    Assert-Scan ($published.Contains('AppCount=2') -and $published.Contains('AppScanWarnings=1')) 'Published catalog omitted the fallback app'
    Assert-Scan ([IO.File]::ReadAllText($catalog + '.bak') -eq 'previous successful catalog') 'Previous catalog was not retained'
    $icons = @(Get-ChildItem -LiteralPath $iconRoot -File)
    Assert-Scan ($icons.Count -eq 2) 'Fallback PNG or normal icon is missing'
    Assert-Scan (@(Get-ChildItem -LiteralPath $iconRoot -Directory).Count -eq 0) 'AppIcons should use flat hash cache without GUID subdirectories'
    Assert-Scan ([IO.File]::Exists((Join-Path $iconRoot 'fallback.png'))) 'fallback.png is missing'
    $hashes = @{}
    $mtimes = @{}
    foreach ($icon in $icons) {
        $hashes[$icon.FullName] = (Get-FileHash -LiteralPath $icon.FullName).Hash
        $mtimes[$icon.FullName] = $icon.LastWriteTimeUtc
    }
    $catalogMtime = (Get-Item -LiteralPath $catalog).LastWriteTimeUtc

    Start-Sleep -Milliseconds 50
    $result = & $powershell -NoProfile -ExecutionPolicy Bypass -File $scanner -IconCacheDir $iconRoot
    Assert-Scan ($LASTEXITCODE -eq 0 -and ($result -join ' ').Contains('APPS:PUBLISHED 2 WARNINGS 1')) 'Second no-op scan failed'
    Assert-Scan (@(Get-ChildItem -LiteralPath $iconRoot -File).Count -eq 2) 'No-op scan created extra icon files'
    foreach ($path in $mtimes.Keys) {
        Assert-Scan ((Get-Item -LiteralPath $path).LastWriteTimeUtc -eq $mtimes[$path]) 'No-op scan rewrote an existing icon PNG'
    }
    Assert-Scan ((Get-Item -LiteralPath $catalog).LastWriteTimeUtc -eq $catalogMtime) 'No-op scan rewrote unchanged Catalog.inc'

    Add-Content -LiteralPath $csv -Value 'Bad,Bad path,Utilities,0,'
    $result = & $powershell -NoProfile -ExecutionPolicy Bypass -File $scanner -IconCacheDir $iconRoot
    Assert-Scan ($LASTEXITCODE -ne 0 -and ($result -join ' ').Contains('APPS:FAILED')) 'Invalid launch path did not fail safely'
    Assert-Scan ([IO.File]::ReadAllText($catalog) -eq $published) 'Failed refresh changed the active catalog'
    foreach ($path in $hashes.Keys) { Assert-Scan ((Get-FileHash -LiteralPath $path).Hash -eq $hashes[$path]) 'Failed refresh overwrote a live icon' }
    Assert-Scan (@(Get-ChildItem -LiteralPath $iconRoot -File).Count -eq 2) 'Failed scan left extra or temporary icon files'
    Assert-Scan (@(Get-ChildItem -LiteralPath $iconRoot -Directory).Count -eq 0) 'Failed scan left a partial icon directory'

    $lock = [IO.File]::Open((Join-Path $resources 'Cache\AppScan.lock'),[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    try {
        $result = & $powershell -NoProfile -ExecutionPolicy Bypass -File $scanner -IconCacheDir $iconRoot
        Assert-Scan ($LASTEXITCODE -ne 0 -and ($result -join ' ').Contains('APPS:FAILED')) 'Concurrent scanner bypassed the publication lock'
    } finally { $lock.Dispose() }
    Assert-Scan ([IO.File]::ReadAllText($catalog) -eq $published) 'Concurrent scanner changed the catalog'

    # --- Isolated auto-import fixture suite (real AppDiscovery.ps1 + AppImport.ps1) ---
    $impRoot = Join-Path $scratch 'ImportSuite'
    $impRes = Join-Path $impRoot '@Resources'
    $impApps = Join-Path $impRoot 'Apps'
    $userDesk = Join-Path $impRoot 'UserDesktop'
    $pubDesk = Join-Path $impRoot 'PublicDesktop'
    $destApps = Join-Path $impRoot 'DestApps'
    $configDir = Join-Path $impRoot 'Config'
    $iconRoot2 = Join-Path $impRes 'Cache\AppIcons'
    $ledger = Join-Path $impRoot 'LocalCache\apps-import.txt'
    $binDir = Join-Path $impRoot 'Bin'
    $gamesRoot = Join-Path $impRoot 'Games'
    $progRoot = Join-Path $impRoot 'ProgramFiles'
    foreach ($d in $impRes, $impApps, $userDesk, $pubDesk, $configDir, $binDir, $gamesRoot, $progRoot) {
        [IO.Directory]::CreateDirectory($d) | Out-Null
    }
    foreach ($f in @('ScanApps.ps1', 'AppDiscovery.ps1', 'AppImport.ps1', 'IconExport.cs')) {
        Copy-Item -LiteralPath (Join-Path $root ('@Resources\' + $f)) -Destination $impRes
    }
    [IO.File]::WriteAllText((Join-Path $impApps 'Shortcuts.csv'), "Shortcut,Label,Category,Favorite,Secondary`r`nDiscord,Discord Chat,Communication,1,`r`n")
    $impScanner = Join-Path $impRes 'ScanApps.ps1'

    $ws = New-Object -ComObject WScript.Shell
    function New-TestLnk([string]$lnkPath, [string]$target, [string]$argsText = '') {
        $sc = $ws.CreateShortcut($lnkPath)
        $sc.TargetPath = $target
        if ($argsText) { $sc.Arguments = $argsText }
        $sc.Save()
        [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($sc)
    }
    function Write-TestExe([string]$exePath) {
        $dir = [IO.Path]::GetDirectoryName($exePath)
        [void][IO.Directory]::CreateDirectory($dir)
        [IO.File]::WriteAllBytes($exePath, [byte[]]@(0x4D, 0x5A, 0x00, 0x00))
    }

    try {
        $goodExe = Join-Path $binDir 'GoodApp.exe'
        $pubExe = Join-Path $binDir 'SharedPub.exe'
        $userWinExe = Join-Path $binDir 'SharedUser.exe'
        $revoExe = Join-Path $binDir 'RevoUnin.exe'
        $uninsExe = Join-Path $binDir 'unins000.exe'
        $discordExe = Join-Path $binDir 'Discord.exe'
        $badNameExe = Join-Path $binDir 'BracketApp.exe'
        $shippingExe = Join-Path $binDir 'UnrealGame\Game-Win64-Shipping.exe'
        $xxmiExe = Join-Path $binDir 'xxmi-launcher.exe'
        $dottedDir = Join-Path $binDir 'My.Folder'
        $gameDir = Join-Path $gamesRoot 'MyGame'
        $gameExe = Join-Path $gameDir 'play.exe'
        $steamGameDir = Join-Path $progRoot 'Steam\steamapps\common\TestGame'
        $steamGameExe = Join-Path $steamGameDir 'game.exe'
        $progRootAppExe = Join-Path $progRoot 'RootApp.exe'
        $markerGameDir = Join-Path $binDir 'IndieGame'
        $markerGameExe = Join-Path $markerGameDir 'indie.exe'
        foreach ($e in $goodExe, $pubExe, $userWinExe, $revoExe, $uninsExe, $discordExe, $badNameExe, $shippingExe, $xxmiExe, $gameExe, $steamGameExe, $progRootAppExe, $markerGameExe) {
            Write-TestExe $e
        }
        [IO.Directory]::CreateDirectory($dottedDir) | Out-Null
        [IO.File]::WriteAllText((Join-Path $steamGameDir 'steam_appid.txt'), '12345')
        [IO.File]::WriteAllText((Join-Path $progRoot 'steam_appid.txt'), '99999')
        [IO.File]::WriteAllText((Join-Path $markerGameDir 'steam_appid.txt'), '54321')

        # 1. AppsAutoImport=0 copies nothing and does not create destination.
        [IO.File]::WriteAllText((Join-Path $configDir 'Variables.inc'), "[Variables]`r`nAppsAutoImport=0`r`nDesktopTidy=1`r`nGamesFolder=$gamesRoot`r`nGamesExcludedDrives=Z:`r`n")
        New-TestLnk (Join-Path $userDesk 'GoodApp.lnk') $goodExe
        $r = & $powershell -NoProfile -ExecutionPolicy Bypass -File $impScanner -IconCacheDir $iconRoot2 -UserDesktop $userDesk -PublicDesktop $pubDesk -Destination $destApps -LedgerPath $ledger -ConfigRoot $configDir -NoProbeRoots $progRoot
        Assert-Scan ($LASTEXITCODE -eq 0 -and ($r -join ' ').Contains('APPS:PUBLISHED')) 'Import-off scan failed'
        Assert-Scan (-not [IO.Directory]::Exists($destApps)) 'AppsAutoImport=0 should not create destination folder'

        # Populate all edge-case shortcuts.
        New-TestLnk (Join-Path $userDesk 'SharedApp.lnk') $userWinExe
        New-TestLnk (Join-Path $pubDesk 'SharedApp.lnk') $pubExe
        New-TestLnk (Join-Path $userDesk 'App [64-bit].lnk') $badNameExe
        New-TestLnk (Join-Path $userDesk 'C# Dev.lnk') $badNameExe
        New-TestLnk (Join-Path $userDesk 'Revo Uninstaller.lnk') $revoExe
        New-TestLnk (Join-Path $userDesk 'Uninstall X.lnk') $goodExe
        New-TestLnk (Join-Path $userDesk 'MyUninstaller.lnk') $uninsExe
        New-TestLnk (Join-Path $userDesk 'DottedFolder.lnk') $dottedDir
        New-TestLnk (Join-Path $userDesk 'UncApp.lnk') '\\nonexistent.invalid\share\app.exe'
        New-TestLnk (Join-Path $userDesk 'ExcludedDrive.lnk') 'Z:\Tools\tool.exe'
        New-TestLnk (Join-Path $userDesk 'StandaloneGame.lnk') $gameExe
        New-TestLnk (Join-Path $userDesk 'MarkerGame.lnk') $markerGameExe
        New-TestLnk (Join-Path $userDesk 'SteamProgGame.lnk') $steamGameExe
        New-TestLnk (Join-Path $userDesk 'ProgRootApp.lnk') $progRootAppExe
        New-TestLnk (Join-Path $userDesk 'ShippingApp.lnk') $shippingExe
        New-TestLnk (Join-Path $userDesk 'XXMI Launcher.lnk') $xxmiExe
        New-TestLnk (Join-Path $userDesk 'OtherXxmi.lnk') $xxmiExe
        New-TestLnk (Join-Path $userDesk 'Discord.lnk') $discordExe
        New-TestLnk (Join-Path $userDesk 'SameName.lnk') $goodExe
        New-TestLnk (Join-Path $userDesk 'NoOverwrite.lnk') $userWinExe

        [IO.File]::WriteAllText((Join-Path $userDesk 'Web.url'), "[InternetShortcut]`r`nURL=https://example.invalid`r`n")
        [IO.File]::WriteAllText((Join-Path $userDesk 'FileLink.url'), "[InternetShortcut]`r`nURL=file:///C:/Windows/notepad.exe`r`n")
        [IO.File]::WriteAllText((Join-Path $userDesk 'SteamUri.url'), "[InternetShortcut]`r`nURL=steam://rungameid/10`r`n")
        [IO.File]::WriteAllText((Join-Path $userDesk 'UplayUri.url'), "[InternetShortcut]`r`nURL=uplay://launch/1`r`n")
        [IO.File]::WriteAllText((Join-Path $userDesk 'EmptyUrl.url'), "[InternetShortcut]`r`nURL=`r`n")
        [IO.File]::WriteAllText((Join-Path $userDesk 'Settings.url'), "[InternetShortcut]`r`nURL=ms-settings:display`r`n")

        # Enable auto-import and pre-seed collision files in $destApps.
        [IO.Directory]::CreateDirectory($destApps) | Out-Null
        [IO.File]::WriteAllText((Join-Path $destApps 'SameName.url'), "[InternetShortcut]`r`nURL=ms-settings:about`r`n")
        $noOverwritePath = Join-Path $destApps 'NoOverwrite.lnk'
        $keepBytes = [Text.Encoding]::ASCII.GetBytes('DO-NOT-OVERWRITE')
        [IO.File]::WriteAllBytes($noOverwritePath, $keepBytes)
        $keepTime = [IO.File]::GetLastWriteTimeUtc($noOverwritePath)
        $goodOrigTime = [IO.File]::GetLastWriteTimeUtc((Join-Path $userDesk 'GoodApp.lnk'))

        [IO.File]::WriteAllText((Join-Path $configDir 'UserSettings.inc'), "[Variables]`r`nAppsAutoImport=1`r`n")
        $r = & $powershell -NoProfile -ExecutionPolicy Bypass -File $impScanner -IconCacheDir $iconRoot2 -UserDesktop $userDesk -PublicDesktop $pubDesk -Destination $destApps -LedgerPath $ledger -ConfigRoot $configDir -NoProbeRoots $progRoot
        Assert-Scan ($LASTEXITCODE -eq 0 -and ($r -join ' ').Contains('APPS:PUBLISHED')) ("Auto-import scan failed: " + ($r -join ' | '))

        # Source kept & mtime preserved.
        Assert-Scan ([IO.File]::Exists((Join-Path $userDesk 'GoodApp.lnk'))) 'Source shortcut was removed'
        Assert-Scan ([IO.File]::Exists((Join-Path $destApps 'GoodApp.lnk'))) 'Eligible .exe .lnk was not imported'
        Assert-Scan ([IO.File]::GetLastWriteTimeUtc((Join-Path $destApps 'GoodApp.lnk')) -eq $goodOrigTime) 'Imported copy did not preserve LastWriteTimeUtc'

        # User desktop wins over Public Desktop.
        $sharedSc = $ws.CreateShortcut((Join-Path $destApps 'SharedApp.lnk'))
        $sharedTarget = $sharedSc.TargetPath
        [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($sharedSc)
        Assert-Scan ($sharedTarget -ieq $userWinExe) "User desktop did not win over Public Desktop (got $sharedTarget)"

        # Allowed shortcuts.
        foreach ($want in @('Revo Uninstaller.lnk', 'Settings.url', 'Discord.lnk', 'ProgRootApp.lnk')) {
            Assert-Scan ([IO.File]::Exists((Join-Path $destApps $want))) "Expected shortcut was not imported: $want"
        }

        # Skipped shortcuts.
        foreach ($skip in @('App [64-bit].lnk', 'C# Dev.lnk', 'Uninstall X.lnk', 'MyUninstaller.lnk', 'DottedFolder.lnk', 'UncApp.lnk', 'ExcludedDrive.lnk', 'StandaloneGame.lnk', 'MarkerGame.lnk', 'SteamProgGame.lnk', 'ShippingApp.lnk', 'XXMI Launcher.lnk', 'OtherXxmi.lnk', 'Web.url', 'FileLink.url', 'SteamUri.url', 'UplayUri.url', 'EmptyUrl.url', 'SameName.lnk')) {
            Assert-Scan (-not [IO.File]::Exists((Join-Path $destApps $skip))) "Disallowed shortcut was imported: $skip"
        }

        # Existing destination never overwritten, no .tmp left behind.
        Assert-Scan (([IO.File]::ReadAllText($noOverwritePath)) -eq 'DO-NOT-OVERWRITE') 'Existing destination was overwritten'
        Assert-Scan ([IO.File]::GetLastWriteTimeUtc($noOverwritePath) -eq $keepTime) 'Existing destination timestamp changed'
        Assert-Scan (@(Get-ChildItem -LiteralPath $destApps -Filter '*.tmp').Count -eq 0) 'Leftover .tmp in destination'
        Assert-Scan (@(Get-ChildItem -LiteralPath ([IO.Path]::GetDirectoryName($ledger)) -Filter '*.tmp').Count -eq 0) 'Leftover .tmp next to ledger'

        # CSV metadata retained for copied Discord.lnk.
        $cat2 = [IO.File]::ReadAllText((Join-Path $impApps 'Catalog.inc'))
        Assert-Scan ($cat2.Contains('Label=Discord Chat') -and $cat2.Contains('Category=Communication') -and $cat2.Contains('Favorite=1')) 'Catalog.inc lost Shortcuts.csv metadata for copied Discord.lnk'

        # Deleting a copied shortcut and rescanning (with inverted ledger path casing) does not re-import it.
        [IO.File]::Delete((Join-Path $destApps 'GoodApp.lnk'))
        $ledgerText = [IO.File]::ReadAllText($ledger)
        $ledgerInverted = ($ledgerText -split "`r?`n" | ForEach-Object {
            if ($_ -like '*GoodApp.lnk*') {
                $parts = $_ -split '\|', 2
                $parts[0].ToUpperInvariant() + '|' + $parts[1]
            } else { $_ }
        }) -join "`r`n"
        [IO.File]::WriteAllText($ledger, $ledgerInverted, [Text.UTF8Encoding]::new($false))
        $r = & $powershell -NoProfile -ExecutionPolicy Bypass -File $impScanner -IconCacheDir $iconRoot2 -UserDesktop $userDesk -PublicDesktop $pubDesk -Destination $destApps -LedgerPath $ledger -ConfigRoot $configDir -NoProbeRoots $progRoot
        Assert-Scan ($LASTEXITCODE -eq 0) 'Rescan after deleting imported copy failed'
        Assert-Scan (-not [IO.File]::Exists((Join-Path $destApps 'GoodApp.lnk'))) 'Deleted copy was re-imported despite case-insensitive ledger entry'

        # Lazy destination creation + DesktopTidy=1 sets Hidden|System on newly created destination.
        $tidyDest = Join-Path $impRoot 'TidyDestApps'
        [IO.File]::WriteAllText((Join-Path $configDir 'UserSettings.inc'), "[Variables]`r`nAppsAutoImport=1`r`nDesktopTidy=1`r`n")
        $ledger2 = Join-Path $impRoot 'LocalCache\apps-import-2.txt'
        $r = & $powershell -NoProfile -ExecutionPolicy Bypass -File $impScanner -IconCacheDir $iconRoot2 -UserDesktop $userDesk -PublicDesktop $pubDesk -Destination $tidyDest -LedgerPath $ledger2 -ConfigRoot $configDir -NoProbeRoots $progRoot
        Assert-Scan ($LASTEXITCODE -eq 0 -and [IO.Directory]::Exists($tidyDest)) 'Tidy auto-import did not create destination'
        $tidyAttrs = [IO.File]::GetAttributes($tidyDest)
        Assert-Scan (($tidyAttrs -band [IO.FileAttributes]::Hidden) -and ($tidyAttrs -band [IO.FileAttributes]::System)) 'Newly created destination with DesktopTidy=1 missing Hidden|System'
    } finally {
        [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($ws)
    }

    Write-Output 'PASS: Hash-cached icons, no-op refresh skip, fallback icon, rollback, exclusive scan lock and auto-import rules'
} finally {
    $resolved = [IO.Path]::GetFullPath($scratch)
    $testRoot = [IO.Path]::GetFullPath($PSScriptRoot)
    if ([IO.Path]::GetDirectoryName($resolved) -eq $testRoot -and [IO.Path]::GetFileName($resolved) -like '.scratch-app-scan-*') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
