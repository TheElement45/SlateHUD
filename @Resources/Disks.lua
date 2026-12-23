local lastMissing, options, variables, ctxMenu, fileStore, usageHist = {}, {}, {}, nil, nil, nil
local sessionRead, sessionWrite, dailyRead, dailyWrite, usageDate, lastUsageSave, usageLoaded = 0, 0, 0, 0, nil, nil, false
local savedDailyRead, savedDailyWrite, savedUsageDate, resolvedUsagePath, legacyUsagePath, resolvedHistoryPath = 0, 0, nil, nil, nil, nil
local historyEntries, pastSums = {}, {d7a = 0, d7b = 0, d30a = 0, d30b = 0, alla = 0, allb = 0}
local helperUsageLive, lastUsageRaw, lastUsageSnap, lastDrivesText = false, nil, nil, ''
local USAGE_SAVE_INTERVAL, USAGE_DIRTY_BYTES = 300, 1024
local CSV_HEADER = 'Date,ReadBytes,WriteBytes,ReadGiB,WriteGiB'
local DAYS_IN_MONTH = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31}
local DRIVE_SUFFIXES = {'C', 'D', 'E'}
local SEVERITY_COLORS = {missing = '#ColorMuted#', critical = '#ColorCrit#', warning = '#ColorWarn#', normal = '#colorText#'}
local cachedUsageDay, cachedUsageHour, nextUsageDayCheck, lastTooltipAt, loadedAt = nil, nil, 0, nil, nil
local driveTick, lastDriveKey, menuSynced, lastStyle = 0, nil, false, nil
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

local function syncWrittenDisplay(modern)
    if modern then
        local sess = variables['DiskWrittenSess'] or SKIN:GetVariable('DiskWrittenSess', '0.0 MB')
        option('meterValueWritten', 'Text', sess)
    else
        local full = variables['DiskWrittenText'] or SKIN:GetVariable('DiskWrittenText', '0.0 MB / 0.0 MB')
        option('meterValueWritten', 'Text', full)
    end
end

local function isModern()
    return tostring(SKIN and SKIN.GetVariable and SKIN:GetVariable('StatCardStyle', 'modern') or 'modern'):lower() ~= 'classic'
end

local function stylePos(x, y)
    return '((' .. x .. '+#CardShiftX#)*#UiScale#)', '((' .. y .. '+#CardShiftY#)*#UiScale#)'
end

local function applyStyleLayout(modern)
    if lastStyle == modern then return false end
    lastStyle = modern

    local driveYs = modern and {52, 74, 96} or {54, 78, 102}
    local barYs = modern and {66, 88, 110} or {68, 92, 116}
    for i = 1, 3 do
        local s = DRIVE_SUFFIXES[i]
        local lx, ly = stylePos(26, driveYs[i])
        option('meterLabelDisk' .. s, 'X', lx)
        option('meterLabelDisk' .. s, 'Y', ly)
        option('meterValueDisk' .. s, 'Y', '0r')
        option('meterSubDisk' .. s, 'Y', '(1*#UiScale#)r')
        option('meterSubDisk' .. s, 'X', '((' .. 212 .. '+#CardShiftX#)*#UiScale#)')
        option('meterSubDisk' .. s, 'Hidden', modern and '0' or '1')
        local bx, by = stylePos(26, barYs[i])
        option('meterBarDisk' .. s, 'X', bx)
        option('meterBarDisk' .. s, 'Y', by)
        option('meterBarShapeDisk' .. s, 'X', bx)
        option('meterBarShapeDisk' .. s, 'Y', by)
    end

    local divY = modern and 121 or 126
    option('meterActivityDivider', 'Shape', 'Line ((26+#CardShiftX#)*#UiScale#),((' .. divY .. '+#CardShiftY#)*#UiScale#),((212+#CardShiftX#)*#UiScale#),((' .. divY .. '+#CardShiftY#)*#UiScale#)| StrokeWidth 1 | Stroke Color #ColorDivider#')
    option('meterIoSectionLabel', 'Hidden', modern and '0' or '1')

    if modern then
        local px, py = stylePos(184, 125)
        option('meterIoScaleBg', 'X', px)
        option('meterIoScaleBg', 'Y', py)
        local tx, ty = stylePos(198, 132)
        option('meterIoScaleText', 'X', tx)
        option('meterIoScaleText', 'Y', ty)
        option('meterLabelRead', 'X', '((' .. 26 .. '+#CardShiftX#)*#UiScale#)')
        option('meterLabelRead', 'Y', '((' .. 141 .. '+#CardShiftY#)*#UiScale#)')
        option('meterBarRead', 'Y', '((' .. 155 .. '+#CardShiftY#)*#UiScale#)')
        option('meterBarShapeRead', 'Y', '((' .. 155 .. '+#CardShiftY#)*#UiScale#)')
        option('meterLabelWrite', 'Y', '((' .. 163 .. '+#CardShiftY#)*#UiScale#)')
        option('meterBarWrite', 'Y', '((' .. 177 .. '+#CardShiftY#)*#UiScale#)')
        option('meterBarShapeWrite', 'Y', '((' .. 177 .. '+#CardShiftY#)*#UiScale#)')
        option('meterLabelWritten', 'Y', '((' .. 185 .. '+#CardShiftY#)*#UiScale#)')
        option('meterWrittenTag', 'Y', '((' .. 187 .. '+#CardShiftY#)*#UiScale#)')
        option('meterValueWritten', 'X', '((' .. 152 .. '+#CardShiftX#)*#UiScale#)')
        option('meterValueWritten', 'Y', '((' .. 185 .. '+#CardShiftY#)*#UiScale#)')
        option('meterValueWritten', 'W', '(64*#UiScale#)')
        syncWrittenDisplay(true)
        option('meterSubWritten', 'Y', '((' .. 186 .. '+#CardShiftY#)*#UiScale#)')
        option('meterSubWritten', 'Hidden', '0')
    else
        local px, py = stylePos(60, 133)
        option('meterIoScaleBg', 'X', px)
        option('meterIoScaleBg', 'Y', py)
        local tx, ty = stylePos(74, 140)
        option('meterIoScaleText', 'X', tx)
        option('meterIoScaleText', 'Y', ty)
        option('meterLabelRead', 'X', '((' .. 26 .. '+#CardShiftX#)*#UiScale#)')
        option('meterLabelRead', 'Y', '((' .. 133 .. '+#CardShiftY#)*#UiScale#)')
        option('meterBarRead', 'Y', '((' .. 148 .. '+#CardShiftY#)*#UiScale#)')
        option('meterBarShapeRead', 'Y', '((' .. 148 .. '+#CardShiftY#)*#UiScale#)')
        option('meterLabelWrite', 'Y', '((' .. 157 .. '+#CardShiftY#)*#UiScale#)')
        option('meterBarWrite', 'Y', '((' .. 172 .. '+#CardShiftY#)*#UiScale#)')
        option('meterBarShapeWrite', 'Y', '((' .. 172 .. '+#CardShiftY#)*#UiScale#)')
        option('meterLabelWritten', 'Y', '((' .. 182 .. '+#CardShiftY#)*#UiScale#)')
        option('meterWrittenTag', 'Y', '((' .. 184 .. '+#CardShiftY#)*#UiScale#)')
        option('meterValueWritten', 'X', '((' .. 212 .. '+#CardShiftX#)*#UiScale#)')
        option('meterValueWritten', 'Y', '((' .. 182 .. '+#CardShiftY#)*#UiScale#)')
        option('meterValueWritten', 'W', '(114*#UiScale#)')
        syncWrittenDisplay(false)
        option('meterSubWritten', 'Hidden', '1')
    end
    option('meterValueWritten', 'StringAlign', 'Right')
    option('meterSubWritten', 'StringAlign', 'Right')
    return true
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

local function historyMod()
    if not usageHist then
        local base = scriptDir ~= '' and scriptDir or SKIN:GetVariable('@', '')
        usageHist = dofile(base .. 'UsageHistory.lua')
    end
    return usageHist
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

local function historyFilePath()
    if resolvedHistoryPath then return resolvedHistoryPath end
    local custom = SKIN and SKIN.GetVariable and SKIN:GetVariable('DiskHistoryFile', '') or ''
    resolvedHistoryPath = historyMod().historyPath(usageFilePath(), custom, 'disk-history.csv')
    return resolvedHistoryPath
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
    if b > 0 then return '< 1 KB' end
    return '0.0 MB'
end

function UsageDay(resetHour, nowTable)
    local h = tonumber(resetHour)
    if not h then h = 4 end
    h = math.max(0, math.min(23, math.floor(h)))
    local t = nowTable or os.date('*t')
    local y, m, d = t.year, t.month, t.day
    if t.hour < h then
        d = d - 1
        if d < 1 then
            m = m - 1
            if m < 1 then m = 12; y = y - 1 end
            if m == 2 and ((y % 4 == 0 and y % 100 ~= 0) or y % 400 == 0) then
                d = 29
            else
                d = DAYS_IN_MONTH[m]
            end
        end
    end
    return string.format('%04d-%02d-%02d', y, m, d)
end

local function currentUsageDay(now)
    local hour = SKIN and SKIN.GetVariable and SKIN:GetVariable('DailyResetHour', '4') or '4'
    now = now or os.time()
    if cachedUsageDay and cachedUsageHour == hour and now < nextUsageDayCheck then
        return cachedUsageDay
    end
    cachedUsageHour = hour
    cachedUsageDay = UsageDay(hour)
    nextUsageDayCheck = now + 60
    return cachedUsageDay
end

local function loadDailyUsage()
    local today = currentUsageDay()
    usageDate = today
    dailyRead, dailyWrite = 0, 0
    historyEntries = historyMod().load(historyFilePath(), store())
    local primary = usageFilePath()
    local raw = store().read(primary)
    if (not raw or raw == '') and legacyUsagePath and legacyUsagePath ~= primary then
        raw = store().read(legacyUsagePath)
    end
    if raw and raw ~= '' then
        local savedDate = raw:match('DATE=([^\r\n]+)')
        local txtRead = tonumber(raw:match('READ=([%d.]+)')) or 0
        local txtWrite = tonumber(raw:match('WRITE=([%d.]+)')) or 0
        if savedDate == today then
            local csvToday = historyEntries[today]
            dailyRead = math.max(csvToday and csvToday.a or 0, txtRead)
            dailyWrite = math.max(csvToday and csvToday.b or 0, txtWrite)
        elseif savedDate and savedDate:match('^%d%d%d%d%-%d%d%-%d%d$') and (txtRead > 0 or txtWrite > 0) then
            local prev = historyEntries[savedDate]
            historyEntries[savedDate] = {
                a = math.max(prev and prev.a or 0, txtRead),
                b = math.max(prev and prev.b or 0, txtWrite)
            }
            historyMod().save(historyFilePath(), CSV_HEADER, historyEntries, store())
        end
    elseif historyEntries[today] then
        dailyRead = historyEntries[today].a or 0
        dailyWrite = historyEntries[today].b or 0
    end
    pastSums = historyMod().pastTotals(historyEntries, today)
    savedDailyRead, savedDailyWrite, savedUsageDate = dailyRead, dailyWrite, usageDate
    usageLoaded = true
end

local function saveDailyUsage(now)
    local target = usageFilePath()
    local dateStr = usageDate or currentUsageDay()
    local body = string.format('DATE=%s\nREAD=%.0f\nWRITE=%.0f\n', dateStr, dailyRead or 0, dailyWrite or 0)
    historyEntries[dateStr] = {a = dailyRead or 0, b = dailyWrite or 0}
    historyMod().save(historyFilePath(), CSV_HEADER, historyEntries, store())
    if store().write(target, body) then
        savedDailyRead, savedDailyWrite, savedUsageDate = dailyRead or 0, dailyWrite or 0, dateStr
        lastUsageSave = now
        if legacyUsagePath and legacyUsagePath ~= target then
            os.remove(legacyUsagePath)
            legacyUsagePath = nil
        end
    end
end

local function parseUsageSnapshot(raw)
    if not raw or raw == '' then return nil end
    local updated = tonumber(raw:match('UPDATED=(%-?%d+)'))
    if not updated then return nil end
    return {
        updated = updated,
        date = raw:match('DATE=([^\r\n]+)') or '',
        sessR = tonumber(raw:match('SESS_DISK_R=(%d+)')) or 0,
        sessW = tonumber(raw:match('SESS_DISK_W=(%d+)')) or 0,
        dayR = tonumber(raw:match('DAY_DISK_R=(%d+)')) or 0,
        dayW = tonumber(raw:match('DAY_DISK_W=(%d+)')) or 0,
        drives = raw:match('DRIVES=([^\r\n]*)') or '',
        h7r = tonumber(raw:match('HIST_DISK_7R=(%d+)')) or 0,
        h7w = tonumber(raw:match('HIST_DISK_7W=(%d+)')) or 0,
        h30r = tonumber(raw:match('HIST_DISK_30R=(%d+)')) or 0,
        h30w = tonumber(raw:match('HIST_DISK_30W=(%d+)')) or 0,
        hallr = tonumber(raw:match('HIST_DISK_ALLR=(%d+)')) or 0,
        hallw = tonumber(raw:match('HIST_DISK_ALLW=(%d+)')) or 0
    }
end

local function readHelperUsage(now)
    local bridge = SKIN.GetMeasure and SKIN:GetMeasure('MeasureUsageBridge')
    local raw = bridge and bridge.GetStringValue and bridge:GetStringValue() or ''
    if raw == '' then
        lastUsageRaw, lastUsageSnap = nil, nil
        return nil
    end
    if raw ~= lastUsageRaw then
        lastUsageRaw = raw
        lastUsageSnap = parseUsageSnapshot(raw)
    end
    local snap = lastUsageSnap
    if not snap then return nil end
    local age = now - snap.updated
    if age < -5 or age > 15 then return nil end
    return snap
end

local function formatDriveBreakdown(drivesText, binary)
    if not drivesText or drivesText == '' then return '' end
    local parts = {}
    for entry in drivesText:gmatch('[^;]+') do
        local letter, r, w = entry:match('^([A-Za-z]:)(%d+),(%d+)$')
        if letter then
            parts[#parts + 1] = letter .. ' ' .. FormatDiskIO(tonumber(w) or 0, binary) ..
                ' w / ' .. FormatDiskIO(tonumber(r) or 0, binary) .. ' r'
        end
    end
    if #parts == 0 then return '' end
    return table.concat(parts, ' | ')
end

local function buildWrittenTooltip(binary)
    local ps = pastSums or {d7a = 0, d7b = 0, d30a = 0, d30b = 0, alla = 0, allb = 0}
    local dr, dw = dailyRead or 0, dailyWrite or 0
    local tip = 'Session: ' .. FormatDiskIO(sessionWrite, binary) .. ' write / ' .. FormatDiskIO(sessionRead, binary) ..
        ' read#CRLF#Today: ' .. FormatDiskIO(dw, binary) .. ' write / ' .. FormatDiskIO(dr, binary) .. ' read'
    local breakdown = formatDriveBreakdown(lastDrivesText, binary)
    if breakdown ~= '' then
        tip = tip .. '#CRLF#By drive: ' .. breakdown
    end
    return tip ..
        '#CRLF#7 days: ' .. FormatDiskIO(ps.d7b + dw, binary) .. ' write / ' .. FormatDiskIO(ps.d7a + dr, binary) ..
        ' read#CRLF#30 days: ' .. FormatDiskIO(ps.d30b + dw, binary) .. ' write / ' .. FormatDiskIO(ps.d30a + dr, binary) ..
        ' read#CRLF#All time: ' .. FormatDiskIO(ps.allb + dw, binary) .. ' write / ' .. FormatDiskIO(ps.alla + dr, binary) ..
        ' read#CRLF#Click for options'
end

function FlushUsage()
    if helperUsageLive then
        SKIN:Bang('!CommandMeasure', 'MeasureUsageBridge', 'usageflush')
        return
    end
    if not usageLoaded then return end
    local dateStr = usageDate or currentUsageDay()
    if dateStr ~= savedUsageDate or
        math.floor(dailyRead or 0) ~= math.floor(savedDailyRead or 0) or
        math.floor(dailyWrite or 0) ~= math.floor(savedDailyWrite or 0) then
        saveDailyUsage(os.time())
    end
end

function Initialize()
    resolvedUsagePath, legacyUsagePath, resolvedHistoryPath = nil, nil, nil
    cachedUsageDay, cachedUsageHour, nextUsageDayCheck, lastTooltipAt = nil, nil, 0, nil
    driveTick, lastDriveKey, menuSynced, lastStyle = 0, nil, false, nil
    helperUsageLive, lastUsageRaw, lastUsageSnap, lastDrivesText = false, nil, nil, ''
    sessionRead, sessionWrite, usageLoaded = 0, 0, false
    loadedAt = os.time()
    lastUsageSave = loadedAt
    applyStyleLayout(isModern())
    contextMenu().syncSuite(SKIN, option)
    menuSynced = true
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
    if not menuSynced then
        contextMenu().syncSuite(SKIN, option)
        menuSynced = true
    end
    option('Rainmeter', 'ContextTitle13', mode == 'free' and 'Disk display: Free only' or 'Disk display: % + free')
    option('Rainmeter', 'ContextTitle14', binary and 'Disk units: Binary (GiB)' or 'Disk units: Decimal (GB)')
    option('Rainmeter', 'ContextTitle15', logScale and 'Disk I/O scale: Log' or 'Disk I/O scale: Linear')
    option('Rainmeter', 'ContextTitle16', 'Reset session disk I/O')
    option('Rainmeter', 'ContextTitle17', "Reset today's disk I/O")
    option('Rainmeter', 'ContextTitle18', 'Open disk usage log')
end

local function updateDiskIOUsage(binary, accumulate)
    if accumulate == nil then accumulate = true end
    local now = os.time()
    loadedAt = loadedAt or now
    local snap = readHelperUsage(now)
    if snap then
        helperUsageLive = true
        sessionRead = snap.sessR
        sessionWrite = snap.sessW
        dailyRead = snap.dayR
        dailyWrite = snap.dayW
        if snap.date ~= '' then usageDate = snap.date end
        lastDrivesText = snap.drives
        pastSums = {
            d7a = snap.h7r, d7b = snap.h7w,
            d30a = snap.h30r, d30b = snap.h30w,
            alla = snap.hallr, allb = snap.hallw
        }
        local sessStr = FormatDiskIO(sessionWrite, binary)
        local dayStr = FormatDiskIO(dailyWrite, binary)
        local text = sessStr .. ' / ' .. dayStr
        local textChanged = variables['DiskWrittenText'] ~= text
        variable('DiskWrittenText', text)
        variable('DiskWrittenSess', sessStr)
        variable('DiskWrittenDay', dayStr)
        syncWrittenDisplay(isModern())
        if not accumulate or textChanged or not lastTooltipAt or now - lastTooltipAt >= 15 or now < lastTooltipAt then
            lastTooltipAt = now
            variable('DiskWrittenTooltip', buildWrittenTooltip(binary))
        end
        return
    end
    helperUsageLive = false
    lastDrivesText = ''
    local customUsage = SKIN.GetVariable and SKIN:GetVariable('DiskUsageFile', '') or ''
    local usageBridge = SKIN.GetMeasure and SKIN:GetMeasure('MeasureUsageBridge')
    if customUsage == '' and usageBridge ~= nil and not usageLoaded and now - loadedAt < 3 then
        return
    end
    if not usageLoaded then
        loadDailyUsage()
        lastUsageSave = now
    end
    local today = currentUsageDay()
    if usageDate ~= today then
        if usageDate and (dailyRead > 0 or dailyWrite > 0 or historyEntries[usageDate]) then
            historyEntries[usageDate] = {a = dailyRead or 0, b = dailyWrite or 0}
        end
        usageDate = today
        dailyRead, dailyWrite = 0, 0
        pastSums = historyMod().pastTotals(historyEntries, today)
        saveDailyUsage(now)
    end
    if accumulate then
        local readMeasure = SKIN.GetMeasure and SKIN:GetMeasure('measureDiskRead')
        local writeMeasure = SKIN.GetMeasure and SKIN:GetMeasure('measureDiskWrite')
        local r = math.max(0, readMeasure and readMeasure:GetValue() or 0)
        local w = math.max(0, writeMeasure and writeMeasure:GetValue() or 0)
        sessionRead = sessionRead + r
        sessionWrite = sessionWrite + w
        dailyRead = dailyRead + r
        dailyWrite = dailyWrite + w
    end
    local dirtyDelta = (dailyRead - (savedDailyRead or 0)) + (dailyWrite - (savedDailyWrite or 0))
    if usageDate ~= savedUsageDate or
        (accumulate and (not lastUsageSave or now - lastUsageSave >= USAGE_SAVE_INTERVAL) and dirtyDelta >= USAGE_DIRTY_BYTES) then
        saveDailyUsage(now)
    end
    local sessStr = FormatDiskIO(sessionWrite, binary)
    local dayStr = FormatDiskIO(dailyWrite, binary)
    local text = sessStr .. ' / ' .. dayStr
    local textChanged = variables['DiskWrittenText'] ~= text
    variable('DiskWrittenText', text)
    variable('DiskWrittenSess', sessStr)
    variable('DiskWrittenDay', dayStr)
    syncWrittenDisplay(isModern())
    if not accumulate or textChanged or not lastTooltipAt or now - lastTooltipAt >= 15 or now < lastTooltipAt then
        lastTooltipAt = now
        variable('DiskWrittenTooltip', buildWrittenTooltip(binary))
    end
end

local function refresh(accumulate)
    local modern = isModern()
    local styleChanged = applyStyleLayout(modern)
    local mode = tostring(SKIN:GetVariable('DiskDisplayMode', 'both')):lower() == 'free' and 'free' or 'both'
    local binary = tostring(SKIN:GetVariable('DiskBinaryUnits', '1')) ~= '0'
    local logScale = tostring(SKIN:GetVariable('DiskLogScale', '1')) ~= '0'
    local autoScaleMode = binary and '1k' or '1'

    option('meterValueRead', 'AutoScale', autoScaleMode)
    option('meterValueWrite', 'AutoScale', autoScaleMode)
    variable('DiskIoScaleText', logScale and 'Log' or 'Linear')
    variable('DiskIoScaleShort', logScale and 'Log' or 'Lin')
    updateContextMenu(mode, binary, logScale)
    updateDiskIOUsage(binary, accumulate)

    local driveKey = (modern and 'M' or 'C') .. mode .. (binary and '1' or '0') .. (logScale and '1' or '0')
    local needDrives = styleChanged or (not accumulate) or (lastDriveKey ~= driveKey) or (driveTick == 0)
    driveTick = (driveTick + 1) % 15
    if not needDrives then return 0 end
    lastDriveKey = driveKey

    local warn = tonumber(SKIN:GetVariable('WarnDisk', '85')) or 85
    local crit = tonumber(SKIN:GetVariable('CritDisk', '95')) or 95
    local warnGB = tonumber(SKIN:GetVariable('WarnDiskFreeGB', '20')) or 20
    local critGB = tonumber(SKIN:GetVariable('CritDiskFreeGB', '5')) or 5
    local unitDiv = binary and 1073741824 or 1000000000
    local splitMode = modern and mode ~= 'free'
    local labelW = mode == 'free' and '(100*#UiScale#)' or (splitMode and '(70*#UiScale#)' or '(78*#UiScale#)')
    local valueW = splitMode and '(44*#UiScale#)' or (mode == 'free' and '(84*#UiScale#)' or '(106*#UiScale#)')
    local valueX = splitMode and '((142+#CardShiftX#)*#UiScale#)' or '((212+#CardShiftX#)*#UiScale#)'

    for i = 1, 3 do
        local suffix = DRIVE_SUFFIXES[i]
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
        local subMeter = 'meterSubDisk' .. suffix
        local barMeter = 'meterBarDisk' .. suffix
        local barShapeMeter = 'meterBarShapeDisk' .. suffix

        local labelText = missing and (drive .. '\\') or FormatDriveLabel(drive, rawLabel)
        local valueText, subText, useSplit = '', '', false
        if missing then
            valueText = 'Not present'
        elseif splitMode then
            useSplit = true
            valueText = string.format('%.0f%%', math.max(0, tonumber(used) or 0))
            subText = FormatDiskSize(free, binary) .. ' free'
        else
            valueText = FormatDiskValue(used, free, mode, binary)
        end
        if not missing and SKIN:GetVariable('AlertSymbols', '0') == '1' then
            if state == 'critical' then valueText = valueText .. ' !!'
            elseif state == 'warning' then valueText = valueText .. ' !' end
        end
        local tooltip
        if missing then
            tooltip = 'Drive not present'
        else
            local usedBytes = math.max(0, total - free)
            tooltip = string.format('%s | %.0f%% used (%s / %s)#CRLF#Click to open %s\\',
                labelText, used, FormatDiskSize(usedBytes, binary), FormatDiskSize(total, binary), drive)
        end

        local barColor = state == 'normal' and '#colorBar#' or SEVERITY_COLORS[state]
        option(labelMeter, 'W', labelW)
        option(valueMeter, 'X', useSplit and valueX or '((212+#CardShiftX#)*#UiScale#)')
        option(valueMeter, 'W', useSplit and valueW or (missing and '(106*#UiScale#)' or valueW))
        option(labelMeter, 'Text', labelText)
        option(labelMeter, 'FontColor', missing and '#ColorMuted#' or '#ColorSecondary#')
        option(valueMeter, 'Text', valueText)
        option(valueMeter, 'FontColor', SEVERITY_COLORS[state])
        option(subMeter, 'Text', subText)
        option(subMeter, 'W', '(68*#UiScale#)')
        option(subMeter, 'Hidden', useSplit and '0' or '1')
        option(barMeter, 'BarColor', barColor)
        variable('BarFillColorDisk' .. suffix, barColor)
        option(labelMeter, 'ToolTipText', tooltip)
        option(valueMeter, 'ToolTipText', tooltip)
        option(subMeter, 'ToolTipText', tooltip)
        option(barMeter, 'ToolTipText', tooltip)
        option(barShapeMeter, 'ToolTipText', tooltip)

        if lastMissing[suffix] ~= missing then
            local actionBang = missing and '!DisableMouseAction' or '!EnableMouseAction'
            local cursor = missing and '0' or '1'
            for _, m in ipairs({labelMeter, valueMeter, subMeter, barMeter, barShapeMeter}) do
                SKIN:Bang(actionBang, m, 'LeftMouseUpAction')
                option(m, 'MouseActionCursor', cursor)
            end
            lastMissing[suffix] = missing
        end
    end
    return 0
end

function Update()
    return refresh(true)
end

local function toggleSetting(key, newValue)
    local settings = contextMenu().ensureUserSettings(SKIN)
    if settings ~= '' then
        SKIN:Bang('!WriteKeyValue', 'Variables', key, newValue, settings)
    end
    SKIN:Bang('!SetVariable', key, newValue)
    if key == 'DiskBinaryUnits' then
        local rootCfg = SKIN:GetVariable('ROOTCONFIG', 'SlateHUD')
        if rootCfg and rootCfg ~= '' then
            SKIN:Bang('!SetVariable', 'DiskBinaryUnits', newValue, rootCfg .. '\\Network')
        end
    elseif key == 'DiskLogScale' then
        local logFlag = newValue == '1' and '1' or '0'
        local maxAct = SKIN:GetVariable('DiskActivityMax', '200000000')
        SKIN:Bang('!SetOption', 'measureDiskReadBar', 'Formula',
            '(' .. logFlag .. '=1 ? (measureDiskRead<=16384 ? (measureDiskRead>0 ? 2 : 0) : Clamp((Log(measureDiskRead/16384)/Log(Max(' .. maxAct .. '/16384,2)))*100,0,100)) : Clamp((measureDiskRead/Max(' .. maxAct .. ',1))*100,0,100))')
        SKIN:Bang('!SetOption', 'measureDiskWriteBar', 'Formula',
            '(' .. logFlag .. '=1 ? (measureDiskWrite<=16384 ? (measureDiskWrite>0 ? 2 : 0) : Clamp((Log(measureDiskWrite/16384)/Log(Max(' .. maxAct .. '/16384,2)))*100,0,100)) : Clamp((measureDiskWrite/Max(' .. maxAct .. ',1))*100,0,100))')
    end
    refresh(false)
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

function ApplyStyle()
    lastStyle = nil
    refresh(false)
    SKIN:Bang('!UpdateMeter', '*')
    SKIN:Bang('!Redraw')
end

function OpenUsageMenu()
    local cm = contextMenu()
    if not cm or not cm.openCustom then return end
    cm.openCustom(SKIN, {
        {'Reset session disk I/O', '[!CommandMeasure MeasureDriveStatus "ResetSessionIO()"]'},
        {"Reset today's disk I/O", '[!CommandMeasure MeasureDriveStatus "ResetDailyIO()"]'},
        {'Open disk usage log', '[!CommandMeasure MeasureDriveStatus "OpenUsageLog()"]'},
        {'---', '[]'},
        {'Cancel', '[]'}
    })
end

function ResetSessionIO()
    if helperUsageLive then
        SKIN:Bang('!CommandMeasure', 'MeasureUsageBridge', 'usagereset disk session')
        sessionRead, sessionWrite = 0, 0
    else
        if not usageLoaded then loadDailyUsage() end
        sessionRead, sessionWrite = 0, 0
    end
    local binary = tostring(SKIN:GetVariable('DiskBinaryUnits', '1')) ~= '0'
    local sessStr = FormatDiskIO(0, binary)
    local dayStr = FormatDiskIO(dailyWrite, binary)
    local text = sessStr .. ' / ' .. dayStr
    local tip = buildWrittenTooltip(binary)
    variable('DiskWrittenText', text)
    variable('DiskWrittenSess', sessStr)
    variable('DiskWrittenDay', dayStr)
    syncWrittenDisplay(isModern())
    variable('DiskWrittenTooltip', tip)
    SKIN:Bang('!UpdateMeter', 'meterLabelWritten')
    SKIN:Bang('!UpdateMeter', 'meterValueWritten')
    SKIN:Bang('!UpdateMeter', 'meterSubWritten')
    SKIN:Bang('!Redraw')
end

function ResetDailyIO()
    if helperUsageLive then
        SKIN:Bang('!CommandMeasure', 'MeasureUsageBridge', 'usagereset disk daily')
        sessionRead, sessionWrite = 0, 0
        dailyRead, dailyWrite = 0, 0
        lastDrivesText = ''
    else
        if not usageLoaded then loadDailyUsage() end
        usageDate = currentUsageDay()
        sessionRead, sessionWrite = 0, 0
        dailyRead, dailyWrite = 0, 0
        historyEntries[usageDate] = {a = 0, b = 0}
        pastSums = historyMod().pastTotals(historyEntries, usageDate)
        saveDailyUsage(os.time())
    end
    local binary = tostring(SKIN:GetVariable('DiskBinaryUnits', '1')) ~= '0'
    local zeroStr = FormatDiskIO(0, binary)
    local text = zeroStr .. ' / ' .. zeroStr
    local tip = buildWrittenTooltip(binary)
    variable('DiskWrittenText', text)
    variable('DiskWrittenSess', zeroStr)
    variable('DiskWrittenDay', zeroStr)
    syncWrittenDisplay(isModern())
    variable('DiskWrittenTooltip', tip)
    SKIN:Bang('!UpdateMeter', 'meterLabelWritten')
    SKIN:Bang('!UpdateMeter', 'meterValueWritten')
    SKIN:Bang('!UpdateMeter', 'meterSubWritten')
    SKIN:Bang('!Redraw')
end

function OpenUsageLog()
    if helperUsageLive then
        SKIN:Bang('!CommandMeasure', 'MeasureUsageBridge', 'usageopen disk')
        return
    end
    if not usageLoaded then loadDailyUsage() end
    local path = historyFilePath()
    if not store().read(path) or
        math.floor(dailyRead or 0) ~= math.floor(savedDailyRead or 0) or
        math.floor(dailyWrite or 0) ~= math.floor(savedDailyWrite or 0) then
        saveDailyUsage(os.time())
    end
    SKIN:Bang('["' .. path .. '"]')
end
