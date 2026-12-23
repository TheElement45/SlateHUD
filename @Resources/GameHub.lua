-- Persistent identities, removable offline favorites, scan feedback, Modern Shelf/Classic layouts, and Notes docking.
local entries, games, paths, favorites = {}, {}, {}, {}
local ready, lastDock, scanning, launching, pickingTarget = false, nil, false, false, false
local favoriteFile, statusFile, notesConfig, baseHeight, migration
local status, limit, maxTiles, maxRail = {}, 8, 20, 8
local groups, pages, pageNumber, pageCount = {}, {}, 1, 1
local openCategory, tiles, railItems, visibleCategories = nil, {}, {}, {}
local animPowerOk, animPowerCheckedAt = nil, -100
local TILE_PARTS = {'Hit', 'Back', 'Mask', 'Icon', 'Initial', 'Label'}
local RAIL_PARTS = {'Hit', 'Mask', 'Icon', 'Initial'}
local ui = {
    scale = nil, accentRgb = nil, pill = nil, divider = nil, input = nil,
    lastRenderScale = nil, lastMaxLimit = nil, lastScaleVal = nil, lastSx = nil, lastSy = nil, lastStyle = nil,
    coldTiles = true, coldRail = true, lastUsedSlots = {}, lastUsedRail = {},
    tileHeights = {}, tileWidths = {}, tileRadii = {}, tileHiddenLabels = {}, tileCatMeta = {},
    hovered = nil, hoveredRail = nil, hoveredControl = nil, hoverStep = 0,
    statusSummary = 'Game library', statusWarn = false, rawPlainCount = false
}
local layout, viewFile, layoutSignature
local search, recentIds, recentFile, store, data = '', {}, nil, nil, nil
local pendingLaunch
local iconPaths = {}
local libraryRevision, libraryPath, iconPath, resourcePath = 'legacy', nil, nil, nil
local sourceEntries = {}
local gamePreferences, gamePreferencesFile, menuSelection = {}, nil, nil
local showingHidden = false
local categories = {'RPG', 'Action', 'Strategy', 'Other'}
local categoryLabels = {Platforms='Platforms', RPG='RPG & Adventure', Action='Action & Shooters',
    Strategy='Strategy & Simulation', Other='Other Games', Utilities='Utilities', Recent='Recent', All='All Games', Pinned='Pinned'}
local tabLabels = {Pinned='Pinned', Recent='Recent', All='All', RPG='RPG', Action='Action', Strategy='Strategy', Other='Other'}

local function isHidden(id)
    return gamePreferences[id] and gamePreferences[id].hidden
end
local function validCategory(category)
    for _, value in ipairs(categories) do if value == category then return true end end
    return false
end
local function currentStyle()
    local raw = SKIN and SKIN:GetVariable('GameHubStyle', 'shelf') or 'shelf'
    return tostring(raw or 'shelf'):lower() == 'classic' and 'classic' or 'shelf'
end
local function scale()
    local value = SKIN:GetVariable('UiScale','1')
    return tonumber(value) or (SKIN.ParseFormula and SKIN:ParseFormula(SKIN:ReplaceVariables(value))) or 1
end
local function num(name, default)
    local raw = SKIN:GetVariable(name, tostring(default))
    return tonumber(raw) or (SKIN.ParseFormula and SKIN:ParseFormula(SKIN:ReplaceVariables(raw))) or default
end
local function cardShift()
    local tight = num('BlurTightFrame', 0) == 1
    return num('CardShiftX', tight and -8 or 0), num('CardShiftY', tight and -16 or 0)
end

local optCache, groupCache, meterCache = {}, {}, {}
local function option(meter, key, value)
    local s = ui.scale or scale()
    if key == 'X' or key == 'Y' or key == 'W' or key == 'H' then
        local n = tonumber(value)
        if n then value = n * s end
    elseif key == 'Padding' then
        value = tostring(value):gsub('%d+', function(n) return tostring(tonumber(n) * s) end)
    end
    value = tostring(value)
    local id = meter .. ':' .. key
    if optCache[id] == value then return end
    optCache[id] = value
    SKIN:Bang('!SetOption', meter, key, value)
end
local function showGroup(group, visible)
    visible = not not visible
    if groupCache[group] == visible then return end
    groupCache[group] = visible
    SKIN:Bang(visible and '!ShowMeterGroup' or '!HideMeterGroup', group)
    local parts = group:match('^GameRail') and RAIL_PARTS or TILE_PARTS
    for i = 1, #parts do
        meterCache[group .. parts[i]] = visible
    end
end
local function showMeter(meter, visible)
    visible = not not visible
    if meterCache[meter] == visible then return end
    meterCache[meter] = visible
    SKIN:Bang(visible and '!ShowMeter' or '!HideMeter', meter)
end
local function display(text)
    return tostring(text or ''):gsub('[\r\n\t]', ' '):gsub('#', '＃'):gsub('%[', '［'):gsub('%]', '］')
end

function SetHint(text, warnColor)
    option('MeterHint', 'Text', display(text))
    option('MeterHint', 'FontColor', warnColor and '#ColorWarn#' or '#ColorMuted#')
    SKIN:Bang('!UpdateMeter', 'MeterHint'); SKIN:Bang('!Redraw')
end
local function defaultHintText()
    if showingHidden then return 'Right-click a game to restore it.', false end
    if currentStyle() == 'shelf' then
        if ui.statusWarn then return ui.statusSummary, true end
        return 'Right-click a game for options', false
    end
    return 'Right-click a tile for options (' .. #favorites .. '/' .. limit .. ' pinned)', false
end
function ClearHint()
    local text, warn = defaultHintText()
    SetHint(text, warn)
end
local function entryHint(entry)
    SetHint(entry.title .. (entry.available == false and ' - unavailable; scan to retry' or
        (entry.confidence == 'uncertain' and ' - check launch target in Overrides.txt' or '')))
end
function Hint(index)
    local entry = entries[tonumber(index)]
    if entry then entryHint(entry) end
end
function HintFavorite(slot)
    local favorite = favorites[tonumber(slot)]
    if not favorite then return end
    local entry = games[favorite.id]
    if entry and entry.available then entryHint(entry)
    else SetHint(favorite.title .. ' - unavailable. Right-click to unpin.') end
end

local function hideLegacyMeters()
    for _, entry in ipairs(sourceEntries) do
        SKIN:Bang('!HideMeter', entry.name); option(entry.name, 'Y', 88)
        option(entry.name, 'H', 1); option(entry.name, 'W', 1)
    end
end

local function readLibrary(path)
    entries, games, paths, libraryRevision = data.readLibrary(path)
    sourceEntries = {}
    for _, entry in ipairs(entries) do
        if entry.legacyMeter then sourceEntries[#sourceEntries + 1] = entry end
    end
    hideLegacyMeters()
end

local function buildGroups()
    groups = {}
    local byKey = {}
    local function groupFor(key)
        if not byKey[key] then
            local group = {key=key, items={}}
            byKey[key] = group
            groups[#groups + 1] = group
        end
        return byKey[key]
    end
    for _, entry in ipairs(entries) do
        if entry.isCategoryHeader and entry.category then
            groupFor(entry.category).title = entry.title
        end
    end
    for _, entry in ipairs(entries) do
        if not entry.isCategoryHeader then
            local key = entry.category or entry.name:match('^Meter(%a+)%d+$')
            if key then
                local saved = gamePreferences[entry.id]
                local group = groupFor(saved and saved.category or key)
                entry.categoryTitle = group.title or categoryLabels[group.key] or group.key
                group.items[#group.items + 1] = entry
            end
        end
    end
end

local function layoutLimit()
    local maximum = tonumber(SKIN:GetVariable('GameMaxCardH', '540')) or 540
    local workHeight = tonumber(SKIN:GetVariable('LayoutWorkHeight')) or tonumber(SKIN:GetVariable('WORKAREAHEIGHT'))
    if workHeight then
        local bottom = (tonumber(SKIN:GetVariable('LayoutWorkY')) or tonumber(SKIN:GetVariable('WORKAREAY')) or 0) + workHeight
        local reserve = tonumber(SKIN:GetVariable('GameNotesReserve', '260')) or 260
        local gap = tonumber(SKIN:GetVariable('NotesGap', '24')) or 24
        local frameW = num('CardFrameW', 16)
        local frameH = num('CardFrameH', 24)
        local bottomPad = num('BlurTightFrame', 0) == 1 and math.floor(frameW / 2) or num('ActiveFrameH', frameH)
        maximum = math.min(maximum, (bottom - SKIN:GetY()) / scale() - reserve - gap - bottomPad)
    end
    return math.max(220, math.floor(maximum))
end

local function readStatus()
    status = data.readStatus(statusFile)
    local summary = status.Summary or 'Game library'
    summary = summary:gsub(' %- updated .*$','')
    if status.State == 'Running' then summary = 'Previous scan interrupted - scan to retry' end
    ui.statusSummary = display(summary)
    ui.rawPlainCount = not not summary:match('^%d+ games?$')
    ui.statusWarn = not not (status.State and status.State ~= 'Success' and not ui.rawPlainCount)
end
local function visibleGameCounts()
    local visible, hiddenCount, seen = 0, 0, {}
    for _, entry in ipairs(entries) do
        if entry.game and entry.path and not seen[entry.id] then
            seen[entry.id] = true
            if isHidden(entry.id) then hiddenCount = hiddenCount + 1
            else visible = visible + 1 end
        end
    end
    return visible, hiddenCount
end
local function applyStatusSubtitle()
    if not ui.statusWarn and ui.rawPlainCount then
        local visible, hiddenCount = visibleGameCounts()
        local label = visible .. (visible == 1 and ' game' or ' games')
        if hiddenCount > 0 then label = label .. ' (' .. hiddenCount .. ' hidden)' end
        option('MeterSubtitle', 'Text', label)
    else
        option('MeterSubtitle', 'Text', ui.statusSummary)
    end
    option('MeterSubtitle', 'FontColor', ui.statusWarn and '#ColorWarn#' or '#ColorSecondary#')
end
function ScanHint()
    local text = status.Detail
    if not text or text == '' then text = 'Scan and update installed games' end
    if status.LastSuccess and status.LastSuccess ~= '' then text = text .. ' | Last successful scan: ' .. status.LastSuccess end
    SetHint(text)
end

local function saveFavorites(nextFavorites)
    local ok, stage = data.saveFavorites(store, favoriteFile, nextFavorites)
    if not ok then
        if stage == 'open' then SetHint('Could not save favorites. Check folder permissions.')
        elseif stage == 'replace' then SetHint('Could not save favorites. Previous pins retained.')
        else SetHint('Could not save favorites. Please try again.') end
        return false
    end
    return true
end

local function readIcons()
    iconPaths = data.readIcons(iconPath)
end

function Initialize()
    optCache, groupCache, meterCache = {}, {}, {}
    ui.coldTiles, ui.coldRail = true, true
    ui.lastUsedSlots, ui.lastUsedRail = {}, {}
    local folder = SKIN:GetVariable('CURRENTPATH')
    local resourceDir = SKIN:GetVariable('@', folder .. '..\\@Resources\\')
    resourcePath = resourceDir
    store = dofile(resourceDir .. 'FileStore.lua')
    data = dofile(resourceDir .. 'GameHubData.lua')
    iconPath = resourceDir .. 'Cache/GameIcons.inc'
    libraryPath = folder .. 'GameList.inc'
    readIcons()
    favoriteFile = folder .. 'Favorites.txt'
    viewFile = folder .. 'View.inc'
    recentFile = folder .. 'Recent.txt'
    gamePreferencesFile = folder .. 'Preferences.txt'
    gamePreferences = data.readPreferences(store, gamePreferencesFile, validCategory)
    recentIds = data.readRecents(store, recentFile)
    layout = dofile(resourceDir .. 'GameHubLayout.lua')
    statusFile = SKIN:GetVariable('GameStatusFile', folder .. '..\\@Resources\\Cache\\game_scan_status.txt')
    notesConfig = SKIN:GetVariable('ROOTCONFIG', 'SlateHUD') .. '\\Notes'
    baseHeight = tonumber(SKIN:GetVariable('GameCardH')) or 324
    readLibrary(libraryPath)
    buildGroups()
    readStatus()
    openCategory, pages = data.readView(store, viewFile)
    limit = math.max(1, math.min(12, math.floor(num('GameFavoriteLimit', 8))))
    favorites, migration = data.readFavorites(store, favoriteFile, limit, games, paths)
end

function DockNotes(explicitHeight)
    if not ready then return end
    local x, y = SKIN:GetX(), SKIN:GetY()
    local height = explicitHeight or tonumber(SKIN:GetVariable('GameCardH')) or baseHeight
    local s = ui.scale or scale()
    if explicitHeight ~= nil and lastDock and lastDock[1] == x and lastDock[2] == y and lastDock[3] == height and lastDock[4] == s then return end
    local width = tonumber(SKIN:GetVariable('GameCardW')) or tonumber(SKIN:GetVariable('WideCardW')) or 320
    local notesWidth = tonumber(SKIN:GetVariable('StatCardW')) or 222
    local gap = tonumber(SKIN:GetVariable('NotesGap')) or 24
    SKIN:Bang('!Move', x + (width - notesWidth) * s, y + (height + gap) * s, notesConfig)
    lastDock = { x, y, height, s }
end
local function saveView()
    if not data.saveView(store, viewFile, openCategory, pages) then SetHint('Could not save category layout.') end
end
local function iconKey(entry)
    if entry.id then
        local byId = 'GameIcon' .. entry.id:gsub('[^%w]', '')
        if iconPaths[byId] then return byId end
    end
    if entry.title then
        local byTitle = 'GameIcon' .. entry.title:gsub('[^%w]', '')
        if iconPaths[byTitle] then return byTitle end
    end
    return 'GameIcon' .. (entry.id or entry.title or ''):gsub('[^%w]', '')
end
local function pinnedEntries()
    local result={}
    for slot,favorite in ipairs(favorites) do
        local entry=games[favorite.id]
        local tile={id=favorite.id,title=favorite.title,path=favorite.path,
            available=entry and entry.available or false,favoriteSlot=slot,game=false,pinnable=true}
        if entry then for key,value in pairs(entry) do tile[key]=value end end
        if not isHidden(favorite.id) then result[#result+1]=tile end
    end
    return result
end
local function collectRailItems()
    local result, seen = {}, {}
    for _, key in ipairs({'Platforms', 'Utilities'}) do
        for _, group in ipairs(groups) do
            if group.key == key then
                for _, entry in ipairs(group.items) do
                    if not isHidden(entry.id) and not seen[entry.id] and #result < maxRail then
                        seen[entry.id] = true
                        result[#result + 1] = entry
                    end
                end
            end
        end
    end
    return result
end
local function categoriesForView(pinned, style)
    local result={}
    if SKIN:GetVariable('GameShowRecent','0')=='1' then
        local recent={key='Recent',title='Recent',items={}}
        for _,id in ipairs(recentIds) do
            if games[id] and games[id].game and not isHidden(id) then recent.items[#recent.items+1]=games[id] end
        end
        result[#result+1]=recent
    end
    local allItems, seenAll = {}, {}
    for _,entry in ipairs(entries) do
        if entry.game and entry.path and not isHidden(entry.id) and not seenAll[entry.id] then
            allItems[#allItems+1]=entry
            seenAll[entry.id]=true
        end
    end
    table.sort(allItems, function(a, b)
        local ta, tb = (a.title or ''):lower(), (b.title or ''):lower()
        if ta ~= tb then return ta < tb end
        return (a.id or '') < (b.id or '')
    end)
    result[#result+1]={key='All',title='All Games',items=allItems}
    local keys = style == 'shelf' and {'RPG','Action','Strategy','Other'} or {'RPG','Action','Strategy','Other','Platforms','Utilities'}
    local ordered={}
    for _,key in ipairs(keys) do
        local found=nil
        for _,group in ipairs(groups) do if group.key==key then found=group; break end end
        if found or validCategory(key) then ordered[#ordered+1]=found or {key=key,items={}} end
    end
    for _,group in ipairs(ordered) do
        local visible={key=group.key,title=categoryLabels[group.key] or group.title or group.key,items={}}
        for _,entry in ipairs(group.items) do
            if not isHidden(entry.id) and not pinned[entry.id] then visible.items[#visible.items+1]=entry end
        end
        result[#result+1]=visible
    end
    return result
end
local function tint(alpha)
    local base = ui.accentRgb or (SKIN:GetVariable('ColorAccent','245,190,45'):match('(%d+,%s*%d+,%s*%d+)') or '245,190,45')
    return base .. ',' .. alpha
end
local shapes = {}
function shapes.rect(w, h, r, fill, strokeWidth, strokeColor)
    local s = ui.scale or scale()
    if strokeWidth and strokeWidth > 0 and strokeColor then
        return ('Rectangle 0,0,%.2f,%.2f,%.2f | Fill Color %s | StrokeWidth %d | Stroke Color %s'):format(
            w * s, h * s, r * s, fill, strokeWidth, strokeColor)
    end
    return ('Rectangle 0,0,%.2f,%.2f,%.2f | Fill Color %s | StrokeWidth 0'):format(w * s, h * s, r * s, fill)
end
function shapes.hit(h, fill, r, strokeColor, w)
    return shapes.rect(w or 70, h, r or 8, fill, strokeColor and 1 or 0, strokeColor)
end
function shapes.railHit(fill, strokeColor)
    return shapes.rect(24, 24, 6, fill, strokeColor and 1 or 0, strokeColor)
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
function shapes.scanBg(fill, strokeColor)
    local div = ui.divider or SKIN:GetVariable('ColorDivider', '255,235,180,24')
    return shapes.rect(56, 20, 5, fill, 1, strokeColor or div)
end
function shapes.searchBg(strokeColor)
    local inputFill = ui.input or SKIN:GetVariable('ColorInputFill', '24,22,19')
    local div = ui.divider or SKIN:GetVariable('ColorDivider', '255,235,180,24')
    return shapes.rect(288, 24, 6, inputFill, 1, strokeColor or div)
end
local function tileColor(entry) return entry.available==false and '#ColorMuted#' or '#ColorSecondary#' end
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
local function resetHighlight()
    stopHoverAnim()
    if ui.hovered then
        local name = 'GameTile' .. ui.hovered
        option(name .. 'Hit', 'Shape', shapes.hit(ui.tileHeights[ui.hovered] or 70, '0,0,0,1', ui.tileRadii[ui.hovered] or 8, nil, ui.tileWidths[ui.hovered] or 70))
        if tiles[ui.hovered] and not ui.tileHiddenLabels[ui.hovered] then
            option(name .. 'Label', 'FontColor', tileColor(tiles[ui.hovered]))
        end
        SKIN:Bang('!UpdateMeterGroup', name); ui.hovered = nil
    end
    if ui.hoveredRail then
        local name = 'GameRail' .. ui.hoveredRail
        option(name .. 'Hit', 'Shape', shapes.railHit('0,0,0,1'))
        SKIN:Bang('!UpdateMeterGroup', name); ui.hoveredRail = nil
    end
    if ui.hoveredControl then
        local m = ui.hoveredControl
        local style = ui.lastStyle or currentStyle()
        local index = tonumber(m:match('^MeterCategory(%d+)$'))
        if index then
            local group = visibleCategories[index]
            local current = search == '' and group and group.key == openCategory
            if style == 'shelf' then
                option(m, 'FontColor', current and '#ColorAccent#' or '#ColorMuted#')
                SKIN:Bang('!UpdateMeter', m)
            else
                local meta = ui.tileCatMeta[index]
                option(m, 'FontColor', current and '#ColorAccent#' or '#ColorSecondary#')
                if meta then
                    option('MeterCatBg' .. index, 'Shape', shapes.pillBg(meta.w, meta.h,
                        current and tint(32) or (ui.pill or SKIN:GetVariable('ColorPill', '255,245,220,12')),
                        current and tint(56) or nil))
                    SKIN:Bang('!UpdateMeter', 'MeterCatBg' .. index)
                end
                SKIN:Bang('!UpdateMeter', m)
            end
        elseif m == 'MeterBtnScan' then
            option('MeterBtnScan', 'FontColor', scanning and '#ColorAccent#' or '#ColorSecondary#')
            option('MeterBtnScanIcon', 'FontColor', scanning and '#ColorAccent#' or '#ColorSecondary#')
            option('MeterBtnScanBg', 'Shape', shapes.scanBg(
                scanning and tint(24) or (ui.pill or SKIN:GetVariable('ColorPill', '255,245,220,12')),
                scanning and tint(80) or nil))
            SKIN:Bang('!UpdateMeter', 'MeterBtnScanBg')
            SKIN:Bang('!UpdateMeter', 'MeterBtnScanIcon')
            SKIN:Bang('!UpdateMeter', 'MeterBtnScan')
        elseif m == 'MeterSearch' then
            option('MeterSearch', 'FontColor', search ~= '' and '#ColorPrimary#' or '#ColorMuted#')
            option('MeterSearchBg', 'Shape', shapes.searchBg(search ~= '' and tint(88) or nil))
            SKIN:Bang('!UpdateMeter', 'MeterSearchBg')
            SKIN:Bang('!UpdateMeter', 'MeterSearch')
        elseif m == 'MeterBtnHidden' then
            option('MeterBtnHidden', 'FontColor', showingHidden and '#ColorAccent#' or '#ColorSecondary#')
            SKIN:Bang('!UpdateMeter', 'MeterBtnHidden')
        elseif m == 'MeterTitle' then
            option('MeterTitle', 'FontColor', '#ColorPrimary#')
            SKIN:Bang('!UpdateMeter', 'MeterTitle')
        elseif m == 'MeterClearSearch' then
            option('MeterClearSearch', 'FontColor', '#ColorMuted#')
            SKIN:Bang('!UpdateMeter', 'MeterClearSearch')
        elseif m == 'MeterPagePrev' then
            option('MeterPagePrev', 'FontColor', pageNumber > 1 and '#ColorSecondary#' or '#ColorMuted#')
            SKIN:Bang('!UpdateMeter', 'MeterPagePrev')
        elseif m == 'MeterPageNext' then
            option('MeterPageNext', 'FontColor', pageNumber < pageCount and '#ColorSecondary#' or '#ColorMuted#')
            SKIN:Bang('!UpdateMeter', 'MeterPageNext')
        else
            option(m, 'FontColor', '#ColorSecondary#')
            SKIN:Bang('!UpdateMeter', m)
        end
        ui.hoveredControl = nil
    end
end
function AnimStep()
    if not ui.hovered or not tiles[ui.hovered] or ui.hoverStep <= 0 then stopHoverAnim(); return end
    ui.hoverStep = ui.hoverStep + 1
    local name = 'GameTile' .. ui.hovered .. 'Hit'
    local alpha = math.min(20, ui.hoverStep * 4)
    local strokeAlpha = math.min(64, math.floor(alpha * 3.2))
    option(name, 'Shape', shapes.hit(ui.tileHeights[ui.hovered] or 70, tint(alpha), ui.tileRadii[ui.hovered] or 8, tint(strokeAlpha), ui.tileWidths[ui.hovered] or 70))
    SKIN:Bang('!UpdateMeter', name); SKIN:Bang('!Redraw')
    if alpha >= 20 then ui.hoverStep = 0 end
end
function HoverTile(slot)
    slot = tonumber(slot)
    local entry = tiles[slot]
    if not entry or ui.hovered == slot then return end
    resetHighlight(); ui.hovered = slot
    local animate = canAnimate()
    if animate then ui.hoverStep = 1 end
    local alpha = animate and 4 or 20
    local strokeAlpha = animate and 12 or 64
    option('GameTile' .. slot .. 'Hit', 'Shape', shapes.hit(ui.tileHeights[slot] or 70, tint(alpha), ui.tileRadii[slot] or 8, tint(strokeAlpha), ui.tileWidths[slot] or 70))
    if not ui.tileHiddenLabels[slot] then option('GameTile' .. slot .. 'Label', 'FontColor', '#ColorAccent#') end
    SKIN:Bang('!UpdateMeterGroup', 'GameTile' .. slot); entryHint(entry)
    if animate then
        SKIN:Bang('!CommandMeasure', 'MeasureHoverAnim', 'Stop 1')
        SKIN:Bang('!CommandMeasure', 'MeasureHoverAnim', 'Execute 1')
    end
end
function LeaveTile(slot)
    if ui.hovered == tonumber(slot) then resetHighlight(); ClearHint() end
end
function HoverRail(slot)
    slot = tonumber(slot)
    local entry = railItems[slot]
    if not entry or ui.hoveredRail == slot then return end
    resetHighlight(); ui.hoveredRail = slot
    option('GameRail' .. slot .. 'Hit', 'Shape', shapes.railHit(tint(22), tint(64)))
    SKIN:Bang('!UpdateMeterGroup', 'GameRail' .. slot)
    entryHint(entry)
end
function LeaveRail(slot)
    if ui.hoveredRail == tonumber(slot) then resetHighlight(); ClearHint() end
end
function HoverControl(meter)
    if ui.hoveredControl == meter then return end
    local style = ui.lastStyle or currentStyle()
    local index = tonumber(meter:match('^MeterCategory(%d+)$'))
    if index then
        local group = visibleCategories[index]
        if not group then return end
        resetHighlight(); ui.hoveredControl = meter
        local current = search == '' and group.key == openCategory
        if style == 'shelf' then
            option(meter, 'FontColor', current and '#ColorAccent#' or '#ColorPrimary#')
            SKIN:Bang('!UpdateMeter', meter)
        else
            local meta = ui.tileCatMeta[index]
            option(meter, 'FontColor', '#ColorAccent#')
            if meta then
                option('MeterCatBg' .. index, 'Shape', shapes.pillBg(meta.w, meta.h, tint(current and 44 or 20), tint(current and 72 or 48)))
                SKIN:Bang('!UpdateMeter', 'MeterCatBg' .. index)
            end
            SKIN:Bang('!UpdateMeter', meter)
        end
        CategoryHint(index)
        return
    end
    local hint
    if meter == 'MeterTitle' then hint = 'Open your games folder'
    elseif meter == 'MeterBtnScan' then
        resetHighlight(); ui.hoveredControl = meter
        option('MeterBtnScan', 'FontColor', '#ColorAccent#')
        option('MeterBtnScanIcon', 'FontColor', '#ColorAccent#')
        option('MeterBtnScanBg', 'Shape', shapes.scanBg(tint(24), tint(90)))
        SKIN:Bang('!UpdateMeter', 'MeterBtnScanBg')
        SKIN:Bang('!UpdateMeter', 'MeterBtnScanIcon')
        SKIN:Bang('!UpdateMeter', 'MeterBtnScan')
        ScanHint(); return
    elseif meter == 'MeterBtnHidden' then
        hint = showingHidden and 'Show visible games' or 'Show hidden games'
    elseif meter == 'MeterBtnStyle' then
        hint = style == 'shelf' and 'Switch to Classic 2x4 layout' or 'Switch to Modern Shelf layout'
    elseif meter == 'MeterSearch' then
        resetHighlight(); ui.hoveredControl = meter
        option('MeterSearchBg', 'Shape', shapes.searchBg(tint(search ~= '' and 110 or 70)))
        SKIN:Bang('!UpdateMeter', 'MeterSearchBg')
        SetHint('Type a game name and press Enter. Right-click to clear.')
        return
    elseif meter == 'MeterClearSearch' then hint = 'Clear search and return to your category'
    elseif meter == 'MeterPagePrev' then
        if pageNumber <= 1 then SetHint('Previous page | Scroll up'); return end
        hint = 'Previous page | Scroll up'
    elseif meter == 'MeterPageNext' then
        if pageNumber >= pageCount then SetHint('Next page | Scroll down'); return end
        hint = 'Next page | Scroll down'
    else return end
    resetHighlight(); ui.hoveredControl = meter
    option(meter, 'FontColor', '#ColorAccent#'); SKIN:Bang('!UpdateMeter', meter)
    SetHint(hint)
end
function LeaveControl(meter)
    if ui.hoveredControl == meter then resetHighlight(); ClearHint()
    elseif meter == 'MeterPagePrev' or meter == 'MeterPageNext' then ClearHint() end
end
function ResetHover() resetHighlight(); ClearHint() end
local function launchEntry(entry)
    if not entry or isHidden(entry.id) then return end
    if entry.favoriteSlot then LaunchFavorite(entry.favoriteSlot)
    elseif entry.game then Launch(entry.index)
    elseif entry.action then
        if entry.available == false then entryHint(entry); return end
        SKIN:Bang(entry.action); SetHint('Opening ' .. entry.title .. '...')
    end
end
function LaunchTile(slot) launchEntry(tiles[tonumber(slot)]) end
function LaunchRail(slot) launchEntry(railItems[tonumber(slot)]) end
local function positionTile(slot, entry, column, y, rowHeight, sx, sy, nowUsed, opts)
    local name = 'GameTile' .. slot
    local isShelf = opts.isShelf
    local hideLabel = opts.hideLabel and true or false
    local iconSz = opts.iconSize or (rowHeight < 72 and 32 or 34)
    local iconR = opts.iconR or (rowHeight < 72 and 6 or 7)
    local hitW = (isShelf and hideLabel) and (iconSz + 8) or 70
    local hitH = opts.hitH or (rowHeight - 2)
    local hitR = opts.hitR or (isShelf and (hideLabel and (iconR + 2) or (iconR + 1)) or 8)
    local x = 24 + column * 72 + sx
    local hitX = x + math.floor((70 - hitW) / 2)
    local ty = y + sy
    local small = rowHeight < 72
    local icon = iconPaths[iconKey(entry)] or ''
    local iconX, iconY, backSize, backR, backX, backY
    if isShelf then
        iconX = x + math.floor((70 - iconSz) / 2)
        iconY = ty + (hideLabel and math.floor((hitH - iconSz) / 2) or 3)
        if icon ~= '' then
            backSize, backR = iconSz + 2, iconR + 1
            backX, backY = iconX - 1, iconY - 1
        else
            backSize, backR = iconSz, iconR
            backX, backY = iconX, iconY
        end
    else
        backSize, backR = small and 36 or 38, small and 7 or 8
        backX, backY = x + (small and 17 or 16), ty + 2
        iconX = backX + math.floor((backSize - iconSz) / 2)
        iconY = backY + math.floor((backSize - iconSz) / 2)
    end
    tiles[slot] = entry
    ui.tileHeights[slot] = hitH
    ui.tileWidths[slot] = hitW
    ui.tileRadii[slot] = hitR
    ui.tileHiddenLabels[slot] = hideLabel
    nowUsed[slot] = true
    option(name .. 'Hit', 'X', hitX); option(name .. 'Hit', 'Y', ty)
    option(name .. 'Hit', 'Shape', shapes.hit(hitH, '0,0,0,1', hitR, nil, hitW))
    option(name .. 'Back', 'X', backX); option(name .. 'Back', 'Y', backY)
    option(name .. 'Back', 'Shape', shapes.back(backSize, backR, (not isShelf) or icon == ''))
    option(name .. 'Mask', 'X', iconX); option(name .. 'Mask', 'Y', iconY)
    option(name .. 'Mask', 'Shape', shapes.mask(iconSz, iconR))
    option(name .. 'Icon', 'X', 0); option(name .. 'Icon', 'Y', 0)
    option(name .. 'Icon', 'W', iconSz); option(name .. 'Icon', 'H', iconSz)
    option(name .. 'Icon', 'ImageName', icon)
    option(name .. 'Icon', 'ImageAlpha', entry.available == false and 100 or 255)
    option(name .. 'Initial', 'X', backX + math.floor(backSize / 2))
    option(name .. 'Initial', 'Y', backY + math.floor(backSize / 2))
    option(name .. 'Initial', 'W', backSize); option(name .. 'Initial', 'H', backSize)
    option(name .. 'Initial', 'Text', (entry.title:match('[A-Za-z0-9][A-Za-z0-9]?') or '?'):upper())
    showGroup(name, true)
    showMeter(name .. 'Mask', icon ~= '')
    showMeter(name .. 'Icon', icon ~= '')
    showMeter(name .. 'Initial', icon == '')
    if hideLabel then
        option(name .. 'Label', 'Y', 88 + sy)
        showMeter(name .. 'Label', false)
    else
        local labelY = isShelf and (iconY + iconSz + (small and 2 or 3)) or (ty + (small and 40 or 42))
        local labelW = isShelf and 70 or 64
        local labelH = small and 16 or (isShelf and 30 or 28)
        local labelFont = (isShelf and 7.5 or 8) * (ui.scale or scale())
        option(name .. 'Label', 'X', x + 35)
        option(name .. 'Label', 'Y', labelY)
        option(name .. 'Label', 'W', labelW)
        option(name .. 'Label', 'H', labelH)
        option(name .. 'Label', 'FontSize', labelFont)
        option(name .. 'Label', 'ClipString', small and 1 or 2)
        option(name .. 'Label', 'FontColor', tileColor(entry))
        option(name .. 'Label', 'Text', display(entry.title))
        showMeter(name .. 'Label', true)
    end
end
local function positionRailItem(slot, entry, x, y, nowUsed)
    local name = 'GameRail' .. slot
    local icon = iconPaths[iconKey(entry)] or ''
    nowUsed[slot] = true
    option(name .. 'Hit', 'X', x); option(name .. 'Hit', 'Y', y)
    option(name .. 'Hit', 'Shape', shapes.railHit('0,0,0,1'))
    option(name .. 'Mask', 'X', x + 3); option(name .. 'Mask', 'Y', y + 3)
    option(name .. 'Mask', 'Shape', shapes.mask(18, 4))
    option(name .. 'Icon', 'X', 0); option(name .. 'Icon', 'Y', 0)
    option(name .. 'Icon', 'W', 18); option(name .. 'Icon', 'H', 18)
    option(name .. 'Icon', 'ImageName', icon)
    option(name .. 'Icon', 'ImageAlpha', entry.available == false and 100 or 255)
    option(name .. 'Initial', 'X', x + 12); option(name .. 'Initial', 'Y', y + 12)
    option(name .. 'Initial', 'Text', (entry.title:match('[A-Za-z0-9][A-Za-z0-9]?') or '?'):upper())
    showGroup(name, true)
    showMeter(name .. 'Mask', icon ~= '')
    showMeter(name .. 'Icon', icon ~= '')
    showMeter(name .. 'Initial', icon == '')
end
local function render()
    resetHighlight(); tiles = {}; ui.tileHeights = {}; ui.tileWidths = {}; ui.tileRadii = {}; ui.tileHiddenLabels = {}; ui.tileCatMeta = {}
    local style = currentStyle()
    local isShelf = (style == 'shelf')
    local s = scale()
    ui.scale = s
    ui.accentRgb = SKIN:GetVariable('ColorAccent','245,190,45'):match('(%d+,%s*%d+,%s*%d+)') or '245,190,45'
    ui.pill = SKIN:GetVariable('ColorPill', '255,245,220,12')
    ui.divider = SKIN:GetVariable('ColorDivider', '255,235,180,24')
    ui.input = SKIN:GetVariable('ColorInputFill', '24,22,19')
    local scaleChanged = (ui.lastRenderScale ~= s) or (ui.lastStyle ~= style)
    ui.lastRenderScale = s
    ui.lastStyle = style
    local maximum = layoutLimit()
    local pinned = {}
    for _, favorite in ipairs(favorites) do pinned[favorite.id] = true end
    local favoriteItems = pinnedEntries()
    local cats = categoriesForView(pinned, style)
    railItems = isShelf and collectRailItems() or {}
    if isShelf and (openCategory == 'Platforms' or openCategory == 'Utilities') then
        openCategory = nil
    end
    if openCategory == nil then
        openCategory = cats[1] and cats[1].key or ''
        for _, group in ipairs(cats) do
            if #group.items > 0 and (group.key == 'Recent' or group.key == 'RPG') then openCategory = group.key; break end
        end
    end
    local active, selected = {}, false
    for _, group in ipairs(cats) do if group.key == openCategory then active = group.items; selected = true end end
    if openCategory == 'Favorites' or openCategory == 'Pinned' then active = favoriteItems; selected = true end
    local filtering = showingHidden or search ~= ''
    if filtering then
        active = {}; selected = true
        local seen, needle = {}, search:lower()
        for _, entry in ipairs(entries) do
            if entry.path and (not not isHidden(entry.id)) == showingHidden and not seen[entry.id or entry.name] and
                (entry.title .. ' ' .. (entry.categoryTitle or '')):lower():find(needle, 1, true) then
                active[#active + 1] = entry; seen[entry.id or entry.name] = true
            end
        end
    end
    if filtering then cats, favoriteItems = {}, {} end
    local categoryKeys = {}
    for _, group in ipairs(cats) do categoryKeys[#categoryKeys + 1] = group.key end
    local plan = layout.plan{
        style = style, favorites = #favoriteItems, categories = #cats, categoryKeys = categoryKeys,
        count = #active, maximum = maximum, page = pageNumber, selected = selected,
        filtering = filtering, railCount = #railItems
    }
    if not filtering and plan.hidePinned and #favoriteItems > 0 then
        local foldKey = isShelf and 'Pinned' or 'Favorites'
        local foldTitle = isShelf and 'Pinned' or 'Favorites'
        if SKIN:GetVariable('GameShowRecent', '0') == '1' then
            for index, group in ipairs(cats) do
                if group.key == 'All' then table.remove(cats, index); break end
            end
            if openCategory == 'All' then
                openCategory = ''; active = {}; selected = false
                local nextKeys = {}
                for _, group in ipairs(cats) do nextKeys[#nextKeys + 1] = group.key end
                plan = layout.plan{
                    style = style, favorites = #favoriteItems, categories = #cats, categoryKeys = nextKeys,
                    count = 0, maximum = maximum, page = 1, selected = false, filtering = false, railCount = #railItems
                }
            end
        end
        if plan.hidePinned then
            table.insert(cats, 1, {key = foldKey, title = foldTitle, items = favoriteItems})
        end
    elseif not filtering and (openCategory == 'Favorites' or openCategory == 'Pinned') then
        openCategory = ''; active = {}; selected = false
        plan = layout.plan{
            style = style, favorites = #favoriteItems, categories = #cats, categoryKeys = categoryKeys,
            count = 0, maximum = maximum, page = 1, selected = false, filtering = false, railCount = #railItems
        }
    end
    pageNumber, pageCount = plan.page, plan.pages
    local sx, sy = cardShift()
    ui.lastMaxLimit, ui.lastScaleVal, ui.lastSx, ui.lastSy = maximum, s, sx, sy
    layoutSignature = style .. ':' .. maximum .. ':' .. s .. ':' .. sx .. ',' .. sy
    visibleCategories = cats

    -- Header controls (visible in both styles)
    local visCount = visibleGameCounts()
    option('MeterCountBadge', 'Text', ui.statusWarn and (visCount .. ' !') or tostring(visCount))
    option('MeterCountBadge', 'FontColor', ui.statusWarn and '#ColorWarn#' or '#ColorMuted#')
    showMeter('MeterCountBadge', isShelf)
    option('MeterBtnHidden', 'Text', showingHidden and '[\\xE890]' or '[\\xED1A]')
    option('MeterBtnHidden', 'FontColor', showingHidden and '#ColorAccent#' or '#ColorSecondary#')
    option('MeterBtnStyle', 'Text', isShelf and '[\\xE80A]' or '[\\xE8FD]')
    if not scanning then
        option('MeterBtnScanBg', 'Shape', shapes.scanBg(ui.pill))
        option('MeterBtnScanIcon', 'FontColor', '#ColorSecondary#')
        option('MeterBtnScan', 'FontColor', '#ColorSecondary#')
        option('MeterBtnScan', 'X', 278 + sx)
        option('MeterBtnScan', 'W', 30)
        option('MeterBtnScan', 'StringAlign', 'LeftCenter')
        option('MeterBtnScan', 'Text', 'SCAN')
        showMeter('MeterBtnScanIcon', true)
    end

    -- Search pill (rounded in both styles)
    option('MeterSearchBg', 'Shape', shapes.searchBg(search ~= '' and tint(88) or nil))
    option('MeterSearch', 'Text', search == '' and (showingHidden and 'Search hidden games...' or 'Search games...') or display(search))
    option('MeterSearch', 'FontColor', search ~= '' and '#ColorPrimary#' or '#ColorMuted#')
    option('MeterSearch', 'W', search ~= '' and 236 or 260)
    showMeter('MeterClearSearch', search ~= '')

    -- Favorites / Pinned header & shelf
    local nowUsed = {}
    local showFavHeader = filtering or not plan.hidePinned
    showMeter('MeterFavoritesTitle', showFavHeader)
    local hiddenPins = #favorites - #favoriteItems
    if filtering then
        option('MeterFavoritesTitle', 'Y', (isShelf and 96 or 88) + sy)
        option('MeterFavoritesTitle', 'W', (isShelf and pageCount > 1) and 160 or 288)
        option('MeterFavoritesTitle', 'Text', showingHidden and ('HIDDEN  ' .. #active) or ('RESULTS  ' .. #active))
        showMeter('MeterFavoritesCount', false)
    elseif isShelf then
        option('MeterFavoritesTitle', 'Y', 96 + sy)
        option('MeterFavoritesTitle', 'W', 200)
        option('MeterFavoritesTitle', 'Text', 'PINNED')
        option('MeterFavoritesCount', 'Y', 96 + sy)
        option('MeterFavoritesCount', 'Text', #favoriteItems .. ' / ' .. limit .. (hiddenPins > 0 and ('  |  ' .. hiddenPins .. ' hidden') or ''))
        showMeter('MeterFavoritesCount', showFavHeader)
    else
        option('MeterFavoritesTitle', 'Y', 88 + sy)
        option('MeterFavoritesTitle', 'W', 288)
        option('MeterFavoritesTitle', 'Text', 'FAVORITES  ' .. #favoriteItems .. ' / ' .. limit .. (hiddenPins > 0 and ('  |  ' .. hiddenPins .. ' hidden') or ''))
        showMeter('MeterFavoritesCount', false)
    end
    showMeter('MeterEmptyFavorites', false)
    if not plan.hidePinned and not filtering then
        if #favoriteItems == 0 then
            option('MeterEmptyFavorites', 'Y', (isShelf and 116 or 110) + sy)
            showMeter('MeterEmptyFavorites', true)
        end
        for slot, entry in ipairs(favoriteItems) do
            if isShelf then
                positionTile(slot, entry, (slot - 1) % 4, plan.pinY + math.floor((slot - 1) / 4) * plan.pinRowH,
                    plan.pinRowH, sx, sy, nowUsed, {
                        isShelf = true, hideLabel = true,
                        iconSize = plan.pinIconSize, iconR = plan.pinIconR, hitH = plan.pinHitH, hitR = plan.pinIconR + 2
                    })
            else
                positionTile(slot, entry, (slot - 1) % 4, 108 + math.floor((slot - 1) / 4) * 72,
                    72, sx, sy, nowUsed, {isShelf = false, iconSize = 34, iconR = 7})
            end
        end
    end

    -- Categories: horizontal tab bar (Shelf) vs 2x4 rounded pill grid (Classic)
    local activeTabPos = nil
    for index = 1, 8 do
        local name = 'MeterCategory' .. index
        local bgName = 'MeterCatBg' .. index
        local group = cats[index]
        if group then
            showMeter(name, true)
            if isShelf then
                local pos = plan.tabPositions[index]
                showMeter(bgName, false); option(bgName, 'Y', 88 + sy)
                local current = search == '' and group.key == openCategory
                if current then activeTabPos = pos end
                option(name, 'StringAlign', 'CenterCenter')
                option(name, 'Padding', '0,0,0,0')
                option(name, 'FontSize', 7.5 * s)
                option(name, 'X', pos.x + pos.w / 2 + sx)
                option(name, 'Y', pos.y + plan.tabH / 2 + sy)
                option(name, 'W', pos.w)
                option(name, 'H', plan.tabH)
                option(name, 'SolidColor', '0,0,0,1')
                option(name, 'Text', tabLabels[group.key] or group.title)
                option(name, 'FontColor', current and '#ColorAccent#' or '#ColorMuted#')
            else
                local pos = plan.categoryPositions[index]
                local pillW = pos.w or 140
                local pillH = plan.categoryStep - 4
                local current = search == '' and group.key == openCategory
                ui.tileCatMeta[index] = {w = pillW, h = pillH}
                option(bgName, 'X', pos.x + sx)
                option(bgName, 'Y', pos.y + sy)
                option(bgName, 'Shape', shapes.pillBg(pillW, pillH, current and tint(32) or ui.pill, current and tint(56) or nil))
                showMeter(bgName, true)
                option(name, 'StringAlign', 'LeftCenter')
                option(name, 'Padding', '0,0,0,0')
                option(name, 'FontSize', 7.5 * s)
                option(name, 'X', pos.x + 8 + sx)
                option(name, 'Y', pos.y + pillH / 2 + sy)
                option(name, 'W', pillW - 16)
                option(name, 'H', pillH)
                option(name, 'SolidColor', '0,0,0,1')
                option(name, 'Text', (current and '- ' or '+ ') .. group.title .. ' ' .. #group.items)
                option(name, 'FontColor', current and '#ColorAccent#' or '#ColorSecondary#')
            end
        else
            showMeter(name, false); option(name, 'Y', 88 + sy)
            showMeter(bgName, false); option(bgName, 'Y', 88 + sy)
        end
    end

    -- Shelf tab rule, indicator, and active section subheader
    if isShelf and not filtering then
        option('MeterTabRule', 'Y', plan.tabRuleY + sy)
        showMeter('MeterTabRule', true)
        if activeTabPos then
            local indW = math.max(12, activeTabPos.w - 8)
            option('MeterTabIndicator', 'X', activeTabPos.x + 4 + sx)
            option('MeterTabIndicator', 'Y', plan.tabRuleY - 1 + sy)
            option('MeterTabIndicator', 'Shape', shapes.rect(indW, 2, 1, '#ColorAccent#', 0))
            showMeter('MeterTabIndicator', true)
        else
            showMeter('MeterTabIndicator', false); option('MeterTabIndicator', 'Y', 88 + sy)
        end
        if selected and plan.sectionY then
            local secTitle = categoryLabels[openCategory] or openCategory
            option('MeterSectionLabel', 'Y', plan.sectionY + sy)
            option('MeterSectionLabel', 'W', pageCount > 1 and 180 or 288)
            option('MeterSectionLabel', 'Text', secTitle .. '  ' .. #active)
            showMeter('MeterSectionLabel', true)
        else
            showMeter('MeterSectionLabel', false); option('MeterSectionLabel', 'Y', 88 + sy)
        end
    else
        showMeter('MeterTabRule', false); option('MeterTabRule', 'Y', 88 + sy)
        showMeter('MeterTabIndicator', false); option('MeterTabIndicator', 'Y', 88 + sy)
        showMeter('MeterSectionLabel', false); option('MeterSectionLabel', 'Y', 88 + sy)
    end

    -- Active library / search / hidden grid
    showMeter('MeterEmpty', false); option('MeterEmpty', 'Y', 88 + sy)
    if #active == 0 and selected then
        option('MeterEmpty', 'Y', plan.gridY + 10 + sy)
        option('MeterEmpty', 'Text', search ~= '' and 'No matching games. Try another name.' or
            (showingHidden and 'No hidden games.' or
                (openCategory == 'Recent' and 'Launch a game here to add it to Recent.' or
                    (openCategory == 'All' and 'No games discovered yet. Click SCAN.' or 'No unpinned items in this category.'))))
        showMeter('MeterEmpty', true)
    else
        for index = plan.first, plan.last do
            local offset = index - plan.first
            positionTile(limit + 1 + offset, active[index], offset % 4,
                plan.gridY + math.floor(offset / 4) * plan.rowHeight, plan.rowHeight, sx, sy, nowUsed, {
                    isShelf = isShelf, iconSize = plan.iconSize, iconR = plan.iconR
                })
        end
    end
    for slot = 1, maxTiles do
        if not nowUsed[slot] and (ui.lastUsedSlots[slot] ~= false) then
            local name = 'GameTile' .. slot
            if ui.coldTiles then
                groupCache[name] = false
                meterCache[name .. 'Mask'] = false
                meterCache[name .. 'Icon'] = false
                meterCache[name .. 'Initial'] = false
                meterCache[name .. 'Label'] = false
            else
                showGroup(name, false)
                for p = 1, #TILE_PARTS do option(name .. TILE_PARTS[p], 'Y', 88 + sy) end
                option(name .. 'Icon', 'Y', 0)
                option(name .. 'Hit', 'Shape', shapes.hit(70, '0,0,0,1', 8))
            end
        end
    end
    ui.coldTiles = false
    ui.lastUsedSlots = nowUsed
    for slot = 1, maxTiles do if ui.lastUsedSlots[slot] == nil then ui.lastUsedSlots[slot] = false end end

    -- Launcher / utility rail (Shelf mode)
    local nowUsedRail = {}
    if isShelf and plan.showRail and plan.railY then
        for slot, entry in ipairs(railItems) do
            positionRailItem(slot, entry, 24 + (slot - 1) * 28 + sx, plan.railY + sy, nowUsedRail)
        end
    end
    for slot = 1, maxRail do
        if not nowUsedRail[slot] and (ui.lastUsedRail[slot] ~= false) then
            local name = 'GameRail' .. slot
            if ui.coldRail then
                groupCache[name] = false
                meterCache[name .. 'Mask'] = false
                meterCache[name .. 'Icon'] = false
                meterCache[name .. 'Initial'] = false
            else
                showGroup(name, false)
                for p = 1, #RAIL_PARTS do option(name .. RAIL_PARTS[p], 'Y', 88 + sy) end
                option(name .. 'Icon', 'Y', 0)
                option(name .. 'Hit', 'Shape', shapes.railHit('0,0,0,1'))
            end
        end
    end
    ui.coldRail = false
    ui.lastUsedRail = nowUsedRail
    for slot = 1, maxRail do if ui.lastUsedRail[slot] == nil then ui.lastUsedRail[slot] = false end end

    -- Footer divider, subtitle (Classic / search / hidden), pager, and hint line
    SKIN:Bang('!SetVariable', 'GameCardH', plan.height)
    option('MeterFooterDivider', 'Y', plan.footerDividerY + sy)
    showMeter('MeterFooterDivider', true)
    if isShelf then
        showMeter('MeterSubtitle', false)
        option('MeterSubtitle', 'Y', 88 + sy)
    else
        showMeter('MeterSubtitle', true)
        option('MeterSubtitle', 'Y', plan.footerY + sy)
        option('MeterSubtitle', 'W', pageCount > 1 and 158 or 288)
        if showingHidden then
            option('MeterSubtitle', 'Text', #active .. ' hidden')
            option('MeterSubtitle', 'FontColor', '#ColorSecondary#')
        elseif search ~= '' then
            option('MeterSubtitle', 'Text', #active .. (#active == 1 and ' match' or ' matches'))
            option('MeterSubtitle', 'FontColor', '#ColorSecondary#')
        else
            applyStatusSubtitle()
        end
    end
    local hintText, hintWarn = defaultHintText()
    option('MeterHint', 'Y', plan.hintY + sy)
    option('MeterHint', 'H', (isShelf or plan.compact) and 16 or 28)
    option('MeterHint', 'ClipString', isShelf and 1 or 2)
    option('MeterHint', 'FontColor', hintWarn and '#ColorWarn#' or '#ColorMuted#')
    option('MeterHint', 'Text', display(hintText))
    for _, name in ipairs({'MeterPagePrev', 'MeterPageNumber', 'MeterPageNext'}) do
        option(name, 'Y', plan.footerY + sy); showMeter(name, pageCount > 1)
    end
    option('MeterPageNumber', 'Text', pageNumber .. ' / ' .. pageCount)
    option('MeterPagePrev', 'FontColor', pageNumber > 1 and '#ColorSecondary#' or '#ColorMuted#')
    option('MeterPageNext', 'FontColor', pageNumber < pageCount and '#ColorSecondary#' or '#ColorMuted#')
    option('MeterPagePrev', 'MouseActionCursor', pageNumber > 1 and 1 or 0)
    option('MeterPageNext', 'MouseActionCursor', pageNumber < pageCount and 1 or 0)

    ui.scale = nil
    SKIN:Bang('!UpdateMeter', '*'); SKIN:Bang('!Redraw'); DockNotes(plan.height)
end
local ctxMenu
local function contextMenu()
    if not ctxMenu then
        local folder = SKIN:GetVariable('CURRENTPATH') or ''
        ctxMenu = dofile((resourcePath or SKIN:GetVariable('@', folder .. '..\\@Resources\\')) .. 'ContextMenu.lua')
    end
    return ctxMenu
end
local function menuAction(call)
    return '[!CommandMeasure MeasureGameHub "' .. call .. '"]'
end
function SuiteMenu()
    menuSelection = nil
    contextMenu().openSuite(SKIN)
end
function ToggleStyle()
    local nextStyle = currentStyle() == 'shelf' and 'classic' or 'shelf'
    local cm = contextMenu()
    if cm and cm.ensureUserSettings then cm.ensureUserSettings(SKIN) end
    SKIN:Bang('!WriteKeyValue', 'Variables', 'GameHubStyle', nextStyle, '#@#UserSettings.inc')
    SKIN:Bang('!SetVariable', 'GameHubStyle', nextStyle)
    if nextStyle == 'shelf' and (openCategory == 'Platforms' or openCategory == 'Utilities') then
        openCategory = nil
    end
    render()
    SetHint(nextStyle == 'shelf' and 'Modern Shelf layout enabled.' or 'Classic 2x4 layout enabled.')
end
function ToggleHiddenGames()
    showingHidden = not showingHidden
    menuSelection, search = nil, ''
    pageNumber = showingHidden and 1 or pages[openCategory] or 1
    render()
end
local function openEntryMenu(entry)
    if not entry or not entry.pinnable then SuiteMenu(); return end
    menuSelection = entry
    local items = {}
    if isHidden(entry.id) then
        items[#items + 1] = {'Restore game', menuAction('SetGameHidden(false)')}
    else
        local pinned = entry.favoriteSlot
        for _, favorite in ipairs(favorites) do if favorite.id == entry.id then pinned = true; break end end
        items[#items + 1] = {pinned and 'Unpin from favorites' or 'Pin to favorites', menuAction('PinSelectedGame()')}
        if entry.game then
            items[#items + 1] = {'Open installation folder', menuAction('OpenInstallation()')}
            items[#items + 1] = {'Change launch target...', menuAction('ChangeLaunchTarget()')}
            items[#items + 1] = {'Hide game', menuAction('SetGameHidden(true)')}
            for _, category in ipairs(categories) do
                items[#items + 1] = {'Change category to ' .. categoryLabels[category], menuAction("SetGameCategory('" .. category .. "')")}
            end
            items[#items + 1] = {'Reset category', menuAction('SetGameCategory()')}
        end
        local visibleRank, visibleTotal = nil, 0
        for _, favorite in ipairs(favorites) do
            if not isHidden(favorite.id) then
                visibleTotal = visibleTotal + 1
                if favorite.id == entry.id then visibleRank = visibleTotal end
            end
        end
        if visibleRank then
            if visibleRank > 1 then items[#items + 1] = {'Move favorite left', menuAction('MoveFavorite(-1)')} end
            if visibleRank < visibleTotal then items[#items + 1] = {'Move favorite right', menuAction('MoveFavorite(1)')} end
        end
    end
    contextMenu().openCustom(SKIN, items)
end
function OpenTileMenu(slot) openEntryMenu(tiles[tonumber(slot)]) end
function OpenRailMenu(slot) openEntryMenu(railItems[tonumber(slot)]) end
function MoveFavorite(delta)
    if delta ~= -1 and delta ~= 1 or not menuSelection then return end
    local visibleSlots, current = {}, nil
    for index, favorite in ipairs(favorites) do
        if not isHidden(favorite.id) then
            visibleSlots[#visibleSlots + 1] = index
            if favorite.id == menuSelection.id then current = #visibleSlots end
        end
    end
    local target = current and visibleSlots[current + delta]
    if not target then return end
    local source = visibleSlots[current]
    local nextFavorites = {}
    for index, favorite in ipairs(favorites) do nextFavorites[index] = favorite end
    nextFavorites[source], nextFavorites[target] = nextFavorites[target], nextFavorites[source]
    if saveFavorites(nextFavorites) then
        favorites = nextFavorites
        render()
        SetHint(menuSelection.title .. ' moved.')
    end
end
local function saveGamePreference(id, hidden, category)
    local previous = gamePreferences[id]
    gamePreferences[id] = (hidden or category) and {hidden=hidden, category=category} or nil
    if not data.savePreferences(store, gamePreferencesFile, gamePreferences) then
        gamePreferences[id] = previous
        SetHint('Could not save changes. Your previous settings are retained.')
        return
    end
    buildGroups()
    render()
    return true
end
function SetGameHidden(hidden)
    local entry = menuSelection
    if not entry or not entry.game or not games[entry.id] then SetHint('This game is unavailable. Scan to restore its catalog entry.'); return end
    local saved = gamePreferences[entry.id]
    if saveGamePreference(entry.id, hidden, saved and saved.category) then
        SetHint(hidden and 'Game hidden. Click the eye button to show hidden games.' or 'Game restored.')
    end
end
function SetGameCategory(category)
    local entry = menuSelection
    if not entry or not entry.game or not games[entry.id] or (category and not validCategory(category)) then return end
    if saveGamePreference(entry.id, isHidden(entry.id), category) then
        SetHint(category and ('Category set to ' .. categoryLabels[category] .. '.') or 'Catalog category restored.')
    end
end
function PinSelectedGame()
    local entry = menuSelection
    if not entry or isHidden(entry.id) then return end
    if entry.favoriteSlot then RemoveFavorite(entry.favoriteSlot)
    else Toggle(entry.index) end
end
function OpenInstallation()
    local entry = menuSelection
    if not entry or not entry.catalog or not entry.folder or entry.folder == '' then
        SetHint('No installation folder is recorded for this game.')
        return
    end
    if launching or pickingTarget then SetHint('Game action already in progress.'); return end
    launching, pendingLaunch = true, nil
    SKIN:Bang('!SetVariable', 'GameLaunchId', entry.id)
    SKIN:Bang('!SetVariable', 'GameLaunchRevision', libraryRevision)
    SKIN:Bang('!SetVariable', 'GameLaunchMode', '-OpenFolder')
    SKIN:Bang('!UpdateMeasure', 'MeasureLaunch')
    SKIN:Bang('!CommandMeasure', 'MeasureLaunch', 'Run')
    SetHint('Opening installation folder...')
end
function ChangeLaunchTarget()
    local entry = menuSelection
    if not entry or not entry.game then return end
    if not entry.catalog then
        SetHint('Scan your game library first to change launch targets.')
        return
    end
    if scanning or launching or pickingTarget then SetHint('Game action already in progress.'); return end
    pickingTarget = true
    SKIN:Bang('!SetVariable', 'GameTargetId', entry.id)
    SKIN:Bang('!UpdateMeasure', 'MeasurePickTarget')
    SKIN:Bang('!CommandMeasure', 'MeasurePickTarget', 'Run')
    SetHint('Select launch target for ' .. entry.title .. '...')
end
function FinishPickTarget()
    pickingTarget = false
    local measure = SKIN:GetMeasure('MeasurePickTarget')
    local output = measure and measure:GetStringValue() or ''
    if output:find('GAMEHUB:TARGET_SAVED', 1, true) then
        SetHint('Launch target saved. Rescanning...')
        BeginScan()
    elseif output:find('GAMEHUB:CANCELLED', 1, true) then
        SetHint('Launch target unchanged.')
    else
        SetHint(output:match('GAMEHUB:FAILED (.*)') or 'Could not update launch target.')
    end
end
function EditSearch()
    SKIN:Bang('!SetOption', 'MeasureSearch', 'DefaultValue', search)
    SKIN:Bang('!CommandMeasure', 'MeasureSearch', 'ExecuteBatch 1')
end
function Filter()
    if not showingHidden and search == '' and openCategory then pages[openCategory] = pageNumber end
    search = SKIN:GetMeasure('MeasureSearchValue'):GetStringValue():sub(1, 120):gsub('^%s+', ''):gsub('%s+$', '')
    pageNumber = 1; render()
end
function ClearSearch() search = ''; pageNumber = showingHidden and 1 or pages[openCategory] or 1; render() end
local function remember(id)
    recentIds = data.rememberRecent(store, recentFile, recentIds, id)
end
function CategoryHint(index)
    local group = visibleCategories[tonumber(index)]
    if group then SetHint(group.title .. ' | ' .. #group.items .. ' items | Click to ' ..
        (openCategory == group.key and 'collapse' or 'expand')) end
end
function ToggleCategory(index)
    local group = visibleCategories[tonumber(index)]
    if not group then return end
    if search == '' and openCategory then pages[openCategory] = pageNumber end
    search = ''; openCategory = openCategory == group.key and '' or group.key
    pageNumber = pages[openCategory] or 1
    render(); saveView()
end
function ChangePage(delta)
    local nextPage = math.max(1, math.min(pageCount, pageNumber + (tonumber(delta) or 0)))
    if nextPage ~= pageNumber then
        pageNumber = nextPage; render()
        if not showingHidden and search == '' and openCategory then pages[openCategory] = pageNumber; saveView() end
    end
end
function Setup()
    ready = true; pageNumber = pages[openCategory] or pageNumber; render()
    if migration then migration = not saveFavorites(favorites) end
end
function PlaceNotes()
    if not ready then return end
    local sx, sy = cardShift()
    if layoutSignature ~= currentStyle() .. ':' .. layoutLimit() .. ':' .. scale() .. ':' .. sx .. ',' .. sy then
        lastDock = nil
        render()
    else
        DockNotes()
    end
end
function RemoveFavorite(slot)
    slot = tonumber(slot)
    if not favorites[slot] then return end
    local nextFavorites = {}
    for index, favorite in ipairs(favorites) do if index ~= slot then nextFavorites[#nextFavorites + 1] = favorite end end
    if saveFavorites(nextFavorites) then favorites = nextFavorites; render() end
end
function Toggle(index)
    local entry = entries[tonumber(index)]
    if not entry or not entry.pinnable or not entry.path then return end
    for slot, favorite in ipairs(favorites) do if favorite.id == entry.id then RemoveFavorite(slot); return end end
    if #favorites >= limit then SetHint(limit .. ' favorites maximum. Unpin one with right-click.'); return end
    local nextFavorites = {}
    for _, favorite in ipairs(favorites) do nextFavorites[#nextFavorites + 1] = favorite end
    nextFavorites[#nextFavorites + 1] = { id=entry.id, title=entry.title, path=entry.path }
    if saveFavorites(nextFavorites) then favorites = nextFavorites; render() end
end
function Launch(index)
    local entry = entries[tonumber(index)]
    if not entry or not entry.game or isHidden(entry.id) then return end
    if not entry.available then entryHint(entry); return end
    if launching or pickingTarget then SetHint('Launch already in progress.'); return end
    if not entry.catalog then SKIN:Bang(entry.action); remember(entry.id); render(); return end -- Legacy includes.
    launching = true
    pendingLaunch = entry.id
    SKIN:Bang('!SetVariable', 'GameLaunchId', entry.id)
    SKIN:Bang('!SetVariable', 'GameLaunchRevision', libraryRevision)
    SKIN:Bang('!SetVariable', 'GameLaunchMode', '')
    SKIN:Bang('!UpdateMeasure', 'MeasureLaunch'); SKIN:Bang('!CommandMeasure', 'MeasureLaunch', 'Run')
    SetHint('Opening ' .. entry.title .. '...')
end
function LaunchFavorite(slot)
    local favorite = favorites[tonumber(slot)]
    local entry = favorite and games[favorite.id]
    if not entry or not entry.available then HintFavorite(slot); return end
    if entry.game then Launch(entry.index)
    elseif entry.action then SKIN:Bang(entry.action); SetHint('Opening ' .. entry.title .. '...') end
end
function FinishLaunch()
    launching = false
    local measure = SKIN:GetMeasure('MeasureLaunch')
    local output = measure and measure:GetStringValue() or ''
    if output:find('GAMEHUB:STALE', 1, true) then
        entries, games, paths, libraryRevision, menuSelection = {}, {}, {}, 'legacy', nil
        readLibrary(libraryPath)
        readIcons()
        buildGroups()
        readStatus()
        render()
        SetHint('Library updated. Select the game again.')
    elseif output:find('GAMEHUB:FOLDER', 1, true) then
        SetHint('Installation folder opened.')
    elseif not output:find('GAMEHUB:LAUNCHED', 1, true) then
        SetHint(output:match('GAMEHUB:FAILED (.*)') or 'Could not launch game. Scan or check its override.')
    elseif pendingLaunch then
        remember(pendingLaunch)
        if SKIN:GetVariable('GameShowRecent', '0') == '1' and openCategory == 'Recent' then render() end
    end
    pendingLaunch = nil
end
function BeginScan()
    if scanning or pickingTarget then SetHint('Scan already in progress.'); return end
    scanning = true
    local sx = cardShift()
    showMeter('MeterBtnScanIcon', false)
    option('MeterBtnScan', 'X', 284 + sx)
    option('MeterBtnScan', 'W', 56)
    option('MeterBtnScan', 'StringAlign', 'CenterCenter')
    option('MeterBtnScan', 'Text', 'SCAN...')
    option('MeterBtnScan', 'FontColor', '#ColorAccent#')
    option('MeterBtnScanBg', 'Shape', shapes.scanBg(tint(24), tint(80)))
    option('MeterSubtitle', 'Text', 'Scanning installed games...')
    if currentStyle() == 'shelf' then SetHint('Scanning installed games...') end
    SKIN:Bang('!UpdateMeter', '*'); SKIN:Bang('!Redraw'); SKIN:Bang('!CommandMeasure', 'MeasureScan', 'Run')
end
function FinishScan()
    scanning = false
    local measure = SKIN:GetMeasure('MeasureScan')
    local output = measure and measure:GetStringValue() or ''
    if output:find('GAMEHUB:PUBLISHED', 1, true) then SKIN:Bang('!Refresh'); return end
    readStatus()
    local sx = cardShift()
    showMeter('MeterBtnScanIcon', true)
    option('MeterBtnScan', 'X', 278 + sx)
    option('MeterBtnScan', 'W', 30)
    option('MeterBtnScan', 'StringAlign', 'LeftCenter')
    option('MeterBtnScan', 'Text', 'SCAN')
    option('MeterBtnScan', 'FontColor', '#ColorSecondary#')
    option('MeterBtnScanIcon', 'FontColor', '#ColorSecondary#')
    option('MeterBtnScanBg', 'Shape', shapes.scanBg(ui.pill or SKIN:GetVariable('ColorPill', '255,245,220,12')))
    local message = output:match('GAMEHUB:FAILED (.*)') or
        (output:find('GAMEHUB:BUSY', 1, true) and 'Another scan is already running.' or 'Scan interrupted or could not start. Previous library retained.')
    option('MeterSubtitle', 'Text', 'Scan incomplete - library retained')
    SKIN:Bang('!UpdateMeter', '*'); SetHint(message)
end
function Update()
    if ready then
        local x, y = SKIN:GetX(), SKIN:GetY()
        local height = tonumber(SKIN:GetVariable('GameCardH')) or baseHeight
        local s = scale()
        local maximum = layoutLimit()
        local sx, sy = cardShift()
        local style = currentStyle()
        if style ~= ui.lastStyle or maximum ~= ui.lastMaxLimit or s ~= ui.lastScaleVal or sx ~= ui.lastSx or sy ~= ui.lastSy then render()
        elseif not lastDock or lastDock[1] ~= x or lastDock[2] ~= y or lastDock[3] ~= height or lastDock[4] ~= s then DockNotes(height) end
        -- RunCommand can fail to start without invoking FinishAction.
        if scanning or launching or pickingTarget then
            local measure = SKIN:GetMeasure(scanning and 'MeasureScan' or (pickingTarget and 'MeasurePickTarget' or 'MeasureLaunch'))
            if measure and measure:GetValue() >= 100 then
                if scanning then FinishScan()
                elseif pickingTarget then FinishPickTarget()
                else FinishLaunch() end
            end
        end
    end
    return 0
end
