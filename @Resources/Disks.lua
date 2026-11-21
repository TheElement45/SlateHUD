local last, options, variables, ctxMenu = {}, {}, {}, nil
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
