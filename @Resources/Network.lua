-- WebParser handles periodic requests; failures back off independently per family.
local failures, identity, pingReady, pingStarted, lastRefresh
local providers, selected, attempted, pending
local pingEnabled, ctxMenu, fileStore
local downPeak, upPeak, lastDownPeak, lastUpPeak, lastCeilings, copyFlash
local pingSamples, lastJitterSuffix, lastPingTooltip
local sessionRx, sessionTx, dailyRx, dailyTx, usageDate, lastUsageSave, lastDataText, lastDataTooltip
local savedDailyRx, savedDailyTx, savedUsageDate, resolvedUsagePath, legacyUsagePath = 0, 0, nil, nil, nil
local USAGE_SAVE_INTERVAL, USAGE_DIRTY_BYTES = 300, 1024
local lastVpnDnsLabel, lastVpnDnsText, lastVpnDnsTooltip, lastVpnActive
local scriptDir = type(debug) == 'table' and debug.getinfo and (debug.getinfo(1, 'S').source:match('^@?(.*[/\\])') or '') or ''

local function set(name, value)
    SKIN:Bang('!SetVariable', name, tostring(value))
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

local function formatBytes(bytes)
    local b = math.max(0, tonumber(bytes) or 0)
    if b >= 1073741824 then return string.format('%.2f GB', b / 1073741824) end
    if b >= 1048576 then return string.format('%.1f MB', b / 1048576) end
    if b >= 1024 then return string.format('%.0f KB', b / 1024) end
    return '0.0 MB'
end

local function loadDailyUsage()
    local today = os.date('%Y-%m-%d')
    usageDate = today
    dailyRx, dailyTx = 0, 0
    local primary = usageFilePath()
    local raw = store().read(primary)
    if (not raw or raw == '') and legacyUsagePath and legacyUsagePath ~= primary then
        raw = store().read(legacyUsagePath)
    end
    if raw and raw ~= '' then
        local savedDate = raw:match('DATE=([^\r\n]+)')
        if savedDate == today then
            dailyRx = tonumber(raw:match('RX=([%d.]+)')) or 0
            dailyTx = tonumber(raw:match('TX=([%d.]+)')) or 0
        end
    end
    savedDailyRx, savedDailyTx, savedUsageDate = dailyRx, dailyTx, usageDate
end

local function saveDailyUsage(now)
    local target = usageFilePath()
    local dateStr = usageDate or os.date('%Y-%m-%d')
    local body = string.format('DATE=%s\nRX=%.0f\nTX=%.0f\n', dateStr, dailyRx or 0, dailyTx or 0)
    if store().write(target, body) then
        savedDailyRx, savedDailyTx, savedUsageDate = dailyRx or 0, dailyTx or 0, dateStr
        lastUsageSave = now
        if legacyUsagePath and legacyUsagePath ~= target then
            os.remove(legacyUsagePath)
        end
    end
end

function FlushUsage()
    local dateStr = usageDate or os.date('%Y-%m-%d')
    if dateStr ~= savedUsageDate or
        math.floor(dailyRx or 0) ~= math.floor(savedDailyRx or 0) or
        math.floor(dailyTx or 0) ~= math.floor(savedDailyTx or 0) then
        saveDailyUsage(os.time())
    end
end

local function syncContextMenu()
    contextMenu().syncSuite(SKIN)
    local hist = SKIN:GetVariable('NetHistory', '0') == '1' and 'On' or 'Off'
    local ping = SKIN:GetVariable('NetPingEnabled', '0') == '1' and 'On' or 'Off'
    local scaleMode = SKIN:GetVariable('NetAutoScale', '1') == '1' and 'Auto' or 'Fixed'
    local host = SKIN:GetVariable('NetPingHost', SKIN:GetVariable('pingHost', '1.1.1.1'))
    local pingTitle = 'Ping target: ' .. host
    if #pingTitle > 30 then pingTitle = pingTitle:sub(1, 27) .. '...' end
    SKIN:Bang('!SetOption', 'Rainmeter', 'ContextTitle20', 'Toggle traffic history (' .. hist .. ')')
    SKIN:Bang('!SetOption', 'Rainmeter', 'ContextTitle21', 'Toggle ping monitoring (' .. ping .. ')')
    SKIN:Bang('!SetOption', 'Rainmeter', 'ContextTitle22', 'Switch traffic scale (' .. scaleMode .. ')')
    SKIN:Bang('!SetOption', 'Rainmeter', 'ContextTitle23', pingTitle)
    SKIN:Bang('!SetOption', 'Rainmeter', 'ContextTitle24', 'Reset session data')
end

function UpdateTrafficPeak(currentBytes, prevPeak, fixedLimit, autoScale, floorBytes)
    floorBytes = floorBytes or 10240
    if not autoScale and fixedLimit and fixedLimit > 0 then
        return fixedLimit
    end
    return math.max(currentBytes or 0, (prevPeak or 0) * 0.88, floorBytes)
end

local function formatRate(value)
    if value >= 1048576 then return string.format('%.1f MB/s', value / 1048576) end
    return string.format('%.1f kB/s', value / 1024)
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
    if lastDownPeak ~= downStr then
        lastDownPeak = downStr
        set('NetDownPeak', downStr)
    end
    if lastUpPeak ~= upStr then
        lastUpPeak = upStr
        set('NetUpPeak', upStr)
    end
    local ceilings = 'Down ' .. formatRate(downPeak) .. ' / Up ' .. formatRate(upPeak)
    if lastCeilings ~= ceilings then
        lastCeilings = ceilings
        set('NetScaleCeilings', ceilings)
    end
    if updateBars then
        SKIN:Bang('!UpdateMeasure', 'measureNetInBar')
        SKIN:Bang('!UpdateMeasure', 'measureNetOutBar')
    end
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
    identity, pingReady, lastRefresh = nil, false, nil
    downPeak, upPeak, lastDownPeak, lastUpPeak, lastCeilings, copyFlash = 10240, 10240, nil, nil, nil, {}
    pingSamples, lastJitterSuffix, lastPingTooltip = {}, '', nil
    resolvedUsagePath, legacyUsagePath = nil, nil
    sessionRx, sessionTx, lastUsageSave, lastDataText, lastDataTooltip = 0, 0, os.time(), nil, nil
    lastVpnDnsLabel, lastVpnDnsText, lastVpnDnsTooltip, lastVpnActive = nil, nil, nil, nil
    loadDailyUsage()
    pingEnabled = SKIN:GetVariable('NetPingEnabled', '1') == '1'
    pingStarted = pingEnabled and os.time() or nil
    set('NetScaleText', SKIN:GetVariable('NetAutoScale', '1') == '1' and 'Auto' or 'Fixed')
    set('NetPingJitterSuffix', '')
    local host = SKIN:GetVariable('NetPingHost', SKIN:GetVariable('pingHost', '1.1.1.1'))
    set('pingHost', host)
    set('NetPingTooltip', 'Latency to ' .. host .. ' | Click to switch target')
    syncContextMenu()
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
    if attempted[family] < #providers[family] then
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

function PingFinished()
    if not pingEnabled then return end
    -- Read on the next skin update, after the plugin has published its result.
    pingReady = true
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
        SKIN:Bang('!SetOption', 'meterPingValue', 'FontColor', SKIN:GetVariable('colorText'))
        pingReady, pingStarted = false, now
        -- Ping has no force-update command. A temporary one-tick rate makes the next
        -- idle plugin update reset its counter; the following tick starts a request.
        SKIN:Bang('!SetOption', 'measurePing', 'UpdateRate', '1')
        SKIN:Bang('!UpdateMeasure', 'measurePing')
    end
    render()
end

local function userSettingsPath()
    return contextMenu().ensureUserSettings(SKIN)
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
    set('NetPingTooltip', 'Latency to ' .. nextHost .. ' | Click to switch target')
    lastPingTooltip = 'Latency to ' .. nextHost .. ' | Click to switch target'
    SKIN:Bang('!SetOption', 'meterPingLabel', 'Text', 'Ping (' .. nextHost .. ')')
    SKIN:Bang('!SetOption', 'measurePing', 'DestAddress', nextHost)
    syncContextMenu()
    if pingEnabled then
        set('NetPingText', 'Checking...')
        SKIN:Bang('!SetOption', 'meterPingValue', 'FontColor', SKIN:GetVariable('colorText'))
        pingReady, pingStarted = false, os.time()
        SKIN:Bang('!SetOption', 'measurePing', 'UpdateRate', '1')
        SKIN:Bang('!UpdateMeasure', 'measurePing')
    end
    render()
end

function ResetSessionData()
    sessionRx, sessionTx = 0, 0
    local sessStr = formatBytes(0)
    local dayStr = formatBytes((dailyRx or 0) + (dailyTx or 0))
    local text = sessStr .. ' / ' .. dayStr
    lastDataText = text
    set('NetDataText', text)
    local tip = 'Session: ' .. sessStr .. ' | Today: ' .. dayStr .. ' | Click to reset session'
    lastDataTooltip = tip
    set('NetDataTooltip', tip)
    render()
end

local function updateDataUsage(now)
    local netInMeasure = SKIN:GetMeasure('measureNetIn')
    local netOutMeasure = SKIN:GetMeasure('measureNetOut')
    local rx = math.max(0, netInMeasure and netInMeasure:GetValue() or 0)
    local tx = math.max(0, netOutMeasure and netOutMeasure:GetValue() or 0)

    local today = os.date('%Y-%m-%d')
    if usageDate ~= today then
        usageDate = today
        dailyRx, dailyTx = 0, 0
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

    local sessTotal = sessionRx + sessionTx
    local dayTotal = dailyRx + dailyTx
    local sessStr = formatBytes(sessTotal)
    local dayStr = formatBytes(dayTotal)
    local text = sessStr .. ' / ' .. dayStr
    if lastDataText ~= text then
        lastDataText = text
        set('NetDataText', text)
    end
    local tip = 'Session: ' .. formatBytes(sessionRx) .. ' down / ' .. formatBytes(sessionTx) ..
        ' up#CRLF#Today: ' .. formatBytes(dailyRx) .. ' down / ' .. formatBytes(dailyTx) ..
        ' up#CRLF#Click to reset session'
    if lastDataTooltip ~= tip then
        lastDataTooltip = tip
        set('NetDataTooltip', tip)
    end
end

local function localSnapshotPath(source, fileName)
    if type(source) == 'string' and source:find('.scratch-', 1, true) then return nil end
    local localApp = os.getenv('LOCALAPPDATA')
    if not localApp or localApp == '' then return nil end
    return localApp .. '\\SlateHUD\\Cache\\' .. fileName
end

local function updateVpnDns()
    local bridge = SKIN.GetMeasure and SKIN:GetMeasure('MeasureNetworkBridge')
    local raw = bridge and bridge:GetStringValue() or ''
    if raw == '' then
        local customPath = SKIN.GetVariable and SKIN:GetVariable('NetworkSnapshotFile', '') or ''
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
    local vpn = raw:match('VPN=([^\r\n]+)') == '1'
    local vpnName = raw:match('VPNNAME=([^\r\n]*)') or ''
    local dns = raw:match('DNS=([^\r\n]*)') or ''
    local dnsRaw = raw:match('DNSRAW=([^\r\n]*)') or ''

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
    if lastJitterSuffix ~= suffix then
        lastJitterSuffix = suffix
        set('NetPingJitterSuffix', suffix)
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

function Update()
    local now = os.time()
    syncTrafficScale(false)
    updateDataUsage(now)
    updateVpnDns()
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
    local current = networkIdentity()
    if identity and current ~= identity then RefreshAll(true) end
    identity = current
    for _, family in ipairs({4, 6}) do
        if pending[family] then
            pending[family] = nil
            -- Apply the dynamic URL before forcing the next request.
            SKIN:Bang('!UpdateMeasure', lookup(family))
            SKIN:Bang('!CommandMeasure', lookup(family), 'Update')
        end
    end
    if pingEnabled and pingReady then
        local value = SKIN:GetMeasure('measurePing'):GetValue()
        local color = 'colorText'
        if value < 0 or value >= 2001 then
            set('NetPingText', 'Timeout')
            color = 'ColorCrit'
            recordPingSample(false, 0)
        else
            set('NetPingText', string.format('%.0f ms', value))
            if value >= tonumber(SKIN:GetVariable('CritPing', '150')) then color = 'ColorCrit'
            elseif value >= tonumber(SKIN:GetVariable('WarnPing', '80')) then color = 'ColorWarn' end
            recordPingSample(true, value)
        end
        SKIN:Bang('!SetOption', 'meterPingValue', 'FontColor', SKIN:GetVariable(color))
        SKIN:Bang('!SetOption', 'measurePing', 'UpdateRate', '5')
        pingReady, pingStarted = false, os.time()
    elseif pingStarted and os.time() - pingStarted >= 10 then
        -- DNS/plugin failures may not execute FinishAction.
        set('NetPingText', 'Unavailable')
        SKIN:Bang('!SetOption', 'meterPingValue', 'FontColor', SKIN:GetVariable('ColorCrit'))
        SKIN:Bang('!SetOption', 'measurePing', 'UpdateRate', '5')
        recordPingSample(false, 0)
        pingStarted = nil
    end
    return 0
end
