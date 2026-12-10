param(
    [string]$GameId = '',
    [string]$RootDirectory = '',
    [switch]$LibraryOnly
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'GameDiscovery.ps1')

function Resolve-GameEntry([string]$rootDir, [string]$gameId) {
    if (-not $gameId) { return $null }
    $cachePath = Join-Path $rootDir '@Resources\Cache\game_library.json'
    if (Test-Path -LiteralPath $cachePath -PathType Leaf) {
        try {
            $snapshot = Get-Content -LiteralPath $cachePath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            if ($snapshot -and $snapshot.Games) {
                foreach ($g in @($snapshot.Games)) {
                    if ($g.Id -eq $gameId) { return $g }
                }
            }
        } catch { }
    }
    $listPath = Join-Path $rootDir 'Games\GameList.inc'
    if (Test-Path -LiteralPath $listPath -PathType Leaf) {
        foreach ($g in @(Read-GeneratedGames $listPath '')) {
            if ($g.Id -eq $gameId) { return $g }
        }
    }
    return $null
}

function Get-OverrideMatchKey($game) {
    if ($game.Source -like 'standalone:*' -and $game.Folder) {
        $name = [IO.Path]::GetFileName($game.Folder.TrimEnd('\', '/'))
        if ($name) { return $name }
    }
    return [string]$game.Title
}

function Format-OverrideTargetPath([string]$selectedPath, [string]$gameFolder) {
    $fullTarget = [IO.Path]::GetFullPath($selectedPath)
    if ($gameFolder) {
        try {
            $fullFolder = [IO.Path]::GetFullPath($gameFolder).TrimEnd('\', '/')
            if ($fullFolder) {
                $prefix = $fullFolder + '\'
                if ($fullTarget.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
                    return $fullTarget.Substring($prefix.Length)
                }
            }
        } catch { }
    }
    return $fullTarget
}

function Get-DefaultOverridesHeader {
    return @(
        '# ==============================================================================',
        '# Game Hub Overrides (Optional)',
        '# ==============================================================================',
        '# One rule per line (lines starting with # are ignored):',
        '#   MatchFolderOrTitle | DisplayTitle | Category | CustomExeOrURI | Arguments | WorkingDirectory',
        '#',
        '# Categories: RPG, ACTION, STRATEGY, OTHER, HIDE',
        '# Leave any field blank to keep the auto-detected value.',
        '# Arguments and WorkingDirectory are optional; existing four-field rules still work.',
        '# Relative executable and working-directory paths resolve against the game folder.',
        '# The executable''s directory is used when WorkingDirectory is blank.',
        '# Example: My Game | My Game | ACTION | launcher.exe | --profile "Player One" | .',
        '# =============================================================================='
    )
}

function Set-GameOverrideTarget([string]$overridesPath, [string]$matchKey, [string]$targetPath) {
    $match = if ($null -eq $matchKey) { '' } else { $matchKey.Trim() }
    $target = if ($null -eq $targetPath) { '' } else { $targetPath.Trim() }
    if (-not $match) { throw 'Override match key cannot be empty.' }
    if (-not $target) { throw 'Launch target path cannot be empty.' }
    if ($match -match '[\|\r\n]' -or $target -match '[\|\r\n]') {
        throw 'Override values cannot contain "|" or line breaks.'
    }

    $lines = [Collections.Generic.List[string]]::new()
    if (Test-Path -LiteralPath $overridesPath -PathType Leaf) {
        foreach ($line in @(Get-Content -LiteralPath $overridesPath -Encoding UTF8 -ErrorAction Stop)) {
            $lines.Add($line)
        }
    } else {
        $parent = Split-Path -Parent $overridesPath
        if ($parent) { [void][IO.Directory]::CreateDirectory($parent) }
        foreach ($headerLine in (Get-DefaultOverridesHeader)) { $lines.Add($headerLine) }
    }

    $updated = $false
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $trimmed = $lines[$i].Trim()
        if (-not $trimmed -or $trimmed.StartsWith('#')) { continue }
        $parts = $lines[$i] -split '\|'
        if ($parts.Count -gt 6) { continue }
        $fields = @('', '', '', '', '', '')
        for ($j = 0; $j -lt $parts.Count; $j++) { $fields[$j] = $parts[$j].Trim() }
        if ($fields[0].Equals($match, [StringComparison]::OrdinalIgnoreCase)) {
            $fields[3] = $target
            if ($fields[4] -or $fields[5]) {
                $lines[$i] = ($fields[0..5] -join ' | ')
            } else {
                $lines[$i] = ($fields[0..3] -join ' | ')
            }
            $updated = $true
            break
        }
    }

    if (-not $updated) {
        $lines.Add("$match | | | $target")
    }

    $text = ($lines.ToArray() -join "`r`n") + "`r`n"
    Write-AtomicText $overridesPath $text
    [void]@(Read-GameOverrides $overridesPath)
}

if (-not $LibraryOnly) {
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
    try {
        if (-not $RootDirectory) { $RootDirectory = Split-Path -Parent $PSScriptRoot }
        $game = Resolve-GameEntry $RootDirectory $GameId
        if (-not $game) {
            Write-Output 'GAMEHUB:FAILED Game not found in catalog. Scan first.'
            exit 1
        }

        Add-Type -AssemblyName System.Windows.Forms
        $owner = New-Object System.Windows.Forms.Form
        $dialog = New-Object System.Windows.Forms.OpenFileDialog
        try {
            $owner.TopMost = $true
            $owner.ShowInTaskbar = $false
            $owner.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
            $owner.Location = New-Object System.Drawing.Point(-32000, -32000)
            $owner.Size = New-Object System.Drawing.Size(1, 1)

            $dialog.Title = "Select launch target for $($game.Title)"
            $dialog.Filter = 'Executables & Scripts (*.exe;*.bat;*.cmd;*.lnk)|*.exe;*.bat;*.cmd;*.lnk|All Files (*.*)|*.*'
            $dialog.DereferenceLinks = $false
            $dialog.CheckFileExists = $true

            $initialDir = 'C:\'
            if ($game.Folder -and (Test-Path -LiteralPath $game.Folder -PathType Container)) {
                $initialDir = $game.Folder
            } elseif ($game.Path -and -not (Test-GameUri $game.Path)) {
                $parentDir = Split-Path -Parent $game.Path
                if ($parentDir -and (Test-Path -LiteralPath $parentDir -PathType Container)) {
                    $initialDir = $parentDir
                }
            }
            $dialog.InitialDirectory = $initialDir

            if ($dialog.ShowDialog($owner) -ne [System.Windows.Forms.DialogResult]::OK) {
                Write-Output 'GAMEHUB:CANCELLED'
                exit 0
            }

            $matchKey = Get-OverrideMatchKey $game
            $targetPath = Format-OverrideTargetPath $dialog.FileName $game.Folder
            $overridesPath = Join-Path $RootDirectory 'Games\Overrides.txt'
            Set-GameOverrideTarget $overridesPath $matchKey $targetPath
            Write-Output 'GAMEHUB:TARGET_SAVED'
            exit 0
        } finally {
            $dialog.Dispose()
            $owner.Dispose()
        }
    } catch {
        Write-Output ('GAMEHUB:FAILED ' + $_.Exception.Message)
        exit 1
    }
}
