local apps, byId, preferences = {}, {}, {}
local categories = {'Communication','Development','Creative','Utilities','System','Productivity'}
local open, search, selected = '', '', nil
local showingHidden = false
local scale, scanning = 1, false
local tidying, pendingTidy = false, nil
local gridY, rowH, pageSize, favoriteLimit, maxTiles = 102, 72, 8, 8, 16
local page, pageCount, pages = 1, 1, {}
local store, preferenceFile
local slots, slotById, lastUsedSlots = {}, {}, {}
local hoveredSlot, hoveredPart, hoveredControl
local hoverStep = 0
local animPowerOk, animPowerCheckedAt = nil, -100
local cachedAccentRgb, cachedColorSecondary, cachedColorAccent = nil, nil, nil
local lastScanError, lastHeightLimit = '', nil
local optCache, groupCache, meterCache = {}, {}, {}
local coldTiles = true
local function option(meter,key,value)
    value = tostring(value)
    local id = meter .. ':' .. key
    if optCache[id] == value then return end
    optCache[id] = value
    SKIN:Bang('!SetOption',meter,key,value)
end
local function show(group,visible)
    visible = not not visible
    if groupCache[group] == visible then return end
    groupCache[group] = visible
    SKIN:Bang(visible and '!ShowMeterGroup' or '!HideMeterGroup',group)
end
local function showMeter(meter,visible)
    visible = not not visible
    if meterCache[meter] == visible then return end
    meterCache[meter] = visible
    SKIN:Bang(visible and '!ShowMeter' or '!HideMeter',meter)
end
local function num(name, default)
    local raw = SKIN:GetVariable(name, tostring(default))
    return tonumber(raw) or (SKIN.ParseFormula and SKIN:ParseFormula(SKIN:ReplaceVariables(raw))) or default
end
local function cardShift()
    local tight = num('BlurTightFrame', 0) == 1
    return num('CardShiftX', tight and -8 or 0), num('CardShiftY', tight and -16 or 0)
end
local function at(meter,x,y,sx,sy)
    if not sx then sx, sy = cardShift() end
    option(meter,'X',(x+sx)*scale); option(meter,'Y',(y+sy)*scale)
end
local function setTileHit(meterPrefix, rgba)
    option(meterPrefix..'Hit','Shape','Rectangle 0,0,'..(70*scale)..','..(70*scale)..','..(8*scale)..' | Fill Color '..rgba..' | StrokeWidth 0')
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
    return tostring(value or ''):gsub('[\r\n\t]',' '):gsub('#','＃'):gsub('%[','［'):gsub('%]','］')
end
local function validCategory(value)
    for _,category in ipairs(categories) do if value==category then return true end end
    return false
end
local function tint(alpha)
    local rgb = cachedAccentRgb or (SKIN:GetVariable('ColorAccent','245,190,45'):match('(%d+,%s*%d+,%s*%d+)') or '245,190,45')
    return rgb..','..alpha
end
function SetHint(text)
    option('MeterHint','Text',display(text))
    SKIN:Bang('!UpdateMeter','MeterHint'); SKIN:Bang('!Redraw')
end
local function defaultHint()
    if showingHidden then return 'Right-click an app to restore it. Right-click the card for visible apps.' end
    return search~='' and 'Results include favorites | Right-click an app for options' or
        'Right-click an app to pin it or change its category'
end
local function positionTile(slot,app,col,y,sx,sy,colorSecondary,nowUsed)
    local prefix='AppTile'..slot
    local x=25+col*72
    slots[slot]=app
    slotById[app.id]=slot
    nowUsed[slot]=true
    at(prefix..'Hit',x,y,sx,sy); at(prefix..'Icon',x+19,y+4,sx,sy)
    at(prefix..'Label',x+35,y+40,sx,sy); at(prefix..'Profile',x+60,y+2,sx,sy)
    setTileHit(prefix,'0,0,0,1')
    option(prefix..'Icon','ImageName',app.icon or '')
    option(prefix..'Label','Text',app.label)
    option(prefix..'Label','FontColor',colorSecondary)
    show(prefix,true)
    if app.secondary=='' then showMeter(prefix..'Profile',false) end
end
local function favoriteApps()
    local list = {}
    for _,app in ipairs(apps) do
        if app.favorite and not app.hidden then list[#list+1] = app end
    end
    table.sort(list, function(a,b)
        if a.rank ~= b.rank then return (a.rank or math.huge) < (b.rank or math.huge) end
        return a.index < b.index
    end)
    return list
end
local function savePreferences(changes)
    local updated = {}
    for key,value in pairs(preferences) do updated[key] = value end
    for app,value in pairs(changes) do updated[app.key] = value end
    local keys,lines={}, {'# Apps preferences v2: stable shortcut key, favorite, category, hidden, order (tab separated)'}
    for key in pairs(updated) do keys[#keys+1]=key end
    table.sort(keys)
    for _,key in ipairs(keys) do
        local value=updated[key]
        lines[#lines+1]=table.concat({key,value.favorite and '1' or '0',value.category,
            value.hidden and '1' or '0',value.rank or 0},'\t')
    end
    if not store.write(preferenceFile,table.concat(lines,'\n')..'\n') then
        SetHint('Could not save changes. Your previous settings are retained.')
        return false
    end
    preferences = updated
    for app,value in pairs(changes) do
        app.favorite,app.category,app.hidden,app.rank = value.favorite,value.category,value.hidden,value.rank
    end
    return true
end
local function preference(favorite,category,hidden,rank)
    return {favorite=favorite,category=category,hidden=hidden,rank=favorite and rank or nil}
end
local function savePreference(app,favorite,category,hidden)
    return savePreferences({[app]=preference(favorite,category,hidden,app.rank)})
end
local function savePage()
    if showingHidden or search~='' or open=='' then return end
    pages[open]=page
    SKIN:Bang('!WriteKeyValue','Variables','AppsPage'..open,page,SKIN:GetVariable('CURRENTPATH')..'View.inc')
end
function Render(initialHint)
    if hoveredSlot or hoveredControl then ResetHover() end
    local sx, sy = cardShift()
    local colorSecondary = SKIN:GetVariable('ColorSecondary')
    local colorAccent = SKIN:GetVariable('ColorAccent')
    local colorPrimary = SKIN:GetVariable('ColorPrimary','255,255,255,255')
    local colorMuted = SKIN:GetVariable('ColorMuted','255,252,240,165')
    local colorPill = SKIN:GetVariable('ColorPill', '255,245,220,12')
    cachedAccentRgb = (colorAccent or '245,190,45'):match('(%d+,%s*%d+,%s*%d+)') or '245,190,45'
    cachedColorSecondary = colorSecondary
    cachedColorAccent = colorAccent

    slots, slotById = {}, {}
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
    lastHeightLimit = heightLimit
    local favRows = math.max(1, math.ceil(#favorites / 4))
    local catHeight = math.ceil(#categories / 2) * 28 + 4
    local compactFavorites = (not filtering) and (open ~= '') and (gridY + favRows * rowH + 10 + catHeight + rowH + 52 > heightLimit)
    local heading = showingHidden and 'HIDDEN  ' or 'RESULTS  '
    option('MeterFavorites','Text',filtering and (heading..#activeItems) or
        (compactFavorites and 'CATEGORIES  (COLLAPSE GROUP FOR FAVORITES)' or ('FAVORITES  '..#favorites..' / '..favoriteLimit)))
    local hasSearch = search ~= ''
    option('MeterSearch','Text',hasSearch and ('  '..display(search)) or
        (showingHidden and '  Search hidden apps...' or '  Search apps...'))
    option('MeterSearch','FontColor',hasSearch and colorPrimary or colorMuted)
    option('MeterSearch','W',(hasSearch and 264 or 288)*scale)
    showMeter('MeterClearSearch',hasSearch)
    showMeter('MeterEmptyFavorites',false)
    showMeter('MeterEmpty',false)
    local y=gridY
    if not filtering and not compactFavorites then
        for i,app in ipairs(favorites) do
            if i > favoriteLimit then break end
            positionTile(i,app,(i-1)%4,y+math.floor((i-1)/4)*rowH,sx,sy,colorSecondary,nowUsed)
        end
        if #favorites==0 then
            at('MeterEmptyFavorites',24,y+8,sx,sy); option('MeterEmptyFavorites','Text','No favorites yet. Right-click an app below to pin it.')
            showMeter('MeterEmptyFavorites',true)
        end
        y=y+favRows*rowH+10
    end
    for i,category in ipairs(categories) do
        local items=buckets[category]
        local meter='MeterCategory'..i
        at(meter,24+((i-1)%2)*148,y+math.floor((i-1)/2)*28,sx,sy)
        option(meter,'Text',(open==category and '- ' or '+ ')..category..'  '..#items)
        option(meter,'FontColor',open==category and colorAccent or colorSecondary)
        option(meter,'SolidColor',open==category and tint(32) or colorPill)
        showMeter(meter,not filtering)
        if not filtering and open==category then activeItems=items end
    end
    if not filtering then y=y+catHeight end
    local maxRows = math.max(1, math.min(2, math.floor((heightLimit - y - 52) / rowH)))
    pageSize = maxRows * 4
    pageCount=math.max(1,math.ceil(#activeItems/pageSize))
    page=math.max(1,math.min(page,pageCount))
    if #activeItems>0 then
        local first=(page-1)*pageSize+1
        local last=math.min(#activeItems,page*pageSize)
        for j=first,last do
            local offset=j-first
            positionTile(favoriteLimit+1+offset,activeItems[j],offset%4,y+math.floor(offset/4)*rowH,sx,sy,colorSecondary,nowUsed)
        end
        -- Every page in this group reserves the same rows, including its last page.
        y=y+math.ceil(math.min(#activeItems,pageSize)/4)*rowH+8
    elseif filtering or open~='' then
        at('MeterEmpty',24,y+12,sx,sy)
        local message = 'No unpinned apps in this category.'
        if search~='' then message = 'No matching apps. Try another name or clear the search.'
        elseif showingHidden then message = 'No hidden apps.' end
        option('MeterEmpty','Text',message)
        showMeter('MeterEmpty',true); y=y+rowH+8
    end
    for slot=1,maxTiles do
        if not nowUsed[slot] and lastUsedSlots[slot] ~= false then
            local prefix='AppTile'..slot
            if coldTiles then
                -- Tiles.inc initializes every pool slot with Hidden=1.
                groupCache[prefix] = false
                meterCache[prefix..'Profile'] = false
            else
                show(prefix,false)
                -- Hidden meters must not retain the previous page's window bounds.
                at(prefix..'Hit',25,gridY,sx,sy); at(prefix..'Icon',44,gridY+4,sx,sy)
                at(prefix..'Label',60,gridY+40,sx,sy); at(prefix..'Profile',85,gridY+2,sx,sy)
                setTileHit(prefix,'0,0,0,1')
                option(prefix..'Label','FontColor',colorSecondary)
            end
        end
    end
    coldTiles = false
    lastUsedSlots = nowUsed
    for slot=1,maxTiles do if lastUsedSlots[slot] == nil then lastUsedSlots[slot] = false end end
    option('MeterFooter','Y',(y+4+sy)*scale); option('MeterHint','Y',(y+24+sy)*scale)
    for _,meter in ipairs({'MeterPrev','MeterPage','MeterNext'}) do
        option(meter,'Y',(y+4+sy)*scale)
        showMeter(meter,pageCount>1)
    end
    option('MeterPage','Text',page..' / '..pageCount)
    option('MeterPrev','FontColor',page>1 and colorSecondary or colorMuted)
    option('MeterNext','FontColor',page<pageCount and colorSecondary or colorMuted)
    option('MeterPrev','MouseActionCursor',page>1 and 1 or 0)
    option('MeterNext','MouseActionCursor',page<pageCount and 1 or 0)
    option('MeterHint','Text',initialHint and display(initialHint) or defaultHint())
    SKIN:Bang('!SetVariable','AppCardH',y+44)
    SKIN:Bang('!UpdateMeter','*'); SKIN:Bang('!Redraw')
end
function Setup()
    local raw=SKIN:GetVariable('UiScale','1')
    scale=tonumber(raw) or SKIN:ParseFormula(SKIN:ReplaceVariables(raw)) or 1
    lastUsedSlots = {}
    optCache, groupCache, meterCache = {}, {}, {}
    store=dofile(SKIN:GetVariable('@')..'FileStore.lua')
    preferenceFile=SKIN:GetVariable('AppPreferencesFile',SKIN:GetVariable('CURRENTPATH')..'Preferences.txt')
    preferences={}
    for line in (store.recover(preferenceFile) or ''):gmatch('[^\r\n]+') do
        local key,favorite,category,rest = line:match('^([a-f0-9]+)\t([01])\t([^\t]+)(.*)$')
        if key and #key==64 and validCategory(category) then
            local hidden,rank = rest:match('^\t([01])\t(%d+)$')
            rank = tonumber(rank) or 0
            if rest=='' or hidden then
                preferences[key] = {favorite=favorite=='1',category=category,hidden=hidden=='1',rank=rank>0 and rank or nil}
            end
        end
    end
    apps,byId={},{}
    for i=1,tonumber(SKIN:GetVariable('AppCount','0')) do
        local id=string.format('App%02d',i)
        local name=SKIN:GetVariable(id..'Name',id)
        local label=SKIN:GetVariable(id..'Label',id)
        local app={id=id,index=i,key=SKIN:GetVariable(id..'Key',id),name=name,
            label=label,searchKey=(name..' '..label):lower(),path=SKIN:GetVariable(id..'Path',''),
            icon=SKIN:GetVariable(id..'Icon',''),action=SKIN:GetVariable(id..'Action',''),
            secondary=SKIN:GetVariable(id..'SecondaryAction',''),
            secondaryLabel=SKIN:GetVariable(id..'SecondaryLabel',''),
            category=SKIN:GetVariable(id..'Category'),
            favorite=SKIN:GetVariable(id..'Favorite')=='1'}
        local saved=preferences[app.key]
        if saved then
            app.favorite,app.category,app.hidden,app.rank=saved.favorite,saved.category,saved.hidden,saved.rank
        end
        apps[#apps+1]=app; byId[id]=app
    end
    local favorites=favoriteApps()
    for i=favoriteLimit+1,#favorites do favorites[i].favorite=false end
    open=SKIN:GetVariable('AppsOpenCategory','')
    if not validCategory(open) then open='' end
    for _,category in ipairs(categories) do pages[category]=tonumber(SKIN:GetVariable('AppsPage'..category,'1')) or 1 end
    page=pages[open] or 1
    local warnings=tonumber(SKIN:GetVariable('AppScanWarnings','0')) or 0
    local initialHint = nil
    if #apps==0 then initialHint='Add shortcuts to Desktop / Apps, then click REFRESH (or turn on Auto-import shortcuts).'
    elseif warnings>0 then initialHint='Refreshed '..#apps..' apps; '..warnings..' icons use a fallback. All apps can still launch.' end
    Render(initialHint)
    SKIN:Bang('!CommandMeasure','MeasureLayout','Update()',SKIN:GetVariable('ROOTCONFIG','SlateHUD')..'\\System')
end
function Toggle(category)
    if not validCategory(category) then return end
    savePage(); search=''; showingHidden=false
    open=open==category and '' or category
    page=pages[open] or 1
    SKIN:Bang('!WriteKeyValue','Variables','AppsOpenCategory',open,SKIN:GetVariable('CURRENTPATH')..'View.inc')
    Render()
end
function ChangePage(delta)
    local nextPage=math.max(1,math.min(page+delta,pageCount))
    if nextPage==page then return end
    page=nextPage; savePage(); Render()
end
function EditSearch()
    option('MeasureSearch','DefaultValue',display(search))
    SKIN:Bang('!CommandMeasure','MeasureSearch','ExecuteBatch 1')
end
function Filter()
    savePage()
    search=SKIN:GetMeasure('MeasureSearchValue'):GetStringValue():sub(1,120):gsub('^%s+',''):gsub('%s+$',''):lower()
    page=1; Render()
end
function ClearSearch() search=''; page=showingHidden and 1 or pages[open] or 1; Render() end
function ToggleHidden()
    savePage()
    showingHidden = not showingHidden
    selected, search = nil, ''
    page = showingHidden and 1 or pages[open] or 1
    Render()
end
function Refit()
    if lastHeightLimit and maxCardHeight() ~= lastHeightLimit then Render() end
end
local function secondaryTitle(app)
    return (app and app.secondaryLabel and app.secondaryLabel ~= '') and app.secondaryLabel or 'Personal profile'
end
local function controlColor(meter)
    local index=tonumber(meter:match('^MeterCategory(%d+)$'))
    if index and categories[index]==open then return SKIN:GetVariable('ColorAccent') end
    if meter=='MeterSearch' then return search~='' and SKIN:GetVariable('ColorPrimary','255,255,255,255') or SKIN:GetVariable('ColorMuted','255,252,240,165') end
    if meter=='MeterFooter' then return SKIN:GetVariable('ColorMuted') end
    if meter=='MeterPrev' and page<=1 or meter=='MeterNext' and page>=pageCount then return SKIN:GetVariable('ColorMuted') end
    return SKIN:GetVariable('ColorSecondary')
end
local function controlFill(meter)
    local index=tonumber(meter:match('^MeterCategory(%d+)$'))
    if index then
        return categories[index]==open and tint(32) or SKIN:GetVariable('ColorPill', '255,245,220,12')
    end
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
    if hoverStep > 0 then
        hoverStep = 0
        SKIN:Bang('!CommandMeasure', 'MeasureHoverAnim', 'Stop 1')
    end
end
local function clearHighlights()
    stopHoverAnim()
    if hoveredSlot then
        local prefix = 'AppTile'..hoveredSlot
        setTileHit(prefix,'0,0,0,1')
        option(prefix..'Label','FontColor',cachedColorSecondary or SKIN:GetVariable('ColorSecondary'))
        SKIN:Bang('!UpdateMeterGroup',prefix)
        hoveredSlot=nil; hoveredPart=nil
    end
    if hoveredControl then
        option(hoveredControl,'FontColor',controlColor(hoveredControl))
        local fill = controlFill(hoveredControl)
        if fill then option(hoveredControl,'SolidColor',fill) end
        SKIN:Bang('!UpdateMeter',hoveredControl)
        hoveredControl=nil
    end
end
function ResetHover()
    clearHighlights(); SetHint(defaultHint())
end
function AnimStep()
    if not hoveredSlot or hoverStep <= 0 then stopHoverAnim(); return end
    hoverStep = hoverStep + 1
    local prefix = 'AppTile'..hoveredSlot
    local alpha = math.min(20, hoverStep * 4)
    setTileHit(prefix,tint(alpha))
    SKIN:Bang('!UpdateMeter',prefix..'Hit'); SKIN:Bang('!Redraw')
    if alpha >= 20 then hoverStep = 0 end
end
function HoverTile(slot, part)
    slot = tonumber(slot)
    local app = slot and slots[slot] or nil
    part = part or 'tile'
    if not app or (hoveredSlot==slot and hoveredPart==part) then return end
    local hint = part=='secondary'
        and ('Open '..secondaryTitle(app)..' | Secondary shortcut')
        or (app.name..' | '..app.category..(app.favorite and ' | Pinned' or ''))
    if hoveredSlot==slot then
        hoveredPart=part
        SetHint(hint)
        return
    end
    clearHighlights(); hoveredSlot=slot; hoveredPart=part
    local animate = canAnimate()
    if animate then hoverStep = 1 end
    local prefix = 'AppTile'..slot
    setTileHit(prefix,tint(animate and 4 or 20))
    option(prefix..'Label','FontColor',cachedColorAccent or SKIN:GetVariable('ColorAccent'))
    SKIN:Bang('!UpdateMeterGroup',prefix)
    SetHint(hint)
    if animate then
        SKIN:Bang('!CommandMeasure','MeasureHoverAnim','Stop 1')
        SKIN:Bang('!CommandMeasure','MeasureHoverAnim','Execute 1')
    end
end
function HoverSecondaryTile(slot) HoverTile(slot, 'secondary') end
function LeaveTile(slot)
    -- A delayed leave from an older tile must not clear the current hover.
    if hoveredSlot==tonumber(slot) then ResetHover() end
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
        SKIN:Bang('["'..app.path..'"]')
    end
end
function LaunchSecondaryTile(slot)
    local app = slots[tonumber(slot)]
    if app and app.secondary~='' then SKIN:Bang(app.secondary) end
end
function OpenTileMenu(slot)
    local app = slots[tonumber(slot)]
    if app then OpenMenu(app.id) end
end
function HoverControl(meter)
    if hoveredControl==meter then return end
    local index=tonumber(meter:match('^MeterCategory(%d+)$'))
    local category=index and categories[index]
    local autoImport = SKIN:GetVariable('AppsAutoImport', '0') == '1'
    local rescanHint = scanning and 'Refreshing shortcuts and app icons...'
        or (lastScanError ~= '' and ('Last refresh failed: '..lastScanError..' | Click RETRY')
        or (autoImport and 'Import new desktop shortcuts and refresh icons.' or 'Refresh shortcuts and app icons.'))
    local hints={MeterSearch='Type an app name and press Enter. Right-click to clear.',
        MeterClearSearch='Clear search and return to your category.',
        MeterRescan=rescanHint,
        MeterFooter='Open the folder containing your app shortcuts.',
        MeterPrev='Previous page | Scroll up',MeterNext='Next page | Scroll down'}
    local hint=category and (category..' | Unpinned apps; favorites are shown above') or hints[meter]
    if not hint then return end
    clearHighlights(); hoveredControl=meter
    if meter=='MeterRescan' and scanning then
        SetHint(hint)
        return
    end
    option(meter,'FontColor',SKIN:GetVariable('ColorAccent'))
    if category then option(meter,'SolidColor',open==category and tint(44) or tint(20)) end
    SKIN:Bang('!UpdateMeter',meter)
    SetHint(hint)
end
function LeaveControl(meter)
    if hoveredControl==meter then ResetHover() end
end
local ctxMenu
local function contextMenu()
    if not ctxMenu then ctxMenu=dofile(SKIN:GetVariable('@')..'ContextMenu.lua') end
    return ctxMenu
end
local function menuAction(call)
    return '[!CommandMeasure MeasureApps "'..call..'"]'
end
function SuiteMenu()
    selected=nil
    local tidyOn
    if tidying then tidyOn = (pendingTidy == 1) else tidyOn = (SKIN:GetVariable('DesktopTidy', '0') == '1') end
    local importOn = SKIN:GetVariable('AppsAutoImport', '0') == '1'
    contextMenu().openSuite(SKIN,{
        {showingHidden and 'Show visible apps' or 'Show hidden apps',menuAction('ToggleHidden()')},
        {'Tidy desktop: '..(tidyOn and 'On' or 'Off'),menuAction('ToggleDesktopTidy()')},
        {'Auto-import shortcuts: '..(importOn and 'On' or 'Off'),menuAction('ToggleAutoImport()')}
    })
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
        SKIN:Bang('!SetVariableGroup', 'DesktopTidy', value, 'SlateHUD')
        SKIN:Bang('!CommandMeasure', 'MeasureLayout', 'Update()', SKIN:GetVariable('ROOTCONFIG', 'SlateHUD')..'\\System')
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
    local app=byId[id]
    if not app then return end
    selected=app
    local items={}
    if app.hidden then
        items[#items+1]={'Restore app',menuAction('ToggleAppHidden()')}
        items[#items+1]={'-','[]'}
        items[#items+1]={'Show visible apps',menuAction('ToggleHidden()')}
        contextMenu().openCustom(SKIN,items)
        return
    end
    items[#items+1]={app.favorite and 'Unpin from favorites' or 'Pin to favorites',menuAction('ToggleFavorite()')}
    items[#items+1]={'Open shortcut location',menuAction('OpenShortcutLocation()')}
    for _,category in ipairs(categories) do
        items[#items+1]={(app.category==category and '* ' or 'Move to ')..category,menuAction("MoveTo('"..category.."')")}
    end
    if app.secondary~='' then
        items[#items+1]={'Open '..secondaryTitle(app),menuAction('LaunchSecondary()')}
    end
    local favorites = favoriteApps()
    for i,item in ipairs(favorites) do
        if item==app then
            if i>1 then items[#items+1]={'Move favorite left',menuAction('MoveFavorite(-1)')} end
            if i<#favorites then items[#items+1]={'Move favorite right',menuAction('MoveFavorite(1)')} end
        end
    end
    items[#items+1]={'-','[]'}
    items[#items+1]={'Hide app',menuAction('ToggleAppHidden()')}
    items[#items+1]={showingHidden and 'Show visible apps' or 'Show hidden apps',menuAction('ToggleHidden()')}
    contextMenu().openCustom(SKIN,items)
end
function ToggleFavorite()
    local app=selected
    if not app or app.hidden then return end
    if not app.favorite and #favoriteApps()>=favoriteLimit then SetHint('All eight favorite slots are full. Unpin an app first.'); return end
    if savePreference(app,not app.favorite,app.category) then
        Render(); savePage(); SetHint(app.label..(app.favorite and ' pinned to favorites.' or ' unpinned.'))
    end
end
function ToggleAppHidden()
    local app=selected
    if not app then return end
    local hidden = not app.hidden
    local unpin = not hidden and app.favorite and #favoriteApps() >= favoriteLimit
    if savePreference(app,app.favorite and not unpin,app.category,hidden) then
        Render(); savePage()
        if hidden then SetHint(app.label..' hidden. Right-click the card to show hidden apps.')
        elseif unpin then SetHint(app.label..' restored. Favorites are full, so it is unpinned.')
        else SetHint(app.label..' restored.') end
    end
end
function MoveFavorite(delta)
    if delta~=-1 and delta~=1 then return end
    local favorites = favoriteApps()
    local index
    for i,app in ipairs(favorites) do if app==selected then index=i; break end end
    if not index or not favorites[index+delta] then return end
    favorites[index], favorites[index+delta] = favorites[index+delta], favorites[index]
    local changes = {}
    for i,app in ipairs(favorites) do changes[app] = preference(true,app.category,false,i) end
    if savePreferences(changes) then Render(); SetHint(selected.label..' moved.') end
end
function MoveTo(category)
    if not selected or selected.hidden or not validCategory(category) then return end
    if savePreference(selected,selected.favorite,category) then Render(); savePage(); SetHint(selected.label..' moved to '..category..'.') end
end
function OpenShortcutLocation()
    if selected and selected.path~='' and not selected.path:find('[%[%]#"\r\n]') then
        SKIN:Bang('["explorer.exe" /select,"'..selected.path..'"]')
    end
end
function LaunchSecondary(id)
    local app=id and byId[id] or selected
    if app and app.secondary~='' then SKIN:Bang(app.secondary) end
end
function OpenFolder()
    local path=SKIN:GetVariable('AppShortcutFolder','')
    if path=='' then SetHint('Click REFRESH first to scan your Desktop / Apps folder.'); return end
    if not path:find('[%[%]#"\r\n]') then SKIN:Bang('["'..path..'"]') end
end
function Scan()
    if scanning then return end
    scanning=true; lastScanError=''
    option('MeterRescan','Text','SCANNING'); option('MeterRescan','MouseActionCursor',0)
    SetHint('Refreshing shortcuts and app icons...')
    SKIN:Bang('!UpdateMeter','MeterRescan'); SKIN:Bang('!Redraw')
    SKIN:Bang('!CommandMeasure','MeasureScanApps','Run')
end
function FinishScan()
    scanning=false
    option('MeterRescan','MouseActionCursor',1)
    local output=SKIN:GetMeasure('MeasureScanApps'):GetStringValue() or ''
    if output:find('APPS:PUBLISHED',1,true) then SKIN:Bang('!Refresh'); return end
    local detail = output:gsub('^APPS:FAILED%s*',''):gsub('[%s]+',' '):gsub('^%s+',''):gsub('%s+$','')
    if #detail > 70 then detail = detail:sub(1,67)..'...' end
    lastScanError = detail
    option('MeterRescan','Text','RETRY')
    SetHint(detail ~= '' and ('Refresh failed: '..detail..' (click RETRY)') or 'Refresh failed. Existing apps are retained. Click RETRY.')
    SKIN:Bang('!UpdateMeter','MeterRescan'); SKIN:Bang('!Redraw')
end
function Update() return 0 end
