local last, options, variables, ctxMenu, fileStore = {}, {}, {}, nil, nil
local sessionRead, sessionWrite, dailyRead, dailyWrite, usageDate, lastUsageSave, usageLoaded = 0, 0, 0, 0, nil, nil, false
local savedDailyRead, savedDailyWrite, savedUsageDate, resolvedUsagePath, legacyUsagePath = 0, 0, nil, nil, nil
local USAGE_SAVE_INTERVAL, USAGE_DIRTY_BYTES = 300, 1024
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

local function contextMenu()
    if not ctxMenu then
        local base = scriptDir ~= '' and scriptDir or SKIN:GetVariable('@', '')
        ctxMenu = dofile(base .. 'ContextMenu.lua')
    end
    return ctxMenu
end

local function store()
    if not fileStore then
        local base = scriptDir ~= '' and scriptDir or SKIN:GetVariable('@', '')
        fileStore = dofile(base .. 'FileStore.lua')
    end
    return fileStore
end

local function canWriteUsageTarget(target)
    local existing = io.open(target, 'rb')
    if existing then existing:close(); return true end
    local probe = target .. '.probe'
    local file = io.open(probe, 'wb')
    if file then
        file:close()
        os.remove(probe)
        return true
    end
    return false
end

local function usageFilePath()
    if resolvedUsagePath then return resolvedUsagePath end
    local custom = SKIN and SKIN.GetVariable and SKIN:GetVariable('DiskUsageFile', '') or ''
    if custom ~= '' then
        resolvedUsagePath = custom
        legacyUsagePath = nil
        return resolvedUsagePath
    end
    local base = SKIN:GetVariable('@', '')
    if base == '' then base = scriptDir end
    legacyUsagePath = base .. 'Cache/disk-usage.txt'
    if not base:find('.scratch-', 1, true) then
        local localApp = os.getenv('LOCALAPPDATA')
        if localApp and localApp ~= '' then
            local target = localApp .. '\\SlateHUD\\Cache\\disk-usage.txt'
            if canWriteUsageTarget(target) then
                resolvedUsagePath = target
                return resolvedUsagePath
            end
        end
    end
    resolvedUsagePath = legacyUsagePath
    return resolvedUsagePath
end

function FormatDiskIO(bytes, binary)
    local b = math.max(0, tonumber(bytes) or 0)
    local k = binary and 1024 or 1000
    local m = k * k
    local g = m * k
    local t = g * k
    if b >= t then return string.format('%.2f TB', b / t) end
    if b >= g then return string.format('%.2f GB', b / g) end
    if b >= m then return string.format('%.1f MB', b / m) end
    if b >= k then return string.format('%.0f KB', b / k) end
    return '0.0 MB'
end

local function loadDailyUsage()
    local today = os.date('%Y-%m-%d')
    usageDate = today
    dailyRead, dailyWrite = 0, 0
    local primary = usageFilePath()
    local raw = store().read(primary)
    if (not raw or raw == '') and legacyUsagePath and legacyUsagePath ~= primary then
        raw = store().read(legacyUsagePath)
    end
    if raw and raw ~= '' then
        local savedDate = raw:match('DATE=([^\r\n]+)')
        if savedDate == today then
            dailyRead = tonumber(raw:match('READ=([%d.]+)')) or 0
            dailyWrite = tonumber(raw:match('WRITE=([%d.]+)')) or 0
        end
    end
    savedDailyRead, savedDailyWrite, savedUsageDate = dailyRead, dailyWrite, usageDate
    usageLoaded = true
end

local function saveDailyUsage(now)
    local target = usageFilePath()
    local dateStr = usageDate or os.date('%Y-%m-%d')
    local body = string.format('DATE=%s\nREAD=%.0f\nWRITE=%.0f\n', dateStr, dailyRead or 0, dailyWrite or 0)
    if store().write(target, body) then
        savedDailyRead, savedDailyWrite, savedUsageDate = dailyRead or 0, dailyWrite or 0, dateStr
        lastUsageSave = now
        if legacyUsagePath and legacyUsagePath ~= target then
            os.remove(legacyUsagePath)
        end
    end
end

function FlushUsage()
    if not usageLoaded then return end
    local dateStr = usageDate or os.date('%Y-%m-%d')
    if dateStr ~= savedUsageDate or
        math.floor(dailyRead or 0) ~= math.floor(savedDailyRead or 0) or
        math.floor(dailyWrite or 0) ~= math.floor(savedDailyWrite or 0) then
        saveDailyUsage(os.time())
    end
end

function Initialize()
    resolvedUsagePath, legacyUsagePath = nil, nil
    sessionRead, sessionWrite = 0, 0
    lastUsageSave = os.time()
    loadDailyUsage()
end

local function sanitizeLabel(text)
    local s = tostring(text or ''):gsub('[\r\n\t]+', ' '):match('^%s*(.-)%s*$') or ''
    return s:gsub('#', '\239\188\131'):gsub('%[', '\239\188\187'):gsub('%]', '\239\188\189')
end

function DiskSeverity(total, free, percent, warnPercent, critPercent, warnGB, critGB, divisor)
    if total <= 0 then return 'missing' end
    local unit = (divisor and divisor > 0) and divisor or 1000000000
    local remaining = free / unit
    if percent >= critPercent or (critGB > 0 and remaining <= critGB) then return 'critical' end
    if percent >= warnPercent or (warnGB > 0 and remaining <= warnGB) then return 'warning' end
    return 'normal'
end

function FormatDiskSize(bytes, binary)
    local base = binary and 1073741824 or 1000000000
    local step = binary and 1024 or 1000
    local gb = math.max(0, tonumber(bytes) or 0) / base
    if gb >= step then
        local tb = gb / step
        return string.format(tb >= 10 and '%.1f TB' or '%.2f TB', tb)
    end
    return string.format('%.1f GB', gb)
end

function FormatDriveLabel(drive, rawLabel)
    local d = (tostring(drive or ''):match('^%s*(.-)%s*$') or ''):gsub('[\\/]+$', '')
    local cleaned = sanitizeLabel(rawLabel)
    if cleaned == '' or cleaned:lower() == 'local disk' then
        return d .. '\\'
    end
    return d .. '\\ ' .. cleaned
end

function FormatDiskValue(percent, freeBytes, mode, binary)
    local sizeText = FormatDiskSize(freeBytes, binary)
    if mode == 'free' then return sizeText .. ' free' end
    return string.format('%.0f%% (%s free)', math.max(0, tonumber(percent) or 0), sizeText)
end

local function updateContextMenu(mode, binary, logScale)
    contextMenu().syncSuite(SKIN, option)
    option('Rainmeter', 'ContextTitle20', mode == 'free' and 'Disk display: Free only' or 'Disk display: % + free')
    option('Rainmeter', 'ContextTitle21', binary and 'Disk units: Binary (GiB)' or 'Disk units: Decimal (GB)')
    option('Rainmeter', 'ContextTitle22', logScale and 'Disk I/O scale: Log' or 'Disk I/O scale: Linear')
    option('Rainmeter', 'ContextTitle23', 'Reset session disk I/O')
end

local function updateDiskIOUsage(binary)
    local now = os.time()
    if not usageLoaded then
        loadDailyUsage()
        lastUsageSave = now
    end
    local today = os.date('%Y-%m-%d')
    if usageDate ~= today then
        usageDate = today
        dailyRead, dailyWrite = 0, 0
        saveDailyUsage(now)
    end
    local readMeasure = SKIN.GetMeasure and SKIN:GetMeasure('measureDiskRead')
    local writeMeasure = SKIN.GetMeasure and SKIN:GetMeasure('measureDiskWrite')
    local r = math.max(0, readMeasure and readMeasure:GetValue() or 0)
    local w = math.max(0, writeMeasure and writeMeasure:GetValue() or 0)
    sessionRead = sessionRead + r
    sessionWrite = sessionWrite + w
    dailyRead = dailyRead + r
    dailyWrite = dailyWrite + w
    local dirtyDelta = (dailyRead - (savedDailyRead or 0)) + (dailyWrite - (savedDailyWrite or 0))
    if usageDate ~= savedUsageDate or
        ((not lastUsageSave or now - lastUsageSave >= USAGE_SAVE_INTERVAL) and dirtyDelta >= USAGE_DIRTY_BYTES) then
        saveDailyUsage(now)
    end
    local text = FormatDiskIO(sessionWrite, binary) .. ' / ' .. FormatDiskIO(dailyWrite, binary)
    local tip = 'Session: ' .. FormatDiskIO(sessionWrite, binary) .. ' write / ' .. FormatDiskIO(sessionRead, binary) ..
        ' read#CRLF#Today: ' .. FormatDiskIO(dailyWrite, binary) .. ' write / ' .. FormatDiskIO(dailyRead, binary) ..
        ' read#CRLF#Click to reset session'
    variable('DiskWrittenText', text)
    variable('DiskWrittenTooltip', tip)
end

function Update()
    local warn = tonumber(SKIN:GetVariable('WarnDisk', '85')) or 85
    local crit = tonumber(SKIN:GetVariable('CritDisk', '95')) or 95
    local warnGB = tonumber(SKIN:GetVariable('WarnDiskFreeGB', '20')) or 20
    local critGB = tonumber(SKIN:GetVariable('CritDiskFreeGB', '5')) or 5
    local mode = tostring(SKIN:GetVariable('DiskDisplayMode', 'both')):lower() == 'free' and 'free' or 'both'
    local binary = tostring(SKIN:GetVariable('DiskBinaryUnits', '1')) ~= '0'
    local logScale = tostring(SKIN:GetVariable('DiskLogScale', '1')) ~= '0'
    local unitDiv = binary and 1073741824 or 1000000000
    local labelW = mode == 'free' and '(100*#UiScale#)' or '(78*#UiScale#)'
    local valueW = mode == 'free' and '(84*#UiScale#)' or '(106*#UiScale#)'
    local colors = {missing = '#ColorMuted#', critical = '#ColorCrit#', warning = '#ColorWarn#', normal = '#colorText#'}

    variable('DiskIoScaleText', logScale and 'Log' or 'Linear')
    updateContextMenu(mode, binary, logScale)
    updateDiskIOUsage(binary)

    for i, suffix in ipairs({'C', 'D', 'E'}) do
        local measureTotal = SKIN:GetMeasure('measureTotalDisk' .. suffix)
        local measureFree = SKIN:GetMeasure('measureFreeDisk' .. suffix)
        local measurePct = SKIN:GetMeasure('measurePercentDisk' .. suffix)
        local total = measureTotal and measureTotal:GetValue() or 0
        local free = measureFree and measureFree:GetValue() or 0
        local used = measurePct and measurePct:GetValue() or 0
        local rawLabel = measureTotal and measureTotal.GetStringValue and measureTotal:GetStringValue() or ''
        local drive = (tostring(SKIN:GetVariable('disk' .. i, suffix .. ':')):match('^%s*(.-)%s*$') or ''):gsub('[\\/]+$', '')

        local state = DiskSeverity(total, free, used, warn, crit, warnGB, critGB, unitDiv)
        local missing = state == 'missing'
        local labelMeter = 'meterLabelDisk' .. suffix
        local valueMeter = 'meterValueDisk' .. suffix
        local barMeter = 'meterBarDisk' .. suffix

        local labelText = missing and (drive .. '\\') or FormatDriveLabel(drive, rawLabel)
        local valueText = missing and 'Not present' or FormatDiskValue(used, free, mode, binary)
        local tooltip
        if missing then
            tooltip = 'Drive not present'
        else
            local usedBytes = math.max(0, total - free)
            tooltip = string.format('%s | %.0f%% used (%s / %s)#CRLF#Click to open %s\\',
                labelText, used, FormatDiskSize(usedBytes, binary), FormatDiskSize(total, binary), drive)
        end

        option(labelMeter, 'W', labelW)
        option(valueMeter, 'W', valueW)
        option(labelMeter, 'Text', labelText)
        option(labelMeter, 'FontColor', missing and '#ColorMuted#' or '#ColorSecondary#')
        option(valueMeter, 'Text', valueText)
        option(valueMeter, 'FontColor', colors[state])
        option(barMeter, 'BarColor', state == 'normal' and '#colorBar#' or colors[state])
        option(labelMeter, 'ToolTipText', tooltip)
        option(valueMeter, 'ToolTipText', tooltip)
        option(barMeter, 'ToolTipText', tooltip)

        local previous = last[suffix] or {}
        if previous.missing ~= missing then
            local actionBang = missing and '!DisableMouseAction' or '!EnableMouseAction'
            local cursor = missing and '0' or '1'
            for _, m in ipairs({labelMeter, valueMeter, barMeter}) do
                SKIN:Bang(actionBang, m, 'LeftMouseUpAction')
                option(m, 'MouseActionCursor', cursor)
            end
        end
        last[suffix] = {state = state, value = valueText, missing = missing}
    end
    return 0
end

local function toggleSetting(key, newValue)
    local settings = contextMenu().ensureUserSettings(SKIN)
    if settings ~= '' then
        SKIN:Bang('!WriteKeyValue', 'Variables', key, newValue, settings)
    end
    SKIN:Bang('!SetVariable', key, newValue)
    Update()
    SKIN:Bang('!UpdateMeasure', 'measureDiskReadBar')
    SKIN:Bang('!UpdateMeasure', 'measureDiskWriteBar')
    SKIN:Bang('!UpdateMeter', '*')
    SKIN:Bang('!Redraw')
end

function ToggleDisplayMode()
    local current = tostring(SKIN:GetVariable('DiskDisplayMode', 'both')):lower() == 'free' and 'free' or 'both'
    toggleSetting('DiskDisplayMode', current == 'both' and 'free' or 'both')
end

function ToggleUnits()
    local current = tostring(SKIN:GetVariable('DiskBinaryUnits', '1')) ~= '0'
    toggleSetting('DiskBinaryUnits', current and '0' or '1')
end

function ToggleIoScale()
    local current = tostring(SKIN:GetVariable('DiskLogScale', '1')) ~= '0'
    toggleSetting('DiskLogScale', current and '0' or '1')
end

function ResetSessionIO()
    if not usageLoaded then loadDailyUsage() end
    sessionRead, sessionWrite = 0, 0
    local binary = tostring(SKIN:GetVariable('DiskBinaryUnits', '1')) ~= '0'
    local text = FormatDiskIO(0, binary) .. ' / ' .. FormatDiskIO(dailyWrite, binary)
    local tip = 'Session: ' .. FormatDiskIO(0, binary) .. ' write / ' .. FormatDiskIO(0, binary) ..
        ' read#CRLF#Today: ' .. FormatDiskIO(dailyWrite, binary) .. ' write / ' .. FormatDiskIO(dailyRead, binary) ..
        ' read#CRLF#Click to reset session'
    variable('DiskWrittenText', text)
    variable('DiskWrittenTooltip', tip)
    SKIN:Bang('!UpdateMeter', 'meterLabelWritten')
    SKIN:Bang('!UpdateMeter', 'meterValueWritten')
    SKIN:Bang('!Redraw')
end
