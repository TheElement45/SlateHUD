# Theme and Accent Regression Test
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

function Assert-True($cond, [string]$msg) {
    if (-not $cond) { throw "FAIL: $msg" }
}

$themes = @('Default', 'Cyberpunk', 'NordFrost', 'TokyoNight', 'Monochrome', 'WindowsAccent', 'CatppuccinMocha', 'GruvboxDark', 'Daylight')
$requiredKeys = @('ThemeName', 'ColorAccent', 'CardFill', 'CardStroke', 'BarBack', 'VisualizerGradient',
    'ColorHistory2', 'ColorDivider', 'ColorPill', 'ColorSwitchFill', 'ColorInputFill', 'ColorCoverFill', 'ColorCoverNote', 'ColorCheckboxEmpty')

foreach ($theme in $themes) {
    $file = Join-Path $root "@Resources\Themes\$theme.inc"
    Assert-True (Test-Path $file) "Theme file missing: $file"
    $text = [IO.File]::ReadAllText($file)
    Assert-True ($text -match '\[Variables\]') "Theme $theme missing [Variables] section"
    foreach ($key in $requiredKeys) {
        Assert-True ($text -match "(?m)^$key=") "Theme $theme missing key $key"
    }
}
$monoText = [IO.File]::ReadAllText((Join-Path $root "@Resources\Themes\Monochrome.inc"))
Assert-True ($monoText -match '(?m)^ColorAccent=([^\r\n]+)' -and ($monoAccent = $Matches[1].Trim()) -ne '' -and
    $monoText -match '(?m)^ColorPrimary=([^\r\n]+)' -and $Matches[1].Trim() -ne $monoAccent) "Monochrome.inc must keep ColorAccent distinct from ColorPrimary"
function Get-HueDeg([string]$rgba) {
    $parts = $rgba.Split(',') | ForEach-Object { [double]$_.Trim() }
    $r = $parts[0] / 255.0; $g = $parts[1] / 255.0; $b = $parts[2] / 255.0
    $max = [Math]::Max($r, [Math]::Max($g, $b)); $min = [Math]::Min($r, [Math]::Min($g, $b))
    $d = $max - $min
    if ($d -lt 1e-9) { return 0.0 }
    if ($max -eq $r) { $h = ($g - $b) / $d + $(if ($g -lt $b) { 6.0 } else { 0.0 }) }
    elseif ($max -eq $g) { $h = ($b - $r) / $d + 2.0 }
    else { $h = ($r - $g) / $d + 4.0 }
    return $h * 60.0
}
function Get-HueGap([double]$h1, [double]$h2) {
    $d = [Math]::Abs($h1 - $h2) % 360.0
    if ($d -gt 180.0) { return 360.0 - $d }
    return $d
}
$defaultText = [IO.File]::ReadAllText((Join-Path $root "@Resources\Themes\Default.inc"))
Assert-True ($defaultText -match '(?m)^ColorWarn=([^\r\n]+)' -and ($defWarn = $Matches[1].Trim()) -ne '' -and
    $defaultText -match '(?m)^ColorCrit=([^\r\n]+)' -and ($defCrit = $Matches[1].Trim()) -ne '' -and
    (Get-HueGap (Get-HueDeg $defWarn) (Get-HueDeg $defCrit)) -ge 30.0) "Default.inc ColorWarn and ColorCrit must stay at least 30 degrees apart"
$nordText = [IO.File]::ReadAllText((Join-Path $root "@Resources\Themes\NordFrost.inc"))
Assert-True ($nordText -match '(?m)^ColorWarn=([^\r\n]+)' -and ($nordWarn = $Matches[1].Trim()) -ne '' -and
    $nordText -match '(?m)^ColorHistory2=([^\r\n]+)' -and ($nordHist = $Matches[1].Trim()) -ne '' -and
    ($nordWarn.Split(',')[0..2] -join ',') -ne ($nordHist.Split(',')[0..2] -join ',')) "NordFrost.inc must keep ColorHistory2 distinct from ColorWarn"
$winThemeText = [IO.File]::ReadAllText((Join-Path $root "@Resources\Themes\WindowsAccent.inc"))
foreach ($winKey in @('WindowsAccentWarn=', 'WindowsAccentCrit=', 'ColorWarn=#WindowsAccentWarn#', 'ColorCrit=#WindowsAccentCrit#')) {
    Assert-True ($winThemeText -match ("(?m)^" + [regex]::Escape($winKey))) "WindowsAccent.inc missing $winKey"
}
Assert-True ($winThemeText -notmatch '(?m)^WindowsAccentHistory2=135,160,245,235\r?$') "WindowsAccent.inc retains stale blue-on-blue fallback WindowsAccentHistory2"
$daylightText = [IO.File]::ReadAllText((Join-Path $root "@Resources\Themes\Daylight.inc"))
Assert-True ($daylightText -match '(?m)^ColorTextShadow=255,255,255,0\r?$' -and $daylightText -match '(?m)^ColorTitleShadow=255,255,255,0\r?$') "Daylight.inc must clear dark text shadows"
Assert-True ($daylightText -match '(?m)^ColorPrimary=(\d+),(\d+),(\d+),\d+\r?$' -and ([int]$Matches[1] + [int]$Matches[2] + [int]$Matches[3]) -lt 200) "Daylight.inc must use dark primary ink"
Write-Output "PASS: All 9 themes defined with required palette keys and semantic separation"

# Test Variables.inc theme inclusion and default visual settings
$varFile = Join-Path $root "@Resources\Variables.inc"
$varText = [IO.File]::ReadAllText($varFile)
Assert-True ($varText -match 'CurrentTheme=') "Variables.inc missing CurrentTheme"
Assert-True ($varText -match '@IncludeTheme=#@#Themes\\#CurrentTheme#\.inc') "Variables.inc missing @IncludeTheme"
Assert-True ($varText -match '@IncludeUserSettings=#@#UserSettings\.inc') "Variables.inc missing @IncludeUserSettings"
$idxUser = $varText.IndexOf('@IncludeUserSettings=#@#UserSettings.inc')
foreach ($preUserKey in @('DesktopTidy=0', 'AppsAutoImport=0')) {
    $m = [regex]::Match($varText, "(?m)^" + [regex]::Escape($preUserKey) + "\r?$")
    Assert-True ($idxUser -ge 0 -and $m.Success -and $m.Index -lt $idxUser) "Variables.inc must define $preUserKey before @IncludeUserSettings"
}
foreach ($derivedKey in @('ActiveFrameW=', 'ActiveFrameH=', 'CardPadX=', 'CardPadY=', 'CardShiftX=', 'CardShiftY=', 'ActiveIconRailW=', 'LayoutRowWidth=', 'UiScale=', 'CardFill=', 'ColorCoverFill=', '@IncludeTheme=', '@IncludeThemeOverrides=', '@IncludeBlur=')) {
    $m = [regex]::Match($varText, "(?m)^" + [regex]::Escape($derivedKey))
    Assert-True ($idxUser -ge 0 -and $m.Success -and $m.Index -gt $idxUser) "Variables.inc must include UserSettings.inc before $derivedKey"
}
Assert-True ($varText.IndexOf('@IncludeThemeOverrides=') -gt $varText.IndexOf('@IncludeTheme=') -and
    $varText.IndexOf('@IncludeBlur=') -gt $varText.IndexOf('@IncludeThemeOverrides=')) "Variables.inc must place @IncludeThemeOverrides between @IncludeTheme and @IncludeBlur"
Assert-True ($varText -match '(?m)^ActiveIconRailW=\(#DesktopTidy#=1 \? 0 : #IconRailW#\)\r?$' -and $varText -match '(?m)^LayoutRowWidth=.*#ActiveIconRailW#') "Variables.inc must derive LayoutRowWidth from ActiveIconRailW"
Assert-True ($varText -match '(?m)^UiScale=.*#LayoutRowWidth#' -and $varText -notmatch '(?m)^UiScale=.*\b1514\b') "Variables.inc UiScale must derive from #LayoutRowWidth# instead of hardcoded 1514"
Assert-True ($varText -notmatch '(?im)^[^;\r\n]*C:\\Users\\') "Variables.inc still contains user-specific C:\Users path"
Assert-True ($varText -notmatch '(?im)^GamesFolder=D:\\Games\r?$') "Variables.inc still hardcodes author GamesFolder=D:\Games"
Assert-True ($varText -notmatch '(?im)^GamesExcludedDrives=G:\r?$') "Variables.inc still hardcodes author GamesExcludedDrives=G:"
Assert-True ($varText -notmatch '(?im)^XXMILauncher=D:\\Application\\') "Variables.inc still hardcodes author XXMILauncher path"
Assert-True ($varText -match '(?m)^AcrylicBlur=(Acrylic|Blur|None)\r?$') "Variables.inc AcrylicBlur must be literal Acrylic, Blur, or None"
Assert-True ($varText -match '(?m)^BlurFile=([^\r\n]*)\r?$') "Variables.inc missing BlurFile"
$blurValue = $Matches[1].Trim()
Assert-True ($blurValue -eq '' -or $blurValue -eq '#@#Blur.inc') "Variables.inc BlurFile must be empty or #@#Blur.inc (got: $blurValue)"
Assert-True ($blurValue -notmatch '[\(\)]' -and $blurValue -notmatch '^[A-Za-z]:\\') "Variables.inc BlurFile must be unexpanded or empty (got: $blurValue)"
Assert-True ($varText -match '(?m)^CardOpacity=(\d+)\r?$') "Variables.inc CardOpacity invalid"
$cardOpacity = [int]$Matches[1]
Assert-True ($cardOpacity -ge 0 -and $cardOpacity -le 255) "Variables.inc CardOpacity out of 0..255 range: $cardOpacity"
foreach ($expectedLine in @(
    'CurrentTheme=Default',
    'disk1=C:',
    'disk2=D:',
    'disk3=E:',
    'NetPingEnabled=0',
    'NetPingHost=1.1.1.1',
    'NetPingCustomHost=',
    'NetCustomDns=',
    'BlurPlugin=FrostBehind',
    'BlurCorner=Round',
    'BlurTightFrame=0',
    'UiAnimations=0',
    'UiAnimationsBatterySaver=1',
    'SysSensorProvider=auto',
    'SysLhmEnabled=0',
    'SysGpuBatterySaver=1',
    'LhmSource=auto',
    'LhmEndpoint=http://127.0.0.1:8085/data.json',
    'GamesFolder=C:\Games',
    'GamesExcludedDrives=',
    'XXMILauncher=',
    'StatCardW=222',
    'StatCardH=168',
    'BatteryCardH=126',
    'WideCardW=320',
    'MediaCardH=140',
    'VisualizerCardH=44',
    'CardFrameW=16',
    'CardFrameH=24',
    'CardGap=8',
    'IconRailW=80',
    'GameMaxCardH=540',
    'GameFavoriteLimit=8',
    'AppMaxCardH=540',
    'MediaCoverAccent=0',
    'MediaCompactIdle=0',
    'MediaCompactCardH=76',
    'DiskDisplayMode=both',
    'DiskBinaryUnits=1',
    'DiskLogScale=1',
    'DailyResetHour=4',
    'LayoutMoveOnMaximized=0',
    'ColorTextShadow=0,0,0,80',
    'ColorTitleShadow=0,0,0,90',
    'AlertSymbols=0',
    'ColorHistory2=130,170,255,235',
    'ColorDivider=255,235,180,24',
    'ColorPill=255,245,220,12',
    'ColorSwitchFill=255,240,200,16',
    'ColorInputFill=24,22,19'
)) {
    Assert-True ($varText -match ("(?m)^" + [regex]::Escape($expectedLine) + "\r?$")) "Variables.inc missing expected default/geometry key: $expectedLine"
}
Write-Output "PASS: Variables.inc correctly wires CurrentTheme, UserSettings.inc overlay, portable defaults, layout metrics, AcrylicBlur, BlurFile, and CardOpacity"

# Test WindowsAccent.inc format (generate if absent on clean checkout)
$accentFile = Join-Path $root "@Resources\Cache\WindowsAccent.inc"
if (-not (Test-Path $accentFile)) {
    $helperExe = Join-Path $root "@Resources\SlateHUDHelper.exe"
    Assert-True (Test-Path $helperExe) "SlateHUDHelper.exe missing for WindowsAccent.inc generation (run @Resources\build.ps1 first)"
    & $helperExe ensure | Out-Null
}
Assert-True (Test-Path $accentFile) "Cache\WindowsAccent.inc missing"
$accentText = [IO.File]::ReadAllText($accentFile)
Assert-True ($accentText -match 'WindowsAccentColor=\d+,\d+,\d+,255') "WindowsAccentColor format invalid"
Assert-True ($accentText -match 'WindowsAccentGradient=270 \|') "WindowsAccentGradient format invalid"
foreach ($accKey in @('WindowsAccentR=', 'WindowsAccentG=', 'WindowsAccentB=', 'WindowsAccentWarn=', 'WindowsAccentCrit=', 'WindowsAccentStroke=', 'WindowsAccentBarBack=', 'WindowsAccentCardFill=', 'WindowsAccentHistory2=')) {
    Assert-True ($accentText -match "(?m)^$accKey") "Cache\WindowsAccent.inc missing key $accKey"
}
Assert-True ($accentText -match '(?m)^WindowsAccentBarBack=\d+,\d+,\d+,48\r?$') "Cache\WindowsAccent.inc BarBack alpha must be 48"
Write-Output "PASS: WindowsAccent.inc generated and correctly formatted"

# Test Context.inc and skin-specific context slot boundaries
$ctxFile = Join-Path $root "@Resources\Context.inc"
$ctxText = [IO.File]::ReadAllText($ctxFile)
Assert-True ($ctxText -match 'Theme: Cyberpunk') "Context.inc missing Cyberpunk option"
Assert-True ($ctxText -match 'Theme: Nord Frost') "Context.inc missing Nord Frost option"
Assert-True ($ctxText -match 'Theme: Tokyo Night') "Context.inc missing Tokyo Night option"
Assert-True ($ctxText -match 'Theme: Monochrome Stealth') "Context.inc missing Monochrome option"
Assert-True ($ctxText -match 'Theme: Windows Accent Sync') "Context.inc missing Windows Accent option"
$blurFile = Join-Path $root "@Resources\Blur.inc"
$blurText = [IO.File]::ReadAllText($blurFile)
Assert-True ($blurText -match '\[MeasureBlur\]' -and $blurText -match '(?m)^Plugin=#BlurPlugin#\r?$' -and
    $blurText -match '(?m)^Type=#AcrylicBlur#\r?$' -and $blurText -match '(?m)^Corner=#BlurCorner#\r?$') "Blur.inc must define [MeasureBlur] with #BlurPlugin#, #AcrylicBlur#, and #BlurCorner#"
$hwinfoFile = Join-Path $root "@Resources\HWiNFO.inc"
Assert-True (-not (Test-Path $hwinfoFile)) "Retired HWiNFO.inc must be removed"
$sysIniText = [IO.File]::ReadAllText((Join-Path $root "System\System.ini"))
Assert-True ($sysIniText -notmatch '@IncludeHWiNFO') "System.ini must not reference @IncludeHWiNFO"
Assert-True ($sysIniText -match 'Toggle external sensors' -and $sysIniText -match 'Sensor priority:') "System.ini missing external sensor context menu actions"
Assert-True ($varText -notmatch '@IncludeHWiNFO|HWiNFOFile') "Variables.inc must not retain retired HWiNFO include keys"

Assert-True ($ctxText -match 'Blur: DWM Acrylic' -and $ctxText -match 'BlurTightFrame 1') "Context.inc missing explicit Acrylic + tight-frame preset"
Assert-True ($ctxText -match 'Blur: Off' -and $ctxText -match 'BlurTightFrame 0') "Context.inc missing explicit Blur Off preset"
Assert-True ($ctxText -notmatch 'Blur: Toggle DWM Acrylic') "Context.inc still has broken formula toggle"
Assert-True ($ctxText -match 'ContextTitle18=Blur: Off') "Context.inc suite menu must end at slot 18"
Assert-True ($ctxText -match '#@#UserSettings\.inc' -and $ctxText -notmatch '#@#Variables\.inc') "Context.inc must write overrides to UserSettings.inc, not Variables.inc"

$ctxMenuLua = [IO.File]::ReadAllText((Join-Path $root "@Resources\ContextMenu.lua"))
Assert-True ($ctxMenuLua -match "Blur: DWM Acrylic" -and $ctxMenuLua -match "Blur: Off" -and $ctxMenuLua -match "BlurTightFrame 1" -and $ctxMenuLua -match "BlurTightFrame 0") "ContextMenu.lua out of sync with Context.inc"
Assert-True ($ctxMenuLua -match '#@#UserSettings\.inc' -and $ctxMenuLua -notmatch '#@#Variables\.inc') "ContextMenu.lua must write overrides to UserSettings.inc, not Variables.inc"

foreach ($ctxMatch in [regex]::Matches($ctxText, '(?m)^ContextTitle(\d*)=([^\r\n]*)')) {
    $titleVal = $ctxMatch.Groups[2].Value
    if ($titleVal -ne '---') {
        Assert-True (($titleVal.Length + 2) -le 30) "Context.inc title exceeds Rainmeter 30-char limit with '* ' prefix: $titleVal"
    }
}
foreach ($skinRel in @("NowPlaying.ini", "System\System.ini", "Network\Network.ini", "Disks\Disks.ini")) {
    $skinText = [IO.File]::ReadAllText((Join-Path $root $skinRel))
    foreach ($m in [regex]::Matches($skinText, '(?m)^ContextTitle(\d*)=([^\r\n]*)')) {
        $slot = if ($m.Groups[1].Value -eq '') { 1 } else { [int]$m.Groups[1].Value }
        $titleVal = $m.Groups[2].Value
        Assert-True ($slot -ge 19 -and $slot -le 25) "$skinRel ContextTitle$slot collides with Context.inc (1..18) or exceeds Rainmeter 25-slot limit"
        Assert-True ($titleVal.Length -le 30) "$skinRel ContextTitle$slot exceeds Rainmeter 30-char limit: $titleVal"
    }
}
foreach ($statRel in @("Disks\Disks.ini", "Network\Network.ini", "System\System.ini", "Battery\Battery.ini")) {
    $statText = [IO.File]::ReadAllText((Join-Path $root $statRel))
    $barMatches = [regex]::Matches($statText, '(?ms)^\[[^\]]+\][^\[]*?^Meter=Bar\r?$[^\[]*')
    Assert-True ($barMatches.Count -gt 0) "$statRel missing Bar meters"
    foreach ($bm in $barMatches) {
        $body = $bm.Value
        Assert-True ($body -match '(?m)^W=\(186\*#UiScale#\)\r?$') "$statRel bar meter must use W=(186*#UiScale#)"
        Assert-True ($body -match '(?m)^H=\(2\*#UiScale#\)\r?$') "$statRel bar meter must use H=(2*#UiScale#)"
    }
}
foreach ($divRel in @("Disks\Disks.ini", "Network\Network.ini", "System\System.ini")) {
    $divText = [IO.File]::ReadAllText((Join-Path $root $divRel))
    Assert-True ($divText -match '\(\(26\+#CardShiftX#\)\*#UiScale#\),[^|]*\(\(212\+#CardShiftX#\)\*#UiScale#\)') "$divRel divider line must span 26..212"
}
$allSkinInis = @(
    "NowPlaying.ini",
    "Apps\Apps.ini",
    "Games\Games.ini",
    "Notes\Notes.ini",
    "System\System.ini",
    "Network\Network.ini",
    "Disks\Disks.ini",
    "Battery\Battery.ini",
    "Visualizer\Visualizer.ini",
    "Visualizer\Idle.ini",
    "Visualizer\Suspended.ini"
)
foreach ($skinRel in $allSkinInis) {
    $skinPath = Join-Path $root $skinRel
    Assert-True (Test-Path $skinPath) "Missing skin ini: $skinRel"
    $skinText = [IO.File]::ReadAllText($skinPath)
    Assert-True ($skinText -match '(?m)^License=MIT\r?$') "$skinRel missing License=MIT in [Metadata]"
}
$economyText = [IO.File]::ReadAllText((Join-Path $root "Visualizer\Economy.ini"))
Assert-True ($economyText -match '(?m)^@Include=Visualizer\.ini\r?$') "Visualizer\Economy.ini must inherit Visualizer.ini metadata"
$nowPlayingText = [IO.File]::ReadAllText((Join-Path $root "NowPlaying.ini"))
Assert-True ($nowPlayingText -match '#WideCardW#' -and $nowPlayingText -match '#MediaCardH#') "NowPlaying.ini must reference #WideCardW# and #MediaCardH#"
Assert-True ($nowPlayingText -match '(?m)^ToolTipHidden=1\r?$' -and $nowPlayingText -notmatch '(?m)^ToolTipText=') "NowPlaying.ini must set ToolTipHidden=1 and omit native ToolTipText"
Assert-True ($nowPlayingText -notmatch 'Stroke Color 255,255,255,14') "NowPlaying.ini still hardcodes audio pill stroke color"
$mediaLuaText = [IO.File]::ReadAllText((Join-Path $root "@Resources\Media.lua"))
Assert-True ($mediaLuaText -notmatch 'Stroke Color 255,255,255,14' -and $mediaLuaText -notmatch 'Fill Color 255,255,255,24') "Media.lua still hardcodes audio pill stroke or hover fill color"
$appsIniText = [IO.File]::ReadAllText((Join-Path $root "Apps\Apps.ini"))
Assert-True ($appsIniText -match '#WideCardW#' -and $appsIniText -notmatch '\(320\*#UiScale#\)') "Apps\Apps.ini must reference #WideCardW#"
$gamesIniText = [IO.File]::ReadAllText((Join-Path $root "Games\Games.ini"))
Assert-True ($gamesIniText -match '(?m)^GameCardW=#WideCardW#\r?$') "Games\Games.ini GameCardW must reference #WideCardW#"
Assert-True ($gamesIniText -match '(?m)^Program="#@#SlateHUDHelper\.exe"\r?$' -and $gamesIniText -match '(?m)^Parameter=launchgame ') "Games\Games.ini [MeasureLaunch] must invoke SlateHUDHelper.exe launchgame"
Assert-True (Test-Path -LiteralPath (Join-Path $root "@Resources\Plugin\SlateHUD.cpp") -PathType Leaf) "Missing native plugin source @Resources\Plugin\SlateHUD.cpp"
Assert-True (Test-Path -LiteralPath (Join-Path $root "@Resources\Plugins\SlateHUD.dll") -PathType Leaf) "Missing built native plugin @Resources\Plugins\SlateHUD.dll (run @Resources\build.ps1 first)"
foreach ($bridgeCheck in @(
    @{ Rel = "NowPlaying.ini"; Sections = @("\[MeasureMediaBridge\]", "\[MeasureMediaHealthBridge\]", "\[MeasureHealthBridge\]") },
    @{ Rel = "System\System.ini"; Sections = @("\[MeasureGpuBridge\]", "\[MeasureMonitorsBridge\]", "\[MeasureHealthBridge\]") },
    @{ Rel = "Disks\Disks.ini"; Sections = @("\[MeasureUsageBridge\]") },
    @{ Rel = "Network\Network.ini"; Sections = @("\[MeasureNetworkBridge\]", "\[MeasureUsageBridge\]") },
    @{ Rel = "Visualizer\Visualizer.ini"; Sections = @("\[MeasureMonitorsBridge\]") },
    @{ Rel = "Visualizer\Idle.ini"; Sections = @("\[MeasureMonitorsBridge\]") },
    @{ Rel = "Visualizer\Suspended.ini"; Sections = @("\[MeasureMonitorsBridge\]") }
)) {
    $t = [IO.File]::ReadAllText((Join-Path $root $bridgeCheck.Rel))
    foreach ($sec in $bridgeCheck.Sections) {
        Assert-True ($t -match $sec) "$($bridgeCheck.Rel) missing $sec plugin bridge measure"
    }
}
$disksIniText = [IO.File]::ReadAllText((Join-Path $root "Disks\Disks.ini"))
$disksTitleMatch = [regex]::Match($disksIniText, '(?ms)^\[meterTitle\]\r?\n.*?(?=^\[|\z)')
Assert-True ($disksTitleMatch.Success -and $disksTitleMatch.Value -match 'shell:MyComputerFolder' -and $disksTitleMatch.Value -match 'W=\(108\*#UiScale#\)') "Disks\Disks.ini [meterTitle] must keep shell:MyComputerFolder and shrink W to (108*#UiScale#)"
$disksBinMatch = [regex]::Match($disksIniText, '(?ms)^\[meterRecycleBin\]\r?\n.*?(?=^\[|\z)')
Assert-True ($disksBinMatch.Success -and $disksBinMatch.Value -match 'shell:RecycleBinFolder' -and $disksBinMatch.Value -match 'Open Recycle Bin' -and $disksBinMatch.Value -match '"#ColorAccent#"' -and $disksBinMatch.Value -match '"#ColorMuted#"') "Disks\Disks.ini [meterRecycleBin] missing expected Recycle Bin action, tooltip, or quoted color variables"
$visIniText = [IO.File]::ReadAllText((Join-Path $root "Visualizer\Visualizer.ini"))
Assert-True ($visIniText -match '(?m)^CardW=#WideCardW#\r?$' -and $visIniText -match '(?m)^CardH=#VisualizerCardH#\r?$') "Visualizer\Visualizer.ini must reference #WideCardW# and #VisualizerCardH#"
$idleIniText = [IO.File]::ReadAllText((Join-Path $root "Visualizer\Idle.ini"))
Assert-True ($idleIniText -match '(?m)^CardW=#WideCardW#\r?$' -and $idleIniText -match '(?m)^CardH=#VisualizerCardH#\r?$') "Visualizer\Idle.ini must reference #WideCardW# and #VisualizerCardH#"
$suspendedIniText = [IO.File]::ReadAllText((Join-Path $root "Visualizer\Suspended.ini"))
Assert-True ($suspendedIniText -match '#WideCardW#' -and $suspendedIniText -match '#VisualizerCardH#' -and $suspendedIniText -notmatch '(?m)^Plugin=AudioLevel\r?$') "Visualizer\Suspended.ini must use shared card variables with zero AudioLevel measures"
$notesIniText = [IO.File]::ReadAllText((Join-Path $root "Notes\Notes.ini"))
Assert-True ($notesIniText -match '(?m)^NotesCardH=216\r?$' -and $notesIniText -match '#NotesCardH#' -and $notesIniText -match '#StatCardW#' -and $notesIniText -match '#ActiveFrameW#' -and $notesIniText -notmatch '\((216|238)\*#UiScale#\)') "Notes\Notes.ini must parameterize #NotesCardH#, #StatCardW#, and #ActiveFrameW#"
foreach ($padSkin in @("NowPlaying.ini", "Apps\Apps.ini", "Games\Games.ini", "Notes\Notes.ini", "System\System.ini", "Network\Network.ini", "Disks\Disks.ini", "Battery\Battery.ini", "Visualizer\Appearance.inc", "Visualizer\Suspended.ini")) {
    $padText = [IO.File]::ReadAllText((Join-Path $root $padSkin))
    Assert-True ($padText -match '#CardPadX#' -and $padText -match '#CardPadY#' -and $padText -match '#ActiveFrameW#' -and $padText -match '#ActiveFrameH#') "$padSkin must parameterize blur-tight card padding (#CardPadX#, #CardPadY#, #ActiveFrameW#, #ActiveFrameH#)"
    Assert-True ($padText -notmatch '(?m)^X=\(8\*#UiScale#\)\r?$') "$padSkin still hardcodes literal X=(8*#UiScale#)"
}
foreach ($animSkin in @("NowPlaying.ini", "Apps\Apps.ini", "Games\Games.ini")) {
    $animText = [IO.File]::ReadAllText((Join-Path $root $animSkin))
    Assert-True ($animText -match '(?m)^Plugin=ActionTimer\r?$' -and $animText -match '\[MeasureAnimPower\]') "$animSkin missing ActionTimer or MeasureAnimPower"
}
Write-Output "PASS: Context menu includes all themes, explicit Blur presets, collision-free slots, MIT skin metadata, and unified skin metrics"
