-- Lua 5.1 controller checks with isolated personal files and a Rainmeter stand-in.
function RunWidgetTests(root,scratch)
    local function check(condition,message) if not condition then error(message,2) end end
    local planner=dofile(root .. '/@Resources/GameHubLayout.lua')
    for _,maximum in ipairs({600,300}) do
        local plan=planner.plan{favorites=4,categories=7,categoryKeys={'Recent','RPG','Action','Strategy','Other','Platforms','Utilities'},count=8,selected=true,maximum=maximum}
        local p=plan.categoryPositions
        local first=plan.compact and 3 or 2
        check(p[first].x==24 and p[first].y>p[1].y,'Genres did not start on a separate row')
        check(p[first+4].x==24 and p[first+4].y>p[first+2].y+plan.categoryStep,'Launcher groups lack a section gap')
        check(plan.gridY>p[#p].y+plan.categoryStep,'Category buttons overlap tiles')
    end
    do
        local plan2=planner.plan{favorites=8,categories=7,categoryKeys={'Recent','RPG','Action','Strategy','Other','Platforms','Utilities'},count=4,selected=true,maximum=540}
        check(not plan2.compact and plan2.categoryY==258,'Two-row favorites did not reserve two rows at maximum=540')
        local compact2=planner.plan{favorites=8,categories=7,categoryKeys={'Recent','RPG','Action','Strategy','Other','Platforms','Utilities'},count=4,selected=true,maximum=300}
        check(compact2.compact,'Two-row favorites did not compact on short maximum=300')
        local paired=planner.plan{favorites=4,categories=8,categoryKeys={'Recent','All','RPG','Action','Strategy','Other','Platforms','Utilities'},count=4,selected=true,maximum=540}
        check(paired.categoryPositions[1].w==140 and paired.categoryPositions[2].w==140 and paired.categoryPositions[2].y==paired.categoryPositions[1].y,
            'Recent and All Games did not pair on row 1')
        local loneAll=planner.plan{favorites=4,categories=7,categoryKeys={'All','RPG','Action','Strategy','Other','Platforms','Utilities'},count=4,selected=true,maximum=540}
        check(loneAll.categoryPositions[1].w==288 and loneAll.categoryPositions[2].y>loneAll.categoryPositions[1].y,
            'Lone All Games pill did not span full width')
        local compactFold=planner.plan{favorites=8,categories=8,categoryKeys={'Recent','All','RPG','Action','Strategy','Other','Platforms','Utilities'},count=4,selected=true,maximum=280}
        check(compactFold.compact and #compactFold.categoryPositions==8 and compactFold.height<=280,
            'Compact planner did not fold All Games to stay within 8 slots and 280px cap')
        local focused=planner.plan{favorites=8,categories=8,categoryKeys={'Recent','All','RPG','Action','Strategy','Other','Platforms','Utilities'},count=8,selected=true,maximum=540,filtering=true}
        check(not focused.compact and focused.gridY==108 and #focused.categoryPositions==0,
            'Focused search plan did not reclaim shelf and category pills')
    end
    local function contents(path)
        local file=assert(io.open(path,'r')); local text=file:read('*a'); file:close(); return text
    end
    local function write(path,text) local file=assert(io.open(path,'w')); file:write(text); file:close() end
    local function library(count,catalog,changed,available,revision)
        local lines={'[Variables]','GameCardH=500','[MeterCatRPG]','Y=74','Text=RPG & ADVENTURE'}
        if revision then table.insert(lines,3,'GameLibraryRevision=' .. revision) end
        for i=1,count do
            local title=i==1 and 'The Witcher 3: Wild Hunt - Complete Edition' or 'Game ' .. i
            local path='D:\\Games\\Game ' .. i .. '\\game.exe'
            lines[#lines+1]='[MeterRPG' .. i .. ']\nY=' .. (74+i*18) .. '\nText=[\\x25B8] ' .. title
            if catalog then
                lines[#lines+1]='GameId=steam:' .. (100+i) .. '\nGamePath=' .. (changed and path:gsub('game.exe','new.exe') or path)
                lines[#lines+1]='GameAvailable=' .. (available==false and '0' or '1') .. '\nGameConfidence=platform\n; GameAlias=' .. path .. '\nLeftMouseUpAction='
            else lines[#lines+1]='LeftMouseUpAction=["' .. path .. '"]' end
        end
        lines[#lines+1]='[MeterCatUtilities]\nY=220\nText=UTILITIES\n[MeterUtilities1]\nY=240\nText=[\\x25B8] Discord\nLeftMouseUpAction=["#pathDiscord#"]'
        write(scratch .. '/GameList.inc',table.concat(lines,'\n'))
    end
    local variables={CURRENTPATH=scratch .. '/',ROOTCONFIG='SlateHUD',['@']=root .. '/@Resources/',
        GameCardH='500',GameCardW='320',StatCardW='222',NotesGap='24',GameMaxCardH='540',GameHubStyle='classic'}
    local options,hidden,calls,moves,measures={},{},{},{},{}
    SKIN={x=1504,y=21}
    function SKIN:GetVariable(name,default) return variables[name] or default end
    function SKIN:GetMeter(name) return {} end
    function SKIN:GetX() return self.x end
    function SKIN:GetY() return self.y end
    function SKIN:GetMeasure(name)
        local result=measures[name] or {value=-1,text=''}
        return {GetValue=function() return result.value end,GetStringValue=function() return result.text end}
    end
    function SKIN:Bang(command,a,b,c,d)
        calls[#calls+1]={command,a,b,c,d}
        if command=='!SetOption' then options[a]=options[a] or {}; options[a][b]=c
        elseif command=='!SetVariable' then variables[a]=tostring(b)
        elseif command=='!Move' then moves[#moves+1]={a,b,c}
        elseif command=='!HideMeter' or command=='!ShowMeter' then hidden[a]=command=='!HideMeter'
        elseif command=='!HideMeterGroup' or command=='!ShowMeterGroup' then
            local parts = a:match('^GameRail') and {'Hit','Mask','Icon','Initial'} or {'Hit','Back','Mask','Icon','Initial','Label'}
            for _,part in ipairs(parts) do hidden[a .. part]=command=='!HideMeterGroup' end
        end
    end
    local function commands(measure)
        local count=0
        for _,call in ipairs(calls) do if call[1]=='!CommandMeasure' and call[2]==measure and call[3]=='Run' then count=count+1 end end
        return count
    end
    local function reload() dofile(root .. '/@Resources/GameHub.lua'); Initialize(); Setup() end
    local function category(name)
        for i=1,8 do
            local meter='MeterCategory' .. i
            if not hidden[meter] and options[meter].Text:find(name,1,true) then return i end
        end
        error('Missing category: ' .. name)
    end
    local function visible(title)
        for slot=1,20 do
            local name='GameTile' .. slot
            if hidden[name .. 'Hit']==false and options[name .. 'Label'].Text==title then return slot end
        end
    end
    library(12)
    dofile(root .. '/@Resources/GameHub.lua'); Initialize(); DockNotes()
    check(#moves==0,'Docking ran before setup'); Setup()
    check(hidden.MeterRPG1 and hidden.MeterUtilities1,'Old list hit targets remain visible')
    check(visible('The Witcher 3: Wild Hunt - Complete Edition')==9,'Default category did not show game tiles')
    check(hidden.GameTile9Initial==false and hidden.GameTile9Icon,'Missing icon has no fallback')
    check(tonumber(options.GameTile12Hit.X)==240,'Tiles do not use four columns')
    check(options.GameTile9Label.W=='64' and options.GameTile9Label.H=='28' and options.GameTile9Label.ClipString=='2',
        'Normal tile labels did not use 2-line 64px bounds')
    check(options.GameTile9Hit.Shape:find('Rectangle 0,0,70.00,70.00,8.00 | Fill Color 0,0,0,1',1,true) and
        options.GameTile9Back.Shape:find('38.00,38.00,8.00',1,true),
        'Rounded tile hit or icon backdrop shapes missing')
    check(options.MeterCategory1.W=='272' and options.MeterCategory1.Text=='+ All Games 12',
        'Lone All Games pill should span full width')
    check(tonumber(variables.GameCardH)<=540,'Expanded grid exceeded height cap')
    check(moves[#moves][1]==1602 and moves[#moves][2]==SKIN.y+tonumber(variables.GameCardH)+24,'Notes dock incorrect')
    local height,count=variables.GameCardH,#moves
    HoverTile(9); HoverTile(10); LeaveTile(9)
    check(options.GameTile10Label.FontColor=='#ColorAccent#','Stale tile leave cleared newer hover')
    for i=1,100 do HoverTile(9+i%8) end
    check(variables.GameCardH==height and #moves==count,'Hover rebuilt the layout')
    ResetHover(); HoverTile(9)
    check(options.MeterHint.Text=='The Witcher 3: Wild Hunt - Complete Edition','Full title lost on hover')
    ChangePage(1)
    check(options.MeterPageNumber.Text=='2 / 2' and visible('Game 9')==9,'Second page unreachable')
    check(tonumber(options.GameTile13Hit.Y)==88 and hidden.GameTile13Hit,'Hidden final-page tile retained hit area')
    check(variables.GameCardH==height,'Final page moved the footer')
    ToggleCategory(category('Utilities'))
    check(visible('Discord')==9 and not visible('Game 9'),'Switching category left stale tiles')
    ToggleCategory(category('RPG & Adventure'))
    check(visible('Game 9')==9,'Category page not remembered')
    reload(); check(visible('Game 9')==9,'Category page did not survive refresh')
    ToggleCategory(category('RPG & Adventure'))
    check(hidden.GameTile9Hit and hidden.MeterPageNext,'Collapsing did not hide grid and pager')
    reload(); check(hidden.GameTile9Hit,'Collapsed view did not persist')
    ToggleCategory(category('RPG & Adventure')); ChangePage(-1)
    OpenTileMenu(9); PinSelectedGame()
    check(visible('The Witcher 3: Wild Hunt - Complete Edition')==1,'Pinned game not shown in shelf')
    check(options.GameTile9Label.Text=='Game 2','Pinned game duplicated in its category')
    Toggle(3); Toggle(4); Toggle(5); Toggle(6); Toggle(7); Toggle(8); Toggle(9); Toggle(10)
    check(options.MeterHint.Text:find('8 favorites maximum',1,true),'Favorite limit not enforced')
    check(hidden.GameTile8Hit==false,'Eighth favorite missing')
    check(tonumber(options.GameTile5Hit.X)==24 and tonumber(options.GameTile5Hit.Y)==180,'Second row of favorites positioned incorrectly')
    local favoritePath=scratch .. '/Favorites.txt'
    reload(); check(options.MeterHint.Text:find('8/8',1,true),'Pins not saved')
    local initialOrder=contents(favoritePath)
    OpenTileMenu(1)
    check(options.Rainmeter.ContextTitle3=='Change launch target...' and
        options.Rainmeter.ContextTitle10=='Move favorite right' and options.Rainmeter.ContextTitle11=='',
        'First favorite slot menu mismatch')
    MoveFavorite(-1)
    check(options.GameTile1Label.Text=='The Witcher 3: Wild Hunt - Complete Edition' and contents(favoritePath)==initialOrder,
        'Boundary MoveFavorite(-1) on first slot altered visible or saved order')
    OpenTileMenu(8)
    check(options.Rainmeter.ContextTitle10=='Move favorite left' and options.Rainmeter.ContextTitle11=='',
        'Last favorite slot offered Move favorite right')
    MoveFavorite(1)
    check(options.GameTile8Label.Text=='Game 8' and contents(favoritePath)==initialOrder,
        'Boundary MoveFavorite(1) on last slot altered visible or saved order')
    OpenTileMenu(4); MoveFavorite(1)
    check(options.GameTile4Label.Text=='Game 5' and options.GameTile5Label.Text=='Game 4','Cross-row MoveFavorite right failed')
    OpenTileMenu(5); MoveFavorite(-1)
    check(options.GameTile4Label.Text=='Game 4' and options.GameTile5Label.Text=='Game 5','Cross-row MoveFavorite left failed')
    SuiteMenu()
    check(options.Rainmeter.ContextTitle=='Size: Compact' and options.Rainmeter.ContextTitle11=='Blur: Off' and
        options.Rainmeter.ContextTitle12=='',
        'SuiteMenu did not restore shared slots or remove duplicate skin actions cleanly')
    local realOpen=io.open
    io.open=function(p,m) if p==favoritePath .. '.tmp' and m=='wb' then return nil,'denied' end return realOpen(p,m) end
    OpenTileMenu(1); MoveFavorite(1); io.open=realOpen
    check(options.MeterHint.Text:find('Check folder permissions',1,true) and
        options.GameTile1Label.Text=='The Witcher 3: Wild Hunt - Complete Edition' and
        options.GameTile2Label.Text=='Game 2' and contents(favoritePath)==initialOrder,
        'Failed temp-open reorder changed visible/saved order or lost permission hint')
    local realRename=os.rename
    os.rename=function(from,to) if from==favoritePath and to==favoritePath .. '.bak' then return nil,'locked' end return realRename(from,to) end
    OpenTileMenu(1); MoveFavorite(1); os.rename=realRename
    check(options.MeterHint.Text:find('Please try again',1,true) and
        options.GameTile1Label.Text=='The Witcher 3: Wild Hunt - Complete Edition' and
        options.GameTile2Label.Text=='Game 2' and contents(favoritePath)==initialOrder,
        'Failed backup-rename reorder changed visible/saved order or lost retry hint')
    os.rename=function(from,to) if from==favoritePath .. '.tmp' and to==favoritePath then return nil,'blocked' end return realRename(from,to) end
    OpenTileMenu(1); MoveFavorite(1); os.rename=realRename
    check(options.MeterHint.Text:find('Previous pins retained',1,true) and
        options.GameTile1Label.Text=='The Witcher 3: Wild Hunt - Complete Edition' and
        options.GameTile2Label.Text=='Game 2' and contents(favoritePath)==initialOrder,
        'Failed final-replace reorder changed visible/saved order or lost retained hint')
    OpenTileMenu(1); MoveFavorite(1)
    check(options.GameTile1Label.Text=='Game 2' and options.GameTile2Label.Text=='The Witcher 3: Wild Hunt - Complete Edition','MoveFavorite right did not reorder shelf')
    reload()
    check(options.GameTile1Label.Text=='Game 2','Reordered game favorites did not persist')
    OpenTileMenu(2); MoveFavorite(-1)
    check(options.GameTile1Label.Text=='The Witcher 3: Wild Hunt - Complete Edition','MoveFavorite left did not restore order')
    OpenTileMenu(2); PinSelectedGame(); check(options.MeterHint.Text:find('7/8',1,true),'Tile unpin failed')
    library(12,true,true); reload()
    check(contents(favoritePath):find('steam:101',1,true),'Path pins did not migrate to stable IDs')
    local launched=commands('MeasureLaunch')
    LaunchTile(1)
    check(variables.GameLaunchId=='steam:101' and commands('MeasureLaunch')==launched+1,'Favorite did not launch by stable ID')
    measures.MeasureLaunch={value=1,text='GAMEHUB:LAUNCHED'}; FinishLaunch()
    local revisionA,revisionB=string.rep('a',32),string.rep('b',32)
    library(12,true,true,true,revisionA); reload()
    LaunchTile(1)
    check(variables.GameLaunchRevision==revisionA,'Tile did not send its library revision')
    library(12,true,true,true,revisionB)
    measures.MeasureLaunch.text='GAMEHUB:STALE'; FinishLaunch()
    check(options.MeterHint.Text:find('Select the game again',1,true),'Stale tile did not prompt for retry')
    LaunchTile(1)
    check(variables.GameLaunchRevision==revisionB,'Stale tile did not reload the published library')
    measures.MeasureLaunch.text='GAMEHUB:LAUNCHED'; FinishLaunch()
    library(12,true,false,false); reload()
    launched=commands('MeasureLaunch'); LaunchTile(1)
    check(commands('MeasureLaunch')==launched and options.MeterHint.Text:find('unavailable',1,true),'Offline favorite launched')
    check(options.GameTile1Icon.ImageAlpha=='100','Offline tile is not dimmed')
    write(favoritePath,'steam:901\tMissing game 1\tD:\\missing.exe\nsteam:902\tMissing game 2\tD:\\missing2.exe\n')
    library(12,true); reload(); OpenTileMenu(1); PinSelectedGame()
    check(options.GameTile1Label.Text=='Missing game 2','Missing favorite could not be removed')
    local before=contents(favoritePath)
    local rename=os.rename
    os.rename=function(from,to) if from==favoritePath .. '.tmp' then return nil,'simulated failure' end return rename(from,to) end
    RemoveFavorite(1); os.rename=rename
    check(contents(favoritePath)==before and options.MeterHint.Text:find('Previous pins retained',1,true),'Failed save lost pins or feedback')
    assert(os.rename(favoritePath,favoritePath .. '.bak')); write(favoritePath .. '.tmp','partial data')
    reload(); check(contents(favoritePath)==before,'Interrupted save did not recover pins')
    print('PASS: Icon grid, one category, stable pages, hover, stable-ID pins, offline games, save rollback/recovery')

    -- Search is independent of the selected category, favorites and case.
    ToggleCategory(category('Utilities'))
    measures.MeasureSearchValue={value=0,text='  THE WITCHER  '}; Filter()
    check(visible('The Witcher 3: Wild Hunt - Complete Edition')==9,'Global literal search failed')
    check(hidden.MeterCategory1 and hidden.MeterCategory2,'Focused search did not hide category pills')
    check(hidden.MeterFavoritesTitle==false and options.MeterFavoritesTitle.Text=='RESULTS  1','Focused search did not update header to RESULTS count')
    check(tonumber(options.GameTile9Hit.Y)==108,'Focused search result did not move up to gridY 108')
    check(options.MeterSubtitle.Text=='1 match' and hidden.MeterClearSearch==false,'Search count or clear control missing')
    measures.MeasureSearchValue.text='Missing [literal] #title'; Filter()
    check(options.MeterSearch.Text=='Missing \239\188\187literal\239\188\189 \239\188\131title','GameHub display did not escape brackets/hashes as valid UTF-8 fullwidth')
    check(options.MeterSearch.W=='236' and options.MeterSubtitle.Text=='0 matches' and hidden.GameTile9Hit and hidden.MeterEmpty==false,'Empty search left stale tiles or did not shrink search width')
    ClearSearch(); check(visible('Discord')==9 and hidden.MeterClearSearch and options.MeterSearch.W=='260','Search did not restore category or search width')
    check(not hidden.MeterCategory1 and options.MeterFavoritesTitle.Text:find('FAVORITES',1,true),'ClearSearch did not restore categories and favorites header')
    variables.GameShowRecent='1'; reload()
    check(options.MeterCategory1.W=='124' and options.MeterCategory2.W=='124' and options.MeterCategory2.Text:find('All Games',1,true),
        'Recent and All Games did not pair on row 1')
    Launch(2); FinishLaunch(); ToggleCategory(category('Recent'))
    check(visible('The Witcher 3: Wild Hunt - Complete Edition')==9,'Recent category did not update after successful launch')
    check(contents(scratch .. '/Recent.txt')=='steam:101\n','Recent identity not stored')
    ToggleCategory(category('All Games'))
    check(visible('Game 10')==9 and visible('Game 2')~=nil and not visible('Discord'),
        'All Games did not list visible games alphabetically without Utilities')
    ChangePage(1)
    check(visible('The Witcher 3: Wild Hunt - Complete Edition')~=nil,'All Games page 2 missing Witcher 3')
    ChangePage(-1)
    check(options.MeterPagePrev.MouseActionCursor=='0' and options.MeterPageNext.MouseActionCursor=='1',
        'Pager cursor state did not reflect page boundaries')
    HoverControl('MeterBtnScan')
    check(options.MeterBtnScan.FontColor=='#ColorAccent#','Control hover did not highlight SCAN')
    LeaveControl('MeterBtnScan')
    check(options.MeterBtnScan.FontColor=='#ColorSecondary#','LeaveControl did not restore SCAN color')
    HoverControl('MeterCategory1')
    check(options.MeterCategory1.FontColor=='#ColorAccent#','Control hover did not highlight category pill')
    ResetHover()
    check(options.MeterCategory1.FontColor=='#ColorSecondary#','ResetHover did not restore inactive category pill')
    HoverControl('MeterPagePrev')
    check(options.MeterPagePrev.FontColor=='#ColorMuted#','Disabled page prev should not highlight on hover')
    LeaveControl('MeterPagePrev')
    HoverControl('MeterPageNext')
    check(options.MeterPageNext.FontColor=='#ColorAccent#','Enabled page next did not highlight on hover')
    LeaveControl('MeterPageNext')
    check(options.MeterPageNext.FontColor=='#ColorSecondary#','LeaveControl did not restore page next color')
    variables.UiScale='1.125'; Update()
    check(tonumber(options.GameTile9Hit.X)==24*1.125,'Tile geometry did not react to scale change')
    check(moves[#moves][1]==SKIN.x+98*1.125,'Scaled Notes right alignment incorrect')
    variables.UiScale='(1.125)'
    function SKIN:ReplaceVariables(value) return value end
    function SKIN:ParseFormula(value) return tonumber(value:match('^%(([%d.]+)%)$')) end
    Setup(); check(tonumber(options.GameTile9Hit.X)==24*1.125,'Formula scale lost')
    variables.UiScale='1'; variables.GameMaxCardH='280'; variables.WORKAREAY='0'; variables.WORKAREAHEIGHT='620'
    SKIN.y=21; Update()
    check(tonumber(variables.GameCardH)<=280,'Compact tiles exceed screen cap')
    check(hidden.MeterFavoritesTitle,'Small display did not reclaim favorites shelf')
    ToggleCategory(category('Favorites'))
    check(visible('Missing game 2')==9,'Compact view lost favorites access')
    check(options.GameTile9Label.H=='16' and options.GameTile9Label.ClipString=='1','Compact tile labels did not clamp to 1 line')
    check(moves[#moves][2]+192<=620,'Compact Game Hub crowds Notes out of work area')
    local movesBeforePlace = #moves; PlaceNotes()
    check(#moves==movesBeforePlace+1,'PlaceNotes skipped re-docking Notes after external move')
    DockNotes()
    check(#moves==movesBeforePlace+2,'External DockNotes skipped re-docking Notes')
    variables.GameMaxCardH='540'; variables.WORKAREAHEIGHT='1080'; Update()
    check(visible('Missing game 2')==1,'Favorites shelf did not return after resize')
    variables.BlurTightFrame='1'; Update()
    check(tonumber(options.GameTile1Hit.X)==16,'Tight frame did not shift GameHub tile X')
    variables.BlurTightFrame='0'; Update()
    variables.UiAnimations='1'; measures.MeasureAnimPower={value=1,text='1'}
    HoverTile(1)
    check(options.GameTile1Hit.Shape:find('Fill Color 245,190,45,4',1,true),'Hover animation did not start at alpha 4')
    check(calls[#calls][1]=='!CommandMeasure' and calls[#calls][2]=='MeasureHoverAnim' and calls[#calls][3]=='Execute 1','Hover animation did not execute ActionList1')
    AnimStep(); check(options.GameTile1Hit.Shape:find('Fill Color 245,190,45,8',1,true),'AnimStep did not advance hover alpha')
    AnimStep(); AnimStep(); AnimStep(); check(options.GameTile1Hit.Shape:find('Fill Color 245,190,45,20',1,true),'AnimStep did not reach target hover alpha')
    LeaveTile(1); measures.MeasureAnimPower={value=0,text='0'}
    local origTime = os.time; local later = origTime() + 10; os.time = function() return later end
    HoverTile(1); os.time = origTime
    check(options.GameTile1Hit.Shape:find('Fill Color 245,190,45,20',1,true),'Battery saver did not bypass hover animation')
    LeaveTile(1); variables.UiAnimations='0'; measures.MeasureAnimPower=nil
    print('PASS: Search/clear, recent category, formula scaling, compact favorites, tight framing, hover animations and screen-aware Notes docking')

    local scans=commands('MeasureScan'); BeginScan(); BeginScan()
    check(commands('MeasureScan')==scans+1,'Repeated click started concurrent scan')
    check(tonumber(options.MeterBtnScan.X)==284 and options.MeterBtnScan.StringAlign=='CenterCenter',
        'SCAN... text was not centered inside MeterBtnScanBg')
    measures.MeasureScan={value=1,text='GAMEHUB:FAILED simulated failure'}; FinishScan()
    check(options.MeterBtnScan.Text=='SCAN' and options.MeterHint.Text:find('simulated failure',1,true),'Scan failure feedback missing')
    BeginScan(); measures.MeasureScan={value=103,text=''}; Update()
    check(options.MeterBtnScan.Text=='SCAN','Startup failure left scan button stuck')
    BeginScan(); measures.MeasureScan={value=1,text=''}; FinishScan()
    check(options.MeterHint.Text:find('interrupted',1,true),'Timeout accepted as success')
    BeginScan(); measures.MeasureScan={value=1,text='GAMEHUB:PUBLISHED'}; FinishScan()
    check(calls[#calls][1]=='!Refresh','Published scan did not refresh')
    variables.GameStatusFile=scratch .. '/scan_status.txt'
    write(variables.GameStatusFile,'State=Warning\nSummary=21 games - updated 2026-11-18 10:00\nDetail=1 launch target needs review in Overrides.txt.\nLastSuccess=2026-11-18 10:00\n')
    reload()
    check(options.MeterSubtitle.Text=='12 games' and options.MeterSubtitle.FontColor=='#ColorSecondary#',
        'Plain game count subtitle did not align with visible catalog count')
    write(variables.GameStatusFile,'State=Warning\nSummary=3 games - scan warnings\nDetail=Drive unavailable\nLastSuccess=2026-10-29 12:00\n')
    reload(); ScanHint()
    check(options.MeterSubtitle.Text=='3 games - scan warnings' and options.MeterSubtitle.FontColor=='#ColorWarn#',
        'Scan warning summary or color missing')
    check(options.MeterHint.Text:find('Drive unavailable',1,true) and options.MeterHint.Text:find('Last successful scan',1,true),'Scan details missing')
    for _,call in ipairs(calls) do check(call[3]~='ToolTipText','Native popup tooltip added') end
    print('PASS: Scan guard, failure/timeout/startup recovery, publication refresh and detailed scan feedback')

    measures.MeasureSearchValue.text='THE WITCHER'; Filter()
    local title='The Witcher 3: Wild Hunt - Complete Edition'
    OpenTileMenu(assert(visible(title))); SetGameCategory('Strategy')
    reload()
    measures.MeasureSearchValue.text='strategy'; Filter()
    check(visible(title),'Category override did not survive catalog reload')
    OpenTileMenu(assert(visible(title))); SetGameHidden(true)
    check(not visible(title),'Hidden game remained in normal search')
    reload(); ToggleHiddenGames()
    OpenTileMenu(assert(visible(title))); SetGameHidden(false); ToggleHiddenGames()
    measures.MeasureSearchValue.text='strategy'; Filter()
    OpenTileMenu(assert(visible(title))); SetGameCategory()
    check(not visible(title),'Category reset retained the override')
    check(commands('MeasureScan')==scans+4,'Changing preferences triggered a game scan')

    -- Change launch target flow: cancelled, failed, and saved->rescan
    measures.MeasureSearchValue.text='witcher'; Filter()
    OpenTileMenu(assert(visible(title)))
    local picksBefore, scansBeforePick = commands('MeasurePickTarget'), commands('MeasureScan')
    ChangeLaunchTarget()
    check(variables.GameTargetId=='steam:101' and commands('MeasurePickTarget')==picksBefore+1,
        'ChangeLaunchTarget did not set GameTargetId and run MeasurePickTarget')
    measures.MeasurePickTarget={value=1,text='GAMEHUB:CANCELLED'}; FinishPickTarget()
    check(options.MeterHint.Text:find('unchanged',1,true) and commands('MeasureScan')==scansBeforePick,
        'Cancelled target picker should not trigger scan')
    ChangeLaunchTarget()
    measures.MeasurePickTarget={value=1,text='GAMEHUB:FAILED bad override'}; FinishPickTarget()
    check(options.MeterHint.Text:find('bad override',1,true) and commands('MeasureScan')==scansBeforePick,
        'Failed target picker did not surface error')
    ChangeLaunchTarget()
    measures.MeasurePickTarget={value=1,text='GAMEHUB:TARGET_SAVED'}; FinishPickTarget()
    check(commands('MeasureScan')==scansBeforePick+1,
        'Saved target did not trigger rescan')
    measures.MeasureScan={value=1,text='GAMEHUB:PUBLISHED'}; FinishScan()
    do
        local dLines={'[Variables]','GameCardH=348','GameLibraryRevision=' .. string.rep('c',32),'GameEntryCount=1',
            'Game1Category=RPG','Game1Title=Data Only RPG','Game1GameId=steam:888',
            'Game1GamePath=D:\\Games\\Data\\game.exe','Game1GameAvailable=1','Game1GameConfidence=platform',
            'PlatformCount=1','Platform1Title=Steam','Platform1Action=["steam://open/main"]',
            'UtilityCount=1','Utility1Title=Discord','Utility1Action=["#pathDiscord#"]'}
        write(scratch .. '/GameList.inc',table.concat(dLines,'\n'))
        local beforeCalls=#calls
        reload()
        for i=beforeCalls+1,#calls do
            local c=calls[i]
            check(c[1]~='!HideMeter' or not tostring(c[2]):match('^MeterRPG'),
                'Data-only GameList.inc should not emit legacy meter hide bangs')
        end
        ToggleCategory(category('RPG & Adventure'))
        check(visible('Data Only RPG')==9,'Data-only GameList.inc did not load RPG game tile')
        ToggleCategory(category('Platforms'))
        check(visible('Steam')==9,'Data-only GameList.inc did not load Platforms tile')

        -- Pinning Platforms (Steam) and Utilities (Discord), icon key fallback, launch, reorder, unavailable pin, and GameFavoriteLimit override.
        local iconFixture = scratch .. '/GameIcons.inc'
        write(iconFixture, 'GameIconSteam=C:\\icons\\steam.png\nGameIconDiscord=C:\\icons\\discord.png\n')
        write(favoritePath, '')
        local origOpen = io.open
        io.open = function(p, m)
            if p == root .. '/@Resources/Cache/GameIcons.inc' then return origOpen(iconFixture, m) end
            return origOpen(p, m)
        end
        reload()
        check(visible('Steam')==9,'Platforms category missing Steam')
        OpenTileMenu(9)
        check(options.Rainmeter.ContextTitle=='Pin to favorites' and options.Rainmeter.ContextTitle2=='',
            'Platform menu offered Pin or game-only actions incorrectly')
        PinSelectedGame()
        check(visible('Steam')==1 and hidden.GameTile9Hit,'Pinned Steam did not move to Favorites shelf')
        check(options.GameTile1Icon.ImageName=='C:\\icons\\steam.png','Pinned Steam lost GameIconSteam icon fallback')
        check(hidden.MeterEmpty==false and options.MeterEmpty.Text=='No unpinned items in this category.',
            'Empty unpinned Platforms message incorrect')
        check(contents(favoritePath):find('platform:steam\tSteam\tsteam://open/main',1,true),
            'Pinned Steam did not persist platform:steam ID')
        reload()
        check(visible('Steam')==1,'Pinned Steam did not survive reload')
        local launchesBefore, callsBefore = commands('MeasureLaunch'), #calls
        LaunchTile(1)
        check(commands('MeasureLaunch')==launchesBefore,'Platform favorite invoked game launcher process')
        check(calls[callsBefore+1][1]=='["steam://open/main"]',
            'Platform favorite did not dispatch Rainmeter action')
        ToggleCategory(category('Utilities'))
        OpenTileMenu(9); PinSelectedGame()
        check(visible('Discord')==2,'Pinned Discord utility missing from Favorites')
        OpenTileMenu(1); MoveFavorite(1)
        check(visible('Discord')==1 and visible('Steam')==2,'Reordering pinned Platform/Utility failed')
        reload()
        check(visible('Discord')==1 and visible('Steam')==2,'Reordered Platform/Utility did not persist')
        OpenTileMenu(2); PinSelectedGame()
        check(visible('Steam')==nil or visible('Steam')>8,'Unpinning Steam left it in Favorites')
        ToggleCategory(category('Platforms'))
        check(visible('Steam')==9,'Unpinned Steam did not return to Platforms')
        write(favoritePath, 'utility:discord\tDiscord\t#pathDiscord#\nplatform:removed\tOld Launcher\tD:\\old.exe\n')
        reload()
        check(options.GameTile2Icon.ImageAlpha=='100','Unavailable platform favorite is not dimmed')
        local callsBeforeMissing = #calls
        LaunchTile(2)
        check(options.MeterHint.Text:find('unavailable',1,true),'Unavailable platform favorite did not report unavailable')
        for i=callsBeforeMissing+1,#calls do
            check(calls[i][1]~='["D:\\old.exe"]' and calls[i][2]~='MeasureLaunch','Unavailable platform favorite dispatched an action')
        end
        OpenTileMenu(2); PinSelectedGame()
        check(visible('Old Launcher')==nil,'Unavailable platform favorite could not be unpinned')
        variables.GameFavoriteLimit='4'; reload()
        check(options.MeterFavoritesTitle.Text:find('1 / 4',1,true),'Custom GameFavoriteLimit override did not apply')
        variables.GameFavoriteLimit=nil
        io.open = origOpen
    end
    print('PASS: Durable game hide/restore, data-only GameList.inc loading, platform/utility pinning and category overrides without rescanning')

    -- Modern Shelf (default) layout, icon-only pinned dock, rounded masks, launcher rail, live toggle, and compact Shelf
    do
        local shelfLines = {'[Variables]','GameCardH=348','GameLibraryRevision=' .. string.rep('d',32),'GameEntryCount=10'}
        for i = 1, 10 do
            shelfLines[#shelfLines + 1] = 'Game' .. i .. 'Category=' .. (i <= 6 and 'Action' or 'RPG')
            shelfLines[#shelfLines + 1] = 'Game' .. i .. 'Title=Shelf Game ' .. i
            shelfLines[#shelfLines + 1] = 'Game' .. i .. 'GameId=steam:' .. (500 + i)
            shelfLines[#shelfLines + 1] = 'Game' .. i .. 'GamePath=D:\\Games\\Shelf' .. i .. '\\game.exe'
            shelfLines[#shelfLines + 1] = 'Game' .. i .. 'GameAvailable=1'
            shelfLines[#shelfLines + 1] = 'Game' .. i .. 'GameConfidence=platform'
        end
        shelfLines[#shelfLines + 1] = 'PlatformCount=1'
        shelfLines[#shelfLines + 1] = 'Platform1Title=Steam'
        shelfLines[#shelfLines + 1] = 'Platform1Action=["steam://open/main"]'
        shelfLines[#shelfLines + 1] = 'UtilityCount=1'
        shelfLines[#shelfLines + 1] = 'Utility1Title=Discord'
        shelfLines[#shelfLines + 1] = 'Utility1Action=["#pathDiscord#"]'
        write(scratch .. '/GameList.inc', table.concat(shelfLines, '\n'))
        local pinLines = {'# GameHub favorites v2'}
        for i = 1, 8 do
            pinLines[#pinLines + 1] = 'steam:' .. (500 + i) .. '\tShelf Game ' .. i .. '\tD:\\Games\\Shelf' .. i .. '\\game.exe'
        end
        write(favoritePath, table.concat(pinLines, '\n'))
        local iconFixture = scratch .. '/GameIcons.inc'
        write(iconFixture, 'GameIconsteam501=C:\\icons\\g1.png\nGameIconSteam=C:\\icons\\steam.png\n')
        local origOpen = io.open
        io.open = function(p, m)
            if p == root .. '/@Resources/Cache/GameIcons.inc' then return origOpen(iconFixture, m) end
            return origOpen(p, m)
        end
        variables.GameHubStyle = nil
        variables.GameShowRecent = '1'
        variables.GameMaxCardH = '540'
        variables.WORKAREAHEIGHT = '1080'
        variables.GameStatusFile = scratch .. '/shelf_status.txt'
        write(variables.GameStatusFile, 'State=Success\nSummary=10 games\nDetail=All good\n')
        local savedAt = variables['@']
        reload()
        check(hidden.MeterCountBadge == false and options.MeterCountBadge.Text == '10', 'Shelf count badge missing or incorrect')
        check(hidden.MeterTabRule == false and hidden.MeterTabIndicator == false and hidden.MeterCatBg1 == true, 'Shelf tab strip or hidden Classic pill bgs wrong')
        check(hidden.MeterCategory7 and hidden.MeterCategory8, 'Shelf should hide extra Classic category slots 7 and 8')
        check(hidden.GameTile1Label == true and options.GameTile1Icon.ImageName == 'C:\\icons\\g1.png' and hidden.GameTile1Mask == false,
            'Shelf pinned tile with icon should hide label and show rounded mask')
        check(options.GameTile1Back.Shape:find('Fill Color 0,0,0,0', 1, true) ~= nil,
            'Shelf icon tile should use transparent hairline rim instead of solid dark box')
        check(hidden.GameTile2Label == true and hidden.GameTile2Mask == true and hidden.GameTile2Initial == false,
            'Shelf pinned tile without icon should show initial fallback and hide mask')
        check(options.GameTile2Back.Shape:find('Fill Color 255,245,220,12', 1, true) ~= nil,
            'Shelf initial fallback should keep filled pill backdrop')
        check(hidden.GameRail1Hit == false and hidden.GameRail2Hit == false and hidden.GameRail1Mask == false,
            'Shelf launcher utility rail missing Steam/Discord slots')
        check(tonumber(variables.GameCardH) <= 505, 'Shelf card exceeded expected height: ' .. tostring(variables.GameCardH))
        -- Switching from a small tab (<=4 items) to a full 8-item tab must keep Initial fallbacks hidden behind icons
        local fullIconLines = {'GameIconSteam=C:\\icons\\steam.png'}
        for i = 1, 10 do fullIconLines[#fullIconLines + 1] = 'GameIconsteam' .. (500 + i) .. '=C:\\icons\\g' .. i .. '.png' end
        write(iconFixture, table.concat(fullIconLines, '\n'))
        reload()
        -- Start on RPG (2 unpinned items -> row 2 slots 13..16 cold/hidden), then switch to All (8 items -> row 2 slots 13..16 shown)
        ToggleCategory(category('RPG'))
        check(hidden.GameTile13Hit == true, 'RPG tab should leave row 2 slot 13 hidden')
        ToggleCategory(category('All'))
        for slot = 13, 16 do
            check(hidden['GameTile' .. slot .. 'Icon'] == false and hidden['GameTile' .. slot .. 'Mask'] == false and hidden['GameTile' .. slot .. 'Initial'] == true,
                'Expanding 2-row grid left Initial fallback visible on slot ' .. slot)
        end
        write(iconFixture, 'GameIconsteam501=C:\\icons\\g1.png\nGameIconSteam=C:\\icons\\steam.png\n')
        reload()
        HoverTile(1); check(options.MeterHint.Text == 'Shelf Game 1', 'Shelf icon-only pinned hover lost full title')
        check(options.GameTile1Hit.Shape:find('Rectangle 0,0,52.00,50.00,12.00 | Fill Color', 1, true) ~= nil and
            tonumber(options.GameTile1Hit.X) == 33,
            'Game Hub Shelf pinned hover box should be tight centered 52x50 at X=33')
        LeaveTile(1)
        HoverRail(1); check(options.MeterHint.Text == 'Steam', 'Shelf rail hover lost launcher title')
        local callsBeforeRail = #calls
        LaunchRail(1)
        check(calls[callsBeforeRail + 1][1] == '["steam://open/main"]', 'Shelf rail click did not launch Steam')
        LeaveRail(1)
        -- Filtering in Shelf reclaims pinned dock/tabs/rail and places inline pager next to RESULTS header
        measures.MeasureSearchValue = {value = 0, text = 'Shelf'}
        Filter()
        check(hidden.MeterTabRule == true and hidden.GameRail1Hit == true and hidden.GameTile1Hit == true,
            'Shelf filtering did not reclaim pinned dock, tab bar, and rail')
        check(options.MeterFavoritesTitle.Text:find('RESULTS', 1, true) and options.MeterFavoritesTitle.Text:find('10', 1, true) and
            hidden.MeterPageNext == false and
            tonumber(options.MeterPageNext.Y) == tonumber(options.MeterFavoritesTitle.Y),
            'Shelf filtering did not show RESULTS count and inline pager aligned with header')
        check(tonumber(options.GameTile9Hit.Y) > tonumber(options.MeterPageNext.Y) and tonumber(options.GameTile9Hit.Y) < 150,
            'Shelf filtering grid did not reclaim vertical space')
        ClearSearch()
        -- Compact Shelf with 8 pinned games: All stays safe & <= 300px; open RPG folds Pinned into tab strip
        variables.GameMaxCardH = '300'; variables.WORKAREAHEIGHT = '620'; SKIN.y = 21; Update()
        check(tonumber(variables.GameCardH) <= 300, 'Compact Shelf with All open exceeded cap: ' .. tostring(variables.GameCardH))
        ToggleCategory(category('RPG'))
        check(tonumber(variables.GameCardH) <= 300 and hidden.MeterFavoritesTitle == true and options.MeterCategory1.Text == 'Pinned',
            'Compact Shelf did not fold Pinned into tab strip within cap')
        variables.GameMaxCardH = '540'; variables.WORKAREAHEIGHT = '1080'; Update()
        -- Live ToggleStyle() persists GameHubStyle into UserSettings.inc and switches immediately
        variables['@'] = scratch .. '/'
        local callsBeforeToggle = #calls
        ToggleStyle()
        local wroteClassic = false
        for i = callsBeforeToggle + 1, #calls do
            local c = calls[i]
            if c[1] == '!WriteKeyValue' and c[2] == 'Variables' and c[3] == 'GameHubStyle' and c[4] == 'classic' then wroteClassic = true end
        end
        check(wroteClassic and variables.GameHubStyle == 'classic', 'ToggleStyle did not write GameHubStyle=classic')
        check(hidden.MeterTabRule == true and hidden.GameRail1Hit == true and hidden.MeterCatBg1 == false and hidden.GameTile1Label == false,
            'Live switch to Classic did not restore rounded pill grid and pinned labels')
        check(options.MeterCategory1.StringAlign == 'LeftCenter' and options.MeterCategory1.Padding == '0,0,0,0' and
            tonumber(options.MeterCategory1.Y) == tonumber(options.MeterCatBg1.Y) + 12 and
            options.MeterCategory7.StringAlign == 'LeftCenter' and
            tonumber(options.MeterCategory7.Y) == tonumber(options.MeterCatBg7.Y) + 12,
            'Shelf->Classic switch did not reset category vertical alignment and centering')
        ToggleStyle()
        check(variables.GameHubStyle == 'shelf' and hidden.MeterTabRule == false and hidden.GameRail1Hit == false and hidden.GameTile1Label == true,
            'Live switch back to Shelf did not restore tab strip, rail, and icon-only dock')
        -- Warning badge in Shelf surfaces scan warnings on badge and hint line
        write(variables.GameStatusFile, 'State=Warning\nSummary=10 games - scan warnings\nDetail=Drive offline\n')
        variables['@'] = savedAt
        reload()
        check(options.MeterCountBadge.Text == '10 !' and options.MeterCountBadge.FontColor == '#ColorWarn#',
            'Shelf count badge did not highlight scan warning')
        check(options.MeterHint.Text == '10 games - scan warnings' and options.MeterHint.FontColor == '#ColorWarn#',
            'Shelf footer hint did not surface scan warning')
        local shelfPlan = planner.plan{style='shelf',favorites=8,categoryKeys={'Recent','All','RPG','Action','Strategy','Other'},count=8,selected=true,maximum=540,railCount=5}
        check(shelfPlan.height <= 505 and shelfPlan.tabPositions[6].x > shelfPlan.tabPositions[1].x and
            shelfPlan.tabPositions[6].x + shelfPlan.tabPositions[6].w <= 320,
            'Shelf planner width/height math invalid')
        io.open = origOpen
        print('PASS: Modern Shelf layout, rounded masks, icon-only pinned dock, launcher rail, filtering, compact fold, warnings and live Shelf/Classic toggle')
    end

    dofile(root .. '/@Resources/Battery.lua')
    local power, label, text, present = DescribeBattery(76, 1, 1, -1, 'Unknown')
    check(power == 'Plugged in' and label == 'Status' and text == 'Charging' and present, 'Charging status incorrect')
    power, label, text = DescribeBattery(100, 1, 4, -1, 'Unknown')
    check(text == 'Fully charged', 'Full charge status incorrect')
    power, label, text = DescribeBattery(80, 1, 4, -1, 'Unknown')
    check(text == 'Not charging', 'Charge-limited AC status incorrect')
    power, label, text = DescribeBattery(56, 0, 4, 7500, '02:05')
    check(power == 'On battery' and label == 'Time left' and text == '02:05', 'Valid lifetime estimate lost')
    power, label, text = DescribeBattery(56, 0, 4, 4294967295, 'Unknown')
    check(label == 'Time left' and text == 'No estimate', 'Unknown lifetime leaked into UI')
    power, label, text, present = DescribeBattery(255, 1, 0, -1, 'Unknown')
    check(not present, 'Battery card visible on a desktop')
    power, label, text = DescribeBattery(255, 255, 255, -1, 'Unknown')
    check(text == 'Power unknown', 'Unavailable power state was guessed')

    -- Battery.lua Update() with MeasureBatteryBridge: wattage, health/wear, power mode, CyclePowerMode()
    measures.measureBattPct = {value = 76, text = '76'}
    measures.measureBattAC = {value = 0, text = '0'}
    measures.measureBattStatus = {value = 4, text = '4'}
    measures.measureBattLife = {value = 7500, text = '02:05'}
    measures.MeasureBatteryBridge = {
        value = 1,
        text = 'PRESENT=1\nDESIGNMWH=50000\nFULLMWH=45000\nHEALTHPCT=90\nWEARPCT=10\nRATEMW=-14200\nPOWERMODE=Balanced\nPOWERKIND=overlay'
    }
    Update()
    check(options.meterValueBattPct.Text == '76%' and options.meterBattWatts.Text == '-14.2 W',
        'Battery modern wattage formatting failed: ' .. tostring(options.meterValueBattPct.Text))
    check(variables.BatteryModeText == 'Balanced' and options.meterPowerPillBg.Hidden == '0',
        'Battery power mode pill failed: ' .. tostring(variables.BatteryModeText))
    check(options.meterValueBattLife.Text == 'On battery [\\x00B7] 02:05',
        'Battery modern combined status failed: ' .. tostring(options.meterValueBattLife.Text))
    check(options.meterValueBattHealth.Text == '90%' and options.meterSubBattHealth.Text == '10% wear' and
        options.meterValueBattHealth.FontColor == '#colorText#',
        'Battery modern health formatting failed: ' .. tostring(options.meterValueBattHealth.Text))

    measures.MeasureBatteryBridge.text = 'PRESENT=1\nDESIGNMWH=50000\nFULLMWH=28000\nHEALTHPCT=56\nWEARPCT=44\nRATEMW=42500\nPOWERMODE=Performance\nPOWERKIND=overlay'
    measures.measureBattAC.value = 1
    measures.measureBattStatus.value = 1
    Update()
    check(options.meterValueBattPct.Text == '76%' and options.meterBattWatts.Text == '+42.5 W',
        'Charging modern wattage formatting failed')
    check(variables.BatteryModeText == 'Perf' and options.meterValueBattLife.Text == 'Plugged in [\\x00B7] Charging',
        'Plugged-in short power mode or status formatting failed')
    check(options.meterValueBattHealth.FontColor == '#ColorCrit#', 'High wear did not use ColorCrit')

    variables.StatCardStyle = 'classic'
    ApplyStyle()
    check(options.meterValueBattPct.Text == '76% (+42.5 W)' and options.meterValueBattAC.Text == 'Plugged in' and
        options.meterValueBattHealth.Text == '56% (44% wear)' and options.meterSubBattHealth.Hidden == '1',
        'Battery classic quick-win layout failed')
    variables.StatCardStyle = 'modern'
    ApplyStyle()

    local cmdsBefore = #calls
    CyclePowerMode()
    check(calls[#calls][1] == '!CommandMeasure' and calls[#calls][2] == 'MeasureBatteryBridge' and calls[#calls][3] == 'powermode cycle',
        'CyclePowerMode did not dispatch powermode cycle bang')
    print('PASS: Battery charging, full charge, AC limit, lifetime estimate, unavailable time, no battery, health/wattage/power mode')
end
