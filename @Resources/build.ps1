# Compile before stopping the daemon. A failed build leaves the installed helper intact.
param([switch]$RestartHelper, [switch]$SkipPlugin, [switch]$RestartRainmeter)
$ErrorActionPreference = 'Stop'
$here = [IO.Path]::GetFullPath($PSScriptRoot)
$helperPath = Join-Path $here 'SlateHUDHelper.exe'
$stagedPath = Join-Path $here ('SlateHUDHelper.' + [Guid]::NewGuid().ToString('N') + '.tmp')
$fw = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
$winmd = Join-Path $env:WINDIR 'System32\WinMetadata'
$restart = $false
$rmStopped = $false
$rmExePath = $null

function Sync-RainmeterPlugin([string]$srcDll, [string]$pluginsDir) {
    [void][IO.Directory]::CreateDirectory($pluginsDir)
    Get-ChildItem -LiteralPath $pluginsDir -Filter 'SlateHUD.dll.*.old' -File -ErrorAction SilentlyContinue | ForEach-Object {
        try { Remove-Item -LiteralPath $_.FullName -Force -ErrorAction Stop } catch {}
    }
    $dstDll = Join-Path $pluginsDir 'SlateHUD.dll'
    if ([IO.File]::Exists($dstDll)) {
        $srcInfo = Get-Item -LiteralPath $srcDll
        $dstInfo = Get-Item -LiteralPath $dstDll
        if ($srcInfo.Length -eq $dstInfo.Length) {
            $srcHash = (Get-FileHash -LiteralPath $srcDll -Algorithm SHA256).Hash
            $dstHash = (Get-FileHash -LiteralPath $dstDll -Algorithm SHA256).Hash
            if ($srcHash -eq $dstHash) { return 'unchanged' }
        }
    }
    $staged = Join-Path $pluginsDir ('SlateHUD.dll.' + [Guid]::NewGuid().ToString('N') + '.tmp')
    try {
        Copy-Item -LiteralPath $srcDll -Destination $staged -Force -ErrorAction Stop
        try {
            if ([IO.File]::Exists($dstDll)) {
                [IO.File]::Replace($staged, $dstDll, [NullString]::Value)
            } else {
                [IO.File]::Move($staged, $dstDll)
            }
            return 'synced'
        } catch {
            if ([IO.File]::Exists($dstDll)) {
                $stale = Join-Path $pluginsDir ('SlateHUD.dll.' + [Guid]::NewGuid().ToString('N') + '.old')
                [IO.File]::Move($dstDll, $stale)
                try {
                    [IO.File]::Move($staged, $dstDll)
                } catch {
                    try { [IO.File]::Move($stale, $dstDll) } catch {}
                    throw
                }
                try { Remove-Item -LiteralPath $stale -Force -ErrorAction Stop } catch {}
                return 'staged'
            }
            throw
        }
    } finally {
        if ([IO.File]::Exists($staged)) { Remove-Item -LiteralPath $staged -Force -ErrorAction SilentlyContinue }
    }
}
try {
    & "$fw\csc.exe" /nologo /target:exe /platform:anycpu /optimize+ `
        "/out:$stagedPath" "/r:$fw\System.Runtime.WindowsRuntime.dll" "/r:$fw\System.Runtime.dll" `
        "/r:$fw\System.Runtime.InteropServices.WindowsRuntime.dll" `
        "/r:$fw\System.Management.dll" `
        "/r:$fw\System.Drawing.dll" `
        "/r:$fw\System.Web.Extensions.dll" `
        "/r:$winmd\Windows.Foundation.winmd" "/r:$winmd\Windows.Media.winmd" "/r:$winmd\Windows.Storage.winmd" `
        (Join-Path $here 'SlateHUDHelper.cs') (Join-Path $here 'MediaHelper.cs') `
        (Join-Path $here 'ArtworkHelper.cs') (Join-Path $here 'TelemetryHelper.cs') `
        (Join-Path $here 'DisplayProbe.cs')
    if ($LASTEXITCODE -ne 0) { throw 'Helper compilation failed; previous binary retained.' }
    if ($RestartHelper) {
        $owned = @(Get-Process -Name SlateHUDHelper -ErrorAction SilentlyContinue | Where-Object {
            $_.Path -and $_.Path.Equals($helperPath, [StringComparison]::OrdinalIgnoreCase)
        })
        foreach ($process in $owned) {
            Stop-Process -Id $process.Id -Force
            $process.WaitForExit()
            $restart = $true
        }
    }
    if ([IO.File]::Exists($helperPath)) {
        [IO.File]::Replace($stagedPath, $helperPath, [NullString]::Value)
    } else {
        [IO.File]::Move($stagedPath, $helperPath)
    }
    Write-Output "Built $helperPath"
}
finally {
    if ([IO.Path]::GetDirectoryName($stagedPath).Equals($here, [StringComparison]::OrdinalIgnoreCase) -and
        (Test-Path -LiteralPath $stagedPath -PathType Leaf)) { Remove-Item -LiteralPath $stagedPath -Force }
    Get-ChildItem -LiteralPath $here -Filter 'SlateHUDHelper.exe~RF*.TMP' -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
}

# Build native x64 Rainmeter plugin (SlateHUD.dll) when Visual Studio C++ tools are present.
$pluginSrc = Join-Path $here 'Plugin\SlateHUD.cpp'
if ($SkipPlugin) {
    Write-Output 'Skipped native SlateHUD.dll build (-SkipPlugin).'
} elseif (Test-Path -LiteralPath $pluginSrc -PathType Leaf) {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    $vsPath = ''
    if (Test-Path -LiteralPath $vswhere -PathType Leaf) {
        $vsPath = (& $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath | Select-Object -First 1)
    }
    $vcvars = if ($vsPath) { Join-Path $vsPath 'VC\Auxiliary\Build\vcvars64.bat' } else { '' }
    if (-not $vcvars -or -not (Test-Path -LiteralPath $vcvars -PathType Leaf)) {
        throw 'MSVC x64 Build Tools (vcvars64.bat) not found; cannot build SlateHUD.dll (pass -SkipPlugin to build only SlateHUDHelper.exe).'
    }

    $pluginsDir = Join-Path $here 'Plugins'
    [void][IO.Directory]::CreateDirectory($pluginsDir)
    $dllPath = Join-Path $pluginsDir 'SlateHUD.dll'
    $stagedDll = Join-Path $pluginsDir ('SlateHUD.' + [Guid]::NewGuid().ToString('N') + '.tmp')
    $buildTmp = Join-Path $here ('.tmp-plugin-' + [Guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($buildTmp)
    try {
        $cmdScript = Join-Path $buildTmp 'build.cmd'
        $objPath = Join-Path $buildTmp 'SlateHUD.obj'
        $impPath = Join-Path $buildTmp 'SlateHUD.lib'
        $cmdBody = @(
            '@echo off',
            "call `"$vcvars`" >nul || exit /b 1",
            "cl.exe /nologo /LD /O2 /EHsc /MT /std:c++17 /DUNICODE /D_UNICODE `"/Fo$objPath`" `"/Fe$stagedDll`" `"$pluginSrc`" /link user32.lib advapi32.lib `"/IMPLIB:$impPath`""
        ) -join "`r`n"
        [IO.File]::WriteAllText($cmdScript, $cmdBody, [Text.Encoding]::ASCII)
        & $env:ComSpec /d /c $cmdScript
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $stagedDll -PathType Leaf)) {
            throw 'Native SlateHUD.dll compilation failed; previous binary retained.'
        }
        if ([IO.File]::Exists($dllPath)) {
            [IO.File]::Replace($stagedDll, $dllPath, [NullString]::Value)
        } else {
            [IO.File]::Move($stagedDll, $dllPath)
        }
        Write-Output "Built $dllPath"

        $runningRm = @(Get-Process -Name Rainmeter -ErrorAction SilentlyContinue)
        foreach ($proc in $runningRm) {
            if (-not $rmExePath -and $proc.Path) { $rmExePath = $proc.Path }
        }
        if ($RestartRainmeter -and $runningRm.Count -gt 0) {
            if ($rmExePath) {
                try { & $rmExePath '!Quit' } catch {}
            }
            $deadline = [DateTime]::UtcNow.AddSeconds(5)
            while ([DateTime]::UtcNow -lt $deadline) {
                $still = @(Get-Process -Name Rainmeter -ErrorAction SilentlyContinue)
                if ($still.Count -eq 0) { break }
                Start-Sleep -Milliseconds 150
            }
            foreach ($proc in @(Get-Process -Name Rainmeter -ErrorAction SilentlyContinue)) {
                try {
                    Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
                    $proc.WaitForExit()
                } catch {}
            }
            $rmStopped = $true
        }

        $rmPluginsDir = $null
        if ($env:APPDATA) {
            $rmUserDir = Join-Path $env:APPDATA 'Rainmeter'
            if (Test-Path -LiteralPath $rmUserDir -PathType Container) {
                $rmPluginsDir = Join-Path $rmUserDir 'Plugins'
            }
        }
        if (-not $rmPluginsDir -and $rmExePath) {
            $rmPluginsDir = Join-Path (Split-Path -Parent $rmExePath) 'Plugins'
        }
        if ($rmPluginsDir) {
            $rmDllPath = Join-Path $rmPluginsDir 'SlateHUD.dll'
            try {
                $syncStatus = Sync-RainmeterPlugin $dllPath $rmPluginsDir
                if ($syncStatus -eq 'synced') {
                    Write-Output "Synced $rmDllPath"
                } elseif ($syncStatus -eq 'unchanged') {
                    Write-Output "Plugin already up to date: $rmDllPath"
                } elseif ($syncStatus -eq 'staged') {
                    Write-Warning "Staged $rmDllPath (previous DLL moved aside while loaded by Rainmeter; restart Rainmeter or re-run with -RestartRainmeter to activate immediately)."
                }
            } catch {
                Write-Warning ("Could not sync Rainmeter plugin {0}: {1}" -f $rmDllPath, $_.Exception.Message)
            }
        }
    }
    finally {
        if (Test-Path -LiteralPath $stagedDll -PathType Leaf) { Remove-Item -LiteralPath $stagedDll -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $buildTmp -PathType Container) { Remove-Item -LiteralPath $buildTmp -Recurse -Force -ErrorAction SilentlyContinue }
        Get-ChildItem -LiteralPath $pluginsDir -Filter 'SlateHUD.dll~RF*.TMP' -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    }
}

if ($rmStopped -and $rmExePath) {
    Start-Process -FilePath $rmExePath
    Write-Output "Restarted Rainmeter: $rmExePath"
}
if ($restart) { Start-Process -FilePath $helperPath -ArgumentList 'ensure' -WindowStyle Hidden }
