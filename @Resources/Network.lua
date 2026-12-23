-- WebParser handles periodic requests; failures back off independently per family.
local failures, identity, pingReady, pingStarted, lastRefresh
local providers, selected, attempted, pending
local pingEnabled, ctxMenu, fileStore, usageHist
local downPeak, upPeak, lastDownPeak, lastUpPeak, lastDownPeakNum, lastUpPeakNum, lastCeilings, copyFlash
local pingSamples, lastJitterSuffix, lastPingTooltip
local sessionRx, sessionTx, dailyRx, dailyTx, usageDate, lastUsageSave, lastDataText, lastDataTooltip, lastDataTooltipAt
local savedDailyRx, savedDailyTx, savedUsageDate, resolvedUsagePath, legacyUsagePath, resolvedHistoryPath = 0, 0, nil, nil, nil, nil
local historyEntries, pastSums = {}, {d7a = 0, d7b = 0, d30a = 0, d30b = 0, alla = 0, allb = 0}
local helperUsageLive, lastUsageRaw, lastUsageSnap, cachedOpts, usageLoaded = false, nil, nil, {}, false
local USAGE_SAVE_INTERVAL, USAGE_DIRTY_BYTES = 300, 1024
local CSV_HEADER = 'Date,DownBytes,UpBytes,DownGiB,UpGiB'
local lastVpnDnsLabel, lastVpnDnsText, lastVpnDnsTooltip, lastVpnActive
local lastNetRaw, lastNetCustomDns, lastIdentityAt, cachedVars = nil, nil, nil, {}
local cachedUsageDay, cachedUsageHour, nextUsageDayCheck, loadedAt = nil, nil, 0, nil
local DAYS_IN_MONTH = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31}
local activeDnsRaw, activeDnsMode, lastStyle = '', '', nil
local MAX_CUSTOM_DNS = 10
local DNS_PRESETS = {
    {name = 'Automatic (DHCP)', mode = 'auto'},
    {name = 'Cloudflare', primary = '1.1.1.1', secondary = '1.0.0.1'},
    {name = 'Google', primary = '8.8.8.8', secondary = '8.8.4.4'},
    {name = 'Quad9', primary = '9.9.9.9', secondary = '149.112.112.112'},
    {name = 'AdGuard', primary = '94.140.14.14', secondary = '94.140.15.15'},
    {name = 'OpenDNS', primary = '208.67.222.222', secondary = '208.67.220.220'},
    {name = 'Control D', primary = '76.76.2.0', secondary = '76.76.10.0'}
}
local scriptDir = type(debug) == 'table' and debug.getinfo and (debug.getinfo(1, 'S').source:match('^@?(.*[/\\])') or '') or ''

local function set(name, value)
    value = tostring(value)
    if cachedVars[name] == value then return end
    cachedVars[name] = value
    SKIN:Bang('!SetVariable', name, value)
end

local function setOption(meter, key, value)
    local id = meter .. ':' .. key
    value = tostring(value)
    if cachedOpts[id] == value then return end
    cachedOpts[id] = value
    SKIN:Bang('!SetOption', meter, key, value)
end

local function usesBinaryUnits()
    return tostring(SKIN:GetVariable('DiskBinaryUnits', '1')) ~= '0'
end

local function render()
    SKIN:Bang('!UpdateMeasureGroup', 'NetworkDisplay')
    SKIN:Bang('!UpdateMeterGroup', 'NetworkUI')
    SKIN:Bang('!Redraw')
end

local function lookup(family)
    return family == 4 and 'measureIPv4Lookup' or 'measureIPv6Lookup'
end

local function networkIdentity()
    return table.concat({
        SKIN:GetMeasure('measureAdapterID'):GetStringValue(),
        SKIN:GetMeasure('measureLANIP'):GetStringValue(),
        tostring(SKIN:GetMeasure('measureConnectivityV4'):GetValue()),
        tostring(SKIN:GetMeasure('measureConnectivityV6'):GetValue())
    }, '|')
end

local function validIPv4(address)
    local a, b, c, d = address:match('^(%d+)%.(%d+)%.(%d+)%.(%d+)$')
    if not a then return false end
    for _, part in ipairs({a, b, c, d}) do
        if #part > 3 or tonumber(part) > 255 then return false end
    end
    return true
end

local function validIPv6(address)
    if not address:find(':', 1, true) or address:find('[^%x:.]') then return false end
    -- An embedded IPv4 suffix occupies two 16-bit groups.
    if address:find('.', 1, true) then
        local prefix, suffix = address:match('^(.*:)([^:]+)$')
        if not prefix or not validIPv4(suffix) then return false end
        address = prefix .. '0:0'
    end
    local compression = address:find('::', 1, true)
    if address:find(':::', 1, true) then return false end
    if address:sub(1, 1) == ':' and address:sub(1, 2) ~= '::' then return false end
    if address:sub(-1) == ':' and address:sub(-2) ~= '::' then return false end
    if compression and address:find('::', compression + 2, true) then return false end
    if not compression and (address:sub(1, 1) == ':' or address:sub(-1) == ':') then return false end
    local count = 0
    for group in address:gmatch('[^:]+') do
        if #group > 4 then return false end
        count = count + 1
    end
    return (compression and count < 8) or (not compression and count == 8)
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
    local custom = SKIN and SKIN.GetVariable and SKIN:GetVariable('NetUsageFile', '') or ''
    if custom ~= '' then
        resolvedUsagePath = custom
        legacyUsagePath = nil
        return resolvedUsagePath
    end
    local base = SKIN:GetVariable('@', '')
    if base == '' then base = scriptDir end
    legacyUsagePath = base .. 'Cache/net-usage.txt'
    if not base:find('.scratch-', 1, true) then
        local localApp = os.getenv('LOCALAPPDATA')
        if localApp and localApp ~= '' then
            local target = localApp .. '\\SlateHUD\\Cache\\net-usage.txt'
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
    local custom = SKIN and SKIN.GetVariable and SKIN:GetVariable('NetHistoryFile', '') or ''
    resolvedHistoryPath = historyMod().historyPath(usageFilePath(), custom, 'net-history.csv')
    return resolvedHistoryPath
end

local function formatBytes(bytes, binary)
    if binary == nil then binary = usesBinaryUnits() end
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
    dailyRx, dailyTx = 0, 0
    historyEntries = historyMod().load(historyFilePath(), store())
    local primary = usageFilePath()
    local raw = store().read(primary)
    if (not raw or raw == '') and legacyUsagePath and legacyUsagePath ~= primary then
        raw = store().read(legacyUsagePath)
    end
    if raw and raw ~= '' then
        local savedDate = raw:match('DATE=([^\r\n]+)')
        local txtRx = tonumber(raw:match('RX=([%d.]+)')) or 0
        local txtTx = tonumber(raw:match('TX=([%d.]+)')) or 0
        if savedDate == today then
            local csvToday = historyEntries[today]
            dailyRx = math.max(csvToday and csvToday.a or 0, txtRx)
            dailyTx = math.max(csvToday and csvToday.b or 0, txtTx)
        elseif savedDate and savedDate:match('^%d%d%d%d%-%d%d%-%d%d$') and (txtRx > 0 or txtTx > 0) then
            local prev = historyEntries[savedDate]
            historyEntries[savedDate] = {
                a = math.max(prev and prev.a or 0, txtRx),
                b = math.max(prev and prev.b or 0, txtTx)
            }
            historyMod().save(historyFilePath(), CSV_HEADER, historyEntries, store())
        end
    elseif historyEntries[today] then
        dailyRx = historyEntries[today].a or 0
        dailyTx = historyEntries[today].b or 0
    end
    pastSums = historyMod().pastTotals(historyEntries, today)
    savedDailyRx, savedDailyTx, savedUsageDate = dailyRx, dailyTx, usageDate
    usageLoaded = true
end

local function saveDailyUsage(now)
    local target = usageFilePath()
    local dateStr = usageDate or currentUsageDay()
    local body = string.format('DATE=%s\nRX=%.0f\nTX=%.0f\n', dateStr, dailyRx or 0, dailyTx or 0)
    historyEntries[dateStr] = {a = dailyRx or 0, b = dailyTx or 0}
    historyMod().save(historyFilePath(), CSV_HEADER, historyEntries, store())
    if store().write(target, body) then
        savedDailyRx, savedDailyTx, savedUsageDate = dailyRx or 0, dailyTx or 0, dateStr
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
        sessRx = tonumber(raw:match('SESS_NET_RX=(%d+)')) or 0,
        sessTx = tonumber(raw:match('SESS_NET_TX=(%d+)')) or 0,
        dayRx = tonumber(raw:match('DAY_NET_RX=(%d+)')) or 0,
        dayTx = tonumber(raw:match('DAY_NET_TX=(%d+)')) or 0,
        h7rx = tonumber(raw:match('HIST_NET_7RX=(%d+)')) or 0,
        h7tx = tonumber(raw:match('HIST_NET_7TX=(%d+)')) or 0,
        h30rx = tonumber(raw:match('HIST_NET_30RX=(%d+)')) or 0,
        h30tx = tonumber(raw:match('HIST_NET_30TX=(%d+)')) or 0,
        hallrx = tonumber(raw:match('HIST_NET_ALLRX=(%d+)')) or 0,
        halltx = tonumber(raw:match('HIST_NET_ALLTX=(%d+)')) or 0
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

local function buildDataTooltip(binary)
    if binary == nil then binary = usesBinaryUnits() end
    local ps = pastSums or {d7a = 0, d7b = 0, d30a = 0, d30b = 0, alla = 0, allb = 0}
    local drx, dtx = dailyRx or 0, dailyTx or 0
    local rx7, tx7 = ps.d7a + drx, ps.d7b + dtx
    local rx30, tx30 = ps.d30a + drx, ps.d30b + dtx
    local rxa, txa = ps.alla + drx, ps.allb + dtx
    return 'Session: ' .. formatBytes(sessionRx or 0, binary) .. ' down / ' .. formatBytes(sessionTx or 0, binary) ..
        ' up#CRLF#Today: ' .. formatBytes(drx, binary) .. ' down / ' .. formatBytes(dtx, binary) ..
        ' up#CRLF#7 days: ' .. formatBytes(rx7 + tx7, binary) .. ' (' .. formatBytes(rx7, binary) .. ' down / ' .. formatBytes(tx7, binary) ..
        ' up)#CRLF#30 days: ' .. formatBytes(rx30 + tx30, binary) .. ' (' .. formatBytes(rx30, binary) .. ' down / ' .. formatBytes(tx30, binary) ..
        ' up)#CRLF#All time: ' .. formatBytes(rxa + txa, binary) .. ' (' .. formatBytes(rxa, binary) .. ' down / ' .. formatBytes(txa, binary) ..
        ' up)#CRLF#Click for options'
end

function FlushUsage()
    if helperUsageLive then
        SKIN:Bang('!CommandMeasure', 'MeasureUsageBridge', 'usageflush')
        return
    end
    if not usageLoaded then return end
    local dateStr = usageDate or currentUsageDay()
    if dateStr ~= savedUsageDate or
        math.floor(dailyRx or 0) ~= math.floor(savedDailyRx or 0) or
        math.floor(dailyTx or 0) ~= math.floor(savedDailyTx or 0) then
        saveDailyUsage(os.time())
    end
end

local function userSettingsPath()
    return contextMenu().ensureUserSettings(SKIN)
end

local function trim(text)
    if text == nil then return '' end
    return tostring(text):match('^%s*(.-)%s*$') or ''
end

local function sanitizeDnsLabel(text)
    local s = trim(text):gsub('[\r\n\t|;"#%[%]]+', ' '):gsub('%s+', ' ')
    s = trim(s)
    if #s > 24 then s = trim(s:sub(1, 24)) end
    return s
end

local function validDnsIp(address)
    local s = trim(address)
    if s == '' then return false end
    return validIPv4(s) or validIPv6(s)
end

local function parseCustomDns(raw)
    local list = {}
    if type(raw) ~= 'string' or raw == '' then return list end
    for entry in raw:gmatch('[^;]+') do
        if #list >= MAX_CUSTOM_DNS then break end
        local label, ips = entry:match('^([^|]+)|(.+)$')
        if label and ips then
            label = sanitizeDnsLabel(label)
            local primary, secondary = ips:match('^([^,]+),(.+)$')
            if not primary then
                primary = trim(ips)
                secondary = ''
            else
                primary = trim(primary)
                secondary = trim(secondary)
            end
            if label ~= '' and validDnsIp(primary) then
                if secondary ~= '' and not validDnsIp(secondary) then
                    secondary = ''
                elseif secondary ~= '' and (validIPv4(primary) ~= validIPv4(secondary)) then
                    secondary = ''
                end
                list[#list + 1] = {name = label, primary = primary, secondary = secondary}
            end
        end
    end
    return list
end

local function serializeCustomDns(list)
    local parts = {}
    for i = 1, math.min(#list, MAX_CUSTOM_DNS) do
        local item = list[i]
        local ips = item.primary
        if item.secondary and item.secondary ~= '' then
            ips = ips .. ',' .. item.secondary
        end
        parts[#parts + 1] = item.name .. '|' .. ips
    end
    return table.concat(parts, ';')
end

local function menuTitle(text, active)
    local s = active and ('* ' .. text) or text
    if #s > 30 then s = s:sub(1, 27) .. '...' end
    return s
end

local function networkExtraMenuItems()
    local hist = SKIN:GetVariable('NetHistory', '0') == '1' and 'On' or 'Off'
    local ping = SKIN:GetVariable('NetPingEnabled', '0') == '1' and 'On' or 'Off'
    local scaleMode = SKIN:GetVariable('NetAutoScale', '1') == '1' and 'Auto' or 'Fixed'
    local host = SKIN:GetVariable('NetPingHost', SKIN:GetVariable('pingHost', '1.1.1.1'))
    local pingTitle = 'Ping target: ' .. host
    if #pingTitle > 30 then pingTitle = pingTitle:sub(1, 27) .. '...' end
    return {
        {'Toggle traffic history (' .. hist .. ')', '[!CommandMeasure measureNetwork "ToggleHistory()"]'},
        {'Toggle ping monitoring (' .. ping .. ')', '[!CommandMeasure measureNetwork "TogglePing()"]'},
        {'Switch traffic scale (' .. scaleMode .. ')', '[!CommandMeasure measureNetwork "ToggleScale()"]'},
        {pingTitle, '[!CommandMeasure measureNetwork "CyclePingHost()"]'},
        {'Data usage...', '[!CommandMeasure measureNetwork "OpenUsageResetMenu()"]'},
        {'DNS server...', '[!CommandMeasure measureNetwork "OpenDnsPicker()"]'}
    }
end

local function syncContextMenu(skipSuite)
    if not skipSuite then contextMenu().syncSuite(SKIN, setOption) end
    local extras = networkExtraMenuItems()
    for i = 1, #extras do
        setOption('Rainmeter', 'ContextTitle' .. tostring(12 + i), extras[i][1])
    end
end

function SuiteMenu()
    local cm = contextMenu()
    if cm and cm.openSuite then
        cm.openSuite(SKIN, networkExtraMenuItems())
    end
end

local function dnsMatchesEntry(ip, entry)
    if not ip or ip == '' or not entry then return false end
    local lower = ip:lower()
    if entry.primary and entry.primary:lower() == lower then return true end
    if entry.secondary and entry.secondary ~= '' and entry.secondary:lower() == lower then return true end
    return false
end

function OpenDnsPicker()
    local cm = contextMenu()
    if not cm or not cm.openCustom then return end
    local items = {}
    local staticMatch = false
    local custom = parseCustomDns(SKIN:GetVariable('NetCustomDns', ''))
    for i = 2, #DNS_PRESETS do
        if dnsMatchesEntry(activeDnsRaw, DNS_PRESETS[i]) then staticMatch = true; break end
    end
    if not staticMatch then
        for i = 1, #custom do
            if dnsMatchesEntry(activeDnsRaw, custom[i]) then staticMatch = true; break end
        end
    end

    for i = 1, #DNS_PRESETS do
        local p = DNS_PRESETS[i]
        local active = false
        local label = p.name
        if p.mode == 'auto' then
            active = (activeDnsMode == 'dhcp' and not staticMatch)
        else
            label = p.name .. ' (' .. p.primary .. ')'
            active = dnsMatchesEntry(activeDnsRaw, p)
        end
        items[#items + 1] = {
            menuTitle(label, active),
            '[!CommandMeasure measureNetwork "SelectDnsPreset(' .. i .. ')"]'
        }
    end

    items[#items + 1] = {'---', '[]'}
    for i = 1, #custom do
        local c = custom[i]
        local label = (c.name ~= c.primary) and (c.name .. ' (' .. c.primary .. ')') or c.primary
        items[#items + 1] = {
            menuTitle(label, dnsMatchesEntry(activeDnsRaw, c)),
            '[!CommandMeasure measureNetwork "SelectCustomDns(' .. i .. ')"]'
        }
    end
    if #custom > 0 then
        items[#items + 1] = {'---', '[]'}
    end
    items[#items + 1] = {'Add custom DNS...', '[!CommandMeasure measureNetwork "PromptAddCustomDns()"]'}
    if #custom > 0 then
        items[#items + 1] = {'Remove custom DNS...', '[!CommandMeasure measureNetwork "OpenRemoveDnsPicker()"]'}
    end
    cm.openCustom(SKIN, items)
end

local function applyDnsSetting(primary, secondary)
    if primary == 'auto' then
        SKIN:Bang('!CommandMeasure', 'MeasureNetworkBridge', 'setdns auto')
    elseif secondary and secondary ~= '' then
        SKIN:Bang('!CommandMeasure', 'MeasureNetworkBridge', 'setdns ' .. primary .. ' ' .. secondary)
    else
        SKIN:Bang('!CommandMeasure', 'MeasureNetworkBridge', 'setdns ' .. primary)
    end
end

function SelectDnsPreset(index)
    local p = DNS_PRESETS[tonumber(index) or 0]
    if not p then return end
    if p.mode == 'auto' then
        applyDnsSetting('auto')
    else
        applyDnsSetting(p.primary, p.secondary)
    end
end

function SelectCustomDns(index)
    local custom = parseCustomDns(SKIN:GetVariable('NetCustomDns', ''))
    local c = custom[tonumber(index) or 0]
    if not c then return end
    applyDnsSetting(c.primary, c.secondary)
end

function PromptAddCustomDns()
    set('NetDnsInput', '')
    SKIN:Bang('!SetOption', 'MeasureDnsInput', 'DefaultValue', '')
    SKIN:Bang('!UpdateMeasure', 'MeasureDnsInput')
    SKIN:Bang('!CommandMeasure', 'MeasureDnsInput', 'ExecuteBatch 1')
end

function SaveCustomDns()
    local raw = trim(SKIN:GetVariable('NetDnsInput', ''))
    set('NetDnsInput', '')
    if raw == '' then return end

    local labelPart, ipPart = raw:match('^(.-)=(.+)$')
    local label, ipsText
    if labelPart and ipPart then
        label = sanitizeDnsLabel(labelPart)
        ipsText = trim(ipPart)
    else
        label = ''
        ipsText = raw
    end

    local ipTokens = {}
    for token in ipsText:gmatch('[^,%s]+') do
        ipTokens[#ipTokens + 1] = trim(token)
    end
    if #ipTokens < 1 or #ipTokens > 2 then return end
    local primary = ipTokens[1]
    local secondary = ipTokens[2] or ''
    if not validDnsIp(primary) then return end
    if secondary ~= '' and (not validDnsIp(secondary) or validIPv4(primary) ~= validIPv4(secondary)) then
        return
    end
    if label == '' then
        label = sanitizeDnsLabel(primary)
    end
    if label == '' then return end

    local custom = parseCustomDns(SKIN:GetVariable('NetCustomDns', ''))
    local updated = false
    for i = 1, #custom do
        if custom[i].name:lower() == label:lower() or custom[i].primary:lower() == primary:lower() then
            custom[i] = {name = label, primary = primary, secondary = secondary}
            updated = true
            break
        end
    end
    if not updated then
        if #custom >= MAX_CUSTOM_DNS then return end
        custom[#custom + 1] = {name = label, primary = primary, secondary = secondary}
    end

    local serialized = serializeCustomDns(custom)
    SKIN:Bang('!WriteKeyValue', 'Variables', 'NetCustomDns', serialized, userSettingsPath())
    set('NetCustomDns', serialized)
    applyDnsSetting(primary, secondary)
end

function OpenRemoveDnsPicker()
    local cm = contextMenu()
    if not cm or not cm.openCustom then return end
    local custom = parseCustomDns(SKIN:GetVariable('NetCustomDns', ''))
    local items = {}
    for i = 1, #custom do
        items[#items + 1] = {
            menuTitle('Remove: ' .. custom[i].name, false),
            '[!CommandMeasure measureNetwork "RemoveCustomDns(' .. i .. ')"]'
        }
    end
    items[#items + 1] = {'---', '[]'}
    items[#items + 1] = {'Cancel', '[]'}
    cm.openCustom(SKIN, items)
end

function RemoveCustomDns(index)
    local idx = tonumber(index) or 0
    local custom = parseCustomDns(SKIN:GetVariable('NetCustomDns', ''))
    if idx < 1 or idx > #custom then return end
    table.remove(custom, idx)
    local serialized = serializeCustomDns(custom)
    SKIN:Bang('!WriteKeyValue', 'Variables', 'NetCustomDns', serialized, userSettingsPath())
    set('NetCustomDns', serialized)
end

function UpdateTrafficPeak(currentBytes, prevPeak, fixedLimit, autoScale, floorBytes)
    floorBytes = floorBytes or 10240
    if not autoScale and fixedLimit and fixedLimit > 0 then
        return fixedLimit
    end
    return math.max(currentBytes or 0, (prevPeak or 0) * 0.88, floorBytes)
end

local function formatRate(value, binary)
    if binary == nil then binary = usesBinaryUnits() end
    local k = binary and 1024 or 1000
    local m = k * k
    if value >= m then return string.format('%.1f MB/s', value / m) end
    return string.format('%.1f %s', value / k, binary and 'KB/s' or 'kB/s')
end

local function syncTrafficScale(updateBars)
    local autoScale = SKIN:GetVariable('NetAutoScale', '1') == '1'
    local netInMeasure = SKIN:GetMeasure('measureNetIn')
    local netOutMeasure = SKIN:GetMeasure('measureNetOut')
    local netIn = netInMeasure and netInMeasure:GetValue() or 0
    local netOut = netOutMeasure and netOutMeasure:GetValue() or 0
    local fixedDown = tonumber(SKIN:GetVariable('maxDownload', '125000000')) or 0
    local fixedUp = tonumber(SKIN:GetVariable('maxUpload', '125000000')) or 0

    downPeak = UpdateTrafficPeak(netIn, downPeak, fixedDown, autoScale, 10240)
    upPeak = UpdateTrafficPeak(netOut, upPeak, fixedUp, autoScale, 10240)

    local downStr = string.format('%.0f', downPeak)
    local upStr = string.format('%.0f', upPeak)
    local downChanged = updateBars or not lastDownPeakNum or downPeak == 10240 or
        math.abs(downPeak - lastDownPeakNum) >= lastDownPeakNum * 0.02
    local upChanged = updateBars or not lastUpPeakNum or upPeak == 10240 or
        math.abs(upPeak - lastUpPeakNum) >= lastUpPeakNum * 0.02
    if downChanged and lastDownPeak ~= downStr then
        lastDownPeak, lastDownPeakNum = downStr, downPeak
        set('NetDownPeak', downStr)
    end
    if upChanged and lastUpPeak ~= upStr then
        lastUpPeak, lastUpPeakNum = upStr, upPeak
        set('NetUpPeak', upStr)
    end
    if downChanged or upChanged or not lastCeilings then
        local ceilings = 'Down ' .. formatRate(lastDownPeakNum or downPeak) .. ' / Up ' .. formatRate(lastUpPeakNum or upPeak)
        if lastCeilings ~= ceilings then
            lastCeilings = ceilings
            set('NetScaleCeilings', ceilings)
        end
    end
    if updateBars then
        SKIN:Bang('!UpdateMeasure', 'measureNetInBar')
        SKIN:Bang('!UpdateMeasure', 'measureNetOutBar')
    end
end

local function isModern()
    return tostring(SKIN and SKIN.GetVariable and SKIN:GetVariable('StatCardStyle', 'modern') or 'modern'):lower() ~= 'classic'
end

local function stylePos(x, y)
    return '((' .. x .. '+#CardShiftX#)*#UiScale#)', '((' .. y .. '+#CardShiftY#)*#UiScale#)'
end

local function syncPingLayout(modern)
    local pingOn = SKIN:GetVariable('NetPingEnabled', '0') == '1'
    local hasJitter = modern and (SKIN:GetVariable('NetPingJitterShort', '') ~= '')
    local pingText = cachedVars['NetPingText'] or SKIN:GetVariable('NetPingText', 'Checking...')
    local suffix = lastJitterSuffix or ''
    setOption('meterPingValue', 'X', hasJitter and '((184+#CardShiftX#)*#UiScale#)' or '((212+#CardShiftX#)*#UiScale#)')
    setOption('meterPingValue', 'W', hasJitter and '(68*#UiScale#)' or '(96*#UiScale#)')
    setOption('meterPingValue', 'Text', modern and pingText or (pingText .. suffix))
    setOption('meterPingSub', 'Hidden', (pingOn and hasJitter) and '0' or '1')
    setOption('meterPingValue', 'StringAlign', 'Right')
    setOption('meterPingSub', 'StringAlign', 'Right')
end

local function syncDataDisplay(modern)
    if modern then
        local sess = cachedVars['NetDataSess'] or SKIN:GetVariable('NetDataSess', '0.0 MB')
        setOption('meterDataValue', 'Text', sess)
    else
        local full = cachedVars['NetDataText'] or SKIN:GetVariable('NetDataText', '0.0 MB / 0.0 MB')
        setOption('meterDataValue', 'Text', full)
    end
end

local function applyStyleLayout(modern)
    if lastStyle == modern then return false end
    lastStyle = modern
    setOption('meterConnSectionLabel', 'Hidden', modern and '0' or '1')

    if modern then
        local ux, uy = stylePos(26, 54)
        setOption('meterUploadLabel', 'X', ux); setOption('meterUploadLabel', 'Y', uy)
        setOption('meterUploadBar', 'Y', '((' .. 69 .. '+#CardShiftY#)*#UiScale#)')
        setOption('meterBarShapeUpload', 'Y', '((' .. 69 .. '+#CardShiftY#)*#UiScale#)')
        local dx, dy = stylePos(26, 78)
        setOption('meterDownloadLabel', 'X', dx); setOption('meterDownloadLabel', 'Y', dy)
        setOption('meterDownloadBar', 'Y', '((' .. 93 .. '+#CardShiftY#)*#UiScale#)')
        setOption('meterBarShapeDownload', 'Y', '((' .. 93 .. '+#CardShiftY#)*#UiScale#)')
        setOption('meterSeperator', 'Shape', 'Line ((26+#CardShiftX#)*#UiScale#),((104+#CardShiftY#)*#UiScale#),((212+#CardShiftX#)*#UiScale#),((104+#CardShiftY#)*#UiScale#)| StrokeWidth 1 | Stroke Color #ColorDivider#')
        setOption('meterIPLabel', 'Y', '((' .. 123 .. '+#CardShiftY#)*#UiScale#)')
        setOption('meterLANLabel', 'Y', '((' .. 138 .. '+#CardShiftY#)*#UiScale#)')
        setOption('meterIPv6Label', 'Y', '((' .. 153 .. '+#CardShiftY#)*#UiScale#)')
        setOption('meterVpnDnsLabel', 'Y', '((' .. 168 .. '+#CardShiftY#)*#UiScale#)')
        setOption('meterPingLabel', 'Y', '((' .. 183 .. '+#CardShiftY#)*#UiScale#)')
        setOption('MeasureDnsInput', 'Y', '((' .. 166 .. '+#CardShiftY#)*#UiScale#)')
        setOption('meterDataLabel', 'Y', '((188+15*#NetPingEnabled#+#CardShiftY#)*#UiScale#)')
        setOption('meterDataTag', 'Y', '((190+15*#NetPingEnabled#+#CardShiftY#)*#UiScale#)')
        setOption('meterDataValue', 'X', '((152+#CardShiftX#)*#UiScale#)')
        setOption('meterDataValue', 'Y', '((188+15*#NetPingEnabled#+#CardShiftY#)*#UiScale#)')
        setOption('meterDataValue', 'W', '(64*#UiScale#)')
        syncDataDisplay(true)
        setOption('meterSubData', 'Y', '((189+15*#NetPingEnabled#+#CardShiftY#)*#UiScale#)')
        setOption('meterSubData', 'Hidden', '0')
    else
        setOption('meterIPLabel', 'Y', '((' .. 54 .. '+#CardShiftY#)*#UiScale#)')
        setOption('meterLANLabel', 'Y', '((' .. 69 .. '+#CardShiftY#)*#UiScale#)')
        setOption('meterIPv6Label', 'Y', '((' .. 84 .. '+#CardShiftY#)*#UiScale#)')
        setOption('meterVpnDnsLabel', 'Y', '((' .. 99 .. '+#CardShiftY#)*#UiScale#)')
        setOption('meterPingLabel', 'Y', '((' .. 114 .. '+#CardShiftY#)*#UiScale#)')
        setOption('MeasureDnsInput', 'Y', '((' .. 97 .. '+#CardShiftY#)*#UiScale#)')
        setOption('meterSeperator', 'Shape', 'Line ((26+#CardShiftX#)*#UiScale#),((126+15*#NetPingEnabled#+#CardShiftY#)*#UiScale#),((212+#CardShiftX#)*#UiScale#),((126+15*#NetPingEnabled#+#CardShiftY#)*#UiScale#)| StrokeWidth 1 | Stroke Color #ColorDivider#')
        setOption('meterUploadLabel', 'Y', '((133+15*#NetPingEnabled#+#CardShiftY#)*#UiScale#)')
        setOption('meterUploadBar', 'Y', '((148+15*#NetPingEnabled#+#CardShiftY#)*#UiScale#)')
        setOption('meterBarShapeUpload', 'Y', '((148+15*#NetPingEnabled#+#CardShiftY#)*#UiScale#)')
        setOption('meterDownloadLabel', 'Y', '((157+15*#NetPingEnabled#+#CardShiftY#)*#UiScale#)')
        setOption('meterDownloadBar', 'Y', '((172+15*#NetPingEnabled#+#CardShiftY#)*#UiScale#)')
        setOption('meterBarShapeDownload', 'Y', '((172+15*#NetPingEnabled#+#CardShiftY#)*#UiScale#)')
        setOption('meterDataLabel', 'Y', '((183+15*#NetPingEnabled#+#CardShiftY#)*#UiScale#)')
        setOption('meterDataTag', 'Y', '((185+15*#NetPingEnabled#+#CardShiftY#)*#UiScale#)')
        setOption('meterDataValue', 'X', '((212+#CardShiftX#)*#UiScale#)')
        setOption('meterDataValue', 'Y', '((183+15*#NetPingEnabled#+#CardShiftY#)*#UiScale#)')
        setOption('meterDataValue', 'W', '(126*#UiScale#)')
        syncDataDisplay(false)
        setOption('meterSubData', 'Hidden', '1')
    end
    setOption('meterDataValue', 'StringAlign', 'Right')
    setOption('meterSubData', 'StringAlign', 'Right')
    syncPingLayout(modern)
    return true
end

function ApplyStyle()
    lastStyle = nil
    applyStyleLayout(isModern())
    render()
end

function Initialize()
    failures = {[4] = 0, [6] = 0}
    providers, selected, attempted, pending = {}, {}, {}, {}
    for _, family in ipairs({4, 6}) do
        providers[family] = {
            SKIN:GetVariable('NetIPv' .. family .. 'PrimaryURL'),
            SKIN:GetVariable('NetIPv' .. family .. 'FallbackURL')
        }
        selected[family], attempted[family] = 1, 0
    end
    identity, pingReady, lastRefresh, lastIdentityAt = nil, false, nil, nil
    downPeak, upPeak, lastDownPeak, lastUpPeak, lastDownPeakNum, lastUpPeakNum, lastCeilings, copyFlash = 10240, 10240, nil, nil, nil, nil, nil, {}
    pingSamples, lastJitterSuffix, lastPingTooltip = {}, '', nil
    resolvedUsagePath, legacyUsagePath, resolvedHistoryPath = nil, nil, nil
    sessionRx, sessionTx, lastUsageSave, lastDataText, lastDataTooltip, lastDataTooltipAt = 0, 0, os.time(), nil, nil, nil
    lastVpnDnsLabel, lastVpnDnsText, lastVpnDnsTooltip, lastVpnActive = nil, nil, nil, nil
    lastNetRaw, lastNetCustomDns, cachedVars, cachedOpts = nil, nil, {}, {}
    helperUsageLive, lastUsageRaw, lastUsageSnap, usageLoaded = false, nil, nil, false
    cachedUsageDay, cachedUsageHour, nextUsageDayCheck = nil, nil, 0
    loadedAt = os.time()
    activeDnsRaw, activeDnsMode, lastStyle = '', '', nil
    pingEnabled = SKIN:GetVariable('NetPingEnabled', '1') == '1'
    pingStarted = pingEnabled and os.time() or nil
    set('NetScaleText', SKIN:GetVariable('NetAutoScale', '1') == '1' and 'Auto' or 'Fixed')
    set('NetPingJitterSuffix', '')
    set('NetPingJitterShort', '')
    local host = SKIN:GetVariable('NetPingHost', SKIN:GetVariable('pingHost', '1.1.1.1'))
    set('pingHost', host)
    set('NetPingTooltip', 'Latency to ' .. host .. ' | Click to switch target')
    applyStyleLayout(isModern())
    syncContextMenu(true)
end

function LookupFailed(family)
    attempted[family] = attempted[family] + 1
    selected[family] = selected[family] % #providers[family] + 1
    SKIN:Bang('!SetOption', lookup(family), 'URL', providers[family][selected[family]])
    SKIN:Bang('!CommandMeasure', lookup(family), 'Reset')
    local v4 = SKIN:GetMeasure('measureConnectivityV4'):GetValue()
    local v6 = SKIN:GetMeasure('measureConnectivityV6'):GetValue()
    local label = v4 < 0 and v6 < 0 and 'Offline' or 'Lookup failed'
    if family == 6 and v6 < 0 and v4 >= 0 then label = 'No IPv6' end
    if family == 6 and v6 < 0 then
        pending[6], attempted[6] = nil, 0
        failures[6] = math.min(failures[6] + 1, 5)
        local retry = math.min(60 * 2 ^ (failures[6] - 1), 900)
        SKIN:Bang('!SetOption', lookup(6), 'UpdateRate', tostring(retry))
    elseif attempted[family] < #providers[family] then
        -- Defer until the next script update, after WebParser's worker exits.
        -- Do not spend a backoff step until both services have failed.
        pending[family] = true
        label = 'Checking...'
    else
        pending[family], attempted[family] = nil, 0
        failures[family] = math.min(failures[family] + 1, 5)
        local retry = math.min(60 * 2 ^ (failures[family] - 1), 900)
        SKIN:Bang('!SetOption', lookup(family), 'UpdateRate', tostring(retry))
    end
    set('NetIPv' .. family .. 'Text', label)
    if family == 6 then set('NetIPv6State', label) end
    render()
end

function LookupFinished(family)
    local address = SKIN:GetMeasure(lookup(family)):GetStringValue():match('^%s*(.-)%s*$')
    if not (family == 4 and validIPv4(address) or family == 6 and validIPv6(address)) then
        LookupFailed(family)
        return
    end
    failures[family], attempted[family], pending[family] = 0, 0, nil
    -- Keep the working provider for periodic checks until it fails or is refreshed.
    SKIN:Bang('!SetOption', lookup(family), 'UpdateRate', '900')
    set('NetIPv' .. family .. 'Text', address)
    set('NetIPv' .. family .. 'Last', os.date('%Y-%m-%d %H:%M:%S'))
    if family == 6 then set('NetIPv6State', 'Available') end
    render()
end

function RefreshAll(networkChanged)
    local now = os.time()
    -- Suppress double-click request bursts, but always follow a changed network.
    if not networkChanged and lastRefresh and now - lastRefresh < 2 then return end
    lastRefresh = now
    SKIN:Bang('!UpdateMeasureGroup', 'NetworkIdentity')
    identity = networkIdentity()
    for _, family in ipairs({4, 6}) do
        failures[family], selected[family], attempted[family], pending[family] = 0, 1, 0, nil
        set('NetIPv' .. family .. 'Text', 'Checking...')
        SKIN:Bang('!SetOption', lookup(family), 'URL', providers[family][1])
        SKIN:Bang('!SetOption', lookup(family), 'UpdateRate', '900')
        SKIN:Bang('!CommandMeasure', lookup(family), 'Reset')
        SKIN:Bang('!UpdateMeasure', lookup(family))
        SKIN:Bang('!CommandMeasure', lookup(family), 'Update')
    end
    set('NetIPv6State', 'Checking...')
    if pingEnabled then
        set('NetPingText', 'Checking...')
        syncPingLayout(isModern())
        SKIN:Bang('!SetOption', 'meterPingValue', 'FontColor', SKIN:GetVariable('colorText'))
        pingReady, pingStarted = false, now
        -- Ping has no force-update command. A temporary one-tick rate makes the next
        -- idle plugin update reset its counter; the following tick starts a request.
        SKIN:Bang('!SetOption', 'measurePing', 'UpdateRate', '1')
        SKIN:Bang('!UpdateMeasure', 'measurePing')
    end
    render()
end

function ToggleScale()
    local automatic = SKIN:GetVariable('NetAutoScale', '1') ~= '1'
    local value = automatic and '1' or '0'
    SKIN:Bang('!WriteKeyValue','Variables','NetAutoScale',value,userSettingsPath())
    set('NetAutoScale', value)
    set('NetScaleText', automatic and 'Auto' or 'Fixed')
    syncContextMenu()
    syncTrafficScale(true)
    -- Leave the traffic measures on their one-second cadence.
    render()
end

function CopyValue(kind)
    local value, meter
    if kind == 'ipv4' then
        value = SKIN:GetVariable('NetIPv4Text', '')
        if not validIPv4(value) then return end
        meter = 'meterIPValue'
    elseif kind == 'lan' then
        local m = SKIN:GetMeasure('measureLANIP')
        value = m and m:GetStringValue() or ''
        value = value:match('^%s*(.-)%s*$') or ''
        if value == '' or value == 'N/A' then return end
        meter = 'meterLANValue'
    elseif kind == 'ipv6' then
        value = SKIN:GetVariable('NetIPv6Text', '')
        if not validIPv6(value) then return end
        meter = 'meterIPv6Value'
    else
        return
    end
    copyFlash = copyFlash or {}
    SKIN:Bang('!SetClip', value)
    SKIN:Bang('!SetOption', meter, 'FontColor', SKIN:GetVariable('ColorAccent', '#ColorAccent#'))
    SKIN:Bang('!UpdateMeter', meter)
    SKIN:Bang('!Redraw')
    copyFlash[meter] = os.time() + 2
end

function ToggleHistory()
    local value = SKIN:GetVariable('NetHistory','0') == '1' and '0' or '1'
    SKIN:Bang('!WriteKeyValue','Variables','NetHistory',value,userSettingsPath())
    SKIN:Bang('!SetVariable','NetHistory',value,SKIN:GetVariable('ROOTCONFIG','SlateHUD')..'\\System')
    SKIN:Bang('!Refresh')
end

function TogglePing()
    local value = SKIN:GetVariable('NetPingEnabled','0') == '1' and '0' or '1'
    SKIN:Bang('!WriteKeyValue','Variables','NetPingEnabled',value,userSettingsPath())
    SKIN:Bang('!Refresh')
end

function CyclePingHost()
    local current = SKIN:GetVariable('NetPingHost', SKIN:GetVariable('pingHost', '1.1.1.1'))
    local custom = SKIN:GetVariable('NetPingCustomHost', ''):match('^%s*(.-)%s*$') or ''
    local hosts = {'1.1.1.1', '8.8.8.8'}
    if custom ~= '' and custom ~= '1.1.1.1' and custom ~= '8.8.8.8' then
        hosts[#hosts + 1] = custom
    end
    local nextHost = hosts[1]
    for i, h in ipairs(hosts) do
        if h == current then
            nextHost = hosts[i % #hosts + 1]
            break
        end
    end
    SKIN:Bang('!WriteKeyValue', 'Variables', 'NetPingHost', nextHost, userSettingsPath())
    set('NetPingHost', nextHost)
    set('pingHost', nextHost)
    pingSamples = {}
    lastJitterSuffix = ''
    set('NetPingJitterSuffix', '')
    set('NetPingJitterShort', '')
    syncPingLayout(isModern())
    set('NetPingTooltip', 'Latency to ' .. nextHost .. ' | Click to switch target')
    lastPingTooltip = 'Latency to ' .. nextHost .. ' | Click to switch target'
    SKIN:Bang('!SetOption', 'meterPingLabel', 'Text', 'Ping (' .. nextHost .. ')')
    SKIN:Bang('!SetOption', 'measurePing', 'DestAddress', nextHost)
    syncContextMenu()
    if pingEnabled then
        set('NetPingText', 'Checking...')
        syncPingLayout(isModern())
        SKIN:Bang('!SetOption', 'meterPingValue', 'FontColor', SKIN:GetVariable('colorText'))
        pingReady, pingStarted = false, os.time()
        SKIN:Bang('!SetOption', 'measurePing', 'UpdateRate', '1')
        SKIN:Bang('!UpdateMeasure', 'measurePing')
    end
    render()
end

function OpenUsageResetMenu()
    local cm = contextMenu()
    if not cm or not cm.openCustom then return end
    cm.openCustom(SKIN, {
        {'Reset session data', '[!CommandMeasure measureNetwork "ResetSessionData()"]'},
        {"Reset today's data", '[!CommandMeasure measureNetwork "ResetDailyData()"]'},
        {'Open data usage log', '[!CommandMeasure measureNetwork "OpenUsageLog()"]'},
        {'---', '[]'},
        {'Cancel', '[]'}
    })
end

function OpenUsageLog()
    if helperUsageLive then
        SKIN:Bang('!CommandMeasure', 'MeasureUsageBridge', 'usageopen net')
        return
    end
    if not usageLoaded then loadDailyUsage() end
    local path = historyFilePath()
    if not store().read(path) or
        math.floor(dailyRx or 0) ~= math.floor(savedDailyRx or 0) or
        math.floor(dailyTx or 0) ~= math.floor(savedDailyTx or 0) then
        saveDailyUsage(os.time())
    end
    SKIN:Bang('["' .. path .. '"]')
end

function ResetSessionData()
    if helperUsageLive then
        SKIN:Bang('!CommandMeasure', 'MeasureUsageBridge', 'usagereset net session')
    end
    sessionRx, sessionTx = 0, 0
    local binary = usesBinaryUnits()
    local sessStr = formatBytes(0, binary)
    local dayStr = formatBytes((dailyRx or 0) + (dailyTx or 0), binary)
    local text = sessStr .. ' / ' .. dayStr
    lastDataText = text
    set('NetDataText', text)
    set('NetDataSess', sessStr)
    set('NetDataDay', dayStr)
    syncDataDisplay(isModern())
    local tip = buildDataTooltip(binary)
    lastDataTooltip = tip
    set('NetDataTooltip', tip)
    render()
end

function ResetDailyData()
    if helperUsageLive then
        SKIN:Bang('!CommandMeasure', 'MeasureUsageBridge', 'usagereset net daily')
        sessionRx, sessionTx, dailyRx, dailyTx = 0, 0, 0, 0
    else
        if not usageLoaded then loadDailyUsage() end
        usageDate = currentUsageDay()
        sessionRx, sessionTx, dailyRx, dailyTx = 0, 0, 0, 0
        historyEntries[usageDate] = {a = 0, b = 0}
        pastSums = historyMod().pastTotals(historyEntries, usageDate)
        saveDailyUsage(os.time())
    end
    local binary = usesBinaryUnits()
    local zeroStr = formatBytes(0, binary)
    local text = zeroStr .. ' / ' .. zeroStr
    lastDataText = text
    set('NetDataText', text)
    set('NetDataSess', zeroStr)
    set('NetDataDay', zeroStr)
    syncDataDisplay(isModern())
    local tip = buildDataTooltip(binary)
    lastDataTooltip = tip
    set('NetDataTooltip', tip)
    render()
end

local function updateDataUsage(now)
    local binary = usesBinaryUnits()
    local autoScaleMode = binary and '1k' or '1'
    setOption('meterUploadValue', 'AutoScale', autoScaleMode)
    setOption('meterDownloadValue', 'AutoScale', autoScaleMode)

    local snap = readHelperUsage(now)
    if snap then
        helperUsageLive = true
        sessionRx = snap.sessRx
        sessionTx = snap.sessTx
        dailyRx = snap.dayRx
        dailyTx = snap.dayTx
        if snap.date ~= '' then usageDate = snap.date end
        pastSums = {
            d7a = snap.h7rx, d7b = snap.h7tx,
            d30a = snap.h30rx, d30b = snap.h30tx,
            alla = snap.hallrx, allb = snap.halltx
        }
    else
        helperUsageLive = false
        local customUsage = SKIN.GetVariable and SKIN:GetVariable('NetUsageFile', '') or ''
        local usageBridge = SKIN.GetMeasure and SKIN:GetMeasure('MeasureUsageBridge')
        if customUsage == '' and usageBridge ~= nil and not usageLoaded and now - loadedAt < 3 then
            return
        end
        if not usageLoaded then
            loadDailyUsage()
            lastUsageSave = now
        end
        local netInMeasure = SKIN:GetMeasure('measureNetIn')
        local netOutMeasure = SKIN:GetMeasure('measureNetOut')
        local rx = math.max(0, netInMeasure and netInMeasure:GetValue() or 0)
        local tx = math.max(0, netOutMeasure and netOutMeasure:GetValue() or 0)

        local today = currentUsageDay()
        if usageDate ~= today then
            if usageDate and ((dailyRx or 0) > 0 or (dailyTx or 0) > 0 or historyEntries[usageDate]) then
                historyEntries[usageDate] = {a = dailyRx or 0, b = dailyTx or 0}
            end
            usageDate = today
            dailyRx, dailyTx = 0, 0
            pastSums = historyMod().pastTotals(historyEntries, today)
            saveDailyUsage(now)
        end

        sessionRx = (sessionRx or 0) + rx
        sessionTx = (sessionTx or 0) + tx
        dailyRx = (dailyRx or 0) + rx
        dailyTx = (dailyTx or 0) + tx

        local dirtyDelta = ((dailyRx or 0) - (savedDailyRx or 0)) + ((dailyTx or 0) - (savedDailyTx or 0))
        if usageDate ~= savedUsageDate or
            ((not lastUsageSave or now - lastUsageSave >= USAGE_SAVE_INTERVAL) and dirtyDelta >= USAGE_DIRTY_BYTES) then
            saveDailyUsage(now)
        end
    end

    local sessTotal = sessionRx + sessionTx
    local dayTotal = dailyRx + dailyTx
    local sessStr = formatBytes(sessTotal, binary)
    local dayStr = formatBytes(dayTotal, binary)
    local text = sessStr .. ' / ' .. dayStr
    local textChanged = lastDataText ~= text
    if textChanged then
        lastDataText = text
        set('NetDataText', text)
        set('NetDataSess', sessStr)
        set('NetDataDay', dayStr)
        syncDataDisplay(isModern())
    end
    if textChanged or not lastDataTooltipAt or now - lastDataTooltipAt >= 15 or now < lastDataTooltipAt then
        lastDataTooltipAt = now
        local tip = buildDataTooltip(binary)
        if lastDataTooltip ~= tip then
            lastDataTooltip = tip
            set('NetDataTooltip', tip)
        end
    end
end

local function localSnapshotPath(source, fileName)
    if type(source) == 'string' and source:find('.scratch-', 1, true) then return nil end
    local localApp = os.getenv('LOCALAPPDATA')
    if not localApp or localApp == '' then return nil end
    return localApp .. '\\SlateHUD\\Cache\\' .. fileName
end

local function updateVpnDns(now)
    local bridge = SKIN.GetMeasure and SKIN:GetMeasure('MeasureNetworkBridge')
    local raw = bridge and bridge:GetStringValue() or ''
    local customPath = SKIN.GetVariable and SKIN:GetVariable('NetworkSnapshotFile', '') or ''
    if raw == '' then
        local base = SKIN.GetVariable and SKIN:GetVariable('@', '') or scriptDir
        local file
        if customPath ~= '' then
            file = io.open(customPath, 'r')
        else
            local localPath = localSnapshotPath(base, 'network.txt')
            file = localPath and io.open(localPath, 'r') or nil
            if not file then file = io.open(base .. 'Cache/network.txt', 'r') end
        end
        if file then
            raw = file:read('*a') or ''
            file:close()
        end
    end
    if raw == '' then
        if customPath == '' and bridge ~= nil and lastNetRaw == nil and now - loadedAt < 3 then
            return
        end
        if lastVpnDnsLabel ~= 'DNS' then
            lastVpnDnsLabel = 'DNS'
            set('NetVpnDnsLabel', 'DNS')
        end
        if lastVpnDnsText ~= 'System' then
            lastVpnDnsText = 'System'
            set('NetVpnDnsText', 'System')
        end
        return
    end
    local customDnsRaw = SKIN:GetVariable('NetCustomDns', '')
    if raw == lastNetRaw and customDnsRaw == lastNetCustomDns then return end
    lastNetRaw, lastNetCustomDns = raw, customDnsRaw
    local vpn = raw:match('VPN=([^\r\n]+)') == '1'
    local vpnName = raw:match('VPNNAME=([^\r\n]*)') or ''
    local dns = raw:match('DNS=([^\r\n]*)') or ''
    local dnsRaw = raw:match('DNSRAW=([^\r\n]*)') or ''
    local dnsMode = raw:match('DNSMODE=([^\r\n]*)') or ''
    activeDnsRaw = dnsRaw:match('^([^,%s]+)') or ''
    activeDnsMode = dnsMode

    if activeDnsRaw ~= '' and (dns == '' or dns == activeDnsRaw) then
        local custom = parseCustomDns(customDnsRaw)
        for i = 1, #custom do
            if dnsMatchesEntry(activeDnsRaw, custom[i]) then
                dns = custom[i].name
                break
            end
        end
    end

    local label = vpn and 'VPN / DNS' or 'DNS'
    local text
    if vpn then
        local vLabel = vpnName ~= '' and vpnName or 'VPN'
        text = dns ~= '' and (vLabel .. ' [\\x00B7] ' .. dns) or vLabel
    else
        text = dns ~= '' and dns or 'System'
    end
    local tip = (vpn and ('VPN: ' .. (vpnName ~= '' and vpnName or 'Active') .. '#CRLF#') or 'VPN: Not detected#CRLF#') ..
        'DNS: ' .. (dnsRaw ~= '' and dnsRaw or (dns ~= '' and dns or 'System'))

    if lastVpnDnsLabel ~= label then
        lastVpnDnsLabel = label
        set('NetVpnDnsLabel', label)
    end
    if lastVpnDnsText ~= text then
        lastVpnDnsText = text
        set('NetVpnDnsText', text)
    end
    if lastVpnDnsTooltip ~= tip then
        lastVpnDnsTooltip = tip
        set('NetVpnDnsTooltip', tip)
    end
    if lastVpnActive ~= vpn then
        lastVpnActive = vpn
        local color = vpn and SKIN:GetVariable('ColorAccent', '#ColorAccent#') or SKIN:GetVariable('colorText', '#colorText#')
        SKIN:Bang('!SetOption', 'meterVpnDnsValue', 'FontColor', color)
    end
end

local function recordPingSample(ok, rtt)
    pingSamples = pingSamples or {}
    pingSamples[#pingSamples + 1] = {ok = ok, rtt = rtt}
    if #pingSamples > 12 then
        table.remove(pingSamples, 1)
    end
    local total, lost = #pingSamples, 0
    local deltaSum, deltaCount = 0, 0
    local prevRtt = nil
    for _, s in ipairs(pingSamples) do
        if s.ok then
            if prevRtt ~= nil then
                deltaSum = deltaSum + math.abs(s.rtt - prevRtt)
                deltaCount = deltaCount + 1
            end
            prevRtt = s.rtt
        else
            lost = lost + 1
            prevRtt = nil
        end
    end
    local jitter = deltaCount > 0 and math.floor((deltaSum / deltaCount) + 0.5) or nil
    local lossPct = total > 0 and math.floor((lost / total) * 100 + 0.5) or 0
    local suffix = jitter and (' [\\x00B7] [\\x00B1]' .. tostring(jitter)) or ''
    local shortJitter = jitter and ('[\\x00B1]' .. tostring(jitter)) or ''
    if lastJitterSuffix ~= suffix then
        lastJitterSuffix = suffix
        set('NetPingJitterSuffix', suffix)
        set('NetPingJitterShort', shortJitter)
        syncPingLayout(isModern())
    end
    local host = SKIN:GetVariable('NetPingHost', SKIN:GetVariable('pingHost', '1.1.1.1'))
    local tip = 'Target: ' .. host ..
        (jitter and (' | Jitter: +/-' .. jitter .. ' ms') or '') ..
        ' | Loss: ' .. lossPct .. '%#CRLF#Click to switch target'
    if lastPingTooltip ~= tip then
        lastPingTooltip = tip
        set('NetPingTooltip', tip)
    end
end

local function applyPingResult(now)
    local value = SKIN:GetMeasure('measurePing'):GetValue()
    local alertSymbols = SKIN:GetVariable('AlertSymbols', '0') == '1'
    local color = 'colorText'
    local pingText
    if value < 0 or value >= 2001 then
        pingText = alertSymbols and 'Timeout !!' or 'Timeout'
        color = 'ColorCrit'
        recordPingSample(false, 0)
    else
        pingText = string.format('%.0f ms', value)
        if value >= tonumber(SKIN:GetVariable('CritPing', '150')) then
            color = 'ColorCrit'
            if alertSymbols then pingText = pingText .. ' !!' end
        elseif value >= tonumber(SKIN:GetVariable('WarnPing', '80')) then
            color = 'ColorWarn'
            if alertSymbols then pingText = pingText .. ' !' end
        end
        recordPingSample(true, value)
    end
    set('NetPingText', pingText)
    syncPingLayout(isModern())
    SKIN:Bang('!SetOption', 'meterPingValue', 'FontColor', SKIN:GetVariable(color))
    SKIN:Bang('!SetOption', 'measurePing', 'UpdateRate', '5')
    pingReady, pingStarted = false, now
end

function PingFinished()
    if not pingEnabled then return end
    applyPingResult(os.time())
    render()
end

function Update()
    local now = os.time()
    loadedAt = loadedAt or now
    applyStyleLayout(isModern())
    syncTrafficScale(false)
    updateDataUsage(now)
    updateVpnDns(now)
    if copyFlash then
        local restored = false
        for meter, expires in pairs(copyFlash) do
            if now >= expires then
                copyFlash[meter] = nil
                SKIN:Bang('!SetOption', meter, 'FontColor', SKIN:GetVariable('colorText', '#colorText#'))
                SKIN:Bang('!UpdateMeter', meter)
                restored = true
            end
        end
        if restored then SKIN:Bang('!Redraw') end
    end
    if not lastIdentityAt or now - lastIdentityAt >= 5 or now < lastIdentityAt then
        lastIdentityAt = now
        local current = networkIdentity()
        if identity and current ~= identity then RefreshAll(true) end
        identity = current
    end
    for _, family in ipairs({4, 6}) do
        if pending[family] then
            pending[family] = nil
            -- Apply the dynamic URL before forcing the next request.
            SKIN:Bang('!UpdateMeasure', lookup(family))
            SKIN:Bang('!CommandMeasure', lookup(family), 'Update')
        end
    end
    if pingEnabled and pingReady then
        applyPingResult(now)
    elseif pingStarted and os.time() - pingStarted >= 10 then
        -- DNS/plugin failures may not execute FinishAction.
        local alertSymbols = SKIN:GetVariable('AlertSymbols', '0') == '1'
        set('NetPingText', alertSymbols and 'Unavailable !!' or 'Unavailable')
        SKIN:Bang('!SetOption', 'meterPingValue', 'FontColor', SKIN:GetVariable('ColorCrit'))
        SKIN:Bang('!SetOption', 'measurePing', 'UpdateRate', '5')
        recordPingSample(false, 0)
        syncPingLayout(isModern())
        pingStarted = nil
    end
    return 0
end
