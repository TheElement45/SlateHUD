-- Persistent identities, removable offline favorites, scan feedback, and Notes docking.
local entries, games, paths, favorites = {}, {}, {}, {}
local ready, lastDock, scanning, launching, pickingTarget = false, nil, false, false, false
local favoriteFile, statusFile, notesConfig, baseHeight, migration
local status, limit, maxTiles = {}, 8, 20
local groups, pages, pageNumber, pageCount = {}, {}, 1, 1
local openCategory, tiles, hovered, visibleCategories = nil, {}, nil, {}
local hoverStep, hoveredControl = 0, nil
local tileHeights = {}
local lastUsedSlots, lastRenderScale, lastMaxLimit, lastScaleVal, lastSx, lastSy = {}, nil, nil, nil, nil, nil
local animPowerOk, animPowerCheckedAt = nil, -100
local TILE_PARTS = {'Hit', 'Back', 'Icon', 'Initial', 'Label'}
local cachedRenderScale, cachedAccentRgb, cachedColorPill = nil, nil, nil
local statusSummary, statusWarn = 'Game library', false
local layout, viewFile, layoutSignature
local search, recentIds, recentFile, store, data = '', {}, nil, nil, nil
local pendingLaunch
local iconPaths = {}
local libraryRevision, libraryPath, iconPath = 'legacy', nil, nil
local sourceEntries = {}
local gamePreferences, gamePreferencesFile, menuSelection = {}, nil, nil
local showingHidden = false
local categories = {'RPG', 'Action', 'Strategy', 'Other'}
local categoryLabels = {Platforms='Platforms', RPG='RPG & Adventure', Action='Action & Shooters',
    Strategy='Strategy & Simulation', Other='Other Games', Utilities='Utilities'}

local function isHidden(id)
    return gamePreferences[id] and gamePreferences[id].hidden
end
local function validCategory(category)
    for _, value in ipairs(categories) do if value == category then return true end end
    return false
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
local coldTiles = true
local function option(meter, key, value)
    local s = cachedRenderScale or scale()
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

function SetHint(text)
    option('MeterHint', 'Text', display(text))
    SKIN:Bang('!UpdateMeter', 'MeterHint'); SKIN:Bang('!Redraw')
end
local function defaultHintText()
    if showingHidden then return 'Right-click a game to restore it.' end
    return 'Right-click a tile for options (' .. #favorites .. '/' .. limit .. ' pinned)'
end
function ClearHint()
    SetHint(defaultHintText())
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
    statusSummary = display(summary)
    statusWarn = not not (status.State and status.State ~= 'Success' and not summary:match('^%d+ games?$'))
end
local function applyStatusSubtitle()
    option('MeterSubtitle', 'Text', statusSummary)
    option('MeterSubtitle', 'FontColor', statusWarn and '#ColorWarn#' or '#ColorSecondary#')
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
    local folder = SKIN:GetVariable('CURRENTPATH')
    local resourceDir = SKIN:GetVariable('@', folder .. '..\\@Resources\\')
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
    layout = dofile(SKIN:GetVariable('@', folder .. '..\\@Resources\\') .. 'GameHubLayout.lua')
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
    local s = cachedRenderScale or scale()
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
local function categoriesForView(pinned)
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
    local ordered={}
    for _,key in ipairs({'RPG','Action','Strategy','Other','Platforms','Utilities'}) do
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
    local base = cachedAccentRgb or (SKIN:GetVariable('ColorAccent','245,190,45'):match('(%d+,%s*%d+,%s*%d+)') or '245,190,45')
    return base .. ',' .. alpha
end
local function hitShape(h, fill)
    local s = cachedRenderScale or scale()
    return ('Rectangle 0,0,%.2f,%.2f,%.2f | Fill Color %s | StrokeWidth 0'):format(70 * s, h * s, 8 * s, fill)
end
local function backShape(size, radius)
    local s = cachedRenderScale or scale()
    return ('Rectangle 0,0,%.2f,%.2f,%.2f | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#'):format(size * s, size * s, radius * s)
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
    if hoverStep > 0 then
        hoverStep = 0
        SKIN:Bang('!CommandMeasure', 'MeasureHoverAnim', 'Stop 1')
    end
end
local function controlRestState(meter)
    if meter == 'MeterTitle' then return '#ColorPrimary#' end
    local index = tonumber(meter:match('^MeterCategory(%d+)$'))
    if index then
        local group = visibleCategories[index]
        local current = search == '' and group and group.key == openCategory
        return current and '#ColorAccent#' or '#ColorSecondary#',
            current and tint(32) or SKIN:GetVariable('ColorPill', '255,245,220,12')
    end
    if meter == 'MeterPagePrev' then return pageNumber > 1 and '#ColorSecondary#' or '#ColorMuted#' end
    if meter == 'MeterPageNext' then return pageNumber < pageCount and '#ColorSecondary#' or '#ColorMuted#' end
    return '#ColorSecondary#'
end
local function resetHighlight()
    stopHoverAnim()
    if hovered then
        local name='GameTile' .. hovered
        option(name .. 'Hit','Shape',hitShape(tileHeights[hovered] or 70,'0,0,0,1'))
        if tiles[hovered] then option(name .. 'Label','FontColor',tileColor(tiles[hovered])) end
        SKIN:Bang('!UpdateMeterGroup',name); hovered=nil
    end
    if hoveredControl then
        local fontColor, solidColor = controlRestState(hoveredControl)
        option(hoveredControl, 'FontColor', fontColor)
        if solidColor then option(hoveredControl, 'SolidColor', solidColor) end
        SKIN:Bang('!UpdateMeter', hoveredControl); hoveredControl = nil
    end
end
function AnimStep()
    if not hovered or not tiles[hovered] or hoverStep <= 0 then stopHoverAnim(); return end
    hoverStep = hoverStep + 1
    local name = 'GameTile' .. hovered .. 'Hit'
    local alpha = math.min(20, hoverStep * 4)
    option(name,'Shape',hitShape(tileHeights[hovered] or 70,tint(alpha)))
    SKIN:Bang('!UpdateMeter',name); SKIN:Bang('!Redraw')
    if alpha >= 20 then hoverStep = 0 end
end
function HoverTile(slot)
    slot=tonumber(slot)
    local entry=tiles[slot]
    if not entry or hovered==slot then return end
    resetHighlight(); hovered=slot
    local animate = canAnimate()
    if animate then hoverStep = 1 end
    option('GameTile' .. slot .. 'Hit','Shape',hitShape(tileHeights[slot] or 70,tint(animate and 4 or 20)))
    option('GameTile' .. slot .. 'Label','FontColor','#ColorAccent#')
    SKIN:Bang('!UpdateMeterGroup','GameTile' .. slot); entryHint(entry)
    if animate then
        SKIN:Bang('!CommandMeasure','MeasureHoverAnim','Stop 1')
        SKIN:Bang('!CommandMeasure','MeasureHoverAnim','Execute 1')
    end
end
function LeaveTile(slot)
    if hovered==tonumber(slot) then resetHighlight(); ClearHint() end
end
function HoverControl(meter)
    if hoveredControl == meter then return end
    local hint
    local index = tonumber(meter:match('^MeterCategory(%d+)$'))
    if index then
        local group = visibleCategories[index]
        if not group then return end
        resetHighlight(); hoveredControl = meter
        local current = search == '' and group.key == openCategory
        option(meter, 'FontColor', '#ColorAccent#')
        option(meter, 'SolidColor', tint(current and 44 or 20))
        SKIN:Bang('!UpdateMeter', meter)
        CategoryHint(index)
        return
    end
    if meter == 'MeterTitle' then hint = 'Open your games folder'
    elseif meter == 'MeterBtnScan' then
        resetHighlight(); hoveredControl = meter
        option(meter, 'FontColor', '#ColorAccent#'); SKIN:Bang('!UpdateMeter', meter)
        ScanHint(); return
    elseif meter == 'MeterSearch' then hint = 'Type a game name and press Enter. Right-click to clear.'
    elseif meter == 'MeterClearSearch' then hint = 'Clear search and return to your category'
    elseif meter == 'MeterPagePrev' then
        if pageNumber <= 1 then SetHint('Previous page | Scroll up'); return end
        hint = 'Previous page | Scroll up'
    elseif meter == 'MeterPageNext' then
        if pageNumber >= pageCount then SetHint('Next page | Scroll down'); return end
        hint = 'Next page | Scroll down'
    else return end
    resetHighlight(); hoveredControl = meter
    option(meter, 'FontColor', '#ColorAccent#'); SKIN:Bang('!UpdateMeter', meter)
    SetHint(hint)
end
function LeaveControl(meter)
    if hoveredControl == meter then resetHighlight(); ClearHint()
    elseif meter == 'MeterPagePrev' or meter == 'MeterPageNext' then ClearHint() end
end
function ResetHover() resetHighlight(); ClearHint() end
function LaunchTile(slot)
    local entry=tiles[tonumber(slot)]
    if not entry or isHidden(entry.id) then return end
    if entry.favoriteSlot then LaunchFavorite(entry.favoriteSlot)
    elseif entry.game then Launch(entry.index)
    elseif entry.action then SKIN:Bang(entry.action); SetHint('Opening ' .. entry.title .. '...') end
end
local function positionTile(slot,entry,column,y,rowHeight,sx,sy,nowUsed)
    local name='GameTile' .. slot
    local x=24+column*72+sx
    local ty=y+sy
    local small=rowHeight<72
    tiles[slot]=entry
    tileHeights[slot]=rowHeight-2
    nowUsed[slot]=true
    option(name .. 'Hit','X',x); option(name .. 'Hit','Y',ty)
    option(name .. 'Hit','Shape',hitShape(rowHeight-2,'0,0,0,1'))
    option(name .. 'Back','X',x+(small and 17 or 16)); option(name .. 'Back','Y',ty+2)
    option(name .. 'Back','Shape',backShape(small and 36 or 38,small and 7 or 8))
    option(name .. 'Icon','X',x+19); option(name .. 'Icon','Y',ty+(small and 4 or 5))
    option(name .. 'Initial','X',x+35); option(name .. 'Initial','Y',ty+(small and 20 or 21))
    option(name .. 'Label','X',x+35); option(name .. 'Label','Y',ty+(small and 40 or 42))
    option(name .. 'Label','W',64); option(name .. 'Label','H',small and 16 or 28)
    option(name .. 'Label','ClipString',small and 1 or 2)
    option(name .. 'Label','FontColor',tileColor(entry)); option(name .. 'Label','Text',display(entry.title))
    option(name .. 'Initial','Text',(entry.title:match('[A-Za-z0-9][A-Za-z0-9]?') or '?'):upper())
    local icon=iconPaths[iconKey(entry)] or ''
    option(name .. 'Icon','ImageName',icon); option(name .. 'Icon','ImageAlpha',entry.available==false and 100 or 255)
    showGroup(name, true)
    showMeter(name .. 'Icon', icon ~= '')
    showMeter(name .. 'Initial', icon == '')
end
local function render()
    resetHighlight(); tiles={}; tileHeights={}
    local s = scale()
    cachedRenderScale = s
    cachedAccentRgb = SKIN:GetVariable('ColorAccent','245,190,45'):match('(%d+,%s*%d+,%s*%d+)') or '245,190,45'
    cachedColorPill = SKIN:GetVariable('ColorPill', '255,245,220,12')
    local scaleChanged = lastRenderScale ~= s
    lastRenderScale = s
    local maximum=layoutLimit()
    local pinned={}
    for _,favorite in ipairs(favorites) do pinned[favorite.id]=true end
    local favoriteItems=pinnedEntries()
    local categories=categoriesForView(pinned)
    if openCategory==nil then
        openCategory=categories[1] and categories[1].key or ''
        for _,group in ipairs(categories) do
            if #group.items>0 and (group.key=='Recent' or group.key=='RPG') then openCategory=group.key; break end
        end
    end
    local active,selected={},false
    for _,group in ipairs(categories) do if group.key==openCategory then active=group.items; selected=true end end
    if openCategory=='Favorites' then active=favoriteItems; selected=true end
    local filtering = showingHidden or search~=''
    if filtering then
        active={}; selected=true
        local seen, needle = {}, search:lower()
        for _,entry in ipairs(entries) do
            if entry.path and (not not isHidden(entry.id)) == showingHidden and not seen[entry.id or entry.name] and
                (entry.title .. ' ' .. (entry.categoryTitle or '')):lower():find(needle,1,true) then
                active[#active+1]=entry; seen[entry.id or entry.name]=true
            end
        end
    end
    if filtering then categories, favoriteItems = {}, {} end
    local categoryKeys={}
    for _,group in ipairs(categories) do categoryKeys[#categoryKeys+1]=group.key end
    local plan=layout.plan{favorites=#favoriteItems,categories=#categories,categoryKeys=categoryKeys,count=#active,
        maximum=maximum,page=pageNumber,selected=selected,filtering=filtering}
    if not filtering and plan.compact and #favoriteItems>0 then
        if SKIN:GetVariable('GameShowRecent','0')=='1' then
            for index, group in ipairs(categories) do
                if group.key=='All' then table.remove(categories, index); break end
            end
            if openCategory=='All' then
                openCategory=''; active={}; selected=false
                local nextKeys={}
                for _,group in ipairs(categories) do nextKeys[#nextKeys+1]=group.key end
                plan=layout.plan{favorites=#favoriteItems,categories=#categories,categoryKeys=nextKeys,count=0,
                    maximum=maximum,page=1,selected=false,filtering=false}
            end
        end
        table.insert(categories,1,{key='Favorites',title='Favorites',items=favoriteItems})
    elseif not filtering and openCategory=='Favorites' then
        openCategory=''; active={}; selected=false
        plan=layout.plan{favorites=#favoriteItems,categories=#categories,categoryKeys=categoryKeys,count=0,
            maximum=maximum,page=1,selected=false,filtering=false}
    end
    pageNumber,pageCount=plan.page,plan.pages
    local sx, sy = cardShift()
    lastMaxLimit, lastScaleVal, lastSx, lastSy = maximum, s, sx, sy
    layoutSignature=maximum .. ':' .. s .. ':' .. sx .. ',' .. sy; visibleCategories=categories
    local nowUsed = {}
    showMeter('MeterFavoritesTitle',not (not filtering and plan.compact))
    local hiddenPins = #favorites - #favoriteItems
    option('MeterFavoritesTitle','Text',showingHidden and ('HIDDEN  ' .. #active) or
        (search~='' and ('RESULTS  ' .. #active) or
            ('FAVORITES  ' .. #favoriteItems .. ' / ' .. limit .. (hiddenPins > 0 and '  |  ' .. hiddenPins .. ' hidden' or ''))))
    showMeter('MeterEmptyFavorites',false)
    if not plan.compact and not filtering then
        if #favoriteItems==0 then showMeter('MeterEmptyFavorites',true) end
        for slot,entry in ipairs(favoriteItems) do
            positionTile(slot,entry,(slot-1)%4,108+math.floor((slot-1)/4)*72,72,sx,sy,nowUsed)
        end
    end
    for index=1,8 do
        local name='MeterCategory' .. index
        local group=categories[index]
        showMeter(name,group ~= nil)
        if group then
            local pos = plan.categoryPositions[index]
            option(name,'X',pos.x+sx)
            option(name,'Y',pos.y+sy)
            -- Padding contributes to the meter bounds; retain the full pill width (140px or 288px).
            option(name,'W',(pos.w or 140)-10)
            option(name,'H',plan.categoryStep-12)
            if scaleChanged then
                option(name,'Padding','5,4,5,4')
                option(name,'FontSize',7.5*s)
            end
            local current=search=='' and group.key==openCategory
            option(name,'Text',(current and '- ' or '+ ') .. group.title .. ' ' .. #group.items)
            option(name,'FontColor',current and '#ColorAccent#' or '#ColorSecondary#')
            option(name,'SolidColor',current and tint(32) or cachedColorPill)
        else
            option(name,'Y',88+sy)
        end
    end
    showMeter('MeterEmpty',false); option('MeterEmpty','Y',88+sy)
    if #active==0 and selected then
        option('MeterEmpty','Y',plan.gridY+10+sy)
        option('MeterEmpty','Text',search~='' and 'No matching games. Try another name.' or
            (showingHidden and 'No hidden games.' or
                (openCategory=='Recent' and 'Launch a game here to add it to Recent.' or
                    (openCategory=='All' and 'No games discovered yet. Click SCAN.' or 'No unpinned items in this category.'))))
        showMeter('MeterEmpty',true)
    else
        for index=plan.first,plan.last do
            local offset=index-plan.first
            positionTile(limit+1+offset,active[index],offset%4,plan.gridY+math.floor(offset/4)*plan.rowHeight,plan.rowHeight,sx,sy,nowUsed)
        end
    end
    for slot=1,maxTiles do
        if not nowUsed[slot] and (lastUsedSlots[slot] ~= false) then
            local name='GameTile' .. slot
            if coldTiles then
                -- Tiles.inc initializes every pool slot with Hidden=1 and Y=88.
                groupCache[name] = false
                meterCache[name .. 'Icon'] = false
                meterCache[name .. 'Initial'] = false
            else
                showGroup(name, false)
                for p=1,#TILE_PARTS do option(name .. TILE_PARTS[p],'Y',88+sy) end
                option(name .. 'Hit','Shape',hitShape(70,'0,0,0,1'))
            end
        end
    end
    coldTiles = false
    lastUsedSlots = nowUsed
    for slot=1,maxTiles do if lastUsedSlots[slot] == nil then lastUsedSlots[slot] = false end end
    SKIN:Bang('!SetVariable','GameCardH',plan.height)
    option('MeterSubtitle','Y',plan.footerY+sy); option('MeterSubtitle','W',pageCount>1 and 158 or 288)
    option('MeterHint','Y',plan.hintY+sy); option('MeterHint','H',plan.compact and 16 or 28)
    option('MeterHint','Text',display(defaultHintText()))
    for _,name in ipairs({'MeterPagePrev','MeterPageNumber','MeterPageNext'}) do
        option(name,'Y',plan.footerY+sy); showMeter(name,pageCount>1)
    end
    option('MeterPageNumber','Text',pageNumber .. ' / ' .. pageCount)
    option('MeterPagePrev','FontColor',pageNumber>1 and '#ColorSecondary#' or '#ColorMuted#')
    option('MeterPageNext','FontColor',pageNumber<pageCount and '#ColorSecondary#' or '#ColorMuted#')
    option('MeterPagePrev','MouseActionCursor',pageNumber>1 and 1 or 0)
    option('MeterPageNext','MouseActionCursor',pageNumber<pageCount and 1 or 0)
    if showingHidden then option('MeterSubtitle','Text',#active .. ' hidden')
    elseif search~='' then option('MeterSubtitle','Text',#active .. (#active==1 and ' match' or ' matches'))
    else applyStatusSubtitle() end
    option('MeterSearch','Text',search=='' and '  Search games...' or '  ' .. display(search))
    showMeter('MeterClearSearch',search~='')
    cachedRenderScale = nil
    SKIN:Bang('!UpdateMeter','*'); SKIN:Bang('!Redraw'); DockNotes(plan.height)
end
local ctxMenu
local function contextMenu()
    if not ctxMenu then
        local folder = SKIN:GetVariable('CURRENTPATH') or ''
        ctxMenu = dofile(SKIN:GetVariable('@', folder .. '..\\@Resources\\') .. 'ContextMenu.lua')
    end
    return ctxMenu
end
local function menuAction(call)
    return '[!CommandMeasure MeasureGameHub "' .. call .. '"]'
end
local function hiddenItem()
    return {showingHidden and 'Show visible games' or 'Show hidden games', menuAction('ToggleHiddenGames()')}
end
function SuiteMenu()
    menuSelection = nil
    contextMenu().openSuite(SKIN, {hiddenItem()})
end
function ToggleHiddenGames()
    showingHidden = not showingHidden
    menuSelection, search = nil, ''
    pageNumber = showingHidden and 1 or pages[openCategory] or 1
    render()
end
function OpenTileMenu(slot)
    local entry = tiles[tonumber(slot)]
    if not entry or not entry.pinnable then SuiteMenu(); return end
    menuSelection = entry
    local items = {
        hiddenItem(),
        {'-', '[]'}
    }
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
local function saveGamePreference(id,hidden,category)
    local previous = gamePreferences[id]
    gamePreferences[id] = (hidden or category) and {hidden=hidden,category=category} or nil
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
    if saveGamePreference(entry.id,hidden,saved and saved.category) then
        SetHint(hidden and 'Game hidden. Right-click the card to show hidden games.' or 'Game restored.')
    end
end
function SetGameCategory(category)
    local entry = menuSelection
    if not entry or not entry.game or not games[entry.id] or (category and not validCategory(category)) then return end
    if saveGamePreference(entry.id,isHidden(entry.id),category) then
        SetHint(category and ('Category set to '..categoryLabels[category]..'.') or 'Catalog category restored.')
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
    if not entry or not entry.catalog or not entry.folder or entry.folder=='' then
        SetHint('No installation folder is recorded for this game.')
        return
    end
    if launching or pickingTarget then SetHint('Game action already in progress.'); return end
    launching, pendingLaunch = true, nil
    SKIN:Bang('!SetVariable','GameLaunchId',entry.id)
    SKIN:Bang('!SetVariable','GameLaunchRevision',libraryRevision)
    SKIN:Bang('!SetVariable','GameLaunchMode','-OpenFolder')
    SKIN:Bang('!UpdateMeasure','MeasureLaunch')
    SKIN:Bang('!CommandMeasure','MeasureLaunch','Run')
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
    SKIN:Bang('!SetOption','MeasureSearch','DefaultValue',search)
    SKIN:Bang('!CommandMeasure','MeasureSearch','ExecuteBatch 1')
end
function Filter()
    if not showingHidden and search=='' and openCategory then pages[openCategory]=pageNumber end
    search=SKIN:GetMeasure('MeasureSearchValue'):GetStringValue():sub(1,120):gsub('^%s+',''):gsub('%s+$','')
    pageNumber=1; render()
end
function ClearSearch() search=''; pageNumber=showingHidden and 1 or pages[openCategory] or 1; render() end
local function remember(id)
    recentIds = data.rememberRecent(store, recentFile, recentIds, id)
end
function CategoryHint(index)
    local group=visibleCategories[tonumber(index)]
    if group then SetHint(group.title .. ' | ' .. #group.items .. ' items | Click to ' ..
        (openCategory==group.key and 'collapse' or 'expand')) end
end
function ToggleCategory(index)
    local group=visibleCategories[tonumber(index)]
    if not group then return end
    if search=='' and openCategory then pages[openCategory]=pageNumber end
    search=''; openCategory=openCategory==group.key and '' or group.key
    pageNumber=pages[openCategory] or 1
    render(); saveView()
end
function ChangePage(delta)
    local nextPage=math.max(1,math.min(pageCount,pageNumber+(tonumber(delta) or 0)))
    if nextPage~=pageNumber then
        pageNumber=nextPage; render()
        if not showingHidden and search=='' and openCategory then pages[openCategory]=pageNumber; saveView() end
    end
end
function Setup()
    ready = true; pageNumber=pages[openCategory] or pageNumber; render()
    if migration then migration = not saveFavorites(favorites) end
end
function PlaceNotes()
    if not ready then return end
    local sx, sy = cardShift()
    if layoutSignature ~= layoutLimit() .. ':' .. scale() .. ':' .. sx .. ',' .. sy then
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
        if SKIN:GetVariable('GameShowRecent','0')=='1' and openCategory=='Recent' then render() end
    end
    pendingLaunch = nil
end
function BeginScan()
    if scanning or pickingTarget then SetHint('Scan already in progress.'); return end
    scanning = true
    option('MeterBtnScan', 'Text', 'SCANNING...'); option('MeterSubtitle', 'Text', 'Scanning installed games...')
    SKIN:Bang('!UpdateMeter', '*'); SKIN:Bang('!Redraw'); SKIN:Bang('!CommandMeasure', 'MeasureScan', 'Run')
end
function FinishScan()
    scanning = false
    local measure = SKIN:GetMeasure('MeasureScan')
    local output = measure and measure:GetStringValue() or ''
    if output:find('GAMEHUB:PUBLISHED', 1, true) then SKIN:Bang('!Refresh'); return end
    readStatus()
    option('MeterBtnScan', 'Text', 'SCAN')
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
        if maximum ~= lastMaxLimit or s ~= lastScaleVal or sx ~= lastSx or sy ~= lastSy then render()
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
