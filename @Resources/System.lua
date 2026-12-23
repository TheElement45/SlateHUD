-- Timestamped GPU telemetry: absent, failed and stale samples never become zeros.
function ParseGpu(text, now)
    local stamp = tonumber(text:match('UPDATED=(%d+)'))
    if not stamp or now - stamp > 10 or stamp - now > 5 then return nil, 'Telemetry stale' end
    local line = text:match('^[^\r\n]+') or ''
    local _, commas = line:gsub(',', '')
    if commas ~= 5 then return nil, 'GPU unavailable' end
    local values = {}
    for value in line:gmatch('[^,]+') do
        local parsed = tonumber(value:match('^%s*(.-)%s*$'))
        if not parsed or parsed ~= parsed or math.abs(parsed) == math.huge then return nil, 'GPU unavailable' end
        values[#values + 1] = parsed
    end
    if #values ~= 6 or values[1] < 0 or values[1] > 100 or values[2] < 0 or
        values[3] <= 0 or values[2] > values[3] then return nil, 'GPU unavailable' end
    return values
end

function ParsePageFile(text, now)
    local stamp = tonumber(text:match('UPDATED=(%d+)'))
    if not stamp or now - stamp > 10 or stamp - now > 5 then return nil end
    local used, total = text:match('PAGEFILE=(%d+),(%d+)')
    used, total = tonumber(used), tonumber(total)
    if not used or not total or total < 0 or used < 0 or used > total then return nil end
    local pct = total > 0 and (used / total * 100) or 0
    return {used = used / 1073741824, total = total / 1073741824, pct = pct}
end

local options, variables, ctxMenu, externalPendingUntil, swapMeasureDisabled = {}, {}, nil, nil, false
local loadedAt, seenSnapshot, lastStyle = nil, nil, nil
local lastGpuText, lastGpuStamp, lastBatteryPaused, lastSuitePlacement
local lastNvml, lastNvmlReason, lastExtGpu, lastExtReason, lastPagefile
local lastCpuTemp, lastCpuTempName, lastCpuSource, lastCpuPower, lastCpuPowerName, lastCpuPowerSource
local function isStampFresh(stamp, now)
    return stamp and (now - stamp <= 10) and (stamp - now <= 5)
end
local function ensureSnapshotParsed(text, now)
    if text ~= lastGpuText then
        lastGpuText = text
        lastGpuStamp = tonumber((text or ''):match('UPDATED=(%d+)'))
        lastBatteryPaused = (text or ''):find('GPUPAUSED=battery', 1, true) ~= nil
        if lastGpuStamp then
            lastNvml, lastNvmlReason = ParseGpu(text, lastGpuStamp)
            lastExtGpu, lastExtReason = ParseExternalGpu(text, lastGpuStamp)
            lastPagefile = ParsePageFile(text, lastGpuStamp)
            lastCpuTemp, lastCpuTempName, lastCpuSource = ParseCpuTemp(text, lastGpuStamp)
            lastCpuPower, lastCpuPowerName, lastCpuPowerSource = ParseCpuPower(text, lastGpuStamp)
        else
            lastNvml, lastNvmlReason = nil, 'Telemetry stale'
            lastExtGpu, lastExtReason = nil, 'Telemetry stale'
            lastPagefile = nil
            lastCpuTemp, lastCpuTempName, lastCpuSource = nil, nil, nil
            lastCpuPower, lastCpuPowerName, lastCpuPowerSource = nil, nil, nil
        end
    end
    return isStampFresh(lastGpuStamp, now)
end
local function trim(text) return tostring(text or ''):match('^%s*(.-)%s*$') end
local function isFinite(n) return type(n) == 'number' and n == n and math.abs(n) ~= math.huge end

local function normalizeProvider(raw)
    local p = trim(raw):lower()
    if p == 'ab' or p == 'mahm' or p == 'msiafterburner' then return 'afterburner' end
    if p == 'hwinfo' or p == 'afterburner' or p == 'lhm' or p == 'nvml' or p == 'auto' then return p end
    return 'auto'
end

local function normalizeSource(raw)
    local s = trim(raw):lower()
    if s == 'hwinfo' then return 'HWiNFO' end
    if s == 'afterburner' or s == 'ab' or s == 'mahm' or s == 'msiafterburner' then return 'Afterburner' end
    if s == 'nvml' then return 'NVML' end
    return 'LHM'
end

local function sourceDisplayName(code)
    if code == 'HWiNFO' then return 'HWiNFO' end
    if code == 'Afterburner' then return 'MSI Afterburner' end
    if code == 'NVML' then return 'NVML' end
    return 'LibreHardwareMonitor'
end

local function providerMatchesSource(provider, sourceCode)
    if provider == 'auto' then return true end
    if provider == 'hwinfo' then return sourceCode == 'HWiNFO' end
    if provider == 'afterburner' then return sourceCode == 'Afterburner' end
    if provider == 'lhm' then return sourceCode == 'LHM' end
    if provider == 'nvml' then return sourceCode == 'NVML' end
    return false
end

local function hasFreshStamp(text, now)
    local stamp = tonumber((text or ''):match('UPDATED=(%d+)'))
    if not stamp or now - stamp > 10 or stamp - now > 5 then return nil end
    return stamp
end

function ParseCpuTemp(text, now)
    if not hasFreshStamp(text, now) then return nil end
    local raw = text:match('CPUTEMP=([^\r\n]+)')
    if not raw then return nil end
    local valStr, rest = raw:match('^([^|]+)|(.*)$')
    if not valStr then return nil end
    local name, srcRaw = rest:match('^(.-)|([^|]+)$')
    if not name then
        name = rest
        srcRaw = 'LHM'
    end
    local val = tonumber(trim(valStr))
    name = trim(name)
    if not isFinite(val) or val < -40 or val > 150 or name == '' then return nil end
    if name:lower():find('distance to tjmax', 1, true) then return nil end
    return val, name, normalizeSource(srcRaw)
end

function ParseCpuPower(text, now)
    if not hasFreshStamp(text, now) then return nil end
    local raw = text:match('CPUPOWER=([^\r\n]+)')
    if not raw then return nil end
    local valStr, rest = raw:match('^([^|]+)|(.*)$')
    if not valStr then return nil end
    local name, srcRaw = rest:match('^(.-)|([^|]+)$')
    if not name then
        name = rest
        srcRaw = 'LHM'
    end
    local val = tonumber(trim(valStr))
    name = trim(name)
    if not isFinite(val) or val < 0 or val > 2000 or name == '' then return nil end
    return val, name, normalizeSource(srcRaw)
end

local function formatLoadParts(tempC, powerW)
    local parts = {}
    if tempC then parts[#parts + 1] = string.format('%.0f[\\x00B0]C', tempC) end
    if powerW and powerW >= 0 then parts[#parts + 1] = string.format('%.0fW', powerW) end
    if #parts == 0 then return '' end
    return table.concat(parts, ' [\\x00B7] ')
end

local function formatLoadDetails(tempC, powerW)
    local inner = formatLoadParts(tempC, powerW)
    if inner == '' then return '' end
    return ' (' .. inner .. ')'
end

function ParseExternalGpu(text, now)
    local stamp = hasFreshStamp(text, now)
    if not stamp then return nil, 'Telemetry stale' end
    local line = text:match('EXTGPU=([^\r\n]+)') or text:match('LHMGPU=([^\r\n]+)')
    if not line then return nil, 'External GPU unavailable' end
    local parts = {}
    for part in line:gmatch('[^,]+') do
        parts[#parts + 1] = trim(part)
    end
    if #parts < 7 then return nil, 'External GPU unavailable' end
    local usage = tonumber(parts[1])
    if not isFinite(usage) or usage < 0 or usage > 100 then return nil, 'External GPU unavailable' end

    local usedMiB = tonumber(parts[2])
    local totalMiB = tonumber(parts[3])
    if isFinite(usedMiB) and isFinite(totalMiB) and usedMiB >= 0 and totalMiB > 0 and usedMiB <= totalMiB * 1.1 then
        usedMiB = math.min(usedMiB, totalMiB)
    else
        usedMiB, totalMiB = nil, nil
    end

    local tempC = tonumber(parts[4])
    if not isFinite(tempC) or tempC < -40 or tempC > 150 then tempC = -1 end

    local powerW = tonumber(parts[5])
    if not isFinite(powerW) or powerW < 0 or powerW > 2000 then powerW = -1 end

    local fanVal = tonumber(parts[6])
    local fan, fanUnit = nil, '%'
    if isFinite(fanVal) and fanVal >= 0 then
        fan = fanVal
        fanUnit = (parts[7] or ''):upper() == 'RPM' and 'RPM' or '%'
    end

    local sourceCode = #parts >= 8 and normalizeSource(parts[8]) or 'LHM'
    return {
        usage = usage, usedMiB = usedMiB, totalMiB = totalMiB, tempC = tempC,
        powerW = powerW, fan = fan, fanUnit = fanUnit,
        age = math.max(0, now - stamp), provider = sourceCode
    }
end

ParseLhmGpu = ParseExternalGpu
local scriptDir = type(debug) == 'table' and debug.getinfo and (debug.getinfo(1, 'S').source:match('^@?(.*[/\\])') or '') or ''
local function option(meter, key, value)
    local id = meter .. ':' .. key
    value = tostring(value)
    if options[id] == value then return end
    options[id] = value
    SKIN:Bang('!SetOption', meter, key, value)
end
local function variable(name, value)
    value = tostring(value)
    if variables[name] == value then return end
    variables[name] = value
    SKIN:Bang('!SetVariable', name, value)
end
local function severity(value, warn, critical)
    if value >= tonumber(SKIN:GetVariable(critical)) then return '#ColorCrit#' end
    if value >= tonumber(SKIN:GetVariable(warn)) then return '#ColorWarn#' end
    return '#colorText#'
end
local function maxSeverity(a, b)
    if a == '#ColorCrit#' or b == '#ColorCrit#' then return '#ColorCrit#' end
    if a == '#ColorWarn#' or b == '#ColorWarn#' then return '#ColorWarn#' end
    return a or b or '#colorText#'
end
local function alertSuffix(color)
    if SKIN:GetVariable('AlertSymbols', '0') ~= '1' then return '' end
    if color == '#ColorCrit#' then return ' !!' end
    if color == '#ColorWarn#' then return ' !' end
    return ''
end
local function applySeverity(meter, color)
    local barColor = color == '#colorText#' and '#colorBar#' or color
    option('meterValue' .. meter, 'FontColor', color)
    option('meterBar' .. meter, 'BarColor', barColor)
    variable('BarFillColor' .. meter, barColor)
end

local function isModern()
    return tostring(SKIN and SKIN.GetVariable and SKIN:GetVariable('StatCardStyle', 'modern') or 'modern'):lower() ~= 'classic'
end

local function setMetricSplit(name, primary, sub, fullW, tooltip)
    option('meterValue' .. name, 'Text', primary)
    option('meterValue' .. name, 'StringAlign', 'Right')
    if sub and sub ~= '' then
        option('meterValue' .. name, 'X', '((122+#CardShiftX#)*#UiScale#)')
        option('meterValue' .. name, 'W', '(46*#UiScale#)')
        option('meterSub' .. name, 'Text', sub)
        option('meterSub' .. name, 'StringAlign', 'Right')
        option('meterSub' .. name, 'Hidden', '0')
    else
        option('meterValue' .. name, 'X', '((212+#CardShiftX#)*#UiScale#)')
        option('meterValue' .. name, 'W', fullW)
        option('meterSub' .. name, 'Text', '')
        option('meterSub' .. name, 'Hidden', '1')
    end
    if tooltip ~= nil then
        option('meterValue' .. name, 'ToolTipText', tooltip)
        option('meterSub' .. name, 'ToolTipText', tooltip)
    end
end

local THEME_ITEMS = {
    {'Default', 'Amber (Default)'},
    {'CatppuccinMocha', 'Catppuccin Mocha'},
    {'Cyberpunk', 'Cyberpunk'},
    {'Daylight', 'Daylight'},
    {'GruvboxDark', 'Gruvbox Dark'},
    {'Monochrome', 'Monochrome Stealth'},
    {'NordFrost', 'Nord Frost'},
    {'TokyoNight', 'Tokyo Night'},
    {'WindowsAccent', 'Windows Accent Sync'}
}
local function applyStyleLayout(modern)
    if lastStyle == modern then return false end
    lastStyle = modern
    option('meterBtnStyle', 'Text', modern and '[\\xE8FD]' or '[\\xE80A]')
    option('meterBtnStyle', 'ToolTipText', modern and 'Switch telemetry cards to Classic layout' or 'Switch telemetry cards to Modern layout')
    local headerY = modern and 34 or 36
    option('meterTitle', 'Y', '((' .. headerY .. '+#CardShiftY#)*#UiScale#)')
    option('meterBtnTheme', 'Y', '((' .. headerY .. '+#CardShiftY#)*#UiScale#)')
    option('meterBtnStyle', 'Y', '((' .. headerY .. '+#CardShiftY#)*#UiScale#)')
    option('meterBtnTaskMgr', 'Y', '((' .. headerY .. '+#CardShiftY#)*#UiScale#)')
    local rows = modern and {
        {'CPU', 48, 62}, {'GPU', 70, 84},
        {'VRAM', 112, 126}, {'RAM', 134, 148}, {'SWAP', 156, 170}
    } or {
        {'CPU', 54, 69}, {'GPU', 76, 91},
        {'VRAM', 105, 120}, {'RAM', 127, 142}, {'SWAP', 149, 164}
    }
    for i = 1, #rows do
        local r = rows[i]
        option('meterLabel' .. r[1], 'Y', '((' .. r[2] .. '+#CardShiftY#)*#UiScale#)')
        option('meterBar' .. r[1], 'Y', '((' .. r[3] .. '+#CardShiftY#)*#UiScale#)')
        option('meterBarShape' .. r[1], 'Y', '((' .. r[3] .. '+#CardShiftY#)*#UiScale#)')
    end
    local divY = modern and 95 or 99
    option('meterMemoryDivider', 'Shape', 'Line ((26+#CardShiftX#)*#UiScale#),((' .. divY .. '+#CardShiftY#)*#UiScale#),((212+#CardShiftX#)*#UiScale#),((' .. divY .. '+#CardShiftY#)*#UiScale#)| StrokeWidth 1 | Stroke Color #ColorDivider#')
    option('meterMemSectionLabel', 'Hidden', modern and '0' or '1')
    return true
end

local function contextMenu()
    if not ctxMenu then
        local base = scriptDir ~= '' and scriptDir or SKIN:GetVariable('@', '')
        ctxMenu = dofile(base .. 'ContextMenu.lua')
    end
    return ctxMenu
end

local function userSettingsPath()
    return contextMenu().ensureUserSettings(SKIN)
end

function ToggleHistory()
    local value = SKIN:GetVariable('SysHistory', '0') == '1' and '0' or '1'
    SKIN:Bang('!WriteKeyValue', 'Variables', 'SysHistory', value, userSettingsPath())
    SKIN:Bang('!SetVariable', 'SysHistory', value)
    SKIN:Bang('!Refresh')
end

function ToggleAnimations()
    local value = SKIN:GetVariable('UiAnimations', '0') == '1' and '0' or '1'
    SKIN:Bang('!WriteKeyValue', 'Variables', 'UiAnimations', value, userSettingsPath())
    SKIN:Bang('!SetVariable', 'UiAnimations', value)
    SKIN:Bang('!RefreshGroup', 'SlateHUD')
end

function ToggleLhm()
    local value = trim(SKIN:GetVariable('SysLhmEnabled', '0')) == '1' and '0' or '1'
    SKIN:Bang('!WriteKeyValue', 'Variables', 'SysLhmEnabled', value, userSettingsPath())
    SKIN:Bang('!SetVariable', 'SysLhmEnabled', value)
    Update()
    SKIN:Bang('!UpdateMeter', '*')
    SKIN:Bang('!Redraw')
end

local function applyGpu(data, modern)
    local detailInner = formatLoadParts(data.tempC >= 0 and data.tempC or nil, data.powerW >= 0 and data.powerW or nil)
    local color = severity(data.usage, 'WarnUsage', 'CritUsage')
    if data.tempC >= 0 then color = maxSeverity(color, severity(data.tempC, 'WarnTemp', 'CritTemp')) end
    local power = data.powerW >= 0 and string.format('%.0f W', data.powerW) or 'Unavailable'
    local fan = data.fan and (data.fanUnit == 'RPM' and string.format('%.0f RPM', data.fan) or string.format('%.0f%%', data.fan)) or 'Unavailable'
    local tooltip = data.provider ~= 'NVML'
        and ('Source: ' .. sourceDisplayName(data.provider) .. '#CRLF#GPU power: ' .. power .. '#CRLF#Fan: ' .. fan .. '#CRLF#Sample age: ' .. data.age .. ' s')
        or ('GPU power: ' .. power .. '#CRLF#Fan: ' .. fan .. '#CRLF#Sample age: ' .. data.age .. ' s')
    if modern then
        setMetricSplit('GPU', string.format('%.0f%%', data.usage) .. alertSuffix(color), detailInner, '(148*#UiScale#)', tooltip)
    else
        local details = detailInner ~= '' and (' (' .. detailInner .. ')') or ''
        setMetricSplit('GPU', string.format('%.0f%%', data.usage) .. details .. alertSuffix(color), nil, '(148*#UiScale#)', tooltip)
    end
    applySeverity('GPU', color)
    local memory = 0
    if data.usedMiB and data.totalMiB and data.totalMiB > 0 then
        memory = data.usedMiB / data.totalMiB * 100
        local memColor = severity(memory, 'WarnMem', 'CritMem')
        local vTip = string.format('%.0f%% dedicated GPU memory used', memory)
        if modern then
            setMetricSplit('VRAM', string.format('%.0f%%', memory) .. alertSuffix(memColor), string.format('%.1f / %.1f GB', data.usedMiB / 1024, data.totalMiB / 1024), '(134*#UiScale#)', vTip)
        else
            setMetricSplit('VRAM', string.format('%.0f%% (%.1f / %.1f GB)', memory, data.usedMiB / 1024, data.totalMiB / 1024) .. alertSuffix(memColor), nil, '(134*#UiScale#)', vTip)
        end
        applySeverity('VRAM', memColor)
    else
        setMetricSplit('VRAM', 'Unavailable', nil, '(134*#UiScale#)', 'GPU VRAM telemetry unavailable or unconfigured.')
        option('meterValueVRAM', 'FontColor', '#ColorMuted#')
        option('meterBarVRAM', 'BarColor', '#ColorMuted#')
        variable('BarFillColorVRAM', '#ColorMuted#')
    end
    variable('GpuUsage', data.usage)
    variable('GpuMemoryPct', memory)
    option('meterHistory', 'MeasureName2', 'measureGPU')
    option('meterHistory', 'LineColor2', SKIN:GetVariable('ColorHistory2', '130,170,255,235'))
    option('meterHistoryLabel', 'Text', 'Recent load (CPU / GPU)')
end

local function systemExtraMenuItems(provider)
    provider = provider or normalizeProvider(SKIN:GetVariable('SysSensorProvider', 'auto'))
    local hist = SKIN:GetVariable('SysHistory', '0') == '1' and 'On' or 'Off'
    local anim = SKIN:GetVariable('UiAnimations', '0') == '1' and 'On' or 'Off'
    local ext = trim(SKIN:GetVariable('SysLhmEnabled', '0')) == '1' and 'On' or 'Off'
    local provLabel = 'Auto'
    if provider == 'hwinfo' then provLabel = 'HWiNFO'
    elseif provider == 'afterburner' then provLabel = 'Afterburner'
    elseif provider == 'lhm' then provLabel = 'LHM'
    elseif provider == 'nvml' then provLabel = 'NVML' end
    return {
        {'Toggle CPU/GPU history (' .. hist .. ')', '[!CommandMeasure measureSystem "ToggleHistory()"]'},
        {'Toggle UI animations (' .. anim .. ')', '[!CommandMeasure measureSystem "ToggleAnimations()"]'},
        {'Toggle external sensors (' .. ext .. ')', '[!CommandMeasure measureSystem "ToggleLhm()"]'},
        {'Sensor priority: ' .. provLabel, '[!CommandMeasure measureSystem "CycleSensorProvider()"]'}
    }
end

local function updateContextMenu(provider)
    local placement = SKIN:GetVariable('LayoutPlacement', '')
    if lastSuitePlacement ~= placement then
        lastSuitePlacement = placement
        contextMenu().syncSuite(SKIN, option)
    end
    local extras = systemExtraMenuItems(provider)
    for i = 1, #extras do
        option('Rainmeter', 'ContextTitle' .. tostring(12 + i), extras[i][1])
    end
end

function SuiteMenu()
    local cm = contextMenu()
    if cm and cm.openSuite then
        cm.openSuite(SKIN, systemExtraMenuItems())
    end
end

function OpenThemeMenu()
    local cm = contextMenu()
    if not cm or not cm.openCustom then return end
    local current = SKIN:GetVariable('CurrentTheme', 'Default')
    local items = {}
    for i = 1, #THEME_ITEMS do
        local id, name = THEME_ITEMS[i][1], THEME_ITEMS[i][2]
        local label = current == id and ('* ' .. name) or name
        items[#items + 1] = {label, '[!CommandMeasure measureSystem "SetTheme(\'' .. id .. '\')"]'}
    end
    cm.openCustom(SKIN, items)
end

function SetTheme(themeId)
    local valid = false
    for i = 1, #THEME_ITEMS do
        if THEME_ITEMS[i][1] == themeId then valid = true; break end
    end
    if not valid then return end
    SKIN:Bang('!WriteKeyValue', 'Variables', 'CurrentTheme', themeId, userSettingsPath())
    SKIN:Bang('!SetVariable', 'CurrentTheme', themeId)
    SKIN:Bang('!Delay', '100')
    SKIN:Bang('!RefreshGroup', 'SlateHUD')
end

local function updateGpu(fresh, provider, externalActive, now, modern)
    local gpuData, reason = nil, nil
    if provider == 'auto' or provider == 'nvml' then
        if fresh and lastNvml then
            local nvml = lastNvml
            local age = math.max(0, now - (lastGpuStamp or now))
            gpuData = {
                usage = nvml[1], usedMiB = nvml[2], totalMiB = nvml[3],
                tempC = nvml[4], powerW = nvml[5],
                fan = nvml[6] >= 0 and nvml[6] or nil, fanUnit = '%',
                age = age, provider = 'NVML'
            }
        else
            reason = fresh and lastNvmlReason or 'Telemetry stale'
        end
    end
    if not gpuData and externalActive then
        if fresh and lastExtGpu and providerMatchesSource(provider, lastExtGpu.provider) then
            gpuData = lastExtGpu
            gpuData.age = math.max(0, now - (lastGpuStamp or now))
        elseif provider ~= 'auto' or not reason then
            reason = fresh and lastExtReason or 'Telemetry stale'
        end
    end
    if gpuData then
        externalPendingUntil = nil
        applyGpu(gpuData, modern)
        return
    end
    if (provider == 'auto' or provider == 'nvml') and fresh and lastBatteryPaused then
        externalPendingUntil = nil
        local pausedHint = 'NVML GPU polling paused on battery to let laptop dGPUs sleep.#CRLF#Set SysGpuBatterySaver=0 in UserSettings.inc to always poll.'
        setMetricSplit('GPU', 'Paused (battery)', nil, '(148*#UiScale#)', pausedHint)
        setMetricSplit('VRAM', 'Paused', nil, '(134*#UiScale#)', pausedHint)
        for _, name in ipairs({'meterValueGPU', 'meterValueVRAM'}) do option(name, 'FontColor', '#ColorMuted#') end
        for _, name in ipairs({'GPU', 'VRAM'}) do
            option('meterBar' .. name, 'BarColor', '#ColorMuted#')
            variable('BarFillColor' .. name, '#ColorMuted#')
        end
        option('meterHistory', 'MeasureName2', '')
        option('meterHistory', 'LineColor2', '0,0,0,0')
        option('meterHistoryLabel', 'Text', 'Recent load (CPU / GPU paused)')
        variable('GpuUsage', 0)
        variable('GpuMemoryPct', 0)
        return
    end
    if (provider == 'hwinfo' or provider == 'afterburner' or provider == 'lhm') and
        externalPendingUntil and now <= externalPendingUntil and fresh then
        local waitName = provider == 'hwinfo' and 'HWiNFO' or (provider == 'afterburner' and 'MSI Afterburner' or 'LibreHardwareMonitor')
        local waitTip = 'Waiting for ' .. waitName .. ' sample...'
        setMetricSplit('GPU', 'Checking...', nil, '(148*#UiScale#)', waitTip)
        setMetricSplit('VRAM', 'Checking...', nil, '(134*#UiScale#)', waitTip)
        for _, name in ipairs({'meterValueGPU', 'meterValueVRAM'}) do option(name, 'FontColor', '#ColorMuted#') end
        return
    end
    externalPendingUntil = nil
    local suffix = '. The helper retries automatically.'
    if provider == 'hwinfo' then suffix = '. Enable HWiNFO Shared Memory Support.'
    elseif provider == 'afterburner' then suffix = '. Run MSI Afterburner with GPU graphs enabled.'
    elseif provider == 'lhm' then suffix = '. Enable LibreHardwareMonitor (WMI or HTTP server).' end
    local hint = (reason or 'GPU unavailable') .. suffix
    setMetricSplit('GPU', 'Unavailable', nil, '(148*#UiScale#)', hint)
    setMetricSplit('VRAM', 'Unavailable', nil, '(134*#UiScale#)', hint)
    for _, name in ipairs({'meterValueGPU', 'meterValueVRAM'}) do option(name, 'FontColor', '#ColorMuted#') end
    for _, name in ipairs({'GPU', 'VRAM'}) do
        option('meterBar' .. name, 'BarColor', '#ColorMuted#')
        variable('BarFillColor' .. name, '#ColorMuted#')
    end
    option('meterHistory', 'MeasureName2', '')
    option('meterHistory', 'LineColor2', '0,0,0,0')
    option('meterHistoryLabel', 'Text', 'Recent load (CPU / GPU unavailable)')
    variable('GpuUsage', 0)
    variable('GpuMemoryPct', 0)
end

function ApplyStyle()
    lastStyle = nil
    Update()
    SKIN:Bang('!UpdateMeter', '*')
    SKIN:Bang('!Redraw')
end

function ToggleStyle()
    local nextStyle = isModern() and 'classic' or 'modern'
    SKIN:Bang('!WriteKeyValue', 'Variables', 'StatCardStyle', nextStyle, userSettingsPath())
    SKIN:Bang('!SetVariable', 'StatCardStyle', nextStyle)
    ApplyStyle()
    local rootCfg = SKIN:GetVariable('ROOTCONFIG', 'SlateHUD')
    if rootCfg and rootCfg ~= '' then
        for _, target in ipairs({
            {'\\Disks', 'MeasureDriveStatus'},
            {'\\Network', 'measureNetwork'},
            {'\\Battery', 'measureBatteryDisplay'}
        }) do
            local cfg = rootCfg .. target[1]
            SKIN:Bang('!SetVariable', 'StatCardStyle', nextStyle, cfg)
            SKIN:Bang('!CommandMeasure', target[2], 'ApplyStyle()', cfg)
        end
    end
end

function CycleSensorProvider()
    local current = normalizeProvider(SKIN:GetVariable('SysSensorProvider', 'auto'))
    local nextProvider = 'auto'
    if current == 'auto' then nextProvider = 'hwinfo'
    elseif current == 'hwinfo' then nextProvider = 'afterburner'
    elseif current == 'afterburner' then nextProvider = 'lhm'
    elseif current == 'lhm' then nextProvider = 'nvml' end
    local settings = userSettingsPath()
    SKIN:Bang('!WriteKeyValue', 'Variables', 'SysSensorProvider', nextProvider, settings)
    SKIN:Bang('!SetVariable', 'SysSensorProvider', nextProvider)
    if nextProvider == 'hwinfo' or nextProvider == 'afterburner' or nextProvider == 'lhm' then
        externalPendingUntil = os.time() + 3
    else
        externalPendingUntil = nil
    end
    Update()
    SKIN:Bang('!UpdateMeter', '*')
    SKIN:Bang('!Redraw')
end

local function localSnapshotPath(source, fileName)
    if type(source) == 'string' and source:find('.scratch-', 1, true) then return nil end
    local localApp = os.getenv('LOCALAPPDATA')
    if not localApp or localApp == '' then return nil end
    return localApp .. '\\SlateHUD\\Cache\\' .. fileName
end

function Update()
    local now = os.time()
    loadedAt = loadedAt or now
    local modern = isModern()
    applyStyleLayout(modern)
    local provider = normalizeProvider(SKIN:GetVariable('SysSensorProvider', 'auto'))
    local externalActive = (provider == 'hwinfo' or provider == 'afterburner' or provider == 'lhm') or
        (provider == 'auto' and trim(SKIN:GetVariable('SysLhmEnabled', '0')) == '1')
    local bridge = SKIN and SKIN.GetMeasure and SKIN:GetMeasure('MeasureGpuBridge')
    local text = bridge and bridge.GetStringValue and bridge:GetStringValue() or ''
    local customPath = SKIN:GetVariable('GpuSnapshotFile', '')
    if text == '' then
        local source = SKIN:GetVariable('@', '')
        local file
        if customPath ~= '' then
            file = io.open(customPath, 'rb')
        else
            local localPath = localSnapshotPath(source, 'gpu.txt')
            file = localPath and io.open(localPath, 'rb') or nil
            if not file then file = io.open(source .. 'Cache/gpu.txt', 'rb') end
        end
        text = file and file:read('*a') or ''
        if file then file:close() end
    end
    if text ~= '' then seenSnapshot = true end
    local coldStartGrace = (text == '' and not seenSnapshot and customPath == '' and bridge ~= nil and now - loadedAt < 3)

    local fresh = ensureSnapshotParsed(text, now)
    if SKIN.GetMeasure then
        local cpuMeasure = SKIN:GetMeasure('measureCPU')
        local cpuUsage = cpuMeasure and cpuMeasure.GetValue and cpuMeasure:GetValue()
        local cpuTemp, cpuTempName, cpuSource
        local cpuPower, cpuPowerName, cpuPowerSource
        if externalActive and fresh then
            if lastCpuTemp and providerMatchesSource(provider, lastCpuSource) then
                cpuTemp, cpuTempName, cpuSource = lastCpuTemp, lastCpuTempName, lastCpuSource
            end
            if lastCpuPower and providerMatchesSource(provider, lastCpuPowerSource) then
                cpuPower, cpuPowerName, cpuPowerSource = lastCpuPower, lastCpuPowerName, lastCpuPowerSource
            end
        end
        if isFinite(cpuUsage) then
            local cpuColor = severity(cpuUsage, 'WarnUsage', 'CritUsage')
            if cpuTemp then cpuColor = maxSeverity(cpuColor, severity(cpuTemp, 'WarnTemp', 'CritTemp')) end
            if cpuTemp or cpuPower then
                local prefix = cpuSource == 'HWiNFO' and 'HWiNFO' or (cpuSource == 'Afterburner' and 'MSI Afterburner' or 'LHM')
                local powerPrefix = cpuPowerSource == 'HWiNFO' and 'HWiNFO' or (cpuPowerSource == 'Afterburner' and 'MSI Afterburner' or 'LHM')
                local tip
                if cpuTemp and cpuPower then
                    local powerLine = string.format('CPU power: %.0f W (%s)', cpuPower, cpuPowerName)
                    if cpuPowerSource ~= cpuSource then
                        powerLine = powerLine .. ' [' .. powerPrefix .. ']'
                    end
                    tip = string.format('%s: %s (%.0f[\\x00B0]C)#CRLF#%s', prefix, cpuTempName, cpuTemp, powerLine)
                elseif cpuTemp then
                    tip = string.format('%s: %s (%.0f[\\x00B0]C)', prefix, cpuTempName, cpuTemp)
                else
                    tip = string.format('%s: %s (%.0f W)', powerPrefix, cpuPowerName, cpuPower)
                end
                if modern then
                    setMetricSplit('CPU', string.format('%.0f%%', cpuUsage) .. alertSuffix(cpuColor), formatLoadParts(cpuTemp, cpuPower), '(148*#UiScale#)', tip)
                else
                    setMetricSplit('CPU', string.format('%.0f%%', cpuUsage) .. formatLoadDetails(cpuTemp, cpuPower) .. alertSuffix(cpuColor), nil, '(148*#UiScale#)', tip)
                end
            else
                setMetricSplit('CPU', '%1%' .. alertSuffix(cpuColor), nil, '(148*#UiScale#)', '')
            end
            applySeverity('CPU', cpuColor)
        end
        local ramMeasure = SKIN:GetMeasure('measureRAMPct')
        if ramMeasure and ramMeasure.GetValue then
            local ramColor = severity(ramMeasure:GetValue(), 'WarnMem', 'CritMem')
            if modern then
                setMetricSplit('RAM', '[measureRAMPct:0]%' .. alertSuffix(ramColor), '[measureRAMUsedGB:1] / [measureRAMTotalGB:1] GB', '(134*#UiScale#)')
            else
                setMetricSplit('RAM', '[measureRAMPct:0]% ([measureRAMUsedGB:1] / [measureRAMTotalGB:1] GB)' .. alertSuffix(ramColor), nil, '(134*#UiScale#)')
            end
            applySeverity('RAM', ramColor)
        end
    end
    local pagefile = fresh and lastPagefile or nil
    if pagefile then
        if not swapMeasureDisabled and SKIN and SKIN.Bang then
            swapMeasureDisabled = true
            SKIN:Bang('!DisableMeasure', 'measureSWAP')
        end
        variable('PagefilePct', string.format('%.1f', pagefile.pct))
        local swapColor = severity(pagefile.pct, 'WarnMem', 'CritMem')
        if modern then
            local pctStr = pagefile.total > 0 and string.format('%.0f%%', pagefile.pct) or '0%'
            local subStr = pagefile.total > 0 and string.format('%.1f / %.1f GB', pagefile.used, pagefile.total) or '0.0 / 0.0 GB'
            setMetricSplit('SWAP', pctStr .. alertSuffix(swapColor), subStr, '(130*#UiScale#)')
        else
            setMetricSplit('SWAP', (pagefile.total > 0 and
                string.format('%.0f%% (%.1f / %.1f GB)', pagefile.pct, pagefile.used, pagefile.total) or '0% (0.0 / 0.0 GB)') .. alertSuffix(swapColor), nil, '(130*#UiScale#)')
        end
        applySeverity('SWAP', swapColor)
    elseif coldStartGrace then
        variable('PagefilePct', '-1')
    else
        if swapMeasureDisabled and SKIN and SKIN.Bang then
            swapMeasureDisabled = false
            SKIN:Bang('!EnableMeasure', 'measureSWAP')
        end
        variable('PagefilePct', '-1')
        local swapSuffix = ''
        if SKIN.GetMeasure then
            local swapMeasure = SKIN:GetMeasure('measureSWAPPct')
            if swapMeasure and swapMeasure.GetValue then
                local swapColor = severity(swapMeasure:GetValue(), 'WarnMem', 'CritMem')
                swapSuffix = alertSuffix(swapColor)
                applySeverity('SWAP', swapColor)
            end
        end
        setMetricSplit('SWAP', '[measureSWAPPct:0]%' .. swapSuffix, nil, '(130*#UiScale#)')
    end
    if not coldStartGrace then
        updateGpu(fresh, provider, externalActive, now, modern)
    else
        setMetricSplit('GPU', 'Checking...', nil, '(148*#UiScale#)')
        setMetricSplit('VRAM', 'Checking...', nil, '(134*#UiScale#)')
        for _, name in ipairs({'meterValueGPU', 'meterValueVRAM'}) do
            option(name, 'FontColor', '#ColorMuted#')
        end
    end
    updateContextMenu(provider)

    return 0
end
