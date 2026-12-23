-- No real requests or Rainmeter settings are changed; exercise callback sequences.
function RunNetworkTests(root, scratch)
    local function check(value, message) if not value then error(message, 2) end end
    local vars = {NetAutoScale = '1', ['@']=root..'/@Resources/', CURRENTPATH=root..'/Network/',
        NetUsageFile = scratch and (scratch .. '/net-usage-test.txt') or nil,
        NetworkSnapshotFile = scratch and (scratch .. '/network-test.txt') or nil,
        colorText = 'normal', ColorAccent = 'accent', ColorWarn = 'warn', ColorCrit = 'critical',
        WarnPing = '80', CritPing = '150',
        NetIPv4PrimaryURL = 'https://ipv4.icanhazip.com', NetIPv4FallbackURL = 'https://4.ident.me',
        NetIPv6PrimaryURL = 'https://ipv6.icanhazip.com', NetIPv6FallbackURL = 'https://6.ident.me'}
    local values = {measureAdapterID = 'wifi-guid', measureLANIP = '192.0.2.10',
        measureConnectivityV4 = 1, measureConnectivityV6 = 1, measurePing = 0}
    local calls, options = {}, {}
    SKIN = {}
    function SKIN:GetVariable(name, fallback) return vars[name] or fallback end
    function SKIN:GetMeasure(name)
        return {GetStringValue = function() return tostring(values[name] or '') end,
            GetValue = function() return tonumber(values[name]) or 0 end}
    end
    function SKIN:Bang(command, name, option, value, path)
        calls[#calls + 1] = {command, name, option, value, path}
        if command == '!SetVariable' then vars[name] = option
        elseif command == '!SetOption' then
            options[name] = options[name] or {}; options[name][option] = value
        elseif command == '!CommandMeasure' and option == 'Reset' then values[name] = '' end
    end
    local function count(command, name, option, path)
        local found = 0
        for _, call in ipairs(calls) do
            if call[1] == command and (not name or call[2] == name) and (not option or call[3] == option) and
                (not path or call[5] == path) then
                found = found + 1
            end
        end
        return found
    end
    local clock = 10000
    local realTime = os.time
    os.time = function() return clock end
    dofile(root .. '/@Resources/Network.lua')
    Initialize()
    Update()
    check(count('!CommandMeasure') == 0, 'Initial identity triggered duplicate public requests')
    local function failBoth(family)
        LookupFailed(family)
        Update()
        LookupFailed(family)
    end

    -- Empty / malformed payloads must never reach the desktop or reveal tooltip.
    for _, address in ipairs({'', '999.1.2.3', '192.0.2.10<script>', '1.2.3', '1.2.3.4.5'}) do
        values.measureIPv4Lookup = address
        LookupFinished(4)
        check(vars.NetIPv4Text == 'Checking...' and values.measureIPv4Lookup == '', 'Bad IPv4 leaked during failover')
        Update()
        values.measureIPv4Lookup = address
        LookupFinished(4)
        check(vars.NetIPv4Text == 'Lookup failed', 'Invalid IPv4 published: ' .. address)
    end
    values.measureIPv4Lookup = '192.0.2.10\r\n'
    LookupFinished(4)
    check(vars.NetIPv4Text == '192.0.2.10', 'Valid IPv4 was not trimmed and published')
    check(options.measureIPv4Lookup.UpdateRate == '900', 'Successful lookup did not reset backoff')
    local lastSuccess = vars.NetIPv4Last
    for index, delay in ipairs({60, 120, 240, 480, 900, 900}) do
        local before = count('!CommandMeasure', 'measureIPv4Lookup', 'Update')
        LookupFailed(4)
        check(vars.NetIPv4Text == 'Checking...' and values.measureIPv4Lookup == '', 'Failover exposed cached IPv4')
        check(options.measureIPv4Lookup.URL == vars.NetIPv4FallbackURL, 'First failure did not select fallback')
        check(count('!CommandMeasure', 'measureIPv4Lookup', 'Update') == before, 'Failover ran inside worker callback')
        Update()
        check(count('!CommandMeasure', 'measureIPv4Lookup', 'Update') == before + 1, 'Fallback was not requested next update')
        LookupFailed(4)
        check(tonumber(options.measureIPv4Lookup.UpdateRate) == delay, 'Wrong retry delay at failure ' .. index)
        check(options.measureIPv4Lookup.URL == vars.NetIPv4PrimaryURL, 'Exhausted providers did not return to primary')
        Update()
        check(count('!CommandMeasure', 'measureIPv4Lookup', 'Update') == before + 1, 'Both failures caused a request loop')
        check(vars.NetIPv4Text == 'Lookup failed' and values.measureIPv4Lookup == '', 'Failed lookup exposed cached IPv4')
        check(vars.NetIPv4Last == lastSuccess, 'Failure changed the last-success timestamp')
    end
    for _, address in ipairs({'::', '::1', '2001:db8::1', '1:2:3:4:5:6:7:8', '::ffff:192.0.2.10'}) do
        values.measureIPv6Lookup = address
        LookupFinished(6)
        check(vars.NetIPv6State == 'Available' and vars.NetIPv6Text == address, 'Valid IPv6 rejected: ' .. address)
    end
    local lastV6 = vars.NetIPv6Last
    for _, address in ipairs({'', 'error: offline', '192.0.2.10', '1:2:3', '1::2::3', '1:::2',
        '12345::1', ':1::2', '1::2:', '1:2:3:4:5:6:7:8::', '::ffff:999.0.0.1'}) do
        values.measureIPv6Lookup = address
        LookupFinished(6)
        check(vars.NetIPv6State == 'Checking...' and values.measureIPv6Lookup == '', 'Bad IPv6 leaked during failover')
        Update()
        values.measureIPv6Lookup = address
        LookupFinished(6)
        check(vars.NetIPv6State == 'Lookup failed' and vars.NetIPv6Text == 'Lookup failed', 'Invalid IPv6 published: ' .. address)
    end
    check(vars.NetIPv6Last == lastV6, 'IPv6 failure changed last-success time')
    local v6Retry = options.measureIPv6Lookup.UpdateRate
    values.measureIPv4Lookup = '198.51.100.10'
    LookupFinished(4)
    check(vars.NetIPv4Text == '198.51.100.10' and options.measureIPv4Lookup.UpdateRate == '900', 'IPv4 failed to recover')
    check(options.measureIPv6Lookup.UpdateRate == v6Retry, 'IPv4 recovery changed independent IPv6 retry timing')
    print('PASS: IPv4/IPv6 validation, stale-result clearing, independent retry backoff and success timestamps')

    local requests = count('!CommandMeasure', nil, 'Update')
    clock = clock + 5
    values.measureAdapterID, values.measureLANIP = 'ethernet-guid', '198.51.100.10'
    Update()
    check(count('!CommandMeasure', nil, 'Update') == requests + 2, 'Adapter change did not refresh both families')
    check(vars.NetIPv4Text == 'Checking...' and vars.NetIPv6State == 'Checking...', 'Network change left old status visible')
    Update()
    check(count('!CommandMeasure', nil, 'Update') == requests + 2, 'Unchanged identity repeatedly refreshed')
    clock = clock + 5
    values.measureConnectivityV6 = -1
    Update()
    check(count('!CommandMeasure', nil, 'Update') == requests + 4, 'IPv6 connectivity change was missed')
    clock = clock + 5
    RefreshAll()
    local manualRequests = count('!CommandMeasure', nil, 'Update')
    RefreshAll()
    check(count('!CommandMeasure', nil, 'Update') == manualRequests, 'Double click caused duplicate request bursts')
    check(options.measurePing.UpdateRate == '1' and vars.NetPingText == 'Checking...', 'Refresh did not request a fresh ping')
    check(count('!UpdateMeasure', 'measureNetIn') == 0 and count('!UpdateMeasure', 'measureNetOut') == 0,
        'Refresh disturbed traffic sampling cadence')
    print('PASS: Adapter/connectivity changes, manual refresh, double-click suppression and traffic sampling cadence')

    for _, sample in ipairs({{0, '0 ms', 'normal'}, {79, '79 ms', 'normal'}, {80, '80 ms', 'warn'},
        {149, '149 ms', 'warn'}, {150, '150 ms', 'critical'}, {999, '999 ms', 'critical'},
        {2000, '2000 ms', 'critical'}, {2001, 'Timeout', 'critical'}, {-1, 'Timeout', 'critical'}}) do
        values.measurePing = sample[1]
        PingFinished()
        Update()
        check(vars.NetPingText == sample[2], 'Wrong ping display for ' .. sample[1])
        check(options.meterPingValue.Text == sample[2], 'meterPingValue.Text froze or diverged for ' .. sample[1] .. ': ' .. tostring(options.meterPingValue.Text))
        check(options.meterPingValue.FontColor == sample[3], 'Wrong ping severity for ' .. sample[1])
        check(options.measurePing.UpdateRate == '5', 'Fast ping rate was not restored')
    end
    clock = clock + 11
    Update()
    check(vars.NetPingText == 'Unavailable' and options.meterPingValue.Text == 'Unavailable', 'Missing ping callback left a stale latency visible')
    values.measurePing = 25
    PingFinished()
    check(vars.NetPingText == '25 ms' and options.meterPingValue.Text == '25 ms', 'PingFinished did not apply immediately before Update()')
    local tipBefore = vars.NetPingTooltip
    Update()
    check(vars.NetPingText == '25 ms' and vars.NetPingTooltip == tipBefore, 'Ping did not recover after failure or changed state on Update')
    check(options.Rainmeter and options.Rainmeter.ContextTitle13 == 'Toggle traffic history (Off)' and
        options.Rainmeter.ContextTitle14 == 'Toggle ping monitoring (Off)' and
        options.Rainmeter.ContextTitle15 == 'Switch traffic scale (Auto)',
        'Initial Network context menu titles missing live state')
    local userSettings = vars['@'] .. 'UserSettings.inc'
    ToggleScale()
    check(vars.NetAutoScale == '0' and vars.NetScaleText == 'Fixed', 'Fixed scale toggle failed')
    check(options.Rainmeter.ContextTitle15 == 'Switch traffic scale (Fixed)',
        'Fixed scale toggle did not update ContextTitle15')
    ToggleScale()
    check(vars.NetAutoScale == '1' and vars.NetScaleText == 'Auto', 'Automatic scale toggle failed')
    check(options.Rainmeter.ContextTitle15 == 'Switch traffic scale (Auto)',
        'Automatic scale toggle did not update ContextTitle15')
    check(count('!WriteKeyValue','Variables','NetAutoScale',userSettings)==2,'Scale choices were not persisted to UserSettings.inc')
    ToggleHistory(); check(count('!WriteKeyValue','Variables','NetHistory',userSettings)==1 and count('!Refresh')==1 and
        count('!SetVariable','NetHistory','1')==1,
        'History toggle did not persist to UserSettings.inc and refresh layout')
    TogglePing(); check(count('!WriteKeyValue','Variables','NetPingEnabled',userSettings)==1 and count('!Refresh')==2,
        'Ping toggle did not persist to UserSettings.inc and refresh Network')
    print('PASS: Ping checking/timeout/recovery, threshold boundaries, missing callbacks and scale toggles')
    values.measureConnectivityV4,values.measureConnectivityV6=-1,-1
    Update()
    failBoth(4);failBoth(6)
    check(vars.NetIPv4Text=='Offline' and vars.NetIPv6State=='Offline','Disconnected network was shown as lookup failure')
    values.measureConnectivityV4=1
    Update()
    local v6CmdsBefore = count('!CommandMeasure', 'measureIPv6Lookup', 'Update')
    LookupFailed(6)
    Update()
    check(vars.NetIPv6State=='No IPv6' and count('!CommandMeasure', 'measureIPv6Lookup', 'Update') == v6CmdsBefore,
        'IPv4-only connection did not fast-fail IPv6 without retrying fallback')
    failBoth(4)
    check(vars.NetIPv4Text=='Lookup failed','Public lookup failure implied an offline connection')
    print('PASS: Offline, IPv4-only and public lookup failure states remain distinct')

    -- Recovery keeps the working service; failures in one family cannot switch the other.
    Initialize()
    Update()
    local v6Before = count('!CommandMeasure', 'measureIPv6Lookup', 'Update')
    LookupFailed(4)
    Update()
    values.measureIPv4Lookup = '198.51.100.20\n'
    LookupFinished(4)
    check(vars.NetIPv4Text == '198.51.100.20' and options.measureIPv4Lookup.UpdateRate == '900', 'Fallback did not recover IPv4')
    check(options.measureIPv4Lookup.URL == vars.NetIPv4FallbackURL, 'Fallback success abandoned working service')
    check(count('!CommandMeasure', 'measureIPv6Lookup', 'Update') == v6Before, 'IPv4 failover requested IPv6')
    LookupFailed(4)
    check(options.measureIPv4Lookup.URL == vars.NetIPv4PrimaryURL, 'Failed fallback did not try primary')
    Update()
    LookupFailed(4)
    check(options.measureIPv4Lookup.UpdateRate == '60', 'Recovery did not reset backoff')
    LookupFailed(6)
    check(options.measureIPv6Lookup.URL == vars.NetIPv6FallbackURL, 'IPv6 fallback was not selected')
    Update()
    values.measureIPv6Lookup = '2001:db8::20\n'
    LookupFinished(6)
    check(vars.NetIPv6State == 'Available' and options.measureIPv6Lookup.UpdateRate == '900', 'IPv6 fallback did not recover')
    check(options.measureIPv6Lookup.URL == vars.NetIPv6FallbackURL, 'IPv6 fallback success abandoned working service')
    LookupFailed(4)
    clock = clock + 5
    RefreshAll()
    local afterRefresh = count('!CommandMeasure', nil, 'Update')
    Update()
    check(count('!CommandMeasure', nil, 'Update') == afterRefresh, 'Manual refresh left a queued fallback request')
    check(options.measureIPv4Lookup.URL == vars.NetIPv4PrimaryURL and options.measureIPv6Lookup.URL == vars.NetIPv6PrimaryURL,
        'Manual refresh did not restore both primary URLs')
    LookupFailed(4)
    clock = clock + 5
    values.measureAdapterID = 'new-guid'
    local beforeChange = count('!CommandMeasure', nil, 'Update')
    Update()
    check(count('!CommandMeasure', nil, 'Update') == beforeChange + 2, 'Network change also sent an obsolete fallback request')
    check(options.measureIPv4Lookup.URL == vars.NetIPv4PrimaryURL, 'Network change kept failed provider')
    print('PASS: Deferred provider failover, sticky recovery, independent families and refresh cancellation')

    check(UpdateTrafficPeak(500000, 10240, 125000000, true) == 500000, 'Auto mode did not adopt traffic spike')
    check(UpdateTrafficPeak(0, 500000, 125000000, true) == 440000, 'Auto mode peak did not decay')
    check(UpdateTrafficPeak(0, 11000, 125000000, true) == 10240, 'Auto mode peak did not respect 10240 floor')
    check(UpdateTrafficPeak(500000, 10240, 125000000, false) == 125000000, 'Fixed mode did not apply fixedLimit')
    check(UpdateTrafficPeak(500000, 10240, 0, false) == 500000, 'Fixed mode with 0 limit did not keep direction auto-scaled')

    Initialize()
    vars.NetAutoScale = '1'; vars.maxDownload = '125000000'; vars.maxUpload = '125000000'
    values.measureNetIn, values.measureNetOut = 204800, 51200
    Update()
    check(vars.NetDownPeak == '204800' and vars.NetUpPeak == '51200', 'Update did not publish rolling traffic peaks')
    local inUpdatesBefore = count('!UpdateMeasure', 'measureNetIn')
    local outUpdatesBefore = count('!UpdateMeasure', 'measureNetOut')
    ToggleScale()
    check(vars.NetAutoScale == '0' and vars.NetDownPeak == '125000000' and vars.NetUpPeak == '125000000',
        'ToggleScale did not switch peaks to fixed ceiling')
    check(count('!UpdateMeasure', 'measureNetInBar') >= 1 and count('!UpdateMeasure', 'measureNetOutBar') >= 1,
        'ToggleScale did not update bar calc measures')
    check(count('!UpdateMeasure', 'measureNetIn') == inUpdatesBefore and count('!UpdateMeasure', 'measureNetOut') == outUpdatesBefore,
        'ToggleScale disturbed NetIn/NetOut sampling cadence')
    ToggleScale()
    check(vars.NetAutoScale == '1', 'ToggleScale did not return to Auto')

    values.measureLANIP = '192.168.1.50'
    Update()
    vars.NetIPv4Text = 'Checking...'; vars.NetIPv6Text = 'Offline'
    local clipsBefore = count('!SetClip')
    CopyValue('ipv4'); CopyValue('ipv6')
    check(count('!SetClip') == clipsBefore, 'CopyValue copied placeholder/unavailable addresses')
    values.measureLANIP = 'N/A'
    CopyValue('lan')
    check(count('!SetClip') == clipsBefore, 'CopyValue copied N/A LAN address')

    values.measureLANIP = '192.168.1.50'
    Update()
    vars.NetIPv4Text = '198.51.100.10'; vars.NetIPv6Text = '2001:db8::1'
    CopyValue('ipv4')
    check(calls[#calls - 3][1] == '!SetClip' and calls[#calls - 3][2] == '198.51.100.10' and
        options.meterIPValue.FontColor == 'accent', 'CopyValue(ipv4) did not copy or highlight')
    clock = clock + 2; Update()
    check(options.meterIPValue.FontColor == 'normal', 'CopyValue(ipv4) highlight did not restore after 2s')
    CopyValue('lan')
    check(options.meterLANValue.FontColor == 'accent' and calls[#calls - 3][2] == '192.168.1.50',
        'CopyValue(lan) did not copy or highlight')
    CopyValue('ipv6')
    check(options.meterIPv6Value.FontColor == 'accent' and calls[#calls - 3][2] == '2001:db8::1',
        'CopyValue(ipv6) did not copy or highlight')
    clock = clock + 2; Update()
    check(options.meterLANValue.FontColor == 'normal' and options.meterIPv6Value.FontColor == 'normal',
        'CopyValue(lan/ipv6) highlights did not restore after 2s')
    print('PASS: Decaying auto traffic peaks, zero-disturbance scale toggle and IP clipboard copy')

    -- Jitter, loss, target switcher, session/daily usage, and VPN/DNS bridge
    Initialize()
    vars.NetPingEnabled = '1'
    vars.NetPingCustomHost = '10.20.30.40'
    pingEnabled = true
    values.measurePing = 20; PingFinished(); Update()
    values.measurePing = 24; PingFinished(); Update()
    check(vars.NetPingJitterSuffix == ' [\\x00B7] [\\x00B1]4', 'Ping jitter suffix incorrect: ' .. tostring(vars.NetPingJitterSuffix))
    check(vars.NetPingTooltip:find('Jitter: +/-4 ms', 1, true) and vars.NetPingTooltip:find('Loss: 0%', 1, true),
        'Ping tooltip missing jitter or loss: ' .. tostring(vars.NetPingTooltip))

    CyclePingHost()
    check(vars.NetPingHost == '8.8.8.8' and options.measurePing.DestAddress == '8.8.8.8', 'CyclePingHost did not switch to 8.8.8.8')
    CyclePingHost()
    check(vars.NetPingHost == '10.20.30.40' and options.measurePing.DestAddress == '10.20.30.40', 'CyclePingHost did not include custom host')
    CyclePingHost()
    check(vars.NetPingHost == '1.1.1.1', 'CyclePingHost did not wrap back to 1.1.1.1')

    check(UsageDay(4, {year=2026, month=12, day=15, hour=3}) == '2026-12-14', 'Network UsageDay before reset hour did not roll to previous day')
    check(UsageDay(4, {year=2026, month=12, day=15, hour=4}) == '2026-12-15', 'Network UsageDay at reset hour did not stay on current day')
    ResetSessionData()
    values.measureNetIn, values.measureNetOut = 10485760, 5242880
    Update()
    check(vars.NetDataText:find('15.0 MB / ', 1, true), 'Session data usage did not accumulate: ' .. tostring(vars.NetDataText))
    ResetSessionData()
    check(vars.NetDataText:find('^0%.0 MB / '), 'ResetSessionData did not zero session counter: ' .. tostring(vars.NetDataText))
    OpenUsageResetMenu()
    check(count('!SkinCustomMenu') >= 1, 'OpenUsageResetMenu did not open !SkinCustomMenu')
    check(options.Rainmeter.ContextTitle == 'Reset session data' and
        options.Rainmeter.ContextTitle2 == "Reset today's data" and
        options.Rainmeter.ContextTitle3 == 'Open data usage log',
        'OpenUsageResetMenu missing session, daily reset, or open log item')

    values.MeasureNetworkBridge = 'VPN=1\nVPNNAME=WireGuard\nDNS=Cloudflare\nDNSRAW=1.1.1.1'
    Update()
    check(vars.NetVpnDnsLabel == 'VPN / DNS' and vars.NetVpnDnsText == 'WireGuard [\\x00B7] Cloudflare',
        'VPN / DNS bridge parsing failed: ' .. tostring(vars.NetVpnDnsText))
    values.MeasureNetworkBridge = 'VPN=0\nVPNNAME=\nDNS=Google\nDNSRAW=8.8.8.8'
    Update()
    check(vars.NetVpnDnsLabel == 'DNS' and vars.NetVpnDnsText == 'Google',
        'Non-VPN DNS bridge parsing failed: ' .. tostring(vars.NetVpnDnsText))

    -- DNS picker, custom DNS entries, persistence and suite menu
    SuiteMenu()
    check(count('!SkinMenu') >= 1, 'SuiteMenu did not open !SkinMenu')
    check(options.Rainmeter.ContextTitle18 == 'DNS server...', 'SuiteMenu missing ContextTitle18 DNS server...')

    values.MeasureNetworkBridge = 'VPN=0\nVPNNAME=\nDNS=Cloudflare\nDNSRAW=1.1.1.1\nDNSMODE=static'
    Update()
    OpenDnsPicker()
    check(count('!SkinCustomMenu') >= 1, 'OpenDnsPicker did not open !SkinCustomMenu')
    check(options.Rainmeter.ContextTitle2 == '* Cloudflare (1.1.1.1)',
        'OpenDnsPicker did not mark active preset: ' .. tostring(options.Rainmeter.ContextTitle2))

    SelectDnsPreset(1)
    check(count('!CommandMeasure', 'MeasureNetworkBridge', 'setdns auto') == 1,
        'SelectDnsPreset(1) did not dispatch setdns auto')
    SelectDnsPreset(2)
    check(count('!CommandMeasure', 'MeasureNetworkBridge', 'setdns 1.1.1.1 1.0.0.1') == 1,
        'SelectDnsPreset(2) did not dispatch Cloudflare primary/secondary')

    -- Invalid custom DNS inputs must be rejected without writing UserSettings.inc
    local writesBefore = count('!WriteKeyValue', 'Variables', 'NetCustomDns', userSettings)
    vars.NetDnsInput = 'BadEntry=not-an-ip'
    SaveCustomDns()
    vars.NetDnsInput = 'Mixed=1.1.1.1,2606:4700:4700::1111'
    SaveCustomDns()
    check(count('!WriteKeyValue', 'Variables', 'NetCustomDns', userSettings) == writesBefore,
        'SaveCustomDns persisted invalid or mixed-family DNS')

    -- Valid custom DNS formats: Label=Primary,Secondary and bare IP
    vars.NetDnsInput = 'NextDNS [Home]=45.90.28.10,45.90.30.10'
    SaveCustomDns()
    check(vars.NetCustomDns == 'NextDNS Home|45.90.28.10,45.90.30.10',
        'SaveCustomDns did not sanitize/serialize custom DNS: ' .. tostring(vars.NetCustomDns))
    check(count('!WriteKeyValue', 'Variables', 'NetCustomDns', userSettings) == writesBefore + 1,
        'SaveCustomDns did not persist NetCustomDns to UserSettings.inc')
    check(count('!CommandMeasure', 'MeasureNetworkBridge', 'setdns 45.90.28.10 45.90.30.10') == 1,
        'SaveCustomDns did not apply newly added custom DNS')

    vars.NetDnsInput = '2606:4700:4700::1111'
    SaveCustomDns()
    check(vars.NetCustomDns:find('2606:4700:4700::1111|2606:4700:4700::1111', 1, true) ~= nil,
        'SaveCustomDns did not accept IPv6-only custom DNS: ' .. tostring(vars.NetCustomDns))

    -- Custom DNS label resolution on card when helper returns raw IP
    values.MeasureNetworkBridge = 'VPN=0\nVPNNAME=\nDNS=45.90.28.10\nDNSRAW=45.90.28.10\nDNSMODE=static'
    Update()
    check(vars.NetVpnDnsText == 'NextDNS Home',
        'updateVpnDns did not resolve custom DNS label: ' .. tostring(vars.NetVpnDnsText))

    OpenDnsPicker()
    check(options.Rainmeter.ContextTitle9 == '* NextDNS Home (45.90.28.10)',
        'OpenDnsPicker did not list or mark active custom DNS: ' .. tostring(options.Rainmeter.ContextTitle9))

    SelectCustomDns(1)
    check(count('!CommandMeasure', 'MeasureNetworkBridge', 'setdns 45.90.28.10 45.90.30.10') == 2,
        'SelectCustomDns did not dispatch setdns for custom entry')

    -- DHCP active check
    values.MeasureNetworkBridge = 'VPN=0\nVPNNAME=\nDNS=192.168.1.1\nDNSRAW=192.168.1.1\nDNSMODE=dhcp'
    Update()
    OpenDnsPicker()
    check(options.Rainmeter.ContextTitle == '* Automatic (DHCP)',
        'OpenDnsPicker did not mark Automatic (DHCP) when DNSMODE=dhcp: ' .. tostring(options.Rainmeter.ContextTitle))

    RemoveCustomDns(1)
    check(vars.NetCustomDns == '2606:4700:4700::1111|2606:4700:4700::1111',
        'RemoveCustomDns did not remove first custom entry: ' .. tostring(vars.NetCustomDns))

    if vars.NetUsageFile then
        local store = dofile(root .. '/@Resources/FileStore.lua')
        local netHistoryFile = scratch .. '/net-history.csv'
        os.remove(vars.NetUsageFile)
        os.remove(netHistoryFile)
        os.time = function(tbl)
            if tbl then return realTime(tbl) end
            return clock
        end
        values.measureNetIn, values.measureNetOut = 0, 0
        Initialize()
        for t = 1, 360, 60 do
            clock = clock + 60
            Update()
        end
        check(store.read(vars.NetUsageFile) == nil, 'Idle 0-byte Network ticks unexpectedly wrote net-usage.txt')
        check(store.read(netHistoryFile) == nil, 'Idle 0-byte Network ticks unexpectedly wrote net-history.csv')
        values.measureNetIn, values.measureNetOut = 1024, 1024
        clock = clock + 1
        Update()
        check(store.read(vars.NetUsageFile) ~= nil, 'Dirty Network delta >= 1 KiB did not save after 300s')
        check((store.read(netHistoryFile) or ''):find('^Date,DownBytes,UpBytes,DownGiB,UpGiB\n') ~= nil,
            'Dirty Network flush did not write net-history.csv with header and GiB columns')
        values.measureNetIn, values.measureNetOut = 500, 0
        clock = clock + 1
        Update()
        FlushUsage()
        check((store.read(vars.NetUsageFile) or ''):find('RX=1524', 1, true) ~= nil, 'FlushUsage did not persist pending Network delta')
        ResetDailyData()
        check(vars.NetDataText == '0.0 MB / 0.0 MB', 'ResetDailyData did not zero both counters: ' .. tostring(vars.NetDataText))
        local resetNetRaw = store.read(vars.NetUsageFile) or ''
        check(resetNetRaw:find('RX=0', 1, true) ~= nil and resetNetRaw:find('TX=0', 1, true) ~= nil,
            'ResetDailyData did not persist RX=0 and TX=0')

        -- Multi-day CSV history: 7 days, 30 days, and all-time totals (including TB formatting)
        os.time = realTime
        os.remove(vars.NetUsageFile)
        local d2 = os.date('%Y-%m-%d', realTime() - 2 * 86400)
        local d15 = os.date('%Y-%m-%d', realTime() - 15 * 86400)
        local d60 = os.date('%Y-%m-%d', realTime() - 60 * 86400)
        local todayStr = UsageDay(4)
        local gib = 1073741824
        local tib = 1099511627776
        check(store.write(netHistoryFile, string.format(
            'Date,DownBytes,UpBytes\n%s,%.0f,0\n%s,%.0f,%.0f\n%s,%.0f,%.0f\n',
            d60, tib, d15, 2 * gib, gib, d2, 4 * gib, gib)), 'Failed to seed net-history.csv')
        values.measureNetIn, values.measureNetOut = gib, gib
        Initialize()
        Update()
        check(vars.NetDataTooltip:find('7 days: 7.00 GB (5.00 GB down / 2.00 GB up)', 1, true) ~= nil,
            'NetDataTooltip 7-day total incorrect: ' .. tostring(vars.NetDataTooltip))
        check(vars.NetDataTooltip:find('30 days: 10.00 GB (7.00 GB down / 3.00 GB up)', 1, true) ~= nil,
            'NetDataTooltip 30-day total incorrect: ' .. tostring(vars.NetDataTooltip))
        check(vars.NetDataTooltip:find('All time: 1.01 TB (1.01 TB down / 3.00 GB up)', 1, true) ~= nil,
            'NetDataTooltip all-time TB total incorrect: ' .. tostring(vars.NetDataTooltip))
        ResetDailyData()
        local afterResetNetCsv = store.read(netHistoryFile) or ''
        check(afterResetNetCsv:find(todayStr .. ',0,0', 1, true) ~= nil and
            afterResetNetCsv:find(d60 .. ',', 1, true) ~= nil,
            'ResetDailyData did not zero today while preserving past days in net-history.csv')
        OpenUsageLog()
        check(count('!Execute') == 0 and calls[#calls][1] == '["' .. netHistoryFile .. '"]',
            'OpenUsageLog did not launch net-history.csv')
        check((store.read(vars.NetUsageFile) or ''):find('RX=0', 1, true) ~= nil,
            'OpenUsageLog did not keep net-usage.txt synced')

        -- Helper MeasureUsageBridge path: persistent session, decimal/binary switch, and pipe commands
        local nowReal = realTime()
        values.MeasureUsageBridge = string.format(
            'UPDATED=%d\nDATE=%s\nSESS_NET_RX=1048576\nSESS_NET_TX=1048576\nDAY_NET_RX=10485760\nDAY_NET_TX=5242880\n' ..
            'HIST_NET_7RX=1048576\nHIST_NET_7TX=0\nHIST_NET_30RX=2097152\nHIST_NET_30TX=0\nHIST_NET_ALLRX=4194304\nHIST_NET_ALLTX=0',
            nowReal, todayStr)
        vars.DiskBinaryUnits = '1'
        Initialize()
        Update()
        check(vars.NetDataText == '2.0 MB / 15.0 MB', 'Helper MeasureUsageBridge NetDataText mismatch: ' .. tostring(vars.NetDataText))
        check(options.meterUploadValue and options.meterUploadValue.AutoScale == '1k' and
            options.meterDownloadValue and options.meterDownloadValue.AutoScale == '1k',
            'Network rate meters did not switch to AutoScale=1k for binary mode')
        check(vars.NetDataTooltip:find('7 days: 16.0 MB (11.0 MB down / 5.0 MB up)', 1, true) ~= nil,
            'Helper MeasureUsageBridge 7-day tooltip mismatch: ' .. tostring(vars.NetDataTooltip))
        vars.DiskBinaryUnits = '0'
        Update()
        check(options.meterUploadValue.AutoScale == '1' and options.meterDownloadValue.AutoScale == '1',
            'Network rate meters did not switch to AutoScale=1 for decimal mode')
        ResetSessionData()
        check(count('!CommandMeasure', 'MeasureUsageBridge', 'usagereset net session') == 1,
            'ResetSessionData did not dispatch usagereset net session')
        ResetDailyData()
        check(count('!CommandMeasure', 'MeasureUsageBridge', 'usagereset net daily') == 1,
            'ResetDailyData did not dispatch usagereset net daily')
        FlushUsage()
        check(count('!CommandMeasure', 'MeasureUsageBridge', 'usageflush') == 1,
            'FlushUsage did not dispatch usageflush')
        OpenUsageLog()
        check(count('!CommandMeasure', 'MeasureUsageBridge', 'usageopen net') == 1,
            'OpenUsageLog did not dispatch usageopen net')
        values.MeasureUsageBridge = ''
        vars.DiskBinaryUnits = nil
    end
    print('PASS: Ping jitter/target switcher, session/daily data tracking, and VPN/DNS bridge')
    os.time = realTime
end
