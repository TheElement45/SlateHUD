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
local loadedAt, seenSnapshot = nil, false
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

local function formatLoadDetails(tempC, powerW)
    local parts = {}
    if tempC then parts[#parts + 1] = string.format('%.0f[\\x00B0]C', tempC) end
    if powerW and powerW >= 0 then parts[#parts + 1] = string.format('%.0fW', powerW) end
    if #parts == 0 then return '' end
    return ' (' .. table.concat(parts, ' [\\x00B7] ') .. ')'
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
    option('meterValue' .. meter, 'FontColor', color)
    option('meterBar' .. meter, 'BarColor', color == '#colorText#' and '#colorBar#' or color)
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

local function applyGpu(data)
    local details = formatLoadDetails(data.tempC >= 0 and data.tempC or nil, data.powerW >= 0 and data.powerW or nil)
    local color = severity(data.usage, 'WarnUsage', 'CritUsage')
    if data.tempC >= 0 then color = maxSeverity(color, severity(data.tempC, 'WarnTemp', 'CritTemp')) end
    option('meterValueGPU', 'Text', string.format('%.0f%%', data.usage) .. details .. alertSuffix(color))
    applySeverity('GPU', color)
    local memory = 0
    if data.usedMiB and data.totalMiB and data.totalMiB > 0 then
        memory = data.usedMiB / data.totalMiB * 100
        local memColor = severity(memory, 'WarnMem', 'CritMem')
        option('meterValueVRAM', 'Text', string.format('%.0f%% (%.1f / %.1f GB)', memory, data.usedMiB / 1024, data.totalMiB / 1024) .. alertSuffix(memColor))
        option('meterValueVRAM', 'ToolTipText', string.format('%.0f%% dedicated GPU memory used', memory))
        applySeverity('VRAM', memColor)
    else
        option('meterValueVRAM', 'Text', 'Unavailable')
        option('meterValueVRAM', 'FontColor', '#ColorMuted#')
        option('meterValueVRAM', 'ToolTipText', 'GPU VRAM telemetry unavailable or unconfigured.')
        option('meterBarVRAM', 'BarColor', '#ColorMuted#')
    end
    local power = data.powerW >= 0 and string.format('%.0f W', data.powerW) or 'Unavailable'
    local fan = data.fan and (data.fanUnit == 'RPM' and string.format('%.0f RPM', data.fan) or string.format('%.0f%%', data.fan)) or 'Unavailable'
    local tooltip = data.provider ~= 'NVML'
        and ('Source: ' .. sourceDisplayName(data.provider) .. '#CRLF#GPU power: ' .. power .. '#CRLF#Fan: ' .. fan .. '#CRLF#Sample age: ' .. data.age .. ' s')
        or ('GPU power: ' .. power .. '#CRLF#Fan: ' .. fan .. '#CRLF#Sample age: ' .. data.age .. ' s')
    option('meterValueGPU', 'ToolTipText', tooltip)
    variable('GpuUsage', data.usage)
    variable('GpuMemoryPct', memory)
    option('meterHistory', 'MeasureName2', 'measureGPU')
    option('meterHistory', 'LineColor2', SKIN:GetVariable('ColorHistory2', '130,170,255,235'))
    option('meterHistoryLabel', 'Text', 'Recent load (CPU / GPU)')
end

local function updateContextMenu(provider)
    local placement = SKIN:GetVariable('LayoutPlacement', '')
    if lastSuitePlacement ~= placement then
        lastSuitePlacement = placement
        contextMenu().syncSuite(SKIN, option)
    end
    local hist = SKIN:GetVariable('SysHistory', '0') == '1' and 'On' or 'Off'
    local anim = SKIN:GetVariable('UiAnimations', '0') == '1' and 'On' or 'Off'
    local ext = trim(SKIN:GetVariable('SysLhmEnabled', '0')) == '1' and 'On' or 'Off'
    local provLabel = 'Auto'
    if provider == 'hwinfo' then provLabel = 'HWiNFO'
    elseif provider == 'afterburner' then provLabel = 'Afterburner'
    elseif provider == 'lhm' then provLabel = 'LHM'
    elseif provider == 'nvml' then provLabel = 'NVML' end
    option('Rainmeter', 'ContextTitle20', 'Toggle CPU/GPU history (' .. hist .. ')')
    option('Rainmeter', 'ContextTitle21', 'Toggle UI animations (' .. anim .. ')')
    option('Rainmeter', 'ContextTitle22', 'Toggle external sensors (' .. ext .. ')')
    option('Rainmeter', 'ContextTitle23', 'Sensor priority: ' .. provLabel)
end

local function updateGpu(fresh, provider, externalActive, now)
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
        applyGpu(gpuData)
        return
    end
    if (provider == 'auto' or provider == 'nvml') and fresh and lastBatteryPaused then
        externalPendingUntil = nil
        option('meterValueGPU', 'Text', 'Paused (battery)')
        option('meterValueVRAM', 'Text', 'Paused')
        local pausedHint = 'NVML GPU polling paused on battery to let laptop dGPUs sleep.#CRLF#Set SysGpuBatterySaver=0 in UserSettings.inc to always poll.'
        for _, name in ipairs({'meterValueGPU', 'meterValueVRAM'}) do
            option(name, 'FontColor', '#ColorMuted#')
            option(name, 'ToolTipText', pausedHint)
        end
        for _, name in ipairs({'meterBarGPU', 'meterBarVRAM'}) do option(name, 'BarColor', '#ColorMuted#') end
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
        for _, name in ipairs({'meterValueGPU', 'meterValueVRAM'}) do
            option(name, 'Text', 'Checking...')
            option(name, 'FontColor', '#ColorMuted#')
            option(name, 'ToolTipText', 'Waiting for ' .. waitName .. ' sample...')
        end
        return
    end
    externalPendingUntil = nil
    local suffix = '. The helper retries automatically.'
    if provider == 'hwinfo' then suffix = '. Enable HWiNFO Shared Memory Support.'
    elseif provider == 'afterburner' then suffix = '. Run MSI Afterburner with GPU graphs enabled.'
    elseif provider == 'lhm' then suffix = '. Enable LibreHardwareMonitor (WMI or HTTP server).' end
    local hint = (reason or 'GPU unavailable') .. suffix
    for _, name in ipairs({'meterValueGPU', 'meterValueVRAM'}) do
        option(name, 'Text', 'Unavailable')
        option(name, 'FontColor', '#ColorMuted#')
        option(name, 'ToolTipText', hint)
    end
    for _, name in ipairs({'meterBarGPU', 'meterBarVRAM'}) do option(name, 'BarColor', '#ColorMuted#') end
    option('meterHistory', 'MeasureName2', '')
    option('meterHistory', 'LineColor2', '0,0,0,0')
    option('meterHistoryLabel', 'Text', 'Recent load (CPU / GPU unavailable)')
    variable('GpuUsage', 0)
    variable('GpuMemoryPct', 0)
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
                option('meterValueCPU', 'Text', string.format('%.0f%%', cpuUsage) .. formatLoadDetails(cpuTemp, cpuPower) .. alertSuffix(cpuColor))
                local prefix = cpuSource == 'HWiNFO' and 'HWiNFO' or (cpuSource == 'Afterburner' and 'MSI Afterburner' or 'LHM')
                local powerPrefix = cpuPowerSource == 'HWiNFO' and 'HWiNFO' or (cpuPowerSource == 'Afterburner' and 'MSI Afterburner' or 'LHM')
                if cpuTemp and cpuPower then
                    local powerLine = string.format('CPU power: %.0f W (%s)', cpuPower, cpuPowerName)
                    if cpuPowerSource ~= cpuSource then
                        powerLine = powerLine .. ' [' .. powerPrefix .. ']'
                    end
                    option('meterValueCPU', 'ToolTipText', string.format('%s: %s (%.0f[\\x00B0]C)#CRLF#%s', prefix, cpuTempName, cpuTemp, powerLine))
                elseif cpuTemp then
                    option('meterValueCPU', 'ToolTipText', string.format('%s: %s (%.0f[\\x00B0]C)', prefix, cpuTempName, cpuTemp))
                else
                    option('meterValueCPU', 'ToolTipText', string.format('%s: %s (%.0f W)', powerPrefix, cpuPowerName, cpuPower))
                end
            else
                option('meterValueCPU', 'Text', '%1%' .. alertSuffix(cpuColor))
                option('meterValueCPU', 'ToolTipText', '')
            end
            applySeverity('CPU', cpuColor)
        end
        local ramMeasure = SKIN:GetMeasure('measureRAMPct')
        if ramMeasure and ramMeasure.GetValue then
            local ramColor = severity(ramMeasure:GetValue(), 'WarnMem', 'CritMem')
            option('meterValueRAM', 'Text', '[measureRAMPct:0]% ([measureRAMUsedGB:1] / [measureRAMTotalGB:1] GB)' .. alertSuffix(ramColor))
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
        option('meterValueSWAP', 'Text', (pagefile.total > 0 and
            string.format('%.0f%% (%.1f / %.1f GB)', pagefile.pct, pagefile.used, pagefile.total) or '0% (0.0 / 0.0 GB)') .. alertSuffix(swapColor))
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
        option('meterValueSWAP', 'Text', '[measureSWAPPct:0]%' .. swapSuffix)
    end
    if not coldStartGrace then
        updateGpu(fresh, provider, externalActive, now)
    else
        for _, name in ipairs({'meterValueGPU', 'meterValueVRAM'}) do
            option(name, 'Text', 'Checking...')
            option(name, 'FontColor', '#ColorMuted#')
        end
    end
    updateContextMenu(provider)

    return 0
end
