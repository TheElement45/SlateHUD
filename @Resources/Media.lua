local capabilities = {}
local active = false
local connected = false
local lastText, lastConnected
local options, variables, visibility = {}, {}, {}

local showRemaining = false
local seekHover = false
local seekPulsing = false
local artHover = false
local pillHover = false
local volHover = false
local volFlashing = false
local volUnavailable = false

local errorMessage = nil
local errorUntil = nil
local compactActive = nil
local lastVisAccent = ''
local lastMediaHeight = nil

local currentAccentRgb = nil
local currentSessionId = ''
local currentSessionName = ''
local currentLocked = false
local currentSessions = {}
local pickerSessionIds = {}

local currentProgress = 0
local currentPosSec = 0
local currentDurSec = 0
local currentPosStr = '00:00'
local currentDurStr = '00:00'
local currentShuffle = 0
local currentRepeat = 0
local currentCover = ''
local currentAlbum = ''
local currentTitle = 'Nothing playing'
local currentArtist = 'Play music in any app'

local ctxMenu
local scriptDir = type(debug) == 'table' and debug.getinfo and (debug.getinfo(1, 'S').source:match('^@?(.*[/\\])') or '') or ''

local function option(meter, key, value)
    local id = meter .. ':' .. key
    if options[id] == value then return end
    options[id] = value
    SKIN:Bang('!SetOption', meter, key, value)
end

local function setVar(name, value)
    if variables[name] == value then return end
    variables[name] = value
    SKIN:Bang('!SetVariable', name, value)
end

local function show(name, visible, group)
    visible = not not visible
    if visibility[name] == visible then return end
    visibility[name] = visible
    SKIN:Bang((visible and '!ShowMeter' or '!HideMeter') .. (group and 'Group' or ''), name)
end

function SanitizeMediaText(text)
    if text == nil then return '' end
    local s = tostring(text):gsub('[\r\n\t]+', ' ')
    s = s:gsub('#', '\239\188\131'):gsub('%[', '\239\188\187'):gsub('%]', '\239\188\189')
    return s
end

function FriendlyPlayerName(id)
    if not id or id == '' then return '' end
    local s = tostring(id):match('^%s*(.-)%s*$')
    local lower = s:lower()
    if lower == 'com.github.th-ch.youtube-music' or lower:find('youtube-music', 1, true) or
       lower:find('youtubemusic', 1, true) or lower:find('pear', 1, true) then return 'YouTube Music' end
    if lower:find('spotify', 1, true) then return 'Spotify' end
    if lower:find('applemusic', 1, true) then return 'Apple Music' end
    if lower:find('zunemusic', 1, true) or lower:find('windowsmediaplayer', 1, true) or lower:find('media.player', 1, true) then return 'Media Player' end
    if lower:find('tidal', 1, true) then return 'TIDAL' end
    if lower:find('deezer', 1, true) then return 'Deezer' end
    if lower:find('qobuz', 1, true) then return 'Qobuz' end
    if lower:find('amazonmusic', 1, true) then return 'Amazon Music' end
    if lower:find('musicbee', 1, true) then return 'MusicBee' end
    if lower:find('foobar2000', 1, true) then return 'foobar2000' end
    if lower:find('aimp', 1, true) then return 'AIMP' end
    if lower:find('vlc', 1, true) then return 'VLC' end
    if lower:find('cider', 1, true) then return 'Cider' end
    if lower:find('plexamp', 1, true) then return 'Plexamp' end
    if lower:find('winamp', 1, true) then return 'Winamp' end
    if lower:find('dopamine', 1, true) then return 'Dopamine' end
    if lower:find('audacious', 1, true) then return 'Audacious' end
    if lower:find('mediamonkey', 1, true) then return 'MediaMonkey' end
    if lower:find('soundcloud', 1, true) then return 'SoundCloud' end
    if lower:find('itunes', 1, true) then return 'iTunes' end
    if lower:find('msedge', 1, true) then return 'Edge' end
    if lower:find('chrome', 1, true) then return 'Chrome' end
    if lower:find('brave', 1, true) then return 'Brave' end
    if lower:find('firefox', 1, true) then return 'Firefox' end
    if lower:find('opera', 1, true) then return 'Opera' end
    if lower:find('vivaldi', 1, true) then return 'Vivaldi' end
    if lower:find('discord', 1, true) then return 'Discord' end

    s = s:match('[/\\]([^/\\]+)$') or s
    local pkg = s:match('^([^_]+)_[^!]+!')
    if pkg then
        s = pkg:match('%.([^%.]+)$') or pkg
    end
    s = s:gsub('%.[Ee][Xx][Ee]$', '')
    return s
end

function MediaConnected(text, now)
    local updated = tonumber(text:match('^UPDATED=(%d+)\r?\nCONNECTED=1%s*$'))
    return updated and updated <= now + 1 and now - updated <= 5
end

function ParseMedia(text)
    local fields, start = {}, 1
    while start <= #text do
        local ending = text:find('||', start, true)
        local field = text:sub(start, ending and ending - 1 or #text)
        local key, value = field:match('^([A-Z]+)=(.*)$')
        if key then fields[key] = value end
        if not ending then break end
        start = ending + 2
    end
    return fields
end

local function parseSeconds(str)
    if not str or str == '' then return 0 end
    local h, m, s = str:match('^(%d+):(%d+):(%d+)$')
    if h then return tonumber(h) * 3600 + tonumber(m) * 60 + tonumber(s) end
    local m2, s2 = str:match('^(%d+):(%d+)$')
    if m2 then return tonumber(m2) * 60 + tonumber(s2) end
    return 0
end

local function formatSeconds(sec)
    sec = math.max(0, math.floor(sec + 0.5))
    if sec >= 3600 then
        local h = math.floor(sec / 3600)
        local m = math.floor((sec % 3600) / 60)
        local s = sec % 60
        return string.format('%d:%02d:%02d', h, m, s)
    end
    return string.format('%02d:%02d', math.floor(sec / 60), sec % 60)
end

local function displayDuration()
    if showRemaining and currentDurSec > 0 then
        return '-' .. formatSeconds(math.max(0, currentDurSec - currentPosSec))
    end
    return currentDurStr
end

local function readStream(measureName, fileVar, defaultPath, mode)
    local customPath = SKIN and SKIN.GetVariable and SKIN:GetVariable(fileVar, '') or ''
    if customPath == '' and SKIN and SKIN.GetMeasure then
        local bridge = SKIN:GetMeasure(measureName)
        local bridged = bridge and bridge.GetStringValue and bridge:GetStringValue() or ''
        if bridged ~= '' then return bridged end
    end
    local path = customPath ~= '' and customPath or defaultPath
    local file = io.open(path, mode or 'r')
    local content = file and file:read('*a') or ''
    if file then file:close() end
    return content
end

local function getVar(name, default)
    if SKIN and SKIN.GetVariable then
        return SKIN:GetVariable(name, default)
    end
    return default
end

local function activeAccentRgb()
    if getVar('MediaCoverAccent', '0') == '1' and connected and active and currentAccentRgb then
        return currentAccentRgb
    end
    return nil
end

local function accentRgba()
    local rgb = activeAccentRgb()
    return rgb and (rgb .. ',255') or '#ColorAccent#'
end

local function syncVisualizerAccent()
    local push = activeAccentRgb() or ''
    if push == lastVisAccent then return end
    lastVisAccent = push
    if not SKIN or not SKIN.Bang then return end
    local root = getVar('ROOTCONFIG', 'SlateHUD')
    SKIN:Bang('!CommandMeasure', 'MeasureVisualState', "SetCoverAccent('" .. push .. "')", root .. '\\Visualizer')
end

local function applyArtBorder()
    local accent = activeAccentRgb()
    local stroke = '#CardStroke#'
    if artHover and connected then
        stroke = accentRgba()
    elseif accent then
        stroke = accent .. ',120'
    end
    option('MeterAlbumArtBorder', 'Shape',
        'Rectangle 0,0,(92*#UiScale#),(92*#UiScale#),(8*#UiScale#)| Fill Color 0,0,0,1 | StrokeWidth 1 | Stroke Color ' .. stroke)
end

local function applyBackgroundStroke(compact)
    local hVar = compact and '#MediaCompactCardH#' or '#MediaCardH#'
    local accent = activeAccentRgb()
    local stroke = accent and (accent .. ',70') or '#CardStroke#'
    option('MeterBackground', 'Shape',
        'Rectangle 0,0,(#WideCardW#*#UiScale#),(' .. hVar .. '*#UiScale#),(#CardRadius#*#UiScale#)| Fill Color #CardFill# | StrokeWidth 1 | Stroke Color ' .. stroke)
end

local function updateProgressShape()
    local progPx = (currentProgress > 0) and math.max(4, math.floor(192 * currentProgress / 100 + 0.5)) or 0
    local barH = seekPulsing and 6 or 4
    local trackY = seekPulsing and 4 or 5
    local radius = seekPulsing and 3 or 2
    local barColor = '#ColorMuted#'
    if progPx == 0 then
        barColor = '0,0,0,0'
    elseif seekPulsing then
        barColor = '#ColorPrimary#'
    elseif capabilities.seek then
        barColor = accentRgba()
    end
    local knobColor = (seekHover and capabilities.seek and not seekPulsing) and '#ColorPrimary#' or '0,0,0,0'
    local knobX = math.max(4, math.min(188, progPx))

    setVar('MediaProgPx', tostring(progPx))
    setVar('MediaBarColor', barColor)
    setVar('MediaKnobColor', knobColor)
    option('MeterProgressBar', 'Shape', string.format(
        'Rectangle 0,(%d*#UiScale#),(192*#UiScale#),(%d*#UiScale#),(%d*#UiScale#)| Fill Color #BarBack# | StrokeWidth 0',
        trackY, barH, radius))
    option('MeterProgressBar', 'Shape2', string.format(
        'Rectangle 0,(%d*#UiScale#),(%d*#UiScale#),(%d*#UiScale#),(%d*#UiScale#)| Fill Color %s | StrokeWidth 0',
        trackY, progPx, barH, radius, barColor))
    option('MeterProgressBar', 'Shape3', string.format(
        'Ellipse (%d*#UiScale#),(7*#UiScale#),(4*#UiScale#)| Fill Color %s | StrokeWidth 0',
        knobX, knobColor))
end

local function isHeadphoneDevice(name)
    local lower = (name or ''):lower()
    return lower:find('headphone', 1, true) ~= nil or
           lower:find('headset', 1, true) ~= nil or
           lower:find('earphone', 1, true) ~= nil or
           lower:find('earbud', 1, true) ~= nil or
           lower:find('airpod', 1, true) ~= nil or
           lower:find('buds', 1, true) ~= nil or
           lower:find('iem', 1, true) ~= nil or
           lower:find('wh-', 1, true) ~= nil or
           lower:find('wf-', 1, true) ~= nil or
           lower:find('bose', 1, true) ~= nil or
           lower:find('sennheiser', 1, true) ~= nil
end

local function applyVolumeColors()
    local accent = accentRgba()
    local color = volUnavailable and '#ColorMuted#' or ((volHover or volFlashing) and accent or '#ColorSecondary#')
    option('MeterVolume', 'FontColor', color)
    option('MeterVolIcon', 'FontColor', color)
    local cursor = volUnavailable and '0' or '1'
    option('MeterVolume', 'MouseActionCursor', cursor)
    option('MeterVolIcon', 'MouseActionCursor', cursor)
end

function SyncAudio()
    local now = os.time()
    if errorMessage and errorUntil and now >= errorUntil then
        errorMessage = nil
        errorUntil = nil
    end

    local raw = SKIN and SKIN.GetMeasure and SKIN:GetMeasure('MeasureVolumeRaw')
    local device = raw and raw.GetStringValue and raw:GetStringValue() or ''
    local volVal = raw and raw.GetValue and raw:GetValue() or nil
    local hasAudioMeasure = (raw ~= nil) and (device ~= '' or volVal ~= nil)

    local pillIcon = '[\\xE7F6]'
    if hasAudioMeasure then
        volUnavailable = (device == '' or device == 'Unavailable')
        if volUnavailable then
            option('MeterVolume', 'Text', 'N/A')
            option('MeterVolIcon', 'Text', '[\\xE74F]')
            pillIcon = '[\\xE74F]'
        else
            local v = tonumber(volVal) or 0
            if v < 0 then
                option('MeterVolume', 'Text', 'Muted')
                option('MeterVolIcon', 'Text', '[\\xE74F]')
            else
                local pct = math.max(0, math.min(100, math.floor(v + 0.5)))
                option('MeterVolume', 'Text', pct .. '%')
                local icon = pct == 0 and '[\\xE74F]' or (pct <= 33 and '[\\xE993]' or (pct <= 66 and '[\\xE994]' or '[\\xE995]'))
                option('MeterVolIcon', 'Text', icon)
            end
            pillIcon = isHeadphoneDevice(device) and '[\\xE7F6]' or '[\\xE7F5]'
        end
    else
        volUnavailable = false
    end

    applyVolumeColors()
    option('MeterAudioPillIcon', 'Text', pillIcon)

    local accent = accentRgba()
    if errorMessage then
        local safeErr = SanitizeMediaText(errorMessage)
        option('MeterAudioPillText', 'Text', safeErr)
        option('MeterAudioPillText', 'FontColor', '#ColorCrit#')
        option('MeterAudioPillIcon', 'FontColor', '#ColorCrit#')
        option('MeterAudioPillSwitchIcon', 'FontColor', '#ColorCrit#')
        option('MeterAudioPillBg', 'Shape',
            'Rectangle 0,0,(296*#UiScale#),(22*#UiScale#),(6*#UiScale#)| Fill Color #ColorSwitchFill# | StrokeWidth 1 | Stroke Color #ColorCrit#')
        option('MeterAudioPillBg', 'ToolTipText', safeErr)
    else
        local safeDevice = SanitizeMediaText(device)
        local pillText = hasAudioMeasure and (volUnavailable and 'No audio device' or safeDevice) or '%1'
        local txtColor = volUnavailable and '#ColorMuted#' or (pillHover and '#ColorPrimary#' or '#ColorSecondary#')
        local iconColor = volUnavailable and '#ColorMuted#' or (pillHover and accent or '#ColorSecondary#')
        local switchColor = pillHover and accent or '#ColorMuted#'
        local bgFill = pillHover and '255,255,255,24' or '#ColorSwitchFill#'
        local bgStroke = pillHover and accent or '255,255,255,14'
        option('MeterAudioPillText', 'Text', pillText)
        option('MeterAudioPillText', 'FontColor', txtColor)
        option('MeterAudioPillIcon', 'FontColor', iconColor)
        option('MeterAudioPillSwitchIcon', 'FontColor', switchColor)
        option('MeterAudioPillBg', 'Shape',
            'Rectangle 0,0,(296*#UiScale#),(22*#UiScale#),(6*#UiScale#)| Fill Color ' .. bgFill .. ' | StrokeWidth 1 | Stroke Color ' .. bgStroke)
        local tipCurrent = hasAudioMeasure and (volUnavailable and 'Unavailable' or safeDevice) or '[MeasureVolumeRaw]'
        option('MeterAudioPillBg', 'ToolTipText',
            'Click: switch audio output | Middle-click: mute | Current: ' .. tipCurrent)
    end
end

local function applyControlButtons()
    local accent = accentRgba()
    local playAccent = activeAccentRgb()
    if not connected then
        option('MeterPlayBg', 'Shape',
            'Ellipse (12*#UiScale#),(12*#UiScale#),(12*#UiScale#)| Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #CardStroke#')
    elseif playAccent then
        option('MeterPlayBg', 'Shape',
            'Ellipse (12*#UiScale#),(12*#UiScale#),(12*#UiScale#)| Fill Color ' .. playAccent .. ',42 | StrokeWidth 1 | Stroke Color ' .. playAccent .. ',120')
    else
        option('MeterPlayBg', 'Shape',
            'Ellipse (12*#UiScale#),(12*#UiScale#),(12*#UiScale#)| Fill Color #ColorSwitchFill# | StrokeWidth 1 | Stroke Color #CardStroke#')
    end

    for command, meter in pairs({prev = 'MeterPrevButton', playpause = 'MeterPlayPauseButton', next = 'MeterNextButton'}) do
        local available = connected and (active and capabilities[command] or command == 'playpause' and not active)
        local color = available and (command == 'playpause' and accent or '#ColorPrimary#') or '#ColorMuted#'
        option(meter, 'FontColor', color)
        option(meter, 'MouseActionCursor', available and '1' or '0')
        option(meter, 'ToolTipText', not available and 'Not supported by this player' or
            command == 'playpause' and (active and 'Play / Pause' or ('Open ' .. SanitizeMediaText(getVar('MusicAppName', 'YouTube Music')))) or
            command == 'prev' and 'Previous track' or 'Next track')
        local hoverColor = command == 'playpause' and '#ColorPrimary#' or accent
        option(meter, 'MouseOverAction', available and
            '[!SetOption ' .. meter .. ' FontColor "' .. hoverColor .. '"][!UpdateMeter ' .. meter .. '][!Redraw]' or '')
    end

    local showTransportExtras = (not compactActive) and connected and active
    show('MeterShuffleButton', showTransportExtras)
    show('MeterRepeatButton', showTransportExtras)

    local shufAvail = connected and active and capabilities.shuffle == true
    local shufActive = shufAvail and currentShuffle == 1
    local shufColor = not shufAvail and '#ColorMuted#' or (shufActive and accent or '#ColorSecondary#')
    local shufHover = shufActive and '#ColorPrimary#' or accent
    option('MeterShuffleButton', 'FontColor', shufColor)
    option('MeterShuffleButton', 'MouseActionCursor', shufAvail and '1' or '0')
    option('MeterShuffleButton', 'ToolTipText', not shufAvail and 'Shuffle not supported by this player' or
        (shufActive and 'Shuffle: On' or 'Shuffle: Off'))
    option('MeterShuffleButton', 'MouseOverAction', shufAvail and
        '[!SetOption MeterShuffleButton FontColor "' .. shufHover .. '"][!UpdateMeter MeterShuffleButton][!Redraw]' or '')

    local repAvail = connected and active and capabilities['repeat'] == true
    local repActive = repAvail and currentRepeat > 0
    option('MeterRepeatButton', 'Text', currentRepeat == 1 and '[\\xE8ED]' or '[\\xE8EE]')
    local repColor = not repAvail and '#ColorMuted#' or (repActive and accent or '#ColorSecondary#')
    local repHover = repActive and '#ColorPrimary#' or accent
    option('MeterRepeatButton', 'FontColor', repColor)
    option('MeterRepeatButton', 'MouseActionCursor', repAvail and '1' or '0')
    option('MeterRepeatButton', 'ToolTipText', not repAvail and 'Repeat not supported by this player' or
        (currentRepeat == 1 and 'Repeat: Track' or (currentRepeat == 2 and 'Repeat: All' or 'Repeat: Off')))
    option('MeterRepeatButton', 'MouseOverAction', repAvail and
        '[!SetOption MeterRepeatButton FontColor "' .. repHover .. '"][!UpdateMeter MeterRepeatButton][!Redraw]' or '')
end

local function loadContextMenu()
    if ctxMenu then return ctxMenu end
    local source = scriptDir ~= '' and scriptDir or getVar('@', '')
    if source ~= '' then
        ctxMenu = dofile(source .. 'ContextMenu.lua')
    end
    return ctxMenu
end

local function mediaExtraMenuItems()
    local focusLabel = active and 'Focus player' or 'Open music app'
    local lockLabel = currentLocked and 'Lock player (On)' or 'Lock player (Off)'
    local accentLabel = getVar('MediaCoverAccent', '0') == '1' and 'Album art accent (On)' or 'Album art accent (Off)'
    local compactLabel = getVar('MediaCompactIdle', '0') == '1' and 'Compact idle mode (On)' or 'Compact idle mode (Off)'
    return {
        {focusLabel, '[!CommandMeasure MeasureMedia "ArtClick()"]'},
        {'Refresh album art', '[!CommandMeasure MeasureMedia "Control(\'refetchcover\')"]'},
        {lockLabel, '[!CommandMeasure MeasureMedia "Control(\'lockplayer\')"]'},
        {'Switch player...', '[!CommandMeasure MeasureMedia "OpenPlayerPicker()"]'},
        {accentLabel, '[!CommandMeasure MeasureMedia "ToggleCoverAccent()"]'},
        {compactLabel, '[!CommandMeasure MeasureMedia "ToggleCompactIdle()"]'}
    }
end

local function syncContextMenu()
    local cm = loadContextMenu()
    if cm and cm.syncSuite then
        cm.syncSuite(SKIN, option)
    end
    local extras = mediaExtraMenuItems()
    for i = 1, #extras do
        local slot = 19 + i
        if slot <= 25 then
            option('Rainmeter', 'ContextTitle' .. slot, extras[i][1])
            option('Rainmeter', 'ContextAction' .. slot, extras[i][2])
        end
    end
end

local function applyCardMode(musicAppName)
    local wantCompact = (getVar('MediaCompactIdle', '0') == '1') and connected and (not active)
    local compactH = tonumber(getVar('MediaCompactCardH', '76')) or 76
    local fullH = tonumber(getVar('MediaCardH', '140')) or 140
    local targetH = wantCompact and compactH or fullH

    if compactActive ~= wantCompact then
        compactActive = wantCompact
        if wantCompact then
            show('MediaFull', false, true)
            show('MediaCompact', true, true)
            option('MeterPad', 'Y', '((#MediaCompactCardH#+#ActiveFrameH#-1)*#UiScale#)')
            option('MeterVolIcon', 'Y', '((40+#CardShiftY#)*#UiScale#)')
            option('MeterVolume', 'Y', '((40+#CardShiftY#)*#UiScale#)')
            option('MeterAudioPillBg', 'Y', '((62+#CardShiftY#)*#UiScale#)')
            option('MeterAudioPillIcon', 'Y', '((73+#CardShiftY#)*#UiScale#)')
            option('MeterAudioPillText', 'Y', '((73+#CardShiftY#)*#UiScale#)')
            option('MeterAudioPillSwitchIcon', 'Y', '((73+#CardShiftY#)*#UiScale#)')
        else
            show('MediaCompact', false, true)
            show('MediaFull', true, true)
            visibility['MediaTimeline'] = nil
            visibility['MeterAlbumArt'] = nil
            visibility['MeterAlbumArtNote'] = nil
            visibility['MeterShuffleButton'] = nil
            visibility['MeterRepeatButton'] = nil
            option('MeterPad', 'Y', '((#MediaCardH#+#ActiveFrameH#-1)*#UiScale#)')
            option('MeterVolIcon', 'Y', '((106+#CardShiftY#)*#UiScale#)')
            option('MeterVolume', 'Y', '((106+#CardShiftY#)*#UiScale#)')
            option('MeterAudioPillBg', 'Y', '((125+#CardShiftY#)*#UiScale#)')
            option('MeterAudioPillIcon', 'Y', '((136+#CardShiftY#)*#UiScale#)')
            option('MeterAudioPillText', 'Y', '((136+#CardShiftY#)*#UiScale#)')
            option('MeterAudioPillSwitchIcon', 'Y', '((136+#CardShiftY#)*#UiScale#)')
        end
    end

    if wantCompact then
        option('MeterCompactSub', 'Text', 'Click to open ' .. SanitizeMediaText(musicAppName))
        option('MeterCompactArtBg', 'ToolTipText', 'Click to open ' .. SanitizeMediaText(musicAppName))
        option('MeterCompactTitle', 'ToolTipText', 'Click to open ' .. SanitizeMediaText(musicAppName))
    end

    applyBackgroundStroke(wantCompact)

    local shouldNotifyLayout = (lastMediaHeight == nil and wantCompact) or (lastMediaHeight ~= nil and lastMediaHeight ~= targetH)
    lastMediaHeight = targetH
    if shouldNotifyLayout and SKIN and SKIN.Bang then
        local root = getVar('ROOTCONFIG', 'SlateHUD')
        SKIN:Bang('!CommandMeasure', 'MeasureLayout', 'SetMediaHeight(' .. targetH .. ')', root .. '\\System')
    end
    return wantCompact
end

local function parseSessionList(raw)
    local out = {}
    if not raw or raw == '' then return out end
    for entry in raw:gmatch('[^;]+') do
        local id, name = entry:match('^(.-)~(.*)$')
        if id and id ~= '' then
            out[#out + 1] = { id = id, name = (name ~= '' and name) or FriendlyPlayerName(id) }
        end
    end
    return out
end

function Update()
    local source = getVar('@', '')
    local heartbeat = readStream('MeasureMediaHealthBridge', 'MediaHealthFile', source .. 'Cache/media-health.txt', 'r')
    connected = MediaConnected(heartbeat, os.time())
    local text = readStream('MeasureMediaBridge', 'MediaStatusFile', source .. 'Cache/media.txt', 'rb')
    if text == lastText and connected == lastConnected then
        SyncAudio()
        return 0
    end
    lastText, lastConnected = text, connected

    local fields = connected and ParseMedia(text) or {}
    local state = tonumber(fields.STATE) or 0
    local player = fields.PLAYER or ''
    active = (player ~= '' or state > 0) and connected
    local rawFriendly = (fields.PLAYERNAME and fields.PLAYERNAME ~= '') and fields.PLAYERNAME or FriendlyPlayerName(player)
    local playerName = SanitizeMediaText(rawFriendly)

    local musicAppName = getVar('MusicAppName', 'YouTube Music')
    local title = SanitizeMediaText(fields.TITLE or '')
    if title == '' or title == 'No Track Playing' then title = 'Nothing playing' end
    local artist = SanitizeMediaText(fields.ARTIST or '')
    if not connected then
        title, artist = 'Media helper offline', 'Waiting for a connection'
    elseif not active then
        if title == '' then title = 'Nothing playing' end
        artist = 'Click to open ' .. SanitizeMediaText(musicAppName)
    elseif artist == '' or artist == 'Unknown Artist' then
        artist = 'Play music in any app'
    end

    currentTitle = title
    currentArtist = artist
    currentAlbum = SanitizeMediaText(fields.ALBUM or '')
    currentSessionId = player
    currentSessionName = playerName ~= '' and playerName or (connected and 'None' or 'Offline')
    currentLocked = fields.LOCKED == '1'
    currentSessions = parseSessionList(fields.SESSIONLIST)
    currentShuffle = tonumber(fields.SHUFFLE) or 0
    currentRepeat = tonumber(fields.REPEAT) or 0

    local cover = fields.COVER or ''
    local image = cover ~= '' and io.open(cover, 'rb')
    if image then image:close() else cover = '' end
    currentCover = cover

    local r, g, b = (fields.ACCENT or ''):match('^(%d+),(%d+),(%d+)$')
    if r and tonumber(r) <= 255 and tonumber(g) <= 255 and tonumber(b) <= 255 then
        currentAccentRgb = r .. ',' .. g .. ',' .. b
    else
        currentAccentRgb = nil
    end

    currentPosStr = fields.POS or '00:00'
    currentDurStr = fields.DUR or '00:00'
    currentPosSec = tonumber(fields.POSSEC) or parseSeconds(currentPosStr)
    currentDurSec = tonumber(fields.DURSEC) or parseSeconds(currentDurStr)
    currentProgress = math.max(0, math.min(100, tonumber(fields.PROG) or 0))

    capabilities = {}
    local names = {'prev', 'playpause', 'next', 'seek', 'shuffle', 'repeat'}
    local index = 1
    for value in (fields.CAPS or '0,0,0,0,0,0'):gmatch('%d') do
        if index > 6 then break end
        capabilities[names[index]] = value == '1'
        index = index + 1
    end

    local compact = applyCardMode(musicAppName)
    syncVisualizerAccent()

    for name, value in pairs({
        MediaTitle = title,
        MediaArtist = artist,
        MediaAlbum = currentAlbum,
        MediaPosition = currentPosStr,
        MediaDuration = displayDuration(),
        MediaProgress = tostring(currentProgress),
        MediaCover = cover,
        MediaSession = currentSessionName,
        MediaStateIcon = state == 1 and '[\\xE769]' or '[\\xE768]'
    }) do
        setVar(name, value)
    end

    if not compact then
        show('MeterAlbumArt', cover ~= '')
        show('MeterAlbumArtNote', cover == '')
    end
    applyArtBorder()

    if not connected then
        option('MeterTrackTitle', 'FontColor', '#ColorWarn#')
        option('MeterTrackTitle', 'MouseActionCursor', '0')
        option('MeterArtistName', 'FontColor', '#ColorMuted#')
        option('MeterArtistName', 'MouseActionCursor', '0')
        option('MeterTrackTitle', 'ToolTipText', 'Media helper is offline - waiting for connection')
        option('MeterAlbumArtBorder', 'MouseActionCursor', '0')
        option('MeterAlbumArtBorder', 'ToolTipText', 'Media helper is offline')
    elseif not active then
        option('MeterTrackTitle', 'FontColor', '#ColorSecondary#')
        option('MeterTrackTitle', 'MouseActionCursor', '1')
        option('MeterArtistName', 'FontColor', '#ColorSecondary#')
        option('MeterArtistName', 'MouseActionCursor', '1')
        local openTip = 'Click to open ' .. SanitizeMediaText(musicAppName)
        option('MeterTrackTitle', 'ToolTipText', openTip)
        option('MeterAlbumArtBorder', 'MouseActionCursor', '1')
        option('MeterAlbumArtBorder', 'ToolTipText', openTip)
    else
        option('MeterTrackTitle', 'FontColor', '#ColorPrimary#')
        option('MeterTrackTitle', 'MouseActionCursor', '1')
        option('MeterArtistName', 'FontColor', '#ColorSecondary#')
        option('MeterArtistName', 'MouseActionCursor', '1')
        local tip = title .. ' - ' .. artist
        if currentAlbum ~= '' then tip = tip .. '#CRLF#Album: ' .. currentAlbum end
        tip = tip .. '#CRLF#Player: ' .. currentSessionName .. (currentLocked and ' (Locked)' or '') ..
            '#CRLF#Click: focus player | Middle-click: switch player'
        option('MeterTrackTitle', 'ToolTipText', tip)
        option('MeterAlbumArtBorder', 'MouseActionCursor', '1')
        option('MeterAlbumArtBorder', 'ToolTipText', 'Click: focus player | Middle-click: refresh album art')
    end

    local timeline = active and currentDurStr ~= '00:00'
    show('MediaTimeline', (not compact) and timeline, true)
    option('MeterTrackTitle', 'Y', timeline and '((27+#CardShiftY#)*#UiScale#)' or '((36+#CardShiftY#)*#UiScale#)')
    option('MeterArtistName', 'Y', timeline and '((47+#CardShiftY#)*#UiScale#)' or '((58+#CardShiftY#)*#UiScale#)')

    option('MeterSeekTarget', 'MouseActionCursor', capabilities.seek and '1' or '0')
    option('MeterSeekTarget', 'ToolTipText', capabilities.seek and 'Click to seek' or 'Seeking not supported by this player')
    updateProgressShape()
    applyControlButtons()
    SyncAudio()
    syncContextMenu()
    return 0
end

local function canAnimate()
    if not SKIN or getVar('UiAnimations', '0') ~= '1' then return false end
    if getVar('UiAnimationsBatterySaver', '1') == '1' and SKIN.GetMeasure then
        local power = SKIN:GetMeasure('MeasureAnimPower')
        if power and power.GetValue then
            SKIN:Bang('!UpdateMeasure', 'MeasureAnimPower')
            if power:GetValue() == 0 then return false end
        end
    end
    return true
end

function HoverSeek(on)
    if on and not capabilities.seek then return end
    seekHover = not not on
    updateProgressShape()
    SKIN:Bang('!UpdateMeter', 'MeterProgressBar')
    SKIN:Bang('!Redraw')
end

function PulseProgress(on)
    seekPulsing = not not on
    updateProgressShape()
    SKIN:Bang('!UpdateMeter', 'MeterProgressBar')
    SKIN:Bang('!Redraw')
end

function RestoreProgress()
    seekPulsing = false
    options['MeterProgressBar:Shape2'] = nil
    updateProgressShape()
    SKIN:Bang('!UpdateMeter', 'MeterProgressBar')
    SKIN:Bang('!Redraw')
end

function HoverArt(on)
    artHover = not not on
    applyArtBorder()
    SKIN:Bang('!UpdateMeter', 'MeterAlbumArtBorder')
    SKIN:Bang('!Redraw')
end

function HoverAudioPill(on)
    pillHover = not not on
    SyncAudio()
    SKIN:Bang('!UpdateMeter', 'MeterAudioPillBg')
    SKIN:Bang('!UpdateMeter', 'MeterAudioPillIcon')
    SKIN:Bang('!UpdateMeter', 'MeterAudioPillText')
    SKIN:Bang('!UpdateMeter', 'MeterAudioPillSwitchIcon')
    SKIN:Bang('!Redraw')
end

function HighlightVolume(on)
    volHover = not not on
    applyVolumeColors()
    SKIN:Bang('!UpdateMeter', 'MeterVolume')
    SKIN:Bang('!UpdateMeter', 'MeterVolIcon')
    SKIN:Bang('!Redraw')
end

function FlashVolumeHighlight(on)
    volFlashing = not not on
    applyVolumeColors()
    SKIN:Bang('!UpdateMeter', 'MeterVolume')
    SKIN:Bang('!UpdateMeter', 'MeterVolIcon')
    SKIN:Bang('!Redraw')
end

function FlashVolume()
    if not canAnimate() then return end
    SKIN:Bang('!CommandMeasure', 'MeasureUiAnim', 'Stop 2')
    SKIN:Bang('!CommandMeasure', 'MeasureUiAnim', 'Execute 2')
end

function RestoreControls()
    for _, meter in ipairs({'MeterShuffleButton', 'MeterPrevButton', 'MeterPlayPauseButton', 'MeterNextButton', 'MeterRepeatButton'}) do
        options[meter .. ':FontColor'] = nil
    end
    lastText = nil
    Update()
end

function ToggleRemaining()
    if not active or currentDurSec <= 0 then return end
    showRemaining = not showRemaining
    local text = displayDuration()
    setVar('MediaDuration', text)
    SKIN:Bang('!UpdateMeasure', 'MeasureDuration')
    SKIN:Bang('!UpdateMeter', 'MeterTimeTotal')
    SKIN:Bang('!Redraw')
end

function ArtClick()
    if not connected then return end
    if not active then
        SKIN:Bang('!EnableMeasure', 'MeasureOpenMusic')
        SKIN:Bang('!UpdateMeasure', 'MeasureOpenMusic')
        SKIN:Bang('!DisableMeasure', 'MeasureOpenMusic')
        return
    end
    Control('focusplayer')
end

function SuiteMenu()
    local cm = loadContextMenu()
    if cm and cm.openSuite then
        cm.openSuite(SKIN, mediaExtraMenuItems())
    end
end

function OpenPlayerPicker()
    if not connected then return end
    local cm = loadContextMenu()
    if not cm or not cm.openCustom then return end
    local items = {}
    pickerSessionIds = {}
    for i = 1, #currentSessions do
        local s = currentSessions[i]
        pickerSessionIds[i] = s.id
        local isCurrent = currentSessionId ~= '' and s.id:lower() == currentSessionId:lower()
        local label = (isCurrent and '* ' or '') .. SanitizeMediaText(s.name)
        if isCurrent and currentLocked then label = label .. ' [Locked]' end
        if #label > 30 then label = label:sub(1, 27) .. '...' end
        items[#items + 1] = { label, '[!CommandMeasure MeasureMedia "SelectPlayerIndex(' .. i .. ')"]' }
    end
    if #items == 0 then
        items[#items + 1] = {'No active players', '[]'}
    end
    items[#items + 1] = {'---', '[]'}
    if active then
        items[#items + 1] = { currentLocked and 'Unlock player' or 'Lock current player', '[!CommandMeasure MeasureMedia "Control(\'lockplayer\')"]' }
    end
    items[#items + 1] = {'Automatic player (reset)', '[!CommandMeasure MeasureMedia "Control(\'resetplayer\')"]'}
    cm.openCustom(SKIN, items)
end

function SelectPlayerIndex(idx)
    local id = pickerSessionIds[tonumber(idx) or 0]
    if id and id ~= '' then
        Control('selectplayer', id)
    end
end

function SelectPlayer(id)
    if id and id ~= '' then
        Control('selectplayer', id)
    end
end

local function writeSetting(key, value)
    local cm = loadContextMenu()
    local settingsPath = (cm and cm.ensureUserSettings and cm.ensureUserSettings(SKIN)) or (getVar('@', '') .. 'UserSettings.inc')
    SKIN:Bang('!WriteKeyValue', 'Variables', key, tostring(value), settingsPath)
    SKIN:Bang('!SetVariable', key, tostring(value))
end

function ToggleCoverAccent()
    local nextVal = getVar('MediaCoverAccent', '0') == '1' and '0' or '1'
    writeSetting('MediaCoverAccent', nextVal)
    lastText = nil
    Update()
    SKIN:Bang('!UpdateMeter', '*')
    SKIN:Bang('!Redraw')
end

function ToggleCompactIdle()
    local nextVal = getVar('MediaCompactIdle', '0') == '1' and '0' or '1'
    writeSetting('MediaCompactIdle', nextVal)
    lastText = nil
    Update()
    SKIN:Bang('!UpdateMeter', '*')
    SKIN:Bang('!Redraw')
end

function Control(command, arg)
    if not connected then return end
    if command == 'playpause' and not active then
        SKIN:Bang('!EnableMeasure', 'MeasureOpenMusic')
        SKIN:Bang('!UpdateMeasure', 'MeasureOpenMusic')
        SKIN:Bang('!DisableMeasure', 'MeasureOpenMusic')
        return
    end
    local sessionFree = (command == 'nextplayer' or command == 'resetplayer' or
                         command == 'lockplayer' or command == 'refetchcover' or
                         command == 'selectplayer' or command == 'focusplayer')
    if not sessionFree and (not active or not capabilities[command]) then return end

    local parameter = command
    if command == 'seek' then
        local clamped = math.max(0, math.min(100, tonumber(arg) or 0))
        parameter = 'seek ' .. clamped
        currentProgress = clamped
        setVar('MediaProgress', tostring(clamped))
        updateProgressShape()
        if canAnimate() then
            SKIN:Bang('!CommandMeasure', 'MeasureUiAnim', 'Stop 1')
            SKIN:Bang('!CommandMeasure', 'MeasureUiAnim', 'Execute 1')
        else
            SKIN:Bang('!UpdateMeter', 'MeterProgressBar')
            SKIN:Bang('!Redraw')
        end
    elseif command == 'selectplayer' then
        if not arg or arg == '' then return end
        parameter = 'selectplayer ' .. tostring(arg)
    end

    if SKIN and SKIN.GetMeasure and getVar('MediaStatusFile', '') == '' then
        local bridge = SKIN:GetMeasure('MeasureMediaBridge')
        if bridge and bridge.GetStringValue and bridge:GetStringValue() ~= '' then
            SKIN:Bang('!CommandMeasure', 'MeasureMediaBridge', parameter)
            return
        end
    end
    SKIN:Bang('!SetOption', 'MeasureSMTCCmd', 'Parameter', parameter)
    SKIN:Bang('!UpdateMeasure', 'MeasureSMTCCmd')
    SKIN:Bang('!CommandMeasure', 'MeasureSMTCCmd', 'Run')
end

function FinishControl(pipeOutput)
    local output = pipeOutput
    if not output or output == '' then
        local measure = SKIN.GetMeasure and SKIN:GetMeasure('MeasureSMTCCmd')
        output = measure and measure.GetStringValue and measure:GetStringValue() or ''
    end
    if output:find('MEDIA:ERROR', 1, true) then
        local message = output:match('MEDIA:ERROR%s*(.-)%s*$')
        if not message or message == '' then message = 'Media command failed' end
        errorMessage = message
        errorUntil = os.time() + 4
        SyncAudio()
        SKIN:Bang('!UpdateMeasureGroup', 'SMTC')
        SKIN:Bang('!UpdateMeter', '*')
        SKIN:Bang('!Redraw')
        return
    end
    errorMessage = nil
    errorUntil = nil
    Update()
    SKIN:Bang('!UpdateMeasureGroup', 'SMTC')
    SKIN:Bang('!UpdateMeter', '*')
    SKIN:Bang('!Redraw')
end
