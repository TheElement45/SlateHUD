-- Apps Hub controller supporting Modern Shelf (tab strip + icon-only pinned dock) and Classic (2x3 rounded pills).
local apps, byId, preferences = {}, {}, {}
local categories = {'Communication','Development','Creative','Utilities','System','Productivity'}
local tabLabels = {Pinned='Pinned', Communication='Comm', Development='Dev', Creative='Creative',
    Utilities='Utilities', System='System', Productivity='Prod'}
local TILE_PARTS = {'Hit', 'Back', 'Mask', 'Icon', 'Label', 'Profile'}
local open, search, selected = '', '', nil
local showingHidden = false
local scale, scanning = 1, false
local tidying, pendingTidy = false, nil
local gridY, rowH, pageSize, favoriteLimit, maxTiles = 102, 72, 8, 8, 16
local page, pageCount, pages = 1, 1, {}
local store, preferenceFile, resourcePath
local slots, slotById = {}, {}
local animPowerOk, animPowerCheckedAt = nil, -100
local lastScanError = ''
local optCache, groupCache, meterCache = {}, {}, {}
local ui = {
    accentRgb = nil, secondary = nil, accent = nil, primary = nil, muted = nil,
    pill = nil, divider = nil, input = nil,
    lastHeightLimit = nil, lastStyle = nil, coldTiles = true, lastUsedSlots = {},
    tileHeights = {}, tileWidths = {}, tileRadii = {}, tileHiddenLabels = {}, catMeta = {},
    hoveredSlot = nil, hoveredPart = nil, hoveredControl = nil, hoverStep = 0
}

local function currentStyle()
    local raw = SKIN and SKIN:GetVariable('AppHubStyle', 'shelf') or 'shelf'
    return tostring(raw or 'shelf'):lower() == 'classic' and 'classic' or 'shelf'
end
local function option(meter, key, value)
    value = tostring(value)
    local id = meter .. ':' .. key
    if optCache[id] == value then return end
    optCache[id] = value
    SKIN:Bang('!SetOption', meter, key, value)
end
local function show(group, visible)
    visible = not not visible
    if groupCache[group] == visible then return end
    groupCache[group] = visible
    SKIN:Bang(visible and '!ShowMeterGroup' or '!HideMeterGroup', group)
    for i = 1, #TILE_PARTS do
        meterCache[group .. TILE_PARTS[i]] = visible
    end
end
local function showMeter(meter, visible)
    visible = not not visible
    if meterCache[meter] == visible then return end
    meterCache[meter] = visible
    SKIN:Bang(visible and '!ShowMeter' or '!HideMeter', meter)
end
local function num(name, default)
    local raw = SKIN:GetVariable(name, tostring(default))
    return tonumber(raw) or (SKIN.ParseFormula and SKIN:ParseFormula(SKIN:ReplaceVariables(raw))) or default
end
local function cardShift()
    local tight = num('BlurTightFrame', 0) == 1
    return num('CardShiftX', tight and -8 or 0), num('CardShiftY', tight and -16 or 0)
end
local function at(meter, x, y, sx, sy)
    if not sx then sx, sy = cardShift() end
    option(meter, 'X', (x + sx) * scale)
    option(meter, 'Y', (y + sy) * scale)
end
local function tint(alpha)
    local rgb = ui.accentRgb or (SKIN:GetVariable('ColorAccent', '245,190,45'):match('(%d+,%s*%d+,%s*%d+)') or '245,190,45')
    return rgb .. ',' .. alpha
end
local shapes = {}
function shapes.rect(w, h, r, fill, strokeWidth, strokeColor)
    if strokeWidth and strokeWidth > 0 and strokeColor then
        return ('Rectangle 0,0,%.2f,%.2f,%.2f | Fill Color %s | StrokeWidth %d | Stroke Color %s'):format(
            w * scale, h * scale, r * scale, fill, strokeWidth, strokeColor)
    end
    return ('Rectangle 0,0,%.2f,%.2f,%.2f | Fill Color %s | StrokeWidth 0'):format(w * scale, h * scale, r * scale, fill)
end
function shapes.hit(h, fill, r, strokeColor, w)
    return shapes.rect(w or 70, h, r or 8, fill, strokeColor and 1 or 0, strokeColor)
end
function shapes.back(size, radius, filled)
    local div = ui.divider or SKIN:GetVariable('ColorDivider', '255,235,180,24')
    local fill = filled and (ui.pill or SKIN:GetVariable('ColorPill', '255,245,220,12')) or '0,0,0,0'
    return shapes.rect(size, size, radius, fill, 1, div)
end
function shapes.mask(size, radius)
    return shapes.rect(size, size, radius, '255,255,255,255', 0)
end
function shapes.pillBg(w, h, fill, strokeColor)
    local div = ui.divider or SKIN:GetVariable('ColorDivider', '255,235,180,24')
    return shapes.rect(w, h, 6, fill, 1, strokeColor or div)
end
function shapes.rescanBg(fill, strokeColor)
    local div = ui.divider or SKIN:GetVariable('ColorDivider', '255,235,180,24')
    return shapes.rect(72, 20, 5, fill, 1, strokeColor or div)
end
function shapes.searchBg(strokeColor)
    local inputFill = ui.input or SKIN:GetVariable('ColorInputFill', '24,22,19')
    local div = ui.divider or SKIN:GetVariable('ColorDivider', '255,235,180,24')
    return shapes.rect(288, 24, 6, inputFill, 1, strokeColor or div)
end
local function maxCardHeight()
    local configured = num('AppMaxCardH', 540)
    local workY = num('LayoutWorkY', num('WORKAREAY', 0))
    local workH = num('LayoutWorkHeight', num('WORKAREAHEIGHT', 0))
    if workH > 0 then
        local frameW = num('CardFrameW', 16)
        local frameH = num('CardFrameH', 24)
        local tight = num('BlurTightFrame', 0) == 1
        local padY = num('CardPadY', tight and 0 or (frameH - math.floor(frameW / 2)))
        local bottomMargin = tight and math.floor(frameW / 2) or num('ActiveFrameH', frameH)
        local gap = num('CardGap', 8)
        local defaultY = workY + (gap + num('MediaCardH', 140) + gap + num('VisualizerCardH', 44) + frameH + gap + (frameH - math.floor(frameW / 2) - padY)) * scale
        local y = (SKIN and SKIN.GetY) and SKIN:GetY() or defaultY
        local available = math.floor((workY + workH - y) / scale) - bottomMargin
        if available > 0 then configured = math.min(configured, available) end
    end
    return configured
end
local function display(value)
    return tostring(value or ''):gsub('[\r\n\t]', ' '):gsub('#', '＃'):gsub('%[', '［'):gsub('%]', '］')
end
local function validCategory(value)
    for _, category in ipairs(categories) do if value == category then return true end end
    return false
end
function SetHint(text, warnColor)
    option('MeterHint', 'Text', display(text))
    option('MeterHint', 'FontColor', warnColor and '#ColorWarn#' or (ui.muted or SKIN:GetVariable('ColorMuted', '255,252,240,165')))
    SKIN:Bang('!UpdateMeter', 'MeterHint'); SKIN:Bang('!Redraw')
end
local function defaultHint()
    return showingHidden and 'Right-click an app to restore it. Click the eye button for visible apps.' or
        (search ~= '' and 'Results include favorites | Right-click an app for options' or
        (currentStyle() == 'shelf' and 'Right-click an app for options' or 'Right-click an app to pin it or change its category'))
end
local function tabPositions(keys, y)
    local count = #keys
    local base = count > 6 and
        {Pinned=42, Communication=40, Development=28, Creative=46, Utilities=44, System=42, Productivity=34} or
        {Communication=44, Development=32, Creative=54, Utilities=52, System=48, Productivity=38}
    local gap = count > 6 and 2 or 4
    local positions, x = {}, 24
    for i, key in ipairs(keys) do
        local w = (i == count) and math.max(24, 312 - x) or (base[key] or 40)
        positions[key] = {x = x, y = y, w = w}
        x = x + w + gap
    end
    return positions
end
local function positionTile(slot, app, col, y, sx, sy, opts, nowUsed)
    local prefix = 'AppTile' .. slot
    local isShelf = opts.isShelf
    local hideLabel = opts.hideLabel and true or false
    local iconSz = opts.iconSize or 34
    local iconR = opts.iconR or 7
    local rowHeight = opts.rowHeight or 72
    local x = 25 + col * 72
    local hitW = (isShelf and hideLabel) and (iconSz + 8) or 70
    local hitX = x + math.floor((70 - hitW) / 2)
    local hitH = opts.hitH or (rowHeight - 2)
    local hitR = opts.hitR or (isShelf and (hideLabel and (iconR + 2) or (iconR + 1)) or 8)
    local small = rowHeight < 72
    local hasIcon = (app.icon or '') ~= ''
    local iconX, iconY, backSize, backR, backX, backY
    if isShelf then
        iconX = x + math.floor((70 - iconSz) / 2)
        iconY = y + (hideLabel and math.floor((hitH - iconSz) / 2) or 3)
        backSize, backR = hasIcon and (iconSz + 2) or iconSz, hasIcon and (iconR + 1) or iconR
        backX, backY = hasIcon and (iconX - 1) or iconX, hasIcon and (iconY - 1) or iconY
    else
        backSize, backR = small and 36 or 38, small and 7 or 8
        backX, backY = x + (small and 17 or 16), y + 2
        iconX = backX + math.floor((backSize - iconSz) / 2)
        iconY = backY + math.floor((backSize - iconSz) / 2)
    end
    slots[slot] = app
    slotById[app.id] = slot
    ui.tileHeights[slot] = hitH
    ui.tileWidths[slot] = hitW
    ui.tileRadii[slot] = hitR
    ui.tileHiddenLabels[slot] = hideLabel
    nowUsed[slot] = true
    at(prefix .. 'Hit', hitX, y, sx, sy)
    option(prefix .. 'Hit', 'Shape', shapes.hit(hitH, '0,0,0,1', hitR, nil, hitW))
    at(prefix .. 'Back', backX, backY, sx, sy)
    option(prefix .. 'Back', 'Shape', shapes.back(backSize, backR, (not isShelf) or (not hasIcon)))
    at(prefix .. 'Mask', iconX, iconY, sx, sy)
    option(prefix .. 'Mask', 'Shape', shapes.mask(iconSz, iconR))
    option(prefix .. 'Icon', 'X', 0); option(prefix .. 'Icon', 'Y', 0)
    option(prefix .. 'Icon', 'W', iconSz * scale); option(prefix .. 'Icon', 'H', iconSz * scale)
    option(prefix .. 'Icon', 'ImageName', app.icon or '')
    at(prefix .. 'Profile', iconX + iconSz + 5, iconY, sx, sy)
    show(prefix, true)
    showMeter(prefix .. 'Mask', hasIcon)
    showMeter(prefix .. 'Icon', hasIcon)
    showMeter(prefix .. 'Profile', app.secondary ~= '')
    if hideLabel then
        at(prefix .. 'Label', x + 35, 102, sx, sy)
        showMeter(prefix .. 'Label', false)
    else
        local labelY = isShelf and (iconY + iconSz + (small and 2 or 3)) or (y + (small and 40 or 42))
        local labelW = isShelf and 70 or 70
        local labelH = small and 16 or (isShelf and 30 or 28)
        local labelFont = (isShelf and 7.5 or 8) * scale
        at(prefix .. 'Label', x + 35, labelY, sx, sy)
        option(prefix .. 'Label', 'W', labelW * scale)
        option(prefix .. 'Label', 'H', labelH * scale)
        option(prefix .. 'Label', 'FontSize', labelFont)
        option(prefix .. 'Label', 'ClipString', small and 1 or 2)
        option(prefix .. 'Label', 'Text', app.label)
        option(prefix .. 'Label', 'FontColor', ui.secondary)
        showMeter(prefix .. 'Label', true)
    end
end
local function favoriteApps()
    local list = {}
    for _, app in ipairs(apps) do
        if app.favorite and not app.hidden then list[#list + 1] = app end
    end
    table.sort(list, function(a, b)
        if a.rank ~= b.rank then return (a.rank or math.huge) < (b.rank or math.huge) end
        return a.index < b.index
    end)
    return list
end
local function visibleAppCount()
    local n = 0
    for _, app in ipairs(apps) do
        if not app.hidden then n = n + 1 end
    end
    return n
end
local function savePreferences(changes)
    local updated = {}
    for key, value in pairs(preferences) do updated[key] = value end
    for app, value in pairs(changes) do updated[app.key] = value end
    local keys, lines = {}, {'# Apps preferences v2: stable shortcut key, favorite, category, hidden, order (tab separated)'}
    for key in pairs(updated) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local value = updated[key]
        lines[#lines + 1] = table.concat({key, value.favorite and '1' or '0', value.category,
            value.hidden and '1' or '0', value.rank or 0}, '\t')
    end
    if not store.write(preferenceFile, table.concat(lines, '\n') .. '\n') then
        SetHint('Could not save changes. Your previous settings are retained.')
        return false
    end
    preferences = updated
    for app, value in pairs(changes) do
        app.favorite, app.category, app.hidden, app.rank = value.favorite, value.category, value.hidden, value.rank
    end
    return true
end
local function preference(favorite, category, hidden, rank)
    return {favorite = favorite, category = category, hidden = hidden, rank = favorite and rank or nil}
end
local function savePreference(app, favorite, category, hidden)
    return savePreferences({[app] = preference(favorite, category, hidden, app.rank)})
end
local function savePage()
    if showingHidden or search ~= '' or open == '' or open == 'Pinned' then return end
    pages[open] = page
    SKIN:Bang('!WriteKeyValue', 'Variables', 'AppsPage' .. open, page, SKIN:GetVariable('CURRENTPATH') .. 'View.inc')
end
local function applyRescanRestState(sx, sy)
    if scanning then
        showMeter('MeterRescanIcon', false)
        at('MeterRescan', 276, 36, sx, sy)
        option('MeterRescan', 'W', 72 * scale)
        option('MeterRescan', 'StringAlign', 'CenterCenter')
        option('MeterRescan', 'Text', 'SCANNING')
        option('MeterRescan', 'FontColor', ui.accent)
        option('MeterRescanBg', 'Shape', shapes.rescanBg(tint(24), tint(64)))
    elseif lastScanError ~= '' then
        showMeter('MeterRescanIcon', false)
        at('MeterRescan', 276, 36, sx, sy)
        option('MeterRescan', 'W', 72 * scale)
        option('MeterRescan', 'StringAlign', 'CenterCenter')
        option('MeterRescan', 'Text', 'RETRY')
        option('MeterRescan', 'FontColor', '#ColorWarn#')
        option('MeterRescanBg', 'Shape', shapes.rescanBg(ui.pill, '#ColorWarn#'))
    else
        showMeter('MeterRescanIcon', true)
        at('MeterRescan', 262, 36, sx, sy)
        option('MeterRescan', 'W', 46 * scale)
        option('MeterRescan', 'StringAlign', 'LeftCenter')
        option('MeterRescan', 'Text', 'REFRESH')
        option('MeterRescan', 'FontColor', ui.secondary)
        option('MeterRescanIcon', 'FontColor', ui.secondary)
        option('MeterRescanBg', 'Shape', shapes.rescanBg(ui.pill))
    end
end
function Render(initialHint)
    if ui.hoveredSlot or ui.hoveredControl then ResetHover() end
    local sx, sy = cardShift()
    local style = currentStyle()
    local isShelf = (style == 'shelf')
    ui.secondary = SKIN:GetVariable('ColorSecondary')
    ui.accent = SKIN:GetVariable('ColorAccent')
    ui.primary = SKIN:GetVariable('ColorPrimary', '255,255,255,255')
    ui.muted = SKIN:GetVariable('ColorMuted', '255,252,240,165')
    ui.pill = SKIN:GetVariable('ColorPill', '255,245,220,12')
    ui.divider = SKIN:GetVariable('ColorDivider', '255,235,180,24')
    ui.input = SKIN:GetVariable('ColorInputFill', '24,22,19')
    ui.accentRgb = (ui.accent or '245,190,45'):match('(%d+,%s*%d+,%s*%d+)') or '245,190,45'
    ui.lastStyle = style

    slots, slotById, ui.tileHeights, ui.tileWidths, ui.tileRadii, ui.tileHiddenLabels, ui.catMeta = {}, {}, {}, {}, {}, {}, {}
    local nowUsed = {}
    local favorites, activeItems, buckets = favoriteApps(), {}, {}
    for i = 1, #categories do buckets[categories[i]] = {} end
    local filtering = search ~= '' or showingHidden
    for _, app in ipairs(apps) do
        if filtering then
            if (not not app.hidden) == showingHidden and app.searchKey:find(search, 1, true) then
                activeItems[#activeItems + 1] = app
            end
        elseif not app.hidden and not app.favorite then
            local bucket = buckets[app.category]
            if bucket then bucket[#bucket + 1] = app end
        end
    end

    local heightLimit = maxCardHeight()
    ui.lastHeightLimit = heightLimit

    -- Header controls (visible in both Shelf & Classic)
    option('MeterCountBadge', 'Text', tostring(visibleAppCount()))
    option('MeterCountBadge', 'FontColor', ui.muted)
    showMeter('MeterCountBadge', isShelf)
    option('MeterBtnHidden', 'Text', showingHidden and '[\\xE890]' or '[\\xED1A]')
    option('MeterBtnHidden', 'FontColor', showingHidden and ui.accent or ui.secondary)
    option('MeterBtnStyle', 'Text', isShelf and '[\\xE80A]' or '[\\xE8FD]')
    applyRescanRestState(sx, sy)

    -- Rounded search pill
    local hasSearch = search ~= ''
    option('MeterSearchBg', 'Shape', shapes.searchBg(hasSearch and tint(88) or nil))
    option('MeterSearch', 'Text', hasSearch and display(search) or (showingHidden and 'Search hidden apps...' or 'Search apps...'))
    option('MeterSearch', 'FontColor', hasSearch and ui.primary or ui.muted)
    option('MeterSearch', 'W', (hasSearch and 236 or 260) * scale)
    showMeter('MeterClearSearch', hasSearch)

    local favHeading = showingHidden and 'HIDDEN  ' or 'RESULTS  '
    showMeter('MeterEmptyFavorites', false)
    showMeter('MeterEmpty', false)
    showMeter('MeterTabRule', false)
    showMeter('MeterTabIndicator', false)
    showMeter('MeterSectionLabel', false)
    showMeter('MeterFavoritesCount', false)
    showMeter('MeterCategory7', false); showMeter('MeterCatBg7', false)

    local footerDividerY, footerY, hintY, pagerY, totalH
    local compactFavorites = false
    if isShelf then
        local hidePinned, compact = false, false
        local pinY, pinRowH, pinIconSz, pinIconR, pinHitH = 114, 54, 44, 10, 50
        local tabH, sectionH, libRowH, libIconSz, libIconR = 26, (open ~= '' and 20 or 0), 80, 42, 9
        local showFooterLink = not filtering
        local footerReserve = (showFooterLink and 20 or 0) + 28
        local y, tabY, activeTabPos = 114, 92, nil
        if filtering then
            hidePinned = true
            y = 114
            if y + 80 + 30 > heightLimit then libRowH, libIconSz, libIconR, compact = 60, 36, 8, true end
            option('MeterFavorites', 'Y', (96 + sy) * scale)
            option('MeterFavorites', 'Text', favHeading .. #activeItems)
            showMeter('MeterFavorites', true)
            for i = 1, 6 do
                showMeter('MeterCategory' .. i, false); at('MeterCategory' .. i, 24, 88, sx, sy)
                showMeter('MeterCatBg' .. i, false); at('MeterCatBg' .. i, 24, 88, sx, sy)
            end
        else
            local favRows = #favorites > 0 and math.ceil(#favorites / 4) or 0
            local pinBottom = favRows > 0 and (pinY + favRows * pinRowH) or 140
            tabY = pinBottom + 6
            y = tabY + tabH + 4 + sectionH
            local minRows = (open ~= '') and 1 or 0
            if y + minRows * libRowH + footerReserve > heightLimit then
                compact = true
                pinRowH, pinIconSz, pinIconR, pinHitH = 44, 36, 8, 40
                tabH, libRowH, libIconSz, libIconR = 24, 60, 36, 8
                showFooterLink = heightLimit >= 360
                footerReserve = (showFooterLink and 18 or 0) + 24
                pinBottom = favRows > 0 and (pinY + favRows * pinRowH) or 134
                tabY = pinBottom + 4
                y = tabY + tabH + 2 + sectionH
                if #favorites > 0 and (y + minRows * libRowH + footerReserve > heightLimit) then
                    hidePinned = true
                    tabY = 92
                    y = tabY + tabH + 2 + sectionH
                end
            end
            compactFavorites = hidePinned
            if open == 'Pinned' and not hidePinned then
                open = ''
                sectionH = 0
                y = tabY + tabH + (compact and 2 or 4)
            end
            if open == 'Pinned' then activeItems = favorites
            elseif open ~= '' then activeItems = buckets[open] or {} end

            showMeter('MeterFavorites', not hidePinned)
            if not hidePinned then
                option('MeterFavorites', 'Y', (96 + sy) * scale)
                option('MeterFavorites', 'W', 200 * scale)
                option('MeterFavorites', 'Text', 'PINNED')
                option('MeterFavoritesCount', 'Y', (96 + sy) * scale)
                option('MeterFavoritesCount', 'Text', #favorites .. ' / ' .. favoriteLimit)
                showMeter('MeterFavoritesCount', true)
                for i, app in ipairs(favorites) do
                    if i > favoriteLimit then break end
                    positionTile(i, app, (i - 1) % 4, pinY + math.floor((i - 1) / 4) * pinRowH, sx, sy, {
                        isShelf = true, hideLabel = true, rowHeight = pinRowH,
                        iconSize = pinIconSz, iconR = pinIconR, hitH = pinHitH, hitR = pinIconR + 2
                    }, nowUsed)
                end
                if #favorites == 0 then
                    at('MeterEmptyFavorites', 24, 116, sx, sy)
                    option('MeterEmptyFavorites', 'Text', 'No favorites yet. Right-click an app below to pin it.')
                    showMeter('MeterEmptyFavorites', true)
                end
            end

            local keys = {}
            if hidePinned then keys[#keys + 1] = 'Pinned' end
            for i = 1, #categories do keys[#keys + 1] = categories[i] end
            local tabs = tabPositions(keys, tabY)
            if hidePinned then
                local pos = tabs.Pinned
                local current = (open == 'Pinned')
                if current then activeTabPos = pos end
                showMeter('MeterCategory7', true)
                option('MeterCategory7', 'StringAlign', 'CenterCenter')
                option('MeterCategory7', 'Padding', '0,0,0,0')
                option('MeterCategory7', 'FontSize', 7.5 * scale)
                at('MeterCategory7', pos.x + pos.w / 2, pos.y + tabH / 2, sx, sy)
                option('MeterCategory7', 'W', pos.w * scale)
                option('MeterCategory7', 'H', tabH * scale)
                option('MeterCategory7', 'SolidColor', '0,0,0,1')
                option('MeterCategory7', 'Text', 'Pinned')
                option('MeterCategory7', 'FontColor', current and ui.accent or ui.muted)
            end
            for i, category in ipairs(categories) do
                local meter = 'MeterCategory' .. i
                local bg = 'MeterCatBg' .. i
                local pos = tabs[category]
                local current = (open == category)
                if current then activeTabPos = pos end
                showMeter(bg, false); at(bg, 24, 88, sx, sy)
                showMeter(meter, true)
                option(meter, 'StringAlign', 'CenterCenter')
                option(meter, 'Padding', '0,0,0,0')
                option(meter, 'FontSize', 7.5 * scale)
                at(meter, pos.x + pos.w / 2, pos.y + tabH / 2, sx, sy)
                option(meter, 'W', pos.w * scale)
                option(meter, 'H', tabH * scale)
                option(meter, 'SolidColor', '0,0,0,1')
                option(meter, 'Text', tabLabels[category] or category)
                option(meter, 'FontColor', current and ui.accent or ui.muted)
            end
            at('MeterTabRule', 24, tabY + tabH, sx, sy)
            showMeter('MeterTabRule', true)
            if activeTabPos then
                local indW = math.max(12, activeTabPos.w - 8)
                at('MeterTabIndicator', activeTabPos.x + 4, tabY + tabH - 1, sx, sy)
                option('MeterTabIndicator', 'Shape', shapes.rect(indW, 2, 1, ui.accent, 0))
                showMeter('MeterTabIndicator', true)
            end
            if open ~= '' then
                at('MeterSectionLabel', 24, tabY + tabH + (compact and 2 or 4), sx, sy)
                option('MeterSectionLabel', 'Text', open .. '  ' .. #activeItems)
                showMeter('MeterSectionLabel', true)
            end
        end

        rowH = libRowH
        local maxRows = math.max(1, math.min(2, math.floor((heightLimit - y - footerReserve) / rowH)))
        pageSize = maxRows * 4
        pageCount = math.max(1, math.ceil(#activeItems / pageSize))
        page = math.max(1, math.min(page, pageCount))
        if #activeItems > 0 then
            local first = (page - 1) * pageSize + 1
            local last = math.min(#activeItems, page * pageSize)
            for j = first, last do
                local offset = j - first
                positionTile(favoriteLimit + 1 + offset, activeItems[j], offset % 4, y + math.floor(offset / 4) * rowH, sx, sy, {
                    isShelf = true, rowHeight = rowH, iconSize = libIconSz, iconR = libIconR
                }, nowUsed)
            end
            y = y + math.ceil(math.min(#activeItems, pageSize) / 4) * rowH
        elseif filtering or open ~= '' then
            at('MeterEmpty', 24, y + 12, sx, sy)
            local message = 'No unpinned apps in this category.'
            if search ~= '' then message = 'No matching apps. Try another name or clear the search.'
            elseif showingHidden then message = 'No hidden apps.' end
            option('MeterEmpty', 'Text', message)
            showMeter('MeterEmpty', true)
            y = y + rowH
        end

        footerDividerY = y + (compact and 3 or 6)
        showMeter('MeterFooter', showFooterLink)
        if showFooterLink then
            footerY = footerDividerY + (compact and 4 or 6)
            hintY = footerY + (compact and 16 or 18)
        else
            footerY = 88
            hintY = footerDividerY + (compact and 4 or 6)
        end
        totalH = hintY + (compact and 18 or 22)
        if filtering then
            option('MeterFavorites', 'W', (pageCount > 1 and 160 or 288) * scale)
            pagerY = 96
        else
            option('MeterSectionLabel', 'W', (pageCount > 1 and 180 or 288) * scale)
            pagerY = tabY + tabH + (compact and 2 or 4)
        end
    else
        -- Classic 2x3 rounded pill layout
        rowH = 72
        if open == 'Pinned' then open = '' end
        local favRows = math.max(1, math.ceil(#favorites / 4))
        local catHeight = math.ceil(#categories / 2) * 28 + 4
        compactFavorites = (not filtering) and (open ~= '') and (gridY + favRows * rowH + 10 + catHeight + rowH + 52 > heightLimit)
        option('MeterFavorites', 'Y', (88 + sy) * scale)
        option('MeterFavorites', 'W', 288 * scale)
        showMeter('MeterFavorites', true)
        option('MeterFavorites', 'Text', filtering and (favHeading .. #activeItems) or
            (compactFavorites and 'CATEGORIES  (COLLAPSE GROUP FOR FAVORITES)' or ('FAVORITES  ' .. #favorites .. ' / ' .. favoriteLimit)))
        local y = gridY
        if not filtering and not compactFavorites then
            for i, app in ipairs(favorites) do
                if i > favoriteLimit then break end
                positionTile(i, app, (i - 1) % 4, y + math.floor((i - 1) / 4) * rowH, sx, sy, {
                    isShelf = false, rowHeight = rowH, iconSize = 34, iconR = 7
                }, nowUsed)
            end
            if #favorites == 0 then
                at('MeterEmptyFavorites', 24, y + 8, sx, sy)
                option('MeterEmptyFavorites', 'Text', 'No favorites yet. Right-click an app below to pin it.')
                showMeter('MeterEmptyFavorites', true)
            end
            y = y + favRows * rowH + 10
        end
        for i, category in ipairs(categories) do
            local items = buckets[category]
            local meter = 'MeterCategory' .. i
            local bg = 'MeterCatBg' .. i
            local px = 24 + ((i - 1) % 2) * 148
            local py = y + math.floor((i - 1) / 2) * 28
            local pillW, pillH = 140, 24
            local current = (open == category)
            ui.catMeta[i] = {w = pillW, h = pillH}
            at(bg, px, py, sx, sy)
            option(bg, 'Shape', shapes.pillBg(pillW, pillH, current and tint(32) or ui.pill, current and tint(56) or nil))
            showMeter(bg, not filtering)
            option(meter, 'StringAlign', 'LeftCenter')
            option(meter, 'Padding', '0,0,0,0')
            option(meter, 'FontSize', 7.5 * scale)
            at(meter, px + 8, py + pillH / 2, sx, sy)
            option(meter, 'W', (pillW - 16) * scale)
            option(meter, 'H', pillH * scale)
            option(meter, 'SolidColor', '0,0,0,1')
            option(meter, 'Text', (current and '- ' or '+ ') .. category .. '  ' .. #items)
            option(meter, 'FontColor', current and ui.accent or ui.secondary)
            showMeter(meter, not filtering)
            if not filtering and current then activeItems = items end
        end
        if not filtering then y = y + catHeight end
        local maxRows = math.max(1, math.min(2, math.floor((heightLimit - y - 52) / rowH)))
        pageSize = maxRows * 4
        pageCount = math.max(1, math.ceil(#activeItems / pageSize))
        page = math.max(1, math.min(page, pageCount))
        if #activeItems > 0 then
            local first = (page - 1) * pageSize + 1
            local last = math.min(#activeItems, page * pageSize)
            for j = first, last do
                local offset = j - first
                positionTile(favoriteLimit + 1 + offset, activeItems[j], offset % 4, y + math.floor(offset / 4) * rowH, sx, sy, {
                    isShelf = false, rowHeight = rowH, iconSize = 34, iconR = 7
                }, nowUsed)
            end
            y = y + math.ceil(math.min(#activeItems, pageSize) / 4) * rowH + 8
        elseif filtering or open ~= '' then
            at('MeterEmpty', 24, y + 12, sx, sy)
            local message = 'No unpinned apps in this category.'
            if search ~= '' then message = 'No matching apps. Try another name or clear the search.'
            elseif showingHidden then message = 'No hidden apps.' end
            option('MeterEmpty', 'Text', message)
            showMeter('MeterEmpty', true)
            y = y + rowH + 8
        end
        showMeter('MeterFooter', true)
        footerDividerY = y + 1
        footerY = y + 6
        pagerY = footerY
        hintY = y + 24
        totalH = y + 44
    end

    for slot = 1, maxTiles do
        if not nowUsed[slot] and ui.lastUsedSlots[slot] ~= false then
            local prefix = 'AppTile' .. slot
            if ui.coldTiles then
                groupCache[prefix] = false
                for i = 1, #TILE_PARTS do meterCache[prefix .. TILE_PARTS[i]] = false end
            else
                show(prefix, false)
                at(prefix .. 'Hit', 25, gridY, sx, sy)
                at(prefix .. 'Back', 41, gridY + 2, sx, sy)
                at(prefix .. 'Mask', 44, gridY + 4, sx, sy)
                option(prefix .. 'Icon', 'X', 0); option(prefix .. 'Icon', 'Y', 0)
                at(prefix .. 'Label', 60, gridY + 40, sx, sy)
                at(prefix .. 'Profile', 85, gridY + 2, sx, sy)
                option(prefix .. 'Hit', 'Shape', shapes.hit(70, '0,0,0,1', 8))
                option(prefix .. 'Label', 'FontColor', ui.secondary)
            end
        end
    end
    ui.coldTiles = false
    ui.lastUsedSlots = nowUsed
    for slot = 1, maxTiles do if ui.lastUsedSlots[slot] == nil then ui.lastUsedSlots[slot] = false end end

    at('MeterFooterDivider', 24, footerDividerY, sx, sy)
    showMeter('MeterFooterDivider', true)
    at('MeterFooter', 24, footerY, sx, sy)
    at('MeterHint', 24, hintY, sx, sy)
    for _, meter in ipairs({'MeterPrev', 'MeterPage', 'MeterNext'}) do
        option(meter, 'Y', (pagerY + sy) * scale)
        showMeter(meter, pageCount > 1)
    end
    option('MeterPage', 'Text', page .. ' / ' .. pageCount)
    option('MeterPrev', 'FontColor', page > 1 and ui.secondary or ui.muted)
    option('MeterNext', 'FontColor', page < pageCount and ui.secondary or ui.muted)
    option('MeterPrev', 'MouseActionCursor', page > 1 and 1 or 0)
    option('MeterNext', 'MouseActionCursor', page < pageCount and 1 or 0)
    option('MeterHint', 'Text', initialHint and display(initialHint) or defaultHint())
    option('MeterHint', 'FontColor', ui.muted)
    SKIN:Bang('!SetVariable', 'AppCardH', totalH)
    SKIN:Bang('!UpdateMeter', '*'); SKIN:Bang('!Redraw')
end
function Setup()
    local raw = SKIN:GetVariable('UiScale', '1')
    scale = tonumber(raw) or SKIN:ParseFormula(SKIN:ReplaceVariables(raw)) or 1
    ui.lastUsedSlots = {}
    ui.coldTiles = true
    optCache, groupCache, meterCache = {}, {}, {}
    resourcePath = SKIN:GetVariable('@')
    store = dofile(resourcePath .. 'FileStore.lua')
    preferenceFile = SKIN:GetVariable('AppPreferencesFile', SKIN:GetVariable('CURRENTPATH') .. 'Preferences.txt')
    preferences = {}
    for line in (store.recover(preferenceFile) or ''):gmatch('[^\r\n]+') do
        local key, favorite, category, rest = line:match('^([a-f0-9]+)\t([01])\t([^\t]+)(.*)$')
        if key and #key == 64 and validCategory(category) then
            local hidden, rank = rest:match('^\t([01])\t(%d+)$')
            rank = tonumber(rank) or 0
            if rest == '' or hidden then
                preferences[key] = {favorite = favorite == '1', category = category, hidden = hidden == '1', rank = rank > 0 and rank or nil}
            end
        end
    end
    apps, byId = {}, {}
    for i = 1, tonumber(SKIN:GetVariable('AppCount', '0')) do
        local id = string.format('App%02d', i)
        local name = SKIN:GetVariable(id .. 'Name', id)
        local label = SKIN:GetVariable(id .. 'Label', id)
        local app = {id = id, index = i, key = SKIN:GetVariable(id .. 'Key', id), name = name,
            label = label, searchKey = (name .. ' ' .. label):lower(), path = SKIN:GetVariable(id .. 'Path', ''),
            icon = SKIN:GetVariable(id .. 'Icon', ''), action = SKIN:GetVariable(id .. 'Action', ''),
            secondary = SKIN:GetVariable(id .. 'SecondaryAction', ''),
            secondaryLabel = SKIN:GetVariable(id .. 'SecondaryLabel', ''),
            category = SKIN:GetVariable(id .. 'Category'),
            favorite = SKIN:GetVariable(id .. 'Favorite') == '1'}
        local saved = preferences[app.key]
        if saved then
            app.favorite, app.category, app.hidden, app.rank = saved.favorite, saved.category, saved.hidden, saved.rank
        end
        apps[#apps + 1] = app; byId[id] = app
    end
    local favorites = favoriteApps()
    for i = favoriteLimit + 1, #favorites do favorites[i].favorite = false end
    open = SKIN:GetVariable('AppsOpenCategory', '')
    if not validCategory(open) then open = '' end
    for _, category in ipairs(categories) do pages[category] = tonumber(SKIN:GetVariable('AppsPage' .. category, '1')) or 1 end
    page = pages[open] or 1
    local warnings = tonumber(SKIN:GetVariable('AppScanWarnings', '0')) or 0
    local initialHint = nil
    if #apps == 0 then initialHint = 'Add shortcuts to Desktop / Apps, then click REFRESH (or turn on Auto-import shortcuts).'
    elseif warnings > 0 then initialHint = 'Refreshed ' .. #apps .. ' apps; ' .. warnings .. ' icons use a fallback. All apps can still launch.' end
    Render(initialHint)
    SKIN:Bang('!CommandMeasure', 'MeasureLayout', 'Update()', SKIN:GetVariable('ROOTCONFIG', 'SlateHUD') .. '\\System')
end
function Toggle(category)
    if category ~= 'Pinned' and not validCategory(category) then return end
    savePage(); search = ''; showingHidden = false
    open = (open == category) and '' or category
    page = pages[open] or 1
    if open ~= 'Pinned' then
        SKIN:Bang('!WriteKeyValue', 'Variables', 'AppsOpenCategory', open, SKIN:GetVariable('CURRENTPATH') .. 'View.inc')
    end
    Render()
end
function ChangePage(delta)
    local nextPage = math.max(1, math.min(page + delta, pageCount))
    if nextPage == page then return end
    page = nextPage; savePage(); Render()
end
function EditSearch()
    option('MeasureSearch', 'DefaultValue', display(search))
    SKIN:Bang('!CommandMeasure', 'MeasureSearch', 'ExecuteBatch 1')
end
function Filter()
    savePage()
    search = SKIN:GetMeasure('MeasureSearchValue'):GetStringValue():sub(1, 120):gsub('^%s+', ''):gsub('%s+$', ''):lower()
    page = 1; Render()
end
function ClearSearch() search = ''; page = showingHidden and 1 or pages[open] or 1; Render() end
function ToggleHidden()
    savePage()
    showingHidden = not showingHidden
    selected, search = nil, ''
    page = showingHidden and 1 or pages[open] or 1
    Render()
end
function Refit()
    if ui.lastHeightLimit and maxCardHeight() ~= ui.lastHeightLimit then Render() end
end
local function secondaryTitle(app)
    return (app and app.secondaryLabel and app.secondaryLabel ~= '') and app.secondaryLabel or 'Personal profile'
end
local function canAnimate()
    if not SKIN or SKIN:GetVariable('UiAnimations', '0') ~= '1' then return false end
    if SKIN:GetVariable('UiAnimationsBatterySaver', '1') == '1' and SKIN.GetMeasure then
        local now = os.time()
        if animPowerOk == nil or now - animPowerCheckedAt >= 10 or now < animPowerCheckedAt then
            animPowerCheckedAt = now
            local power = SKIN:GetMeasure('MeasureAnimPower')
            if power and power.GetValue then
                SKIN:Bang('!UpdateMeasure', 'MeasureAnimPower')
                animPowerOk = power:GetValue() ~= 0
            else
                animPowerOk = true
            end
        end
        if not animPowerOk then return false end
    end
    return true
end
local function stopHoverAnim()
    if ui.hoverStep > 0 then
        ui.hoverStep = 0
        SKIN:Bang('!CommandMeasure', 'MeasureHoverAnim', 'Stop 1')
    end
end
local function clearHighlights()
    stopHoverAnim()
    if ui.hoveredSlot then
        local prefix = 'AppTile' .. ui.hoveredSlot
        option(prefix .. 'Hit', 'Shape', shapes.hit(ui.tileHeights[ui.hoveredSlot] or 70, '0,0,0,1', ui.tileRadii[ui.hoveredSlot] or 8, nil, ui.tileWidths[ui.hoveredSlot] or 70))
        if not ui.tileHiddenLabels[ui.hoveredSlot] then
            option(prefix .. 'Label', 'FontColor', ui.secondary or SKIN:GetVariable('ColorSecondary'))
        end
        SKIN:Bang('!UpdateMeterGroup', prefix)
        ui.hoveredSlot = nil; ui.hoveredPart = nil
    end
    if ui.hoveredControl then
        local m = ui.hoveredControl
        local style = ui.lastStyle or currentStyle()
        local index = tonumber(m:match('^MeterCategory(%d+)$'))
        if index then
            local cat = index == 7 and 'Pinned' or categories[index]
            local current = (cat == open)
            if style == 'shelf' then
                option(m, 'FontColor', current and (ui.accent or SKIN:GetVariable('ColorAccent')) or (ui.muted or SKIN:GetVariable('ColorMuted')))
                SKIN:Bang('!UpdateMeter', m)
            else
                local meta = ui.catMeta[index]
                option(m, 'FontColor', current and (ui.accent or SKIN:GetVariable('ColorAccent')) or (ui.secondary or SKIN:GetVariable('ColorSecondary')))
                if meta then
                    option('MeterCatBg' .. index, 'Shape', shapes.pillBg(meta.w, meta.h,
                        current and tint(32) or (ui.pill or SKIN:GetVariable('ColorPill', '255,245,220,12')),
                        current and tint(56) or nil))
                    SKIN:Bang('!UpdateMeter', 'MeterCatBg' .. index)
                end
                SKIN:Bang('!UpdateMeter', m)
            end
        elseif m == 'MeterRescan' then
            local sx, sy = cardShift()
            applyRescanRestState(sx, sy)
            SKIN:Bang('!UpdateMeter', 'MeterRescanBg')
            SKIN:Bang('!UpdateMeter', 'MeterRescanIcon')
            SKIN:Bang('!UpdateMeter', 'MeterRescan')
        elseif m == 'MeterSearch' then
            option('MeterSearch', 'FontColor', search ~= '' and (ui.primary or SKIN:GetVariable('ColorPrimary', '255,255,255,255')) or (ui.muted or SKIN:GetVariable('ColorMuted')))
            option('MeterSearchBg', 'Shape', shapes.searchBg(search ~= '' and tint(88) or nil))
            SKIN:Bang('!UpdateMeter', 'MeterSearchBg')
            SKIN:Bang('!UpdateMeter', 'MeterSearch')
        elseif m == 'MeterBtnHidden' then
            option('MeterBtnHidden', 'FontColor', showingHidden and (ui.accent or SKIN:GetVariable('ColorAccent')) or (ui.secondary or SKIN:GetVariable('ColorSecondary')))
            SKIN:Bang('!UpdateMeter', 'MeterBtnHidden')
        elseif m == 'MeterFooter' or m == 'MeterClearSearch' then
            option(m, 'FontColor', ui.muted or SKIN:GetVariable('ColorMuted'))
            SKIN:Bang('!UpdateMeter', m)
        elseif m == 'MeterPrev' then
            option(m, 'FontColor', page > 1 and (ui.secondary or SKIN:GetVariable('ColorSecondary')) or (ui.muted or SKIN:GetVariable('ColorMuted')))
            SKIN:Bang('!UpdateMeter', m)
        elseif m == 'MeterNext' then
            option(m, 'FontColor', page < pageCount and (ui.secondary or SKIN:GetVariable('ColorSecondary')) or (ui.muted or SKIN:GetVariable('ColorMuted')))
            SKIN:Bang('!UpdateMeter', m)
        else
            option(m, 'FontColor', ui.secondary or SKIN:GetVariable('ColorSecondary'))
            SKIN:Bang('!UpdateMeter', m)
        end
        ui.hoveredControl = nil
    end
end
function ResetHover()
    clearHighlights(); SetHint(defaultHint())
end
function AnimStep()
    if not ui.hoveredSlot or ui.hoverStep <= 0 then stopHoverAnim(); return end
    ui.hoverStep = ui.hoverStep + 1
    local prefix = 'AppTile' .. ui.hoveredSlot
    local alpha = math.min(20, ui.hoverStep * 4)
    local strokeAlpha = math.min(64, math.floor(alpha * 3.2))
    option(prefix .. 'Hit', 'Shape', shapes.hit(ui.tileHeights[ui.hoveredSlot] or 70, tint(alpha), ui.tileRadii[ui.hoveredSlot] or 8, tint(strokeAlpha), ui.tileWidths[ui.hoveredSlot] or 70))
    SKIN:Bang('!UpdateMeter', prefix .. 'Hit'); SKIN:Bang('!Redraw')
    if alpha >= 20 then ui.hoverStep = 0 end
end
function HoverTile(slot, part)
    slot = tonumber(slot)
    local app = slot and slots[slot] or nil
    part = part or 'tile'
    if not app or (ui.hoveredSlot == slot and ui.hoveredPart == part) then return end
    local hint = part == 'secondary'
        and ('Open ' .. secondaryTitle(app) .. ' | Secondary shortcut')
        or (app.name .. ' | ' .. app.category .. (app.favorite and ' | Pinned' or ''))
    if ui.hoveredSlot == slot then
        ui.hoveredPart = part
        SetHint(hint)
        return
    end
    clearHighlights(); ui.hoveredSlot = slot; ui.hoveredPart = part
    local animate = canAnimate()
    if animate then ui.hoverStep = 1 end
    local prefix = 'AppTile' .. slot
    local alpha = animate and 4 or 20
    local strokeAlpha = animate and 12 or 64
    option(prefix .. 'Hit', 'Shape', shapes.hit(ui.tileHeights[slot] or 70, tint(alpha), ui.tileRadii[slot] or 8, tint(strokeAlpha), ui.tileWidths[slot] or 70))
    if not ui.tileHiddenLabels[slot] then
        option(prefix .. 'Label', 'FontColor', ui.accent or SKIN:GetVariable('ColorAccent'))
    end
    SKIN:Bang('!UpdateMeterGroup', prefix)
    SetHint(hint)
    if animate then
        SKIN:Bang('!CommandMeasure', 'MeasureHoverAnim', 'Stop 1')
        SKIN:Bang('!CommandMeasure', 'MeasureHoverAnim', 'Execute 1')
    end
end
function HoverSecondaryTile(slot) HoverTile(slot, 'secondary') end
function LeaveTile(slot)
    if ui.hoveredSlot == tonumber(slot) then ResetHover() end
end
function Hover(id, part)
    local slot = slotById[id]
    if slot then HoverTile(slot, part) end
end
function HoverSecondary(id) Hover(id, 'secondary') end
function Leave(id)
    local slot = slotById[id]
    if slot then LeaveTile(slot) end
end
function LaunchTile(slot)
    local app = slots[tonumber(slot)]
    if not app or app.hidden then return end
    if app.action and app.action ~= '' then
        SKIN:Bang(app.action)
    elseif app.path and app.path ~= '' and not app.path:find('[%[%]#"\r\n]') then
        SKIN:Bang('["' .. app.path .. '"]')
    end
end
function LaunchSecondaryTile(slot)
    local app = slots[tonumber(slot)]
    if app and app.secondary ~= '' then SKIN:Bang(app.secondary) end
end
function OpenTileMenu(slot)
    local app = slots[tonumber(slot)]
    if app then OpenMenu(app.id) end
end
function HoverControl(meter)
    if ui.hoveredControl == meter then return end
    local style = ui.lastStyle or currentStyle()
    local index = tonumber(meter:match('^MeterCategory(%d+)$'))
    local category = index and (index == 7 and 'Pinned' or categories[index]) or nil
    if category then
        clearHighlights(); ui.hoveredControl = meter
        local current = (open == category)
        if style == 'shelf' then
            option(meter, 'FontColor', current and (ui.accent or SKIN:GetVariable('ColorAccent')) or (ui.primary or SKIN:GetVariable('ColorPrimary', '255,255,255,255')))
            SKIN:Bang('!UpdateMeter', meter)
        else
            local meta = ui.catMeta[index]
            option(meter, 'FontColor', ui.accent or SKIN:GetVariable('ColorAccent'))
            if meta then
                option('MeterCatBg' .. index, 'Shape', shapes.pillBg(meta.w, meta.h, tint(current and 44 or 20), tint(current and 72 or 48)))
                SKIN:Bang('!UpdateMeter', 'MeterCatBg' .. index)
            end
            SKIN:Bang('!UpdateMeter', meter)
        end
        SetHint(category == 'Pinned' and 'Pinned apps | Click to toggle' or (category .. ' | Unpinned apps; favorites are shown above'))
        return
    end
    local autoImport = SKIN:GetVariable('AppsAutoImport', '0') == '1'
    local rescanHint = scanning and 'Refreshing shortcuts and app icons...'
        or (lastScanError ~= '' and ('Last refresh failed: ' .. lastScanError .. ' | Click RETRY')
        or (autoImport and 'Import new desktop shortcuts and refresh icons.' or 'Refresh shortcuts and app icons.'))
    if meter == 'MeterRescan' then
        clearHighlights(); ui.hoveredControl = meter
        if not scanning then
            option('MeterRescan', 'FontColor', ui.accent or SKIN:GetVariable('ColorAccent'))
            option('MeterRescanIcon', 'FontColor', ui.accent or SKIN:GetVariable('ColorAccent'))
            option('MeterRescanBg', 'Shape', shapes.rescanBg(tint(24), tint(80)))
            SKIN:Bang('!UpdateMeter', 'MeterRescanBg')
            SKIN:Bang('!UpdateMeter', 'MeterRescanIcon')
            SKIN:Bang('!UpdateMeter', 'MeterRescan')
        end
        SetHint(rescanHint)
        return
    elseif meter == 'MeterSearch' then
        clearHighlights(); ui.hoveredControl = meter
        option('MeterSearchBg', 'Shape', shapes.searchBg(tint(search ~= '' and 110 or 70)))
        SKIN:Bang('!UpdateMeter', 'MeterSearchBg')
        SetHint('Type an app name and press Enter. Right-click to clear.')
        return
    end
    local hints = {
        MeterClearSearch = 'Clear search and return to your category.',
        MeterBtnHidden = showingHidden and 'Show visible apps' or 'Show hidden apps',
        MeterBtnStyle = style == 'shelf' and 'Switch to Classic 2x3 layout' or 'Switch to Modern Shelf layout',
        MeterFooter = 'Open the folder containing your app shortcuts.',
        MeterPrev = 'Previous page | Scroll up',
        MeterNext = 'Next page | Scroll down'
    }
    local hint = hints[meter]
    if not hint then return end
    clearHighlights(); ui.hoveredControl = meter
    option(meter, 'FontColor', ui.accent or SKIN:GetVariable('ColorAccent'))
    SKIN:Bang('!UpdateMeter', meter)
    SetHint(hint)
end
function LeaveControl(meter)
    if ui.hoveredControl == meter then ResetHover() end
end
local ctxMenu
local function contextMenu()
    if not ctxMenu then ctxMenu = dofile((resourcePath or SKIN:GetVariable('@')) .. 'ContextMenu.lua') end
    return ctxMenu
end
local function menuAction(call)
    return '[!CommandMeasure MeasureApps "' .. call .. '"]'
end
function SuiteMenu()
    selected = nil
    local tidyOn
    if tidying then tidyOn = (pendingTidy == 1) else tidyOn = (SKIN:GetVariable('DesktopTidy', '0') == '1') end
    local importOn = SKIN:GetVariable('AppsAutoImport', '0') == '1'
    contextMenu().openSuite(SKIN, {
        {'Tidy desktop: ' .. (tidyOn and 'On' or 'Off'), menuAction('ToggleDesktopTidy()')},
        {'Auto-import shortcuts: ' .. (importOn and 'On' or 'Off'), menuAction('ToggleAutoImport()')}
    })
end
function ToggleStyle()
    local nextStyle = currentStyle() == 'shelf' and 'classic' or 'shelf'
    contextMenu().ensureUserSettings(SKIN)
    SKIN:Bang('!WriteKeyValue', 'Variables', 'AppHubStyle', nextStyle, '#@#UserSettings.inc')
    SKIN:Bang('!SetVariable', 'AppHubStyle', nextStyle)
    if nextStyle == 'classic' and open == 'Pinned' then open = '' end
    Render(nextStyle == 'shelf' and 'Modern Shelf layout enabled.' or 'Classic 2x3 layout enabled.')
end
function ToggleDesktopTidy()
    if tidying then return end
    local current = SKIN:GetVariable('DesktopTidy', '0') == '1' and 1 or 0
    pendingTidy = 1 - current
    tidying = true
    SKIN:Bang('!SetVariable', 'DesktopTidyMode', pendingTidy == 1 and 'Hide' or 'Show')
    SKIN:Bang('!UpdateMeasure', 'MeasureDesktopTidy')
    SKIN:Bang('!CommandMeasure', 'MeasureDesktopTidy', 'Run')
    SetHint(pendingTidy == 1 and 'Tidying desktop...' or 'Restoring desktop icons...')
end
function FinishDesktopTidy()
    local target = pendingTidy
    tidying = false
    pendingTidy = nil
    local measure = SKIN.GetMeasure and SKIN:GetMeasure('MeasureDesktopTidy') or nil
    local output = (measure and measure.GetStringValue and measure:GetStringValue()) or ''
    if target ~= nil and output:find('TIDY:OK', 1, true) then
        contextMenu().ensureUserSettings(SKIN)
        local value = tostring(target)
        SKIN:Bang('!WriteKeyValue', 'Variables', 'DesktopTidy', value, '#@#UserSettings.inc')
        SKIN:Bang('!SetVariable', 'DesktopTidy', value)
        SetHint(target == 1 and 'Desktop tidied' or 'Desktop icons restored')
    else
        SetHint('Desktop tidy failed')
    end
end
function ToggleAutoImport()
    local nextVal = SKIN:GetVariable('AppsAutoImport', '0') == '1' and '0' or '1'
    contextMenu().ensureUserSettings(SKIN)
    SKIN:Bang('!WriteKeyValue', 'Variables', 'AppsAutoImport', nextVal, '#@#UserSettings.inc')
    SKIN:Bang('!SetVariable', 'AppsAutoImport', nextVal)
    SetHint(nextVal == '1' and 'Auto-import on - click REFRESH' or 'Auto-import off')
end
function OpenMenu(id)
    local app = byId[id]
    if not app then return end
    selected = app
    local items = {}
    if app.hidden then
        items[#items + 1] = {'Restore app', menuAction('ToggleAppHidden()')}
        contextMenu().openCustom(SKIN, items)
        return
    end
    items[#items + 1] = {app.favorite and 'Unpin from favorites' or 'Pin to favorites', menuAction('ToggleFavorite()')}
    items[#items + 1] = {'Open shortcut location', menuAction('OpenShortcutLocation()')}
    for _, category in ipairs(categories) do
        items[#items + 1] = {(app.category == category and '* ' or 'Move to ') .. category, menuAction("MoveTo('" .. category .. "')")}
    end
    if app.secondary ~= '' then
        items[#items + 1] = {'Open ' .. secondaryTitle(app), menuAction('LaunchSecondary()')}
    end
    local favorites = favoriteApps()
    for i, item in ipairs(favorites) do
        if item == app then
            if i > 1 then items[#items + 1] = {'Move favorite left', menuAction('MoveFavorite(-1)')} end
            if i < #favorites then items[#items + 1] = {'Move favorite right', menuAction('MoveFavorite(1)')} end
        end
    end
    items[#items + 1] = {'-', '[]'}
    items[#items + 1] = {'Hide app', menuAction('ToggleAppHidden()')}
    contextMenu().openCustom(SKIN, items)
end
function ToggleFavorite()
    local app = selected
    if not app or app.hidden then return end
    if not app.favorite and #favoriteApps() >= favoriteLimit then SetHint('All eight favorite slots are full. Unpin an app first.'); return end
    if savePreference(app, not app.favorite, app.category) then
        Render(); savePage(); SetHint(app.label .. (app.favorite and ' pinned to favorites.' or ' unpinned.'))
    end
end
function ToggleAppHidden()
    local app = selected
    if not app then return end
    local hidden = not app.hidden
    local unpin = not hidden and app.favorite and #favoriteApps() >= favoriteLimit
    if savePreference(app, app.favorite and not unpin, app.category, hidden) then
        Render(); savePage()
        if hidden then SetHint(app.label .. ' hidden. Click the eye button to show hidden apps.')
        elseif unpin then SetHint(app.label .. ' restored. Favorites are full, so it is unpinned.')
        else SetHint(app.label .. ' restored.') end
    end
end
function MoveFavorite(delta)
    if delta ~= -1 and delta ~= 1 then return end
    local favorites = favoriteApps()
    local index
    for i, app in ipairs(favorites) do if app == selected then index = i; break end end
    if not index or not favorites[index + delta] then return end
    favorites[index], favorites[index + delta] = favorites[index + delta], favorites[index]
    local changes = {}
    for i, app in ipairs(favorites) do changes[app] = preference(true, app.category, false, i) end
    if savePreferences(changes) then Render(); SetHint(selected.label .. ' moved.') end
end
function MoveTo(category)
    if not selected or selected.hidden or not validCategory(category) then return end
    if savePreference(selected, selected.favorite, category) then Render(); savePage(); SetHint(selected.label .. ' moved to ' .. category .. '.') end
end
function OpenShortcutLocation()
    if selected and selected.path ~= '' and not selected.path:find('[%[%]#"\r\n]') then
        SKIN:Bang('["explorer.exe" /select,"' .. selected.path .. '"]')
    end
end
function LaunchSecondary(id)
    local app = id and byId[id] or selected
    if app and app.secondary ~= '' then SKIN:Bang(app.secondary) end
end
function OpenFolder()
    local path = SKIN:GetVariable('AppShortcutFolder', '')
    if path == '' then SetHint('Click REFRESH first to scan your Desktop / Apps folder.'); return end
    if not path:find('[%[%]#"\r\n]') then SKIN:Bang('["' .. path .. '"]') end
end
function Scan()
    if scanning then return end
    scanning = true; lastScanError = ''
    local sx, sy = cardShift()
    applyRescanRestState(sx, sy)
    option('MeterRescan', 'MouseActionCursor', 0)
    SetHint('Refreshing shortcuts and app icons...')
    SKIN:Bang('!UpdateMeter', 'MeterRescanBg')
    SKIN:Bang('!UpdateMeter', 'MeterRescanIcon')
    SKIN:Bang('!UpdateMeter', 'MeterRescan')
    SKIN:Bang('!Redraw')
    SKIN:Bang('!CommandMeasure', 'MeasureScanApps', 'Run')
end
function FinishScan()
    scanning = false
    option('MeterRescan', 'MouseActionCursor', 1)
    local output = SKIN:GetMeasure('MeasureScanApps'):GetStringValue() or ''
    if output:find('APPS:PUBLISHED', 1, true) then SKIN:Bang('!Refresh'); return end
    local detail = output:gsub('^APPS:FAILED%s*', ''):gsub('[%s]+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    if #detail > 70 then detail = detail:sub(1, 67) .. '...' end
    lastScanError = detail
    local sx, sy = cardShift()
    applyRescanRestState(sx, sy)
    SetHint(detail ~= '' and ('Refresh failed: ' .. detail .. ' (click RETRY)') or 'Refresh failed. Existing apps are retained. Click RETRY.')
    SKIN:Bang('!UpdateMeter', 'MeterRescanBg')
    SKIN:Bang('!UpdateMeter', 'MeterRescanIcon')
    SKIN:Bang('!UpdateMeter', 'MeterRescan')
    SKIN:Bang('!Redraw')
end
function Update() return 0 end
