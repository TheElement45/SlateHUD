-- Keep unavailable time estimates useful without inventing a remaining duration.
function DescribeBattery(percent, ac, status, seconds, formatted)
    if status == 0 then return '', 'Status', 'No battery', false end
    if ac == 1 then
        if percent == 100 then return 'Plugged in', 'Status', 'Fully charged', true end
        if status == 1 then return 'Plugged in', 'Status', 'Charging', true end
        return 'Plugged in', 'Status', 'Not charging', true
    end
    if ac == 0 then
        if seconds > 0 and seconds < 4294967295 and formatted ~= '' and formatted ~= 'Unknown' then
            return 'On battery', 'Time left', formatted, true
        end
        return 'On battery', 'Time left', 'No estimate', true
    end
    return 'Unavailable', 'Status', 'Power unknown', true
end

function ParseBatterySnapshot(raw)
    if type(raw) ~= 'string' or raw == '' then return nil end
    local info = {}
    for line in raw:gmatch('[^\r\n]+') do
        local k, v = line:match('^([A-Z]+)=(.*)$')
        if k then info[k] = v end
    end
    return info
end

local function shortPowerMode(mode)
    if mode == 'Efficiency' then return 'Eff' end
    if mode == 'Performance' then return 'Perf' end
    return mode
end

local function formatWatts(rateMw)
    local mw = tonumber(rateMw)
    if not mw or math.abs(mw) < 100 then return nil end
    return string.format('%+.1f W', mw / 1000)
end

local visible, blurType, lastRaw, lastSnap, lastStyle
local options, fill, iconFill, modeTextCache = {}, nil, nil, nil
local POLL_MEASURES = {'measureBattPct', 'measureBattAC', 'measureBattLife', 'MeasureBatteryBridge'}
local function option(meter, key, value)
    local id = meter .. ':' .. key
    if options[id] == value then return end
    options[id] = value
    SKIN:Bang('!SetOption', meter, key, value)
end
local function isModern()
    return tostring(SKIN and SKIN.GetVariable and SKIN:GetVariable('StatCardStyle', 'modern') or 'modern'):lower() ~= 'classic'
end
local function applyStyleLayout(modern)
    if lastStyle == modern then return false end
    lastStyle = modern
    if modern then
        option('meterLabelBattPct', 'Hidden', '1')
        option('meterValueBattPct', 'StringAlign', 'LeftCenter')
        option('meterValueBattPct', 'FontSize', '(14*#UiScale#)')
        option('meterValueBattPct', 'X', '((26+#CardShiftX#)*#UiScale#)')
        option('meterValueBattPct', 'Y', '((60+#CardShiftY#)*#UiScale#)')
        option('meterValueBattPct', 'W', '(70*#UiScale#)')
        option('meterValueBattPct', 'H', '(22*#UiScale#)')
        option('meterBattWatts', 'Hidden', '0')
        option('meterPowerPillBg', 'X', '((158+#CardShiftX#)*#UiScale#)')
        option('meterPowerPillBg', 'Y', '((52+#CardShiftY#)*#UiScale#)')
        option('meterPowerPillBg', 'Shape', 'Rectangle 0,0,(54*#UiScale#),(17*#UiScale#),(5*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#')
        option('meterPowerPillText', 'X', '((185+#CardShiftX#)*#UiScale#)')
        option('meterPowerPillText', 'Y', '((60.5+#CardShiftY#)*#UiScale#)')
        option('meterPowerPillText', 'H', '(17*#UiScale#)')
        option('meterBarBatt', 'Y', '((74+#CardShiftY#)*#UiScale#)')
        option('meterBarShapeBatt', 'Hidden', '0')
        option('meterBarShapeBattClassic', 'Hidden', '1')
        option('meterBattDivider', 'Hidden', '0')
        option('meterLabelBattAC', 'Hidden', '1')
        option('meterValueBattAC', 'Hidden', '1')
        option('meterLabelBattLife', 'Y', '((93+#CardShiftY#)*#UiScale#)')
        option('meterLabelBattHealth', 'Y', '((112+#CardShiftY#)*#UiScale#)')
        option('meterValueBattLife', 'StringAlign', 'Right')
        option('meterValueBattHealth', 'StringAlign', 'Right')
        option('meterSubBattHealth', 'StringAlign', 'Right')
    else
        option('meterLabelBattPct', 'Hidden', '0')
        option('meterValueBattPct', 'StringAlign', 'Right')
        option('meterValueBattPct', 'FontSize', '#textSize#')
        option('meterValueBattPct', 'X', '((212+#CardShiftX#)*#UiScale#)')
        option('meterValueBattPct', 'Y', '0r')
        option('meterValueBattPct', 'W', '(118*#UiScale#)')
        option('meterValueBattPct', 'H', '(14*#UiScale#)')
        option('meterBattWatts', 'Hidden', '1')
        option('meterPowerPillBg', 'X', '((158+#CardShiftX#)*#UiScale#)')
        option('meterPowerPillBg', 'Y', '((77+#CardShiftY#)*#UiScale#)')
        option('meterPowerPillBg', 'Shape', 'Rectangle 0,0,(54*#UiScale#),(15*#UiScale#),(4*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#')
        option('meterPowerPillText', 'X', '((185+#CardShiftX#)*#UiScale#)')
        option('meterPowerPillText', 'Y', '((84.5+#CardShiftY#)*#UiScale#)')
        option('meterPowerPillText', 'H', '(15*#UiScale#)')
        option('meterBarBatt', 'Y', '((69+#CardShiftY#)*#UiScale#)')
        option('meterBarShapeBatt', 'Hidden', '1')
        option('meterBarShapeBattClassic', 'Hidden', '0')
        option('meterBattDivider', 'Hidden', '1')
        option('meterLabelBattAC', 'Hidden', '0')
        option('meterValueBattAC', 'Hidden', '0')
        option('meterLabelBattLife', 'Y', '((97+#CardShiftY#)*#UiScale#)')
        option('meterLabelBattHealth', 'Y', '((115+#CardShiftY#)*#UiScale#)')
        option('meterValueBattLife', 'StringAlign', 'Right')
        option('meterValueBattHealth', 'StringAlign', 'Right')
        option('meterSubBattHealth', 'Hidden', '1')
    end
    return true
end
local function syncBlur(show)
    if not SKIN or SKIN:GetVariable('BlurFile', '') == '' then return end
    if not SKIN.GetMeasure or not SKIN:GetMeasure('MeasureBlur') then return end
    local targetType = show and SKIN:GetVariable('AcrylicBlur', 'None') or 'None'
    if blurType == targetType then return end
    if blurType == nil and show then blurType = targetType; return end
    blurType = targetType
    SKIN:Bang('!SetOption', 'MeasureBlur', 'Type', targetType)
    SKIN:Bang('!UpdateMeasure', 'MeasureBlur')
end
function Update()
    local status = SKIN:GetMeasure('measureBattStatus'):GetValue()
    local present = status ~= 0
    if visible ~= present then
        SKIN:Bang(present and '!ShowMeterGroup' or '!HideMeterGroup', 'BatteryUI')
        syncBlur(present)
        if not present or visible == false then
            for i = 1, #POLL_MEASURES do
                SKIN:Bang(present and '!EnableMeasure' or '!DisableMeasure', POLL_MEASURES[i])
                if present then SKIN:Bang('!UpdateMeasure', POLL_MEASURES[i]) end
            end
            SKIN:Bang('!SetOption', 'measureBattStatus', 'UpdateDivider', present and '1' or '30')
        end
        visible = present
        if present then lastStyle = nil end
    end
    if not present then return 0 end

    local modern = isModern()
    applyStyleLayout(modern)

    local life = SKIN:GetMeasure('measureBattLife')
    local percent = SKIN:GetMeasure('measureBattPct'):GetValue()
    local power, label, value = DescribeBattery(
        percent,
        SKIN:GetMeasure('measureBattAC'):GetValue(),
        status,
        life:GetValue(), life:GetStringValue())

    local bridge = SKIN.GetMeasure and SKIN:GetMeasure('MeasureBatteryBridge')
    local raw = bridge and bridge:GetStringValue() or ''
    if raw == '' then
        local customPath = SKIN.GetVariable and SKIN:GetVariable('BatterySnapshotFile', '') or ''
        local base = SKIN.GetVariable and SKIN:GetVariable('@', '') or ''
        local file
        if customPath ~= '' then
            file = io.open(customPath, 'r')
        elseif not base:find('.scratch-', 1, true) then
            local localApp = os.getenv('LOCALAPPDATA')
            if localApp and localApp ~= '' then
                file = io.open(localApp .. '\\SlateHUD\\Cache\\battery.txt', 'r')
            end
        end
        if not file and customPath == '' then
            file = io.open(base .. 'Cache/battery.txt', 'r')
        end
        if file then
            raw = file:read('*a') or ''
            file:close()
        end
    end
    if raw ~= lastRaw then
        lastRaw = raw
        lastSnap = ParseBatterySnapshot(raw)
    end
    local snap = lastSnap

    local mode = snap and snap.POWERMODE or ''
    local pillLabel = mode ~= '' and shortPowerMode(mode) or ''
    if modeTextCache ~= pillLabel then
        modeTextCache = pillLabel
        SKIN:Bang('!SetVariable', 'BatteryModeText', pillLabel)
    end
    local hasMode = pillLabel ~= ''
    option('meterPowerPillBg', 'Hidden', hasMode and '0' or '1')
    option('meterPowerPillText', 'Hidden', hasMode and '0' or '1')
    if hasMode then
        local modeTip = 'Power mode: ' .. mode .. '#CRLF#Click to cycle Efficiency / Balanced / Performance'
        option('meterLabelBattAC', 'ToolTipText', modeTip)
        option('meterValueBattAC', 'ToolTipText', modeTip)
        option('meterPowerPillText', 'ToolTipText', modeTip)
    else
        option('meterLabelBattAC', 'ToolTipText', 'Click to switch Windows Power Mode')
        option('meterValueBattAC', 'ToolTipText', 'Click to switch Windows Power Mode')
    end
    if modern then
        local statusText = (power ~= '' and power ~= 'Unavailable') and (power .. ' [\\x00B7] ' .. value) or value
        option('meterValueBattAC', 'Text', power)
        option('meterLabelBattLife', 'Text', label)
        option('meterValueBattLife', 'Text', statusText)
    else
        option('meterValueBattAC', 'Text', power)
        option('meterValueBattAC', 'X', hasMode and '((152+#CardShiftX#)*#UiScale#)' or '((212+#CardShiftX#)*#UiScale#)')
        option('meterValueBattAC', 'W', hasMode and '(96*#UiScale#)' or '(130*#UiScale#)')
        option('meterLabelBattLife', 'Text', label)
        option('meterValueBattLife', 'Text', value)
    end

    -- Low charge while connected is different from a critical discharge.
    local valid = percent >= 0 and percent <= 100
    local watts = snap and formatWatts(snap.RATEMW) or nil
    local pctText = valid and string.format('%.0f%%', percent) or 'Unavailable'
    if modern then
        option('meterBattWatts', 'Text', (valid and watts) and watts or '')
    else
        if valid and watts then pctText = pctText .. ' (' .. watts .. ')' end
    end
    option('meterValueBattPct', 'Text', pctText)

    local alertSymbols = SKIN:GetVariable('AlertSymbols', '0') == '1'
    local healthPct = snap and tonumber(snap.HEALTHPCT) or -1
    local wearPct = snap and tonumber(snap.WEARPCT) or -1
    if healthPct and healthPct >= 0 and wearPct and wearPct >= 0 then
        local healthColor = '#colorText#'
        local healthSuffix = ''
        if wearPct >= 40 then
            healthColor = '#ColorCrit#'
            if alertSymbols then healthSuffix = ' !!' end
        elseif wearPct >= 25 then
            healthColor = '#ColorWarn#'
            if alertSymbols then healthSuffix = ' !' end
        end
        if modern then
            option('meterValueBattHealth', 'X', '((152+#CardShiftX#)*#UiScale#)')
            option('meterValueBattHealth', 'W', '(46*#UiScale#)')
            option('meterValueBattHealth', 'Text', string.format('%d%%', healthPct) .. healthSuffix)
            option('meterSubBattHealth', 'Text', string.format('%d%% wear', wearPct))
            option('meterSubBattHealth', 'Hidden', '0')
        else
            option('meterValueBattHealth', 'X', '((212+#CardShiftX#)*#UiScale#)')
            option('meterValueBattHealth', 'W', '(118*#UiScale#)')
            option('meterValueBattHealth', 'Text', string.format('%d%% (%d%% wear)', healthPct, wearPct) .. healthSuffix)
            option('meterSubBattHealth', 'Hidden', '1')
        end
        option('meterValueBattHealth', 'FontColor', healthColor)
        local designWh = (tonumber(snap.DESIGNMWH) or 0) / 1000
        local fullWh = (tonumber(snap.FULLMWH) or 0) / 1000
        local hTip = string.format('Design: %.1f Wh | Full: %.1f Wh | Wear: %d%%', designWh, fullWh, wearPct)
        option('meterLabelBattHealth', 'ToolTipText', hTip)
        option('meterValueBattHealth', 'ToolTipText', hTip)
        option('meterSubBattHealth', 'ToolTipText', hTip)
    else
        option('meterValueBattHealth', 'X', '((212+#CardShiftX#)*#UiScale#)')
        option('meterValueBattHealth', 'W', '(118*#UiScale#)')
        option('meterValueBattHealth', 'Text', 'Unavailable')
        option('meterValueBattHealth', 'FontColor', '#ColorMuted#')
        option('meterSubBattHealth', 'Hidden', '1')
    end

    local nextFill = valid and tostring(percent) or '0'
    if fill ~= nextFill then
        fill = nextFill
        SKIN:Bang('!SetVariable', 'BatteryFillPct', fill)
    end
    option('meterBatteryIcon', 'ToolTipText', power .. ': ' .. value)
    local color = valid and '#colorText#' or '#ColorMuted#'
    local pctSuffix = ''
    if power == 'On battery' then
        if percent <= tonumber(SKIN:GetVariable('CritBatt', '15')) then
            color = '#ColorCrit#'
            if alertSymbols then pctSuffix = ' !!' end
        elseif percent <= tonumber(SKIN:GetVariable('WarnBatt', '30')) then
            color = '#ColorWarn#'
            if alertSymbols then pctSuffix = ' !' end
        end
    end
    if pctSuffix ~= '' then option('meterValueBattPct', 'Text', pctText .. pctSuffix) end
    local barColor = color == '#colorText#' and '#colorBar#' or color
    option('meterValueBattPct', 'FontColor', color)
    option('meterBarBatt', 'BarColor', barColor)
    if iconFill ~= barColor then
        iconFill = barColor
        SKIN:Bang('!SetVariable', 'BatteryFillColor', iconFill)
    end
    return 0
end

function CyclePowerMode()
    SKIN:Bang('!CommandMeasure', 'MeasureBatteryBridge', 'powermode cycle')
end

function ApplyStyle()
    lastStyle = nil
    Update()
    SKIN:Bang('!UpdateMeter', '*')
    SKIN:Bang('!Redraw')
end
