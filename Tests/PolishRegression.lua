function TestLayout(root, scratch)
    local function check(v,m) if not v then error(m,2) end end
    dofile(root .. '/@Resources/Layout.lua')
    for _,case in ipairs({{1920,1080,1},{1920,1080,1.125},{1536,824,1.125},{1366,728,1.125},{1280,680,1.125}}) do
        local w,h,preferred=unpack(case)
        for _,origin in ipairs({0,-1920}) do
            local s=preferred
            local p,wrapped,fitted=PlanLayout({x=origin,y=40,w=w,h=h},s,false,false)
            check(not wrapped,'Automatic mode wrapped instead of fitting the top row')
            if w==1920 then check(fitted==s,'External monitor preferred size changed')
            else check(fitted<s,'Laptop widgets were not reduced to fit') end
            s=fitted
            check(math.abs((p[''].x - origin) - 8 * s) < 0.01, 'Left sidebar did not align to outer margin')
            check(math.abs((p[''].x - origin) - ((origin + w) - (p.Games.x + 336 * s))) < 0.01, 'Sidebars are not symmetric')
            check(math.abs((p.Network.x + 238 * s / 2) - (origin + w / 2)) < 0.01, 'Top status cluster is not centered')
            check(p.Apps.x==p[''].x,'Laptop Apps lost sidebar alignment')
            if w >= 1536 then
                check(p.Apps.y+(540+24)*s<=40+h,'Expanded six-category Apps falls outside the work area')
            else
                check(p.Apps.y+388*s<=40+h,'Compact Apps falls outside the narrow work area')
            end
            local boxes={}
            for name,size in pairs({['']={336,208},Disks={238,192},Network={238,192},System={238,334},Games={336,220}}) do
                local point=p[name]
                check(math.abs(point.y-p.Games.y)<0.01,'Top-row card moved onto desktop icons: '..name)
                check(point.x >= origin and point.x+size[1]*s <= origin+w+1,'Card outside monitor horizontally: '..name)
                check(point.y >= 40 and point.y+size[2]*s <= 40+h+1,'Card outside monitor vertically: '..name)
                local box={point.x,point.y,point.x+size[1]*s,point.y+size[2]*s}
                for _,other in ipairs(boxes) do
                    check(box[3]<=other[1] or box[1]>=other[3] or box[4]<=other[2] or box[2]>=other[4],'Cards overlap')
                end
                boxes[#boxes+1]=box
            end
        end
    end
    local p,wrapped,fitted=PlanLayout({x=0,y=0,w=1536,h=864},1.125,true,false)
    check(wrapped and fitted==1.125,'Explicit shelf mode did not preserve preferred size')
    local vars={PWORKAREAX='0',PWORKAREAY='0',PWORKAREAWIDTH='1920',PWORKAREAHEIGHT='1080',UiScale='1.125',
        ['@']=root..'/@Resources/',LayoutStateFile=scratch..'/Display.inc',LayoutWorkWidth='1920',
        MonitorSnapshotFile=scratch..'/monitors.txt'}
    local calls={}
    SKIN={GetVariable=function(_,key,fallback) return vars[key] or fallback end}
    function SKIN:Bang(...) calls[#calls+1]={...} end
    dofile(root..'/@Resources/Layout.lua');Update()
    local first=#calls
    vars.PWORKAREAWIDTH,vars.PWORKAREAHEIGHT='1536','864'
    Update()
    check(calls[#calls][1]=='!RefreshGroup' and #calls==first+1,'Display change moved windows without reloading geometry')
    -- A fresh script instance models the group refresh. It must not refresh itself again.
    vars.UiScale=tostring(FitScale(1536,1.125,false))
    vars.LayoutWorkWidth='1536'
    dofile(root..'/@Resources/Layout.lua');Update()
    check(calls[#calls][1]~='!RefreshGroup','Monitor switch entered a refresh loop')
    local count=#calls;Update();check(#calls==count,'Unchanged display repeated work')
    vars.UiScale='(0.950)'
    function SKIN:ReplaceVariables(value) return value end
    function SKIN:ParseFormula(value) return tonumber(value:match('^%(([%d.]+)%)$')) end
    dofile(root..'/@Resources/Layout.lua');Update()
    local moved
    for _,call in ipairs(calls) do if call[1]=='!Move' and call[4]=='SlateHUD\\System' then moved=call end end
    check(moved and moved[3]==7,'Formula-valued fitted scale was treated as the default size')
    check(FitScale(1536,1.125,false)==0.95,'Laptop compact preset was not selected')
    check(FitScale(1536,1.125,false,0.9)==0.9,'Custom laptop compact size was ignored')
    check(FitScale(1920,1.125,false)==1.125,'External display did not restore preferred size')
    check(FitScale(1920,1.125,false,0.95,true)==0.95,'Full HD laptop missed compact size')
    local laptop = {x=1920,y=392,w=1920,h=1080,role='laptop'}
    local lp,_,ls = PlanLayout(laptop,1.125,false,false,0.95)
    check(ls==0.95,'Laptop role did not reach layout sizing')
    check(lp.System.x+238*ls<=lp.Games.x,'Laptop System overlaps Games')
    check(lp.Battery.x+238*ls<=lp.Games.x,'Laptop Battery overlaps Games')
    local lpHist = PlanLayout(laptop,1.125,false,false,0.95,true)
    check(math.abs((lpHist.Battery.y - lp.Battery.y) - 40*ls) < 0.01,'System history did not shift Battery card down')
    local tightVars = {BlurTightFrame='1'}
    local prevSkin = SKIN
    SKIN = {GetVariable=function(_,k,d) return tightVars[k] or d end}
    local tp,_,ts = PlanLayout({x=0,y=0,w=1920,h=1080},1,false,false)
    check(math.abs(tp.Games.x - (1920 - 8 - (320 + 16) + 8)) < 0.01 and math.abs(tp.Games.y - 24) < 0.01,
        'Tight blur frame layout did not preserve visible screen card bounds')
    SKIN = prevSkin
    local store=dofile(root..'/@Resources/FileStore.lua')
    local realTime=os.time
    local clock=1000
    os.time=function() return clock end
    vars.PWORKAREAWIDTH,vars.PWORKAREAHEIGHT='1920','1040'
    vars['WORKAREAX@2'],vars['WORKAREAY@2'],vars['WORKAREAWIDTH@2'],vars['WORKAREAHEIGHT@2']='-1536','0','1536','864'
    local function sample(occupied, external)
        local text=('UPDATED=%d\nBB\tlaptop\t0\t125\t-1536\t0\t1920\t1080\t0\n'):format(clock)
        if external then text=text..('AA\texternal\t1\t100\t0\t0\t1920\t1040\t%d\n'):format(occupied and 1 or 0) end
        check(store.write(vars.MonitorSnapshotFile,text),'Monitor fixture could not publish')
        Update()
    end
    local function movedTo(id)
        local text = store.read(vars.LayoutStateFile)
        return text:find('LayoutDisplayId=' .. id .. '\n',1,true) ~= nil
    end
    dofile(root..'/@Resources/Layout.lua')
    sample(false,true); check(movedTo('AA'),'Auto did not prefer the external display')
    clock=1001; sample(true,true)
    clock=1002; sample(false,true)
    check(movedTo('AA'),'Unstable fullscreen moved the suite')
    for time=1003,1005 do clock=time; sample(true,true) end
    check(movedTo('BB'),'Stable fullscreen did not select the laptop')
    local laptopState = store.read(vars.LayoutStateFile)
    check(laptopState:find('LayoutWorkWidth=1536\nLayoutWorkHeight=864\n',1,true),
        'Laptop layout used the helper\'s physical dimensions instead of Rainmeter\'s work area')
    local firstLaptopMove = #calls
    Update()
    local gamesMove
    for i=firstLaptopMove+1,#calls do
        local call = calls[i]
        if call[1]=='!Move' and call[4]=='SlateHUD\\Games' then gamesMove = call end
    end
    check(gamesMove and gamesMove[2]==math.floor(-344*0.95),
        'Game Hub did not move to the right edge of Rainmeter\'s laptop work area')
    vars.LayoutPlacement='external'; Update(); check(movedTo('AA'),'Manual external did not override fullscreen')
    vars.LayoutPlacement='laptop'; Update(); check(movedTo('BB'),'Manual laptop mode did not apply')
    vars.LayoutPlacement='auto'
    for time=1006,1008 do clock=time; sample(false,true) end
    check(movedTo('AA'),'Fullscreen exit did not restore external placement')
    clock=1013; vars.LayoutPlacement='laptop'; Update()
    check(movedTo('BB'),'Stale helper disabled manual placement to an available display')
    vars.LayoutPlacement='auto'
    clock=1014; sample(false,false); check(movedTo('BB'),'Unplugged external display did not fall back')
    clock=1015
    local inventory='SKINS=1\nSKIN\tSystem\t1\nSKIN\tApps\t0\n'
    check(store.write(vars.MonitorSnapshotFile,('UPDATED=%d\nAA\texternal\t1\t100\t0\t0\t1920\t1080\t0\n'):format(clock)..inventory),
        'Visibility fixture failed')
    local firstVisibility = #calls
    Update(); Update()
    local movedApps, refreshedSystem = false, false
    for i=firstVisibility+1,#calls do
        local call=calls[i]
        check(call[1]~='!RefreshGroup' and not (call[1]=='!Refresh' and call[2]=='SlateHUD\\Apps'),
            'Display switch reloaded a hidden skin')
        if call[1]=='!Move' then
            check(call[4]=='SlateHUD\\Apps' or call[4]=='SlateHUD\\System','Display switch moved an unloaded skin')
            if call[4]=='SlateHUD\\Apps' then movedApps=true end
        end
        if call[1]=='!Refresh' and call[2]=='SlateHUD\\System' then refreshedSystem=true end
    end
    check(movedApps and refreshedSystem,'Loaded hidden and visible skins did not update correctly')
    check(store.write(vars.MonitorSnapshotFile,('UPDATED=%d\nAA\texternal\t1\t100\t0\t0\t1920\t1080\t0\n')
        :format(clock)..inventory:gsub('Apps\t0','Apps\t1')),'Visibility fixture failed')
    local start = #calls
    Update()
    local reloadedApp = false
    for i=start+1,#calls do
        local call=calls[i]
        if call[1]=='!Refresh' and call[2]=='SlateHUD\\Apps' then reloadedApp=true end
    end
    check(reloadedApp,'Newly shown skin never refreshed its geometry')
    vars['WORKAREAX@2'],vars['WORKAREAY@2'],vars['WORKAREAWIDTH@2'],vars['WORKAREAHEIGHT@2']='1920','432','1536','864'
    clock=1020
    check(store.write(vars.MonitorSnapshotFile,
        ('UPDATED=%d\nAA\texternal\t1\t100\t0\t0\t1920\t1040\t0\nBB\tlaptop\t0\t125\t1920\t392\t1920\t1080\t0\n'):format(clock)),
        'Mixed-DPI origin fixture failed')
    vars.LayoutPlacement='laptop'
    local beforeMixedMove = #calls
    Update(); Update()
    local mixedState = store.read(vars.LayoutStateFile)
    check(mixedState:find('LayoutWorkWidth=1536\nLayoutWorkHeight=864\nLayoutWorkX=1920\nLayoutWorkY=432\nLayoutDisplayId=BB\nLayoutDisplayRole=laptop\n',1,true),
        'Fresh mixed-DPI snapshot kept helper origin instead of matched Rainmeter work area')
    local mixedGamesMove
    for i=beforeMixedMove+1,#calls do
        local call = calls[i]
        if call[1]=='!Move' and call[4]=='SlateHUD\\Games' then mixedGamesMove = call end
    end
    check(mixedGamesMove and mixedGamesMove[3]==439,'Fresh mixed-DPI placement moved Game Hub to wrong Y origin')
    clock=1030
    vars.LayoutPlacement='external'; Update(); Update()
    vars.LayoutPlacement='laptop'
    local beforeStaleMixedMove = #calls
    Update(); Update()
    local staleMixedState = store.read(vars.LayoutStateFile)
    check(staleMixedState:find('LayoutWorkWidth=1536\nLayoutWorkHeight=864\nLayoutWorkX=1920\nLayoutWorkY=432\nLayoutDisplayId=BB\nLayoutDisplayRole=laptop\n',1,true),
        'Stale mixed-DPI snapshot kept helper origin instead of matched Rainmeter work area')
    local staleGamesMove
    for i=beforeStaleMixedMove+1,#calls do
        local call = calls[i]
        if call[1]=='!Move' and call[4]=='SlateHUD\\Games' then staleGamesMove = call end
    end
    check(staleGamesMove and staleGamesMove[3]==439,'Stale mixed-DPI placement moved Game Hub to wrong Y origin')
    vars.StatCardW = '280'
    vars.WideCardW = '360'
    local shrunkScale = FitScale(1920, 1.25, false)
    local customPlan = PlanLayout({x=0,y=0,w=1920,h=1080}, 1.0, false, false)
    check(shrunkScale < 1.25, 'Custom larger card metrics did not tighten FitScale')
    check(customPlan.Games.x == 1920 - 8 - 376, 'Custom WideCardW override did not shift Games X placement')
    vars.StatCardW = nil
    vars.WideCardW = nil
    local savedAt = vars['@']
    local callsBeforeToggle = #calls
    vars['@'] = scratch .. '/'
    vars.LayoutMode = '0'
    Toggle()
    local wroteMode, refreshedGroup = false, false
    for i = callsBeforeToggle + 1, #calls do
        local c = calls[i]
        if c[1] == '!WriteKeyValue' and c[2] == 'Variables' and c[3] == 'LayoutMode' and c[4] == '1' then wroteMode = true end
        if c[1] == '!RefreshGroup' and c[2] == 'SlateHUD' then refreshedGroup = true end
    end
    check(wroteMode, 'Toggle() did not write LayoutMode=1 via !WriteKeyValue')
    check(refreshedGroup, 'Toggle() did not trigger !RefreshGroup SlateHUD')
    local usf = io.open(scratch .. '/UserSettings.inc', 'r')
    check(usf ~= nil, 'Toggle() did not seed UserSettings.inc')
    if usf then
        local ust = usf:read('*a')
        usf:close()
        check(ust:find('%[Variables%]') ~= nil, 'Seeded UserSettings.inc missing [Variables] header')
    end
    vars['@'] = savedAt
    vars.LayoutMode = nil
    do
        local beforeCompact = #calls
        SetMediaHeight(76)
        local compactVis, compactApps, compactRefresh
        for i = beforeCompact + 1, #calls do
            local c = calls[i]
            if c[1] == '!Move' and c[4] == 'SlateHUD\\Visualizer' then compactVis = c[3] end
            if c[1] == '!Move' and c[4] == 'SlateHUD\\Apps' then compactApps = c[3] end
            if c[1] == '!RefreshGroup' then compactRefresh = true end
        end
        check(compactVis ~= nil and compactApps ~= nil and not compactRefresh,
            'SetMediaHeight(76) did not reposition docked skins smoothly')
        local beforeFull = #calls
        SetMediaHeight(140)
        local fullVis, fullApps
        for i = beforeFull + 1, #calls do
            local c = calls[i]
            if c[1] == '!Move' and c[4] == 'SlateHUD\\Visualizer' then fullVis = c[3] end
            if c[1] == '!Move' and c[4] == 'SlateHUD\\Apps' then fullApps = c[3] end
        end
        check(fullVis ~= nil and fullApps ~= nil and fullVis > compactVis and fullApps > compactApps,
            'SetMediaHeight(140) did not restore docked Visualizer and Apps Y positions')
    end
    do
        -- Layout stays symmetric regardless of DesktopTidy; opt-in IconRailW override still works.
        vars.DesktopTidy = '0'
        local plan0, _, s0 = PlanLayout({x=0,y=0,w=1920,h=1040}, 1.125, false, false)
        local narrow0 = FitScale(1280, 1.125, false)
        vars.DesktopTidy = '1'
        local plan1, _, s1 = PlanLayout({x=0,y=0,w=1920,h=1040}, 1.125, false, false)
        local narrow1 = FitScale(1280, 1.125, false)
        check(s0 == s1 and narrow0 == narrow1, 'DesktopTidy must not change layout scale')
        check(math.abs(plan0[''].x - plan1[''].x) < 0.01 and math.abs(plan0.Network.x - plan1.Network.x) < 0.01,
            'DesktopTidy must not shift cards')
        check(math.abs(plan0[''].x - 8 * s0) < 0.01, 'Default layout did not align left sidebar to outer margin')
        check(math.abs(plan0[''].x - (1920 - (plan0.Games.x + 336 * s0))) < 0.01,
            'Default sidebars are not symmetric')
        check(math.abs((plan0.Network.x + 238 * s0 / 2) - 960) < 0.01,
            'Default layout did not center Network card')

        local prevPlacement, prevPreferred = vars.LayoutPlacement, vars.PreferredUiScale
        vars.LayoutPlacement = 'external'
        vars.PreferredUiScale = '1.125'
        vars.DesktopTidy = '0'; Update(); Update()
        local beforeTidy = #calls
        vars.DesktopTidy = '1'; Update()
        local tidyMovedOrRefreshed = false
        for i = beforeTidy + 1, #calls do
            local c = calls[i]
            if c[1] == '!Move' or c[1] == '!Refresh' or c[1] == '!RefreshGroup' then tidyMovedOrRefreshed = true end
        end
        check(not tidyMovedOrRefreshed, 'Toggling DesktopTidy must not move or refresh skins')

        vars.IconRailW = '80'
        local railPlan = PlanLayout({x=0,y=0,w=1920,h=1040}, 1.125, false, false)
        local railNarrow = FitScale(1280, 1.125, false)
        check(railPlan[''].x > plan0[''].x + 80, 'Opt-in IconRailW=80 did not reserve left icon rail')
        check(railNarrow < narrow0, 'Opt-in IconRailW=80 did not tighten FitScale on 1280px')
        vars.IconRailW = nil
        vars.DesktopTidy = nil; vars.LayoutPlacement = prevPlacement; vars.PreferredUiScale = prevPreferred; Update()
    end
    do
        local driftCalls = {}
        local driftVars = {
            PWORKAREAX='0', PWORKAREAY='0', PWORKAREAWIDTH='1920', PWORKAREAHEIGHT='1040',
            ['WORKAREAX@2']='0', ['WORKAREAY@2']='0', ['WORKAREAWIDTH@2']='1536', ['WORKAREAHEIGHT@2']='864',
            PreferredUiScale='1.125', UiScale='1.125', LaptopUiScale='0.95',
            LayoutPlacement='external', ['@']=root..'/@Resources/',
            LayoutStateFile=scratch..'/drift-Display.inc',
            MonitorSnapshotFile=scratch..'/drift-monitors.txt'
        }
        local prevSkin = SKIN
        SKIN = {GetVariable=function(_, k, d) return driftVars[k] or d end}
        function SKIN:Bang(...) driftCalls[#driftCalls+1] = {...} end
        local t = 2000
        os.time = function() return t end
        local snap = ('UPDATED=%d\nAA\texternal\t1\t100\t0\t0\t1920\t1040\t0\nBB\tlaptop\t0\t125\t0\t0\t1536\t864\t0\nSKINS=1\nSKIN\tSystem\t1\nSKIN\tBattery\t1\nSKIN\tGames\t1\n'):format(t)
        check(store.write(driftVars.MonitorSnapshotFile, snap), 'Drift monitor fixture failed')
        dofile(root .. '/@Resources/Layout.lua')
        Update()
        local refreshOrder = {}
        for _, c in ipairs(driftCalls) do
            if c[1] == '!Refresh' then refreshOrder[#refreshOrder+1] = c[2] end
        end
        check(#refreshOrder == 3 and refreshOrder[3] == 'SlateHUD\\System',
            'syncArea did not refresh SlateHUD\\System last among visible skins')

        driftVars.LayoutPlacement = 'laptop'
        Update()
        local beforeDrift = #driftCalls
        Update()
        local movedSystem, refreshedSelf = false, 0
        for i = beforeDrift + 1, #driftCalls do
            local c = driftCalls[i]
            if c[1] == '!Move' and c[4] == 'SlateHUD\\System' then movedSystem = true end
            if c[1] == '!Refresh' and c[2] == 'SlateHUD\\System' then refreshedSelf = refreshedSelf + 1 end
        end
        check(movedSystem and refreshedSelf == 1,
            'Self-scale drift recovery did not move skins and refresh SlateHUD\\System once')

        local beforeNoLoop = #driftCalls
        Update()
        local loopRefreshes = 0
        for i = beforeNoLoop + 1, #driftCalls do
            if driftCalls[i][1] == '!Refresh' then loopRefreshes = loopRefreshes + 1 end
        end
        check(loopRefreshes == 0, 'Self-scale drift recovery looped when UiScale had not yet reloaded')

        driftVars.UiScale = '0.95'
        dofile(root .. '/@Resources/Layout.lua')
        local beforeSettled = #driftCalls
        Update()
        local settledRefreshes = 0
        for i = beforeSettled + 1, #driftCalls do
            if driftCalls[i][1] == '!Refresh' then settledRefreshes = settledRefreshes + 1 end
        end
        check(settledRefreshes == 0, 'Settled laptop UiScale still triggered !Refresh')
        SKIN = prevSkin
    end
    do
        -- Mixed-DPI matching beyond 64px drift (left-of-primary, stacked, 3-monitor chain, stale unplug) + case-insensitive LayoutPlacement.
        local dpiCalls = {}
        local dpiVars = {
            PWORKAREAX='0', PWORKAREAY='0', PWORKAREAWIDTH='1920', PWORKAREAHEIGHT='1040',
            ['WORKAREAX@2']='-1707', ['WORKAREAY@2']='0', ['WORKAREAWIDTH@2']='1707', ['WORKAREAHEIGHT@2']='1067',
            PreferredUiScale='1.125', UiScale='1.125', LaptopUiScale='0.95',
            LayoutPlacement='Laptop', ['@']=root..'/@Resources/',
            LayoutStateFile=scratch..'/dpi-Display.inc',
            MonitorSnapshotFile=scratch..'/dpi-monitors.txt'
        }
        local prevSkin = SKIN
        SKIN = {GetVariable=function(_, k, d) return dpiVars[k] or d end}
        function SKIN:Bang(...) dpiCalls[#dpiCalls+1] = {...} end
        local t = 3000
        os.time = function() return t end
        -- Case-insensitive LayoutPlacement='Laptop' + left-of-primary 150% monitor (853px origin drift).
        local leftSnap = ('UPDATED=%d\nAA\texternal\t1\t100\t0\t0\t1920\t1040\t0\nBB\tlaptop\t0\t150\t-2560\t0\t2560\t1600\t0\n'):format(t)
        check(store.write(dpiVars.MonitorSnapshotFile, leftSnap), 'Left-of-primary DPI fixture failed')
        dofile(root .. '/@Resources/Layout.lua')
        Update(); Update()
        local leftState = store.read(dpiVars.LayoutStateFile)
        check(leftState:find('LayoutWorkWidth=1707\nLayoutWorkHeight=1067\nLayoutWorkX=-1707\nLayoutWorkY=0\nLayoutDisplayId=BB\nLayoutDisplayRole=laptop\n', 1, true),
            'Left-of-primary mixed-DPI (>64px drift) or case-insensitive LayoutPlacement=Laptop failed: ' .. tostring(leftState))
        -- Case-insensitive LayoutPlacement='EXTERNAL'.
        dpiVars.LayoutPlacement = 'EXTERNAL'
        Update(); Update()
        check(store.read(dpiVars.LayoutStateFile):find('LayoutDisplayId=AA\nLayoutDisplayRole=external\n', 1, true),
            'Case-insensitive LayoutPlacement=EXTERNAL failed')
        -- Stacked below scaled primary (Rainmeter 100% virtualized, 720px Y drift).
        dpiVars.PWORKAREAWIDTH, dpiVars.PWORKAREAHEIGHT = '2560', '1400'
        dpiVars['WORKAREAX@2'], dpiVars['WORKAREAY@2'], dpiVars['WORKAREAWIDTH@2'], dpiVars['WORKAREAHEIGHT@2'] = '640', '1440', '1536', '864'
        dpiVars.LayoutPlacement = 'laptop'
        t = 3005
        local stackSnap = ('UPDATED=%d\nAA\texternal\t1\t150\t0\t0\t3840\t2100\t0\nBB\tlaptop\t0\t125\t960\t2160\t1920\t1080\t0\n'):format(t)
        check(store.write(dpiVars.MonitorSnapshotFile, stackSnap), 'Stacked DPI fixture failed')
        Update(); Update()
        local stackState = store.read(dpiVars.LayoutStateFile)
        check(stackState:find('LayoutWorkWidth=1536\nLayoutWorkHeight=864\nLayoutWorkX=640\nLayoutWorkY=1440\nLayoutDisplayId=BB\nLayoutDisplayRole=laptop\n', 1, true),
            'Stacked mixed-DPI (>64px drift) matching failed: ' .. tostring(stackState))
        -- 3-monitor chain where the 3rd monitor origin shifts 384px due to the middle scaled laptop.
        dpiVars.PWORKAREAWIDTH, dpiVars.PWORKAREAHEIGHT = '1920', '1040'
        dpiVars['WORKAREAX@2'], dpiVars['WORKAREAY@2'], dpiVars['WORKAREAWIDTH@2'], dpiVars['WORKAREAHEIGHT@2'] = '1920', '0', '1536', '864'
        dpiVars['WORKAREAX@3'], dpiVars['WORKAREAY@3'], dpiVars['WORKAREAWIDTH@3'], dpiVars['WORKAREAHEIGHT@3'] = '3456', '0', '1920', '1080'
        dpiVars.LayoutExternalId = 'CC'
        dpiVars.LayoutPlacement = 'external'
        t = 3010
        local chainSnap = ('UPDATED=%d\nAA\texternal\t1\t100\t0\t0\t1920\t1040\t0\nBB\tlaptop\t0\t125\t1920\t0\t1920\t1080\t0\nCC\texternal\t0\t100\t3840\t0\t1920\t1080\t0\n'):format(t)
        check(store.write(dpiVars.MonitorSnapshotFile, chainSnap), '3-monitor chain fixture failed')
        Update(); Update()
        local chainState = store.read(dpiVars.LayoutStateFile)
        check(chainState:find('LayoutWorkWidth=1920\nLayoutWorkHeight=1080\nLayoutWorkX=3456\nLayoutWorkY=0\nLayoutDisplayId=CC\nLayoutDisplayRole=external\n', 1, true),
            '3-monitor mixed-DPI chain (>64px drift) matching failed: ' .. tostring(chainState))
        -- Stale unplug rejection: left-of-primary laptop unplugged, unrelated display on right.
        dpiVars['WORKAREAX@2'], dpiVars['WORKAREAY@2'], dpiVars['WORKAREAWIDTH@2'], dpiVars['WORKAREAHEIGHT@2'] = '1920', '0', '1280', '1024'
        dpiVars['WORKAREAX@3'], dpiVars['WORKAREAY@3'], dpiVars['WORKAREAWIDTH@3'], dpiVars['WORKAREAHEIGHT@3'] = nil, nil, nil, nil
        dpiVars.LayoutExternalId = nil
        dpiVars.LayoutPlacement = 'laptop'
        t = 3015
        local unplugSnap = ('UPDATED=%d\nAA\texternal\t1\t100\t0\t0\t1920\t1040\t0\nBB\tlaptop\t0\t125\t-1920\t0\t1920\t1080\t0\n'):format(t)
        check(store.write(dpiVars.MonitorSnapshotFile, unplugSnap), 'Stale unplug fixture failed')
        t = 3025 -- stale (>4s)
        dofile(root .. '/@Resources/Layout.lua')
        Update(); Update()
        local unplugState = store.read(dpiVars.LayoutStateFile)
        check(unplugState:find('LayoutDisplayId=AA\nLayoutDisplayRole=external\n', 1, true),
            'Stale unplugged laptop falsely matched an unrelated display: ' .. tostring(unplugState))
        -- ContextMenu suite slots 6-8 propagate LayoutPlacement via !SetVariableGroup.
        local cm = dofile(root .. '/@Resources/ContextMenu.lua')
        for slot = 6, 8 do
            local act = cm.suiteItems[slot][2]
            check(act:find('[!SetVariableGroup LayoutPlacement ', 1, true) and act:find(' SlateHUD]', 1, true),
                'ContextMenu slot ' .. slot .. ' missing !SetVariableGroup SlateHUD propagation')
        end
        -- Occupancy '2' (maximized covering full monitor bounds) only moves layout when LayoutMoveOnMaximized=1,
        -- and never pauses Visualizer (stabilize without includeMaximized).
        local ds = dofile(root .. '/@Resources/DisplayState.lua')
        local visState = {active = false}
        local extMax = {id = 'AA', occupancy = '2'}
        local extFull = {id = 'AA', occupancy = '1'}
        check(not ds.stabilize(visState, extMax, 4000) and not ds.stabilize(visState, extMax, 4002),
            'Visualizer stabilize paused on maximized-only occupancy (2)')
        check(not ds.stabilize(visState, extFull, 4003) and ds.stabilize(visState, extFull, 4005),
            'Visualizer stabilize failed to pause on true fullscreen occupancy (1)')
        check(ds.stabilize(visState, extMax, 4006) and not ds.stabilize(visState, extMax, 4008),
            'Visualizer stabilize did not resume when exiting true fullscreen to maximized')
        dpiVars.PWORKAREAWIDTH, dpiVars.PWORKAREAHEIGHT = '1920', '1080'
        dpiVars['WORKAREAX@2'], dpiVars['WORKAREAY@2'], dpiVars['WORKAREAWIDTH@2'], dpiVars['WORKAREAHEIGHT@2'] = '1920', '0', '1920', '1080'
        dpiVars.LayoutPlacement = 'auto'
        dpiVars.LayoutMoveOnMaximized = '0'
        dofile(root .. '/@Resources/Layout.lua')
        for time = 4010, 4012 do
            t = time
            check(store.write(dpiVars.MonitorSnapshotFile,
                ('UPDATED=%d\nAA\texternal\t1\t100\t0\t0\t1920\t1080\t2\nBB\tlaptop\t0\t100\t1920\t0\t1920\t1080\t0\n'):format(t)),
                'Maximized fixture failed')
            Update(); Update()
        end
        check(store.read(dpiVars.LayoutStateFile):find('LayoutDisplayId=AA\nLayoutDisplayRole=external\n', 1, true),
            'LayoutMoveOnMaximized=0 moved suite on maximized window')
        dpiVars.LayoutMoveOnMaximized = '1'
        for time = 4013, 4015 do
            t = time
            check(store.write(dpiVars.MonitorSnapshotFile,
                ('UPDATED=%d\nAA\texternal\t1\t100\t0\t0\t1920\t1080\t2\nBB\tlaptop\t0\t100\t1920\t0\t1920\t1080\t0\n'):format(t)),
                'Maximized opt-in fixture failed')
            Update(); Update()
        end
        check(store.read(dpiVars.LayoutStateFile):find('LayoutDisplayId=BB\nLayoutDisplayRole=laptop\n', 1, true),
            'LayoutMoveOnMaximized=1 did not move suite to laptop on maximized window')
        SKIN = prevSkin
    end
    os.time=realTime
    print('PASS: Fitted single-row laptop layouts, unchanged external size, monitor offsets, display-change refresh and no refresh loop')
end

function TestGpu(root,scratch)
    local function check(v,m) if not v then error(m,2) end end
    dofile(root .. '/@Resources/System.lua')
    local gpu=ParseGpu('0, 0, 8192, -1, -1, -1\nUPDATED=1000',1005)
    check(gpu and gpu[1]==0 and gpu[3]==8192,'Valid idle GPU or unsupported optional sensors rejected')
    local pf=ParsePageFile('0, 0, 8192, -1, -1, -1\nUPDATED=1000\nPAGEFILE=536870912,2147483648',1005)
    check(pf and math.abs(pf.used-0.5)<0.001 and math.abs(pf.total-2.0)<0.001 and math.abs(pf.pct-25)<0.001,'Valid pagefile sample rejected')
    check(ParsePageFile('0, 0, 8192, -1, -1, -1\nUPDATED=900\nPAGEFILE=536870912,2147483648',1005)==nil,'Stale pagefile sample accepted')
    check(ParsePageFile('0, 0, 8192, -1, -1, -1\nUPDATED=1000\nPAGEFILE=3000,2000',1005)==nil,'Invalid pagefile sample accepted')
    for _,text in ipairs({'0,0,6144,0,0,-1','-1,-1,-1,-1,-1,-1\nUPDATED=1000',
        '101,10,8192,40,20,0\nUPDATED=1000','20,9000,8192,40,20,0\nUPDATED=1000',
        '1,2,0,40,20,0\nUPDATED=1000','1,2,8192,40,20,x\nUPDATED=1000',
        '1,2,8192,40,20,0\nUPDATED=900','1,2,8192,40,20,0\nUPDATED=1100'}) do
        check(ParseGpu(text,1005)==nil,'Bad/stale telemetry accepted: '..text)
    end
    local store=dofile(root .. '/@Resources/FileStore.lua')
    local sysDir=scratch .. '/sys/'
    local gpuPath=scratch .. '/gpu.txt'
    local varsFile=scratch .. '/Variables.inc'
    check(store.write(varsFile,'[Variables]\nSysHistory=0\n'),'System variables fixture failed')
    local now=os.time()
    check(store.write(gpuPath,('25, 2048, 8192, 55, 45, 30\nUPDATED=%d'):format(now)),'GPU fixture failed')
    local vars={['@']=scratch .. '/',WarnUsage='80',CritUsage='95',WarnTemp='75',CritTemp='85',WarnMem='80',CritMem='92',SysHistory='0',StatCardStyle='classic'}
    local measures={measureCPU=30,measureRAMPct=50,measureSWAPPct=40}
    local options,calls={},{}
    local realOpen=io.open
    io.open=function(p,m) if p==scratch .. '/Cache/gpu.txt' then return realOpen(gpuPath,m) end return realOpen(p,m) end
    SKIN={
        GetVariable=function(_,k,d) return vars[k] or d end,
        GetMeasure=function(_,k) return {GetValue=function() return measures[k] end} end,
        Bang=function(_,cmd,a,b,c,d)
            calls[#calls+1]={cmd,a,b,c,d}
            if cmd=='!SetOption' then options[a]=options[a] or {}; options[a][b]=c
            elseif cmd=='!SetVariable' then vars[a]=b end
        end
    }
    Update()
    check(options.meterBarGPU.BarColor=='#colorBar#' and options.meterBarCPU.BarColor=='#colorBar#','Normal GPU/CPU bar did not use #colorBar#')
    local count=#calls
    Update()
    check(#calls==count,'Unchanged System telemetry reissued UI bangs')
    measures.measureCPU=85; measures.measureRAMPct=95; Update()
    check(options.meterBarCPU.BarColor=='#ColorWarn#' and options.meterBarRAM.BarColor=='#ColorCrit#','CPU/RAM threshold severity did not update')
    check(store.write(gpuPath,('55, 2048, 8192, 55, 45, 30\nUPDATED=%d\nPAGEFILE=1932735283,2147483648'):format(now)),'Active GPU fixture failed')
    Update()
    check(vars.PagefilePct=='90.0','Active pagefile sample did not publish PagefilePct')
    check(options.meterValueSWAP.Text=='90% (1.8 / 2.0 GB)' and options.meterBarSWAP.BarColor=='#ColorWarn#','Pagefile used/total GB and severity did not update')
    check(vars.GpuUsage=='55' and options.meterHistory.MeasureName2=='measureGPU' and
        options.meterHistory.LineColor2=='130,170,255,235' and
        options.meterHistoryLabel.Text=='Recent load (CPU / GPU)',
        'Active GPU sample was not bound to history chart')
    check(store.write(gpuPath,('55, 2048, 8192, 55, 45, 30\nUPDATED=%d\nPAGEFILE=1932735283,2147483648'):format(now - 20)),'Expired GPU fixture failed')
    Update()
    check(vars.PagefilePct=='-1','Expired pagefile sample did not reset PagefilePct')
    check(options.meterValueSWAP.Text=='[measureSWAPPct:0]%' and options.meterBarSWAP.BarColor=='#colorBar#','Expired pagefile sample did not fall back to measureSWAPPct')
    check(options.meterValueGPU.Text=='Unavailable' and options.meterHistory.MeasureName2=='' and
        options.meterHistory.LineColor2=='0,0,0,0' and
        options.meterHistoryLabel.Text=='Recent load (CPU / GPU unavailable)',
        'Expired GPU sample was graphed as 0% instead of marking GPU history unavailable')
    check(store.write(gpuPath,('0, 1024, 8192, 40, 15, 0\nUPDATED=%d'):format(now)),'Idle GPU fixture failed')
    Update()
    check(options.meterValueGPU.Text=='0% (40[\\x00B0]C [\\x00B7] 15W)' and vars.GpuUsage=='0' and
        options.meterHistory.MeasureName2=='measureGPU' and
        options.meterHistory.LineColor2=='130,170,255,235' and
        options.meterHistoryLabel.Text=='Recent load (CPU / GPU)',
        'Genuine 0% idle GPU reading was not restored to history chart')
    vars.ColorHistory2='255,90,200,245'; Update()
    check(options.meterHistory.LineColor2=='255,90,200,245','Themed ColorHistory2 override did not apply to history chart')
    vars.ColorHistory2=nil; Update()
    ToggleHistory()
    io.open=realOpen
    check(vars.SysHistory=='1','System history toggle did not update variable')
    local lastWrite = calls[#calls - 2]
    check(lastWrite and lastWrite[1]=='!WriteKeyValue' and lastWrite[3]=='SysHistory' and
        lastWrite[5]==scratch..'/UserSettings.inc','System history toggle did not write to UserSettings.inc')
    check((store.read(scratch..'/UserSettings.inc') or ''):find('[Variables]',1,true),'System history toggle did not initialize UserSettings.inc')
    ToggleAnimations()
    check(vars.UiAnimations=='1','System animations toggle did not update variable')
    local animWrite = calls[#calls - 2]
    check(calls[#calls] and calls[#calls][1]=='!RefreshGroup' and calls[#calls][2]=='SlateHUD','System animations toggle did not refresh SlateHUD group')
    check(animWrite and animWrite[1]=='!WriteKeyValue' and animWrite[3]=='UiAnimations' and
        animWrite[5]==scratch..'/UserSettings.inc','System animations toggle did not write to UserSettings.inc')
    do
        local tempVal, tempName, tempSrc = ParseCpuTemp(('0, 0, 8192, 40, 10, 0\nUPDATED=%d\nCPUTEMP=64.5|CPU Package'):format(now), now)
        check(tempVal and math.abs(tempVal - 64.5) < 0.01 and tempName == 'CPU Package' and tempSrc == 'LHM', 'Valid legacy CPUTEMP line rejected')
        local hwVal, hwName, hwSrc = ParseCpuTemp(('UPDATED=%d\nCPUTEMP=67.5|CPU (Tctl/Tdie)|HWiNFO'):format(now), now)
        check(hwVal and math.abs(hwVal - 67.5) < 0.01 and hwName == 'CPU (Tctl/Tdie)' and hwSrc == 'HWiNFO', 'HWiNFO CPUTEMP line rejected')
        local abVal, abName, abSrc = ParseCpuTemp(('UPDATED=%d\nCPUTEMP=62|CPU temperature|Afterburner'):format(now), now)
        check(abVal and math.abs(abVal - 62) < 0.01 and abName == 'CPU temperature' and abSrc == 'Afterburner', 'Afterburner CPUTEMP line rejected')
        check(ParseCpuTemp(('UPDATED=%d\nCPUTEMP=64.5|CPU Package'):format(now - 20), now) == nil, 'Stale CPUTEMP sample accepted')
        check(ParseCpuTemp(('UPDATED=%d\nCPUTEMP=20|Distance to TjMax'):format(now), now) == nil, 'Distance to TjMax was treated as CPU temp')
        check(ParseCpuTemp(('UPDATED=%d\nCPUTEMP=999|CPU Package'):format(now), now) == nil, 'Out-of-range CPUTEMP accepted')

        local pVal, pName, pSrc = ParseCpuPower(('UPDATED=%d\nCPUPOWER=42.7|CPU Package Power|HWiNFO'):format(now), now)
        check(pVal and math.abs(pVal - 42.7) < 0.01 and pName == 'CPU Package Power' and pSrc == 'HWiNFO', 'Valid CPUPOWER line rejected')
        check(ParseCpuPower(('UPDATED=%d\nCPUPOWER=42.7|CPU Package Power|HWiNFO'):format(now - 20), now) == nil, 'Stale CPUPOWER sample accepted')
        check(ParseCpuPower(('UPDATED=%d\nCPUPOWER=2500|CPU Package Power|HWiNFO'):format(now), now) == nil, 'Out-of-range CPUPOWER accepted')

        local lhmParsed = ParseLhmGpu(('UPDATED=%d\nLHMGPU=42, 2048, 8192, 61, 145, 1450, RPM'):format(now), now)
        check(lhmParsed and lhmParsed.usage == 42 and lhmParsed.usedMiB == 2048 and lhmParsed.totalMiB == 8192 and
            lhmParsed.tempC == 61 and lhmParsed.powerW == 145 and lhmParsed.fan == 1450 and lhmParsed.fanUnit == 'RPM' and lhmParsed.provider == 'LHM',
            'Valid legacy LHMGPU snapshot parsing failed')
        local extParsed = ParseExternalGpu(('UPDATED=%d\nEXTGPU=74, 6144, 16384, 66, 245, 52, %%, Afterburner'):format(now), now)
        check(extParsed and extParsed.usage == 74 and extParsed.usedMiB == 6144 and extParsed.totalMiB == 16384 and
            extParsed.tempC == 66 and extParsed.powerW == 245 and extParsed.fan == 52 and extParsed.fanUnit == '%' and extParsed.provider == 'Afterburner',
            'Valid EXTGPU Afterburner snapshot parsing failed')
        check(ParseExternalGpu(('UPDATED=%d\nEXTGPU=42, 2048, 8192, 61, 145, 1450, RPM, HWiNFO'):format(now - 20), now) == nil,
            'Stale EXTGPU snapshot accepted')

        local origOpen = io.open
        io.open = function(p, m) if p == scratch .. '/Cache/gpu.txt' then return origOpen(gpuPath, m) end return origOpen(p, m) end

        -- auto + SysLhmEnabled=1 combines healthy NVML GPU with LHM CPU temp.
        vars.SysSensorProvider = 'auto'; vars.SysLhmEnabled = '1'
        measures.measureCPU = 30
        check(store.write(gpuPath, ('10, 1024, 8192, 45, 25, 0\nUPDATED=%d\nCPUTEMP=88|CPU Package'):format(now)), 'Active NVML+LHM fixture failed')
        Update()
        check(options.meterValueCPU.Text == '30% (88[\\x00B0]C)' and options.meterBarCPU.BarColor == '#ColorCrit#',
            'LHM CPU temp display or WarnTemp/CritTemp severity failed')
        vars.AlertSymbols = '1'
        Update()
        check(options.meterValueCPU.Text == '30% (88[\\x00B0]C) !!',
            'AlertSymbols=1 did not append critical marker to CPU text')
        vars.AlertSymbols = '0'
        check(options.meterValueCPU.ToolTipText == 'LHM: CPU Package (88[\\x00B0]C)', 'LHM CPU temp tooltip incorrect')
        check(options.meterValueGPU.Text == '10% (45[\\x00B0]C [\\x00B7] 25W)', 'Auto provider dropped healthy NVML GPU')

        -- auto + SysLhmEnabled=1 with both CPUTEMP and CPUPOWER renders inline temp + watt and combined tooltip.
        check(store.write(gpuPath, ('10, 1024, 8192, 45, 25, 0\nUPDATED=%d\nCPUTEMP=70|CPU Package|LHM\nCPUPOWER=35.4|CPU Package|LHM'):format(now)), 'NVML+LHM CPU temp+power fixture failed')
        Update()
        check(options.meterValueCPU.Text == '30% (70[\\x00B0]C [\\x00B7] 35W)', 'CPU temp+power inline text incorrect')
        check(options.meterValueCPU.ToolTipText == 'LHM: CPU Package (70[\\x00B0]C)#CRLF#CPU power: 35 W (CPU Package)', 'CPU temp+power tooltip incorrect')

        -- CPU power-only (without temp) and GPU power-only (without temp) render gracefully.
        check(store.write(gpuPath, ('10, 1024, 8192, -1, 45, 0\nUPDATED=%d\nCPUPOWER=28|CPU power|Afterburner'):format(now)), 'Power-only fixture failed')
        Update()
        check(options.meterValueCPU.Text == '30% (28W)' and options.meterValueCPU.ToolTipText == 'MSI Afterburner: CPU power (28 W)', 'CPU power-only text or tooltip incorrect')
        check(options.meterValueGPU.Text == '10% (45W)', 'GPU power-only inline text incorrect')

        -- auto + SysLhmEnabled=0 ignores LHM lines even if present in gpu.txt.
        vars.SysLhmEnabled = '0'
        Update()
        check(options.meterValueCPU.Text == '%1%', 'Disabled SysLhmEnabled still displayed CPUTEMP in auto mode')

        -- NVML absent/unavailable -> auto + SysLhmEnabled=1 falls back to LHM GPU (AMD/Intel support).
        vars.SysLhmEnabled = '1'
        check(store.write(gpuPath, ('-1, -1, -1, -1, -1, -1\nUPDATED=%d\nCPUTEMP=65|Core (Tctl/Tdie)\nLHMGPU=42, 2048, 8192, 61, 145, 1450, RPM'):format(now)),
            'Unavailable NVML + LHM GPU fixture failed')
        Update()
        check(options.meterValueGPU.Text == '42% (61[\\x00B0]C [\\x00B7] 145W)' and options.meterValueVRAM.Text == '25% (2.0 / 8.0 GB)',
            'Auto fallback to LHM GPU failed')
        check(options.meterValueGPU.ToolTipText:find('Source: LibreHardwareMonitor', 1, true) and
            options.meterValueGPU.ToolTipText:find('145 W', 1, true) and
            options.meterValueGPU.ToolTipText:find('1450 RPM', 1, true), 'LHM GPU tooltip/units incorrect')
        check(vars.GpuUsage == '42' and options.meterHistory.MeasureName2 == 'measureGPU',
            'LHM GPU usage did not feed GPU history graph')

        -- Partial LHM GPU (usage present, VRAM total unavailable) keeps GPU alive and marks VRAM Unavailable.
        check(store.write(gpuPath, ('-1, -1, -1, -1, -1, -1\nUPDATED=%d\nLHMGPU=42, 2048, -1, 61, -1, -1, %%'):format(now)),
            'Partial LHM GPU fixture failed')
        Update()
        check(options.meterValueGPU.Text == '42% (61[\\x00B0]C)' and options.meterValueVRAM.Text == 'Unavailable' and
            options.meterBarVRAM.BarColor == '#ColorMuted#', 'Partial LHM GPU without VRAM total did not handle VRAM gracefully')

        -- LHM offline/absent in lhm mode must never fall back to 0°C / 0%.
        vars.SysSensorProvider = 'lhm'
        check(store.write(gpuPath, ('-1, -1, -1, -1, -1, -1\nUPDATED=%d'):format(now)), 'Offline LHM fixture failed')
        Update()
        check(options.meterValueCPU.Text == '%1%' and options.meterBarCPU.BarColor == '#colorBar#',
            'Offline LHM CPU temp was not cleared cleanly')
        check(options.meterValueGPU.Text == 'Unavailable' and options.meterBarGPU.BarColor == '#ColorMuted#' and
            vars.GpuUsage == '0' and options.meterHistory.MeasureName2 == '',
            'Offline LHM GPU displayed 0% instead of Unavailable')

        -- Explicit nvml provider ignores LHM even when LHM lines are present.
        check(store.write(gpuPath, ('-1, -1, -1, -1, -1, -1\nUPDATED=%d\nCPUTEMP=88|CPU Package\nCPUPOWER=35|CPU Package\nLHMGPU=42, 2048, 8192, 61, 145, 55, %%'):format(now)),
            'Explicit nvml ignore fixture failed')
        vars.SysSensorProvider = 'nvml'
        Update()
        check(options.meterValueCPU.Text == '%1%' and options.meterValueGPU.Text == 'Unavailable',
            'Explicit nvml mode still used LHM readings')

        -- Explicit hwinfo / afterburner tooltips and isolation
        vars.SysSensorProvider = 'hwinfo'
        check(store.write(gpuPath, ('-1, -1, -1, -1, -1, -1\nUPDATED=%d\nCPUTEMP=68|CPU (Tctl/Tdie)|HWiNFO\nCPUPOWER=52|CPU Package Power|HWiNFO\nEXTGPU=63, 4096, 16384, 64, 210, 48, %%, HWiNFO'):format(now)),
            'HWiNFO fixture failed')
        Update()
        check(options.meterValueCPU.Text == '30% (68[\\x00B0]C [\\x00B7] 52W)', 'HWiNFO CPU temp+power text incorrect')
        check(options.meterValueCPU.ToolTipText == 'HWiNFO: CPU (Tctl/Tdie) (68[\\x00B0]C)#CRLF#CPU power: 52 W (CPU Package Power)', 'HWiNFO CPU tooltip incorrect')
        check(options.meterValueGPU.ToolTipText:find('Source: HWiNFO', 1, true), 'HWiNFO GPU tooltip incorrect')

        -- Explicit afterburner provider ignores HWiNFO snapshot data
        vars.SysSensorProvider = 'afterburner'
        Update()
        check(options.meterValueCPU.Text == '%1%' and options.meterValueGPU.Text == 'Unavailable',
            'Explicit afterburner mode still used HWiNFO readings')

        check(store.write(gpuPath, ('-1, -1, -1, -1, -1, -1\nUPDATED=%d\nCPUTEMP=62|CPU temperature|Afterburner\nEXTGPU=74, 6144, 16384, 66, 245, 52, %%, Afterburner'):format(now)),
            'Afterburner fixture failed')
        Update()
        check(options.meterValueCPU.ToolTipText == 'MSI Afterburner: CPU temperature (62[\\x00B0]C)', 'Afterburner CPU tooltip incorrect')
        check(options.meterValueGPU.ToolTipText:find('Source: MSI Afterburner', 1, true), 'Afterburner GPU tooltip incorrect')

        -- Menu actions persist to UserSettings.inc and cycle auto -> hwinfo -> afterburner -> lhm -> nvml -> auto.
        local beforeLhm = #calls
        vars.SysLhmEnabled = '0'; ToggleLhm()
        check(vars.SysLhmEnabled == '1', 'ToggleLhm did not enable SysLhmEnabled')
        check(options.Rainmeter and options.Rainmeter.ContextTitle15 == 'Toggle external sensors (On)',
            'ToggleLhm did not update ContextTitle15 state')
        local wroteLhm = false
        for i = beforeLhm + 1, #calls do
            local c = calls[i]
            if c[1] == '!WriteKeyValue' and c[3] == 'SysLhmEnabled' and c[4] == '1' and
                c[5] == scratch .. '/UserSettings.inc' then
                wroteLhm = true
            end
        end
        check(wroteLhm, 'ToggleLhm did not write to UserSettings.inc')
        check(store.write(gpuPath, ('10, 1024, 8192, 45, 25, 0\nUPDATED=%d'):format(now)),
            'NVML transition fixture failed')
        vars.SysSensorProvider = 'auto'; vars.SysLhmEnabled = '0'; Update()
        check(options.Rainmeter.ContextTitle13 == 'Toggle CPU/GPU history (On)' and
            options.Rainmeter.ContextTitle14 == 'Toggle UI animations (On)' and
            options.Rainmeter.ContextTitle15 == 'Toggle external sensors (Off)' and
            options.Rainmeter.ContextTitle16 == 'Sensor priority: Auto',
            'System context menu titles did not reflect live state')
        CycleSensorProvider()
        check(vars.SysSensorProvider == 'hwinfo' and vars.SysLhmEnabled == '0',
            'CycleSensorProvider did not advance auto -> hwinfo without mutating SysLhmEnabled')
        check(options.Rainmeter.ContextTitle16 == 'Sensor priority: HWiNFO' and
            options.meterValueGPU.Text == 'Checking...',
            'CycleSensorProvider auto -> hwinfo missed live label or Checking transition grace')
        CycleSensorProvider()
        check(vars.SysSensorProvider == 'afterburner' and
            options.Rainmeter.ContextTitle16 == 'Sensor priority: Afterburner' and
            options.meterValueGPU.Text == 'Checking...',
            'CycleSensorProvider hwinfo -> afterburner missed live label or Checking transition grace')
        CycleSensorProvider()
        check(vars.SysSensorProvider == 'lhm' and
            options.Rainmeter.ContextTitle16 == 'Sensor priority: LHM' and
            options.meterValueGPU.Text == 'Checking...',
            'CycleSensorProvider afterburner -> lhm missed live label or Checking transition grace')
        CycleSensorProvider()
        check(vars.SysSensorProvider == 'nvml' and
            options.Rainmeter.ContextTitle16 == 'Sensor priority: NVML' and
            options.meterValueGPU.Text == '10% (45[\\x00B0]C [\\x00B7] 25W)',
            'CycleSensorProvider did not advance lhm -> nvml')
        CycleSensorProvider()
        check(vars.SysSensorProvider == 'auto' and
            options.Rainmeter.ContextTitle16 == 'Sensor priority: Auto',
            'CycleSensorProvider did not wrap nvml -> auto')
        vars.PreferredUiScale = '1.125'; vars.CardOpacity = '85'; vars.LayoutPlacement = 'auto'
        vars.CurrentTheme = 'Cyberpunk'; vars.AcrylicBlur = 'None'
        Update()
        check(options.Rainmeter.ContextTitle == 'Size: Compact' and
            options.Rainmeter.ContextTitle2 == '* Size: Readable' and
            options.Rainmeter.ContextTitle5 == '* Background: Frosted Glass' and
            options.Rainmeter.ContextTitle6 == '* Display: Auto' and
            options.Rainmeter.ContextTitle11 == '* Blur: Off',
            'System suite menu presets did not mark active choices with * ')
        OpenThemeMenu()
        check(options.Rainmeter.ContextTitle3 == '* Cyberpunk' and
            options.Rainmeter.ContextTitle10 == '' and
            calls[#calls][1] == '!SkinCustomMenu',
            'OpenThemeMenu did not list all 9 themes or mark active theme')
        local beforeSetTheme = #calls
        SetTheme('TokyoNight')
        local wroteTheme, refreshedSuite = false, false
        for i = beforeSetTheme + 1, #calls do
            local c = calls[i]
            if c[1] == '!WriteKeyValue' and c[3] == 'CurrentTheme' and c[4] == 'TokyoNight' and
                c[5] == scratch .. '/UserSettings.inc' then wroteTheme = true end
            if c[1] == '!RefreshGroup' and c[2] == 'SlateHUD' then refreshedSuite = true end
        end
        check(wroteTheme and refreshedSuite and vars.CurrentTheme == 'TokyoNight',
            'SetTheme did not persist CurrentTheme and refresh SlateHUD')
        SuiteMenu()
        check(options.Rainmeter.ContextTitle11 == '* Blur: Off' and options.Rainmeter.ContextTitle12 == '---' and
            options.Rainmeter.ContextTitle16 == 'Sensor priority: Auto' and options.Rainmeter.ContextTitle17 == '' and
            calls[#calls][1] == '!SkinMenu',
            'System SuiteMenu did not restore freed slots 1..16 cleanly')
        vars.PreferredUiScale = nil; vars.CardOpacity = nil; vars.LayoutPlacement = nil
        vars.CurrentTheme = nil; vars.AcrylicBlur = nil

        -- Plugin bridge MeasureGpuBridge is preferred when non-empty and falls back when empty.
        vars.SysSensorProvider = 'auto'; vars.SysLhmEnabled = '0'
        local prevMeasure = SKIN.GetMeasure
        SKIN.GetMeasure = function(_, name)
            if name == 'MeasureGpuBridge' then
                return {GetStringValue = function() return ('37, 1536, 8192, 58, 95, 40\nUPDATED=%d'):format(now) end}
            end
            return prevMeasure(_, name)
        end
        io.open = function(p, m)
            if p == scratch .. '/Cache/gpu.txt' then error('System.lua opened disk gpu.txt while MeasureGpuBridge had data') end
            return origOpen(p, m)
        end
        Update()
        check(vars.GpuUsage == '37' and options.meterValueGPU.Text:find('37%', 1, true) ~= nil,
            'System.lua did not consume MeasureGpuBridge snapshot')
        SKIN.GetMeasure = prevMeasure
        io.open = origOpen

        -- Battery-paused NVML displays Paused (battery) and swapMeasureDisabled toggles cleanly.
        vars.SysSensorProvider = 'auto'; vars.SysLhmEnabled = '0'
        check(store.write(gpuPath, ('-1, -1, -1, -1, -1, -1\nUPDATED=%d\nPAGEFILE=536870912,2147483648\nGPUPAUSED=battery'):format(now)),
            'Battery-paused GPU fixture failed')
        local origOpen2 = io.open
        io.open = function(p, m) if p == scratch .. '/Cache/gpu.txt' then return origOpen2(gpuPath, m) end return origOpen2(p, m) end
        Update()
        check(options.meterValueGPU.Text == 'Paused (battery)' and options.meterValueVRAM.Text == 'Paused' and
            vars.GpuUsage == '0' and options.meterHistoryLabel.Text == 'Recent load (CPU / GPU paused)',
            'Battery-paused GPU state did not render Paused (battery)')
        local disabledSwap, enabledSwap = false, false
        for _, c in ipairs(calls) do
            if c[1] == '!DisableMeasure' and c[2] == 'measureSWAP' then disabledSwap = true end
        end
        check(disabledSwap, 'System.lua did not disable redundant measureSWAP when helper PAGEFILE was valid')
        check(store.write(gpuPath, ('-1, -1, -1, -1, -1, -1\nUPDATED=%d'):format(now - 20)), 'Expired swap fixture failed')
        Update()
        for _, c in ipairs(calls) do
            if c[1] == '!EnableMeasure' and c[2] == 'measureSWAP' then enabledSwap = true end
        end
        check(enabledSwap, 'System.lua did not re-enable measureSWAP when helper PAGEFILE expired')
        io.open = origOpen2
    end
    -- Modern StatCardStyle splits primary percentages from muted secondary metadata.
    do
        local origOpen3 = io.open
        io.open = function(p, m) if p == scratch .. '/Cache/gpu.txt' then return origOpen3(gpuPath, m) end return origOpen3(p, m) end
        check(store.write(gpuPath, ('18, 1126, 6144, 43, 17, 0\nUPDATED=%d\nPAGEFILE=536870912,2147483648'):format(now)), 'Modern GPU fixture failed')
        ToggleStyle()
        check(vars.StatCardStyle == 'modern' and options.meterMemSectionLabel.Hidden == '0' and
            options.meterValueGPU.Text == '18%' and options.meterSubGPU.Text == '43[\\x00B0]C [\\x00B7] 17W' and
            options.meterValueVRAM.Text == '18%' and options.meterSubVRAM.Text == '1.1 / 6.0 GB' and
            options.meterValueRAM.Text == '[measureRAMPct:0]%' and options.meterSubRAM.Text == '[measureRAMUsedGB:1] / [measureRAMTotalGB:1] GB' and
            options.meterValueSWAP.Text == '25%' and options.meterSubSWAP.Text == '0.5 / 2.0 GB' and
            vars.BarFillColorGPU == '#colorBar#',
            'System modern ToggleStyle did not split telemetry rows')
        ToggleStyle()
        check(vars.StatCardStyle == 'classic' and options.meterMemSectionLabel.Hidden == '1' and
            options.meterSubGPU.Hidden == '1' and options.meterSubVRAM.Hidden == '1',
            'System ToggleStyle did not return to classic layout')
        io.open = origOpen3
    end
    print('PASS: GPU idle versus failure, malformed samples, optional sensors, memoized CPU/RAM/GPU colors and stale/future timestamps')
end

function TestNotes(root,scratch)
    local function check(v,m) if not v then error(m,2) end end
    local store=dofile(root .. '/@Resources/FileStore.lua')
    local path=scratch..'/Page1.inc'
    local original='[Variables]\r\nPageTitle=TASKS\r\nNote1=Original rain \233\155\168\r\nStatus1=0\r\n'
    check(store.write(path,original),'Fixture write failed')
    local vars={['@']=root..'/@Resources/',PageFile=path,CurrentPage='1',PageTitle='TASKS',Note1='Original rain \233\155\168',Status1='0'}
    local commit,hidden,options='Edited',{},{}
    SKIN={}
    function SKIN:GetVariable(k,d) return vars[k] or d end
    function SKIN:GetMeasure(k) return {GetStringValue=function() return commit end} end
    function SKIN:Bang(command,a,b,c,d)
        if command=='!SetVariable' then vars[a]=b
        elseif command=='!SetOption' then options[a]=options[a] or {};options[a][b]=c
        elseif command=='!ShowMeter' or command=='!HideMeter' then hidden[a]=command=='!HideMeter'
        elseif command=='!WriteKeyValue' then
            local text=assert(store.read(d))
            local pattern='\n'..b..'=[^\r\n]*'
            if text:find(pattern) then text=text:gsub(pattern,function() return '\n'..b..'='..c end)
            else text=text..b..'='..c..'\r\n' end
            check(store.write(d,text),'Fixture mutation failed')
        end
    end
    dofile(root..'/@Resources/Notes.lua');Initialize()
    check(hidden.meterBtnUndo,'Undo visible before first edit')
    Save(1)
    check(store.read(path..'.undo')==original,'Edit did not preserve exact Unicode snapshot')
    check(vars.Note1=='Edited' and not hidden.meterBtnUndo,'Edit not applied or undo missing')
    local edited=store.read(path)
    -- Reloading another tab cannot consume this page's history.
    vars.PageFile=scratch..'/Page2.inc';store.write(vars.PageFile,'[Variables]\nNote1=Other\n')
    dofile(root..'/@Resources/Notes.lua');Initialize()
    check(hidden.meterBtnUndo,'History leaked across pages')
    vars.PageFile=path
    dofile(root..'/@Resources/Notes.lua');Initialize()
    check(not hidden.meterBtnUndo,'History lost after tab/skin refresh')
    Undo()
    check(store.read(path)==original and store.read(path..'.undo')==edited,'Undo/redo snapshot incorrect')
    Undo();check(store.read(path)==edited,'Redo lost the edited page')
    local previousUndo=store.read(path..'.undo')
    Clear('done');check(store.read(path..'.undo')==previousUndo,'No-op clear destroyed undo')
    local realOpen=io.open
    io.open=function(p,mode) if p==path..'.undo.tmp' and mode=='wb' then return nil,'locked' end return realOpen(p,mode) end
    commit='Must not save';Save(1)
    io.open=realOpen
    check(vars.Note1=='Edited' and store.read(path)==edited,'Failed recovery save modified the page')
    Toggle(1);check(vars.Status1=='1','Checkbox toggle failed')
    check(options.meterProgress.Text=='1/1 done','Completion count incorrect')
    Clear('done');check(vars.Note1=='' and vars.Status1=='0','Clear completed did not reset text/status')
    local binary='\255\254[\000V\000a\000r\000]\000\r\000\n\000'
    check(store.write(scratch..'/binary',binary) and store.read(scratch..'/binary')==binary,'UTF-16 bytes changed')
    local realRename=os.rename
    os.rename=function(a,b) if a==path..'.tmp' then return nil,'blocked' end return realRename(a,b) end
    local before=store.read(path)
    check(not store.write(path,'bad') and store.read(path)==before,'Replacement failure did not roll back')
    os.rename=realRename
    assert(os.rename(path,path..'.bak'))
    check(store.recover(path)==before and store.read(path)==before,'Interrupted swap did not recover')
    print('PASS: Durable per-page undo/redo, edit/clear/toggle recovery, failed-save blocking, Unicode and interrupted-write recovery')
end

function TestMedia(root,scratch,entrySource)
    local function check(v,m) if not v then error(m,2) end end
    local text='TITLE=Idle||STATE=0||DUR=00:00||CAPS=0,0,0,0'
    local options,calls,hidden,variables,acPower={}, {}, {}, {}, 1
    local store=dofile(root..'/@Resources/FileStore.lua')
    local path=scratch..'/media-health.txt'
    local statusPath=scratch..'/media-status.txt'
    local function health(age,connected)
        check(store.write(path,('UPDATED=%d\nCONNECTED=%d'):format(os.time()-age,connected and 1 or 0)),'Heartbeat fixture failed')
    end
    health(0,true)
    local SKIN={}
    function SKIN:GetVariable(name,default)
        if variables[name]~=nil then return variables[name] end
        if name=='@' then return root..'/@Resources/' end
        if name=='MediaHealthFile' then return path end
        if name=='MediaStatusFile' then return statusPath end
        return default
    end
    function SKIN:Bang(command,a,b,c,d)
        calls[#calls+1]={command,a,b,c,d}
        if command=='!SetOption' then options[a]=options[a] or {};options[a][b]=c
        elseif command=='!SetVariable' then variables[a]=b
        elseif command=='!HideMeter' or command=='!ShowMeter' then hidden[a]=command=='!HideMeter'
        elseif command=='!HideMeterGroup' or command=='!ShowMeterGroup' then hidden[a]=command=='!HideMeterGroup' end
    end
    local entry=setmetatable({}, {__index=_G})
    setfenv(assert(loadstring(entrySource,'@MediaUnicode.lua')),entry)()
    check(type(entry.Update)=='function','Rainmeter could not find Update before Initialize')
    entry.SKIN=SKIN
    entry.Initialize()
    local Update,Control,RestoreControls=entry.Update,entry.Control,entry.RestoreControls
    local function sample()
        check(store.write(statusPath,text),'Media fixture failed')
        Update()
    end
    sample()
    local parsed=entry.ParseMedia('TITLE=A | B||ARTIST=\233\155\168||COVER=||PLAYER=Brave||CAPS=1,1,1,0')
    check(parsed.TITLE=='A | B' and parsed.COVER=='' and parsed.PLAYER=='Brave','Empty media fields or single pipes broke parsing')
    check(hidden.MediaTimeline,'Idle timestamps remained visible')
    check(options.MeterTrackTitle.Y=='((46+#CardShiftY#)*#UiScale#)' and options.MeterArtistName.Y=='((66+#CardShiftY#)*#UiScale#)',
        'Idle media header was not vertically balanced without timeline')
    local n=#calls;Control('next');check(#calls==n,'Inactive next control sent a command')
    Control('playpause');check(calls[#calls][2]=='MeasureOpenMusic','Idle play did not open music')
    text='TITLE=Live||ARTIST=\233\155\168||STATE=1||DUR=00:00||CAPS=1,1,1,0';sample()
    check(variables.MediaTitle=='Live' and variables.MediaArtist=='\233\155\168','Active Unicode metadata did not reach the skin')
    n=#calls;Control('seek',50);check(#calls==n,'Unsupported seek sent a command')
    text='TITLE=Track||STATE=2||DUR=03:12||PLAYER=com.github.th-ch.youtube-music||CAPS=1,1,1,1';sample()
    check(variables.MediaSession=='YouTube Music','Player label exposed the YouTube Music app ID')
    check(not hidden.MediaTimeline,'Paused track lost its timeline')
    check(options.MeterTrackTitle.Y=='((38+#CardShiftY#)*#UiScale#)' and options.MeterArtistName.Y=='((56+#CardShiftY#)*#UiScale#)',
        'Active timeline track did not restore compact header Y coordinates')
    Control('seek',150);check(options.MeasureSMTCCmd.Parameter=='seek 100','Seek was not bounded')
    Control('nextplayer');check(options.MeasureSMTCCmd.Parameter=='nextplayer','Session cycling command missing')
    Control('lockplayer');check(options.MeasureSMTCCmd.Parameter=='lockplayer','Session lock command missing')
    Control('resetplayer');check(options.MeasureSMTCCmd.Parameter=='resetplayer','Session reset command missing')
    local cmdOutput = 'MEDIA:ERROR Could not reset player preference'
    function SKIN:GetMeasure(name)
        if name=='MeasureSMTCCmd' then return {GetStringValue=function() return cmdOutput end} end
    end
    entry.FinishControl()
    check(options.MeterAudioPillText and options.MeterAudioPillText.Text=='Could not reset player preference' and
        options.MeterAudioPillText.FontColor=='#ColorCrit#' and
        options.MeterAudioPillBg.Shape:find('#ColorCrit#',1,true),
        'Reset player failure was not surfaced in the audio pill')
    do
        local realTime = os.time
        local mediaClock = realTime()
        os.time = function() return mediaClock end
        cmdOutput = 'MEDIA:ERROR Transient toast'
        entry.FinishControl()
        entry.HoverControl('playpause')
        check(options.MeterAudioPillText.Text=='Transient toast' and options.MeterAudioPillText.FontColor=='#ColorCrit#',
            'Transient error toast was not displayed or was overwritten by hover hint')
        entry.LeaveControl('playpause')
        mediaClock = mediaClock + 5
        Update()
        check(options.MeterAudioPillText.FontColor=='#ColorSecondary#' and options.MeterAudioPillText.Text=='%1',
            'Transient error toast did not auto-clear after 4s')
        os.time = realTime
    end
    cmdOutput = ''
    check(store.write(statusPath,'TITLE=Delayed Track||ARTIST=Artist||STATE=1||DUR=02:30||PLAYER=Spotify||CAPS=1,1,1,1'),
        'Delayed media snapshot fixture failed')
    entry.FinishControl()
    check(variables.MediaTitle=='Delayed Track' and variables.MediaSession=='Spotify' and
        options.MeterAudioPillText.FontColor=='#ColorSecondary#',
        'FinishControl did not redraw immediately from published command snapshot')
    text='TITLE=Stopped track||STATE=0||DUR=03:12||PLAYER=Brave||CAPS=1,1,1,1';sample()
    Control('playpause');check(options.MeasureSMTCCmd.Parameter=='playpause','Stopped session was mistaken for no player')
    do
        local origMeasure=SKIN.GetMeasure
        function SKIN:GetMeasure(name)
            if name=='MeasureAnimPower' then
                return {GetValue=function() return acPower end,GetStringValue=function() return tostring(acPower) end}
            end
            return origMeasure(self,name)
        end
        variables.UiAnimations='1'; variables.UiAnimationsBatterySaver='1'; acPower=1
        calls={}
        Control('seek',42)
        local exec1=false
        for _,cmd in ipairs(calls) do
            if cmd[1]=='!CommandMeasure' and cmd[2]=='MeasureUiAnim' and cmd[3]=='Execute 1' then exec1=true end
        end
        check(exec1,'Seek did not trigger progress pulse animation')
        entry.PulseProgress(true)
        check(options.MeterProgressBar and options.MeterProgressBar.Shape2 and
            options.MeterProgressBar.Shape2:find('#ColorPrimary#',1,true) and
            options.MeterProgressBar.Shape2:find('(6*#UiScale#)',1,true),
            'PulseProgress did not expand bar and highlight #ColorPrimary#')
        entry.RestoreProgress()
        check(options.MeterProgressBar and options.MeterProgressBar.Shape2 and
            options.MeterProgressBar.Shape2:find('#ColorAccent#',1,true) and
            options.MeterProgressBar.Shape2:find('(4*#UiScale#)',1,true),
            'RestoreProgress did not reset rounded bar color and height')
        calls={}
        entry.FlashVolume()
        local exec2=false
        for _,cmd in ipairs(calls) do
            if cmd[1]=='!CommandMeasure' and cmd[2]=='MeasureUiAnim' and cmd[3]=='Execute 2' then exec2=true end
        end
        check(exec2,'FlashVolume did not trigger volume highlight animation')
        acPower=0; calls={}
        Control('seek',45); entry.FlashVolume()
        for _,cmd in ipairs(calls) do
            check(cmd[2]~='MeasureUiAnim','Battery saver should suppress media UI animations')
        end
        variables.UiAnimations=nil; variables.UiAnimationsBatterySaver=nil; SKIN.GetMeasure=origMeasure
    end
    health(20,true); Update()
    check(hidden.MediaTimeline and options.MeterPlayPauseButton.MouseActionCursor=='0' and
        options.MeterTrackTitle.FontColor=='#ColorWarn#',
        'Stale heartbeat left playback controls active')
    local before=#calls; Control('nextplayer'); check(#calls==before,'Stale helper accepted playback commands')
    health(0,true); Update()
    check(not hidden.MediaTimeline and options.MeterPlayPauseButton.MouseActionCursor=='1' and
        options.MeterTrackTitle.FontColor=='#ColorPrimary#',
        'Unchanged media did not recover with fresh heartbeat')
    local unchanged=#calls; Update()
    check(#calls==unchanged,'Unchanged media republished the UI')
    options.MeterPrevButton.FontColor='#ColorAccent#'
    RestoreControls()
    check(options.MeterPrevButton.FontColor=='#ColorPrimary#','Cached media failed to restore hover color')
    check(options.MeterPlayPauseButton.MouseOverAction and options.MeterPlayPauseButton.MouseOverAction:find('16,15,13,255',1,true),
        'Play/Pause hover did not use contrasting ink inside solid accent circle')
    check(options.MeterPrevButton.MouseOverAction and options.MeterPrevButton.MouseOverAction:find('#ColorAccent#',1,true),
        'Prev hover did not highlight with #ColorAccent#')

    -- Sanitization, remaining-time toggle, shuffle/repeat, volume states, ArtClick, cover accent, compact idle, and context menu 19-25
    text='TITLE=Song [Official Video] #1||ARTIST=Band #2||ALBUM=Live [2026]||STATE=1||POS=01:00||DUR=03:12||POSSEC=60||DURSEC=192||PROG=31||PLAYER=Spotify.exe||PLAYERNAME=Spotify||LOCKED=1||SESSIONS=2||SESSIONLIST=Spotify.exe~Spotify;msedge.exe~Edge||CAPS=1,1,1,1,1,1||SHUFFLE=1||REPEAT=1||ACCENT=120,180,255'
    sample()
    entry.HoverControl('title')
    check(variables.MediaTitle=='Song \239\188\187Official Video\239\188\189 \239\188\1311' and
        variables.MediaArtist=='Band \239\188\1312' and
        options.MeterSourceText.Text:find('Song \239\188\187Official Video\239\188\189 \239\188\1311',1,true) and
        not options.MeterSourceText.Text:find('#1',1,true),
        'Rainmeter syntax characters (#, [, ]) were not escaped in media metadata or source-row hover hint')
    entry.LeaveControl('title')
    check(options.MeterSourceText.Text=='Spotify [Locked]' and options.MeterSourceIcon.Text=='[\\xE72E]' and
        hidden.MeterSourceIcon==false and options.MeterAudioPillText.Text=='%1',
        'LeaveControl did not restore player source row and lock glyph')
    check(hidden.MeterShuffleButton==false and hidden.MeterRepeatButton==false,
        'Shuffle and repeat buttons were not shown during active playback')
    check(options.MeterShuffleButton.FontColor=='#ColorAccent#' and
        options.MeterRepeatButton.Text=='[\\xE8ED]' and
        options.MeterRepeatButton.FontColor=='#ColorAccent#',
        'Active shuffle or repeat-track indicator did not render')
    Control('shuffle'); check(options.MeasureSMTCCmd.Parameter=='shuffle','Shuffle command was not dispatched')
    Control('repeat'); check(options.MeasureSMTCCmd.Parameter=='repeat','Repeat command was not dispatched')
    entry.ToggleRemaining()
    check(variables.MediaDuration=='-02:12','ToggleRemaining did not display remaining duration')
    entry.ToggleRemaining()
    check(variables.MediaDuration=='03:12','Second ToggleRemaining did not restore total duration')
    entry.HoverSeek(true)
    check(options.MeterProgressBar.Shape3:find('#ColorPrimary#',1,true),'HoverSeek did not reveal scrub knob')
    entry.HoverSeek(false)
    check(options.MeterProgressBar.Shape3:find('0,0,0,0',1,true),'HoverSeek(false) did not hide scrub knob')
    entry.ArtClick()
    check(options.MeasureSMTCCmd.Parameter=='focusplayer','Active ArtClick did not dispatch focusplayer')

    do
        local origMeasure=SKIN.GetMeasure
        local devName, devVol = 'Headphones (WH-1000XM5)', 25
        function SKIN:GetMeasure(name)
            if name=='MeasureVolumeRaw' then
                return {GetStringValue=function() return devName end, GetValue=function() return devVol end}
            end
            return origMeasure and origMeasure(self,name)
        end
        entry.SyncAudio()
        check(options.MeterVolume.Text=='25%' and options.MeterVolIcon.Text=='[\\xE993]' and
            options.MeterAudioPillIcon.Text=='[\\xE7F6]' and options.MeterAudioPillText.Text=='Headphones (WH-1000XM5)',
            'Stepped low volume or headphone glyph failed')
        entry.HoverControl('playpause')
        check(options.MeterSourceText.Text=='Play / Pause' and options.MeterAudioPillText.Text=='Headphones (WH-1000XM5)',
            'HoverControl(playpause) did not route hint to source row without overwriting audio device')
        entry.HoverControl('prev')
        check(options.MeterSourceText.Text=='Previous track' and options.MeterAudioPillText.Text=='Headphones (WH-1000XM5)',
            'HoverControl(prev) did not route hint to source row without overwriting audio device')
        entry.HoverArt(true)
        check(options.MeterSourceText.Text=='Click: focus player | Mid-click: refresh art' and options.MeterAudioPillText.Text=='Headphones (WH-1000XM5)',
            'HoverArt did not route hint to source row')
        entry.HoverSeek(true)
        check(options.MeterSourceText.Text=='Click to seek' and options.MeterAudioPillText.Text=='Headphones (WH-1000XM5)',
            'HoverSeek did not route hint to source row')
        entry.HighlightVolume(true)
        check(options.MeterSourceText.Text=='Scroll: volume | Click: mute | Mid: switch' and options.MeterAudioPillText.Text=='Headphones (WH-1000XM5)',
            'HighlightVolume did not route hint to source row')
        entry.HoverAudioPill(true)
        check(options.MeterAudioPillText.Text=='Click: switch output | Mid-click: mute','HoverAudioPill did not show pill action hint')
        entry.ResetHover()
        check(options.MeterAudioPillText.Text=='Headphones (WH-1000XM5)' and options.MeterSourceText.Text=='Spotify [Locked]',
            'ResetHover did not restore audio device name and player source row')
        devName, devVol = 'Speakers (Realtek)', 85
        entry.SyncAudio()
        check(options.MeterVolume.Text=='85%' and options.MeterVolIcon.Text=='[\\xE995]' and
            options.MeterAudioPillIcon.Text=='[\\xE7F5]',
            'Stepped high volume or speaker glyph failed')
        devName, devVol = 'Unavailable', 0
        entry.SyncAudio()
        check(options.MeterVolume.Text=='N/A' and options.MeterVolIcon.Text=='[\\xE74F]' and
            options.MeterVolume.FontColor=='#ColorMuted#' and options.MeterAudioPillText.Text=='No audio device',
            'Unavailable audio device was not surfaced as N/A')
        SKIN.GetMeasure=origMeasure
    end

    do
        local savedAt = variables['@']
        variables['@'] = scratch .. '/'
        local visCall, accentWrite
        calls = {}
        entry.ToggleCoverAccent()
        for _, c in ipairs(calls) do
            if c[1] == '!WriteKeyValue' and c[3] == 'MediaCoverAccent' and c[4] == '1' then accentWrite = c[5] end
            if c[1] == '!CommandMeasure' and c[2] == 'MeasureVisualState' and tostring(c[3]):find("SetCoverAccent('120,180,255')", 1, true) then
                visCall = true
            end
        end
        check(accentWrite == scratch .. '/UserSettings.inc' and visCall,
            'ToggleCoverAccent did not persist to UserSettings.inc or notify Visualizer')
        check(options.MeterProgressBar.Shape2:find('120,180,255,255', 1, true) and
            options.MeterPlayBg.Shape:find('Fill Color 120,180,255,255', 1, true) and
            options.MeterPlayPauseButton.FontColor=='16,15,13,255',
            'Active cover accent did not tint NowPlaying controls or solid play CTA')
        entry.ToggleCoverAccent()
        check(variables.MediaCoverAccent=='0' and options.MeterPlayBg.Shape:find('Fill Color #ColorAccent#', 1, true),
            'Disabling cover accent did not restore theme colors')

        entry.SuiteMenu()
        check(options.Rainmeter.ContextTitle12=='---' and options.Rainmeter.ContextTitle13=='Focus player' and
            options.Rainmeter.ContextTitle15=='Lock player (On)' and options.Rainmeter.ContextTitle16=='Switch player...' and
            options.Rainmeter.ContextTitle17=='Album art accent (Off)' and options.Rainmeter.ContextTitle18=='Compact idle mode (Off)' and
            calls[#calls][1]=='!SkinMenu',
            'SuiteMenu did not populate NowPlaying slots 12..18 cleanly')
        entry.OpenPlayerPicker()
        check(options.Rainmeter.ContextTitle=='* Spotify [Locked]' and options.Rainmeter.ContextTitle2=='Edge' and
            calls[#calls][1]=='!SkinCustomMenu',
            'OpenPlayerPicker did not build custom player selection menu')
        entry.SelectPlayerIndex(2)
        check(options.MeasureSMTCCmd.Parameter=='selectplayer msedge.exe',
            'SelectPlayerIndex did not dispatch selectplayer command')

        entry.ToggleCompactIdle()
        check(variables.MediaCompactIdle=='1', 'ToggleCompactIdle did not enable compact mode')
        text='TITLE=No Track Playing||STATE=0||DUR=00:00||CAPS=0,0,0,0,0,0'; sample()
        local compactMove
        for _, c in ipairs(calls) do
            if c[1] == '!CommandMeasure' and c[2] == 'MeasureLayout' and c[3] == 'SetMediaHeight(76)' then compactMove = true end
        end
        check(hidden.MediaFull and hidden.MediaCompact==false and hidden.MeterShuffleButton and hidden.MeterRepeatButton and
            options.MeterBackground.Shape:find('#MediaCompactCardH#', 1, true) and
            options.MeterAudioPillBg.Y=='((62+#CardShiftY#)*#UiScale#)' and compactMove,
            'MediaCompactIdle did not shrink idle card, reposition pill, or notify Layout.lua')
        entry.ArtClick()
        check(calls[#calls][2]=='MeasureOpenMusic','Idle ArtClick did not open MusicApp')
        text='TITLE=Back Live||STATE=1||DUR=02:00||PLAYER=Spotify.exe||CAPS=1,1,1,1,0,0'; sample()
        check(hidden.MediaFull==false and hidden.MediaCompact and
            options.MeterShuffleButton.FontColor=='#ColorMuted#' and
            options.MeterBackground.Shape:find('#MediaCardH#', 1, true),
            'Returning to active playback did not restore full card height or dim unsupported shuffle')
        local beforeUnsupported=#calls; Control('shuffle'); check(#calls==beforeUnsupported,'Unsupported shuffle sent a command')
        entry.ToggleCompactIdle()
        variables['@'] = savedAt
    end

    for _, m in pairs(options) do
        check(m.ToolTipText == nil, 'NowPlaying Media.lua must not set native ToolTipText')
    end

    assert(os.remove(statusPath)); Update()
    check(hidden.MediaTimeline,'Missing media snapshot retained the old track')

    -- Plugin bridge (MeasureMediaBridge / MeasureMediaHealthBridge) path & Bang dispatch
    do
        local bridgeVars = {['@'] = root .. '/@Resources/'}
        local bridgeCalls, bridgeVarsOut = {}, {}
        local bridgeEntry = setmetatable({}, {__index = _G})
        local bridgeSkin = {}
        function bridgeSkin:GetVariable(name, default)
            if bridgeVars[name] ~= nil then return bridgeVars[name] end
            if bridgeVarsOut[name] ~= nil then return bridgeVarsOut[name] end
            return default
        end
        function bridgeSkin:GetMeasure(name)
            if name == 'MeasureMediaHealthBridge' then
                return {GetStringValue = function() return ('UPDATED=%d\nCONNECTED=1'):format(os.time()) end}
            elseif name == 'MeasureMediaBridge' then
                return {GetStringValue = function() return 'TITLE=Bridged Track||ARTIST=Artist||STATE=1||DUR=02:00||PLAYER=Spotify||CAPS=1,1,1,1' end}
            end
        end
        function bridgeSkin:Bang(command, a, b, c)
            bridgeCalls[#bridgeCalls + 1] = {command, a, b, c}
            if command == '!SetVariable' then bridgeVarsOut[a] = b end
        end
        local origOpen = io.open
        local localApp = os.getenv('LOCALAPPDATA') or ''
        local localPrefix = localApp ~= '' and (localApp:gsub('\\', '/'):lower() .. '/slatehud/cache/') or nil
        local cachePrefix = (root .. '/@Resources/Cache/'):gsub('\\', '/'):lower()
        io.open = function(p, m)
            if type(p) == 'string' then
                local norm = p:gsub('\\', '/'):lower()
                if norm:find(cachePrefix, 1, true) == 1 then
                    return origOpen(scratch .. '/bridge-' .. p:sub(#(root .. '/@Resources/Cache/') + 1), m)
                elseif localPrefix and norm:find(localPrefix, 1, true) == 1 then
                    return origOpen(scratch .. '/bridge-' .. norm:sub(#localPrefix + 1), m)
                end
            end
            return origOpen(p, m)
        end
        local ok, err = pcall(function()
            setfenv(assert(loadstring(entrySource, '@MediaUnicode.lua')), bridgeEntry)()
            bridgeEntry.SKIN = bridgeSkin
            bridgeEntry.Initialize()
            bridgeEntry.Update()
            check(bridgeVarsOut.MediaTitle == 'Bridged Track' and bridgeVarsOut.MediaSession == 'Spotify',
                'Media.lua did not read snapshots from MeasureMediaBridge')
            bridgeEntry.Control('next')
            local lastCall = bridgeCalls[#bridgeCalls]
            check(lastCall and lastCall[1] == '!CommandMeasure' and lastCall[2] == 'MeasureMediaBridge' and lastCall[3] == 'next',
                'Media.lua did not route control bang through MeasureMediaBridge')
            local origMeasure = bridgeSkin.GetMeasure
            bridgeSkin.GetMeasure = function(_, name)
                if name == 'MeasureMediaBridge' or name == 'MeasureMediaHealthBridge' then
                    return {GetStringValue = function() return '' end}
                end
                return origMeasure(_, name)
            end
            bridgeEntry.Update()
            check(bridgeVarsOut.MediaTitle == 'Media helper offline',
                'Empty plugin bridge did not fall back to missing disk cache')
        end)
        io.open = origOpen
        if not ok then error(err, 2) end
    end
    print('PASS: Idle media UI, live/paused timelines, supported controls, bounded seeking and session cycling')
end

function TestWatchdog(root,scratch)
    local path=scratch..'/helper-health.txt'
    local store=dofile(root..'/@Resources/FileStore.lua')
    local realTime=os.time
    local clock,calls=100,0
    os.time=function() return clock end
    SKIN={GetVariable=function(_,name,default)
        if name=='@' then return root..'/@Resources/' end
        if name=='HelperHealthFile' then return path end
        return default
    end, Bang=function(_,command,measure,action)
        assert(command=='!CommandMeasure' and measure=='MeasureHelper' and action=='Run')
        calls=calls+1
    end}
    assert(store.write(path,'UPDATED=100'))
    dofile(root..'/@Resources/HelperWatchdog.lua'); Check(); Update()
    assert(calls==0,'Healthy helper spawned a process')
    clock=116; Update(); Check()
    assert(calls==1,'Stale helper recovery missing or duplicated on refresh')
    clock=120; Update(); assert(calls==1,'Watchdog retried too quickly')
    clock=131; Update(); assert(calls==2,'Failed startup did not retry')
    assert(store.write(path,'UPDATED=131')); clock=136; Update()
    assert(calls==2,'Recovered helper still spawned watchdog processes')
    assert(store.write(path,'UPDATED=999')); clock=150; Update()
    assert(calls==3,'Future heartbeat suppressed recovery')
    os.time=realTime
    print('PASS: Healthy watchdog silence, stale/future heartbeat recovery, retry limits and recovery')

    -- Native MeasureHealthBridge ensure path and 5s fallback to MeasureHelper Run.
    local nativeClock,nativeCalls=200,{}
    os.time=function() return nativeClock end
    SKIN={GetVariable=function(_,name,default)
        if name=='@' then return scratch..'/' end
        if name=='HelperHealthFile' then return '' end
        return default
    end, GetMeasure=function(_,name)
        if name=='MeasureHealthBridge' then return {GetStringValue=function() return '' end} end
        return nil
    end, Bang=function(_,command,measure,action)
        nativeCalls[#nativeCalls+1]=command..':'..measure..':'..action
    end}
    dofile(root..'/@Resources/HelperWatchdog.lua'); Check()
    assert(#nativeCalls==1 and nativeCalls[1]=='!CommandMeasure:MeasureHealthBridge:ensure',
        'Watchdog did not use native MeasureHealthBridge ensure first')
    nativeClock=202; Check()
    assert(#nativeCalls==1,'Watchdog retried native ensure before 5s fallback')
    nativeClock=205; Check()
    assert(#nativeCalls==2 and nativeCalls[2]=='!CommandMeasure:MeasureHelper:Run',
        'Watchdog did not fall back to MeasureHelper Run after 5s')
    os.time=realTime
    print('PASS: Native watchdog ensure path and 5s CLI fallback')
end

function TestBatteryUpdates(root)
    local values={measureBattPct=25,measureBattAC=1,measureBattStatus=1,measureBattLife=0}
    local calls,options,vars=0,{},{}
    SKIN={GetVariable=function(_,name,default) return vars[name] or default end}
    function SKIN:GetMeasure(name)
        return {GetValue=function() return values[name] end,GetStringValue=function() return 'Unknown' end}
    end
    function SKIN:Bang(command,name,key,value)
        calls=calls+1
        if command=='!SetOption' then options[name..':'..key]=value
        elseif command=='!SetVariable' then vars[name]=key end
    end
    dofile(root..'/@Resources/Battery.lua'); Update()
    assert(options['meterValueBattPct:FontColor']=='#colorText#' and vars.BatteryFillColor=='#colorBar#','Charging battery showed a discharge warning')
    local before=calls; Update()
    assert(calls==before,'Unchanged battery republished the UI')
    values.measureBattAC=0; Update()
    assert(options['meterValueBattPct:FontColor']=='#ColorWarn#' and vars.BatteryFillColor=='#ColorWarn#','Unplugging did not update warning color')
    values.measureBattPct=10; Update()
    assert(options['meterValueBattPct:FontColor']=='#ColorCrit#' and vars.BatteryFillColor=='#ColorCrit#','Critical battery color did not update')
    values.measureBattAC=1; Update()
    assert(options['meterValueBattPct:FontColor']=='#colorText#' and vars.BatteryFillColor=='#colorBar#','Plugging in retained discharge warning')
    vars.AlertSymbols='1'; values.measureBattAC=0; values.measureBattPct=20; Update()
    assert(options['meterValueBattPct:Text']=='20% !','AlertSymbols=1 did not mark battery warning')
    values.measureBattPct=10; Update()
    assert(options['meterValueBattPct:Text']=='10% !!','AlertSymbols=1 did not mark battery critical')
    vars.AlertSymbols='0'
    assert(options['meterValueBattPct:FontSize']=='(14*#UiScale#)' and options['meterBattDivider:Hidden']=='0' and
        options['meterLabelBattAC:Hidden']=='1','Battery modern hero layout did not initialize')
    vars.StatCardStyle='classic'; ApplyStyle()
    assert(options['meterValueBattPct:FontSize']=='#textSize#' and options['meterBattDivider:Hidden']=='1' and
        options['meterLabelBattAC:Hidden']=='0' and options['meterBarShapeBatt:Hidden']=='1' and
        options['meterBarShapeBattClassic:Hidden']=='0' and options['meterBarShapeBatt:Shape2']==nil,
        'Battery classic layout did not switch cleanly')
    vars.StatCardStyle='modern'; ApplyStyle()
    assert(options['meterBarShapeBatt:Hidden']=='0' and options['meterBarShapeBattClassic:Hidden']=='1',
        'Battery modern bar did not restore cleanly')
    do
        local origVar,origMeasure,origBang=SKIN.GetVariable,SKIN.GetMeasure,SKIN.Bang
        local blurVars={BlurFile='#@#Blur.inc',AcrylicBlur='Acrylic'}
        local blurType='Acrylic'
        function SKIN:GetVariable(name,default) return blurVars[name]~=nil and blurVars[name] or origVar(self,name,default) end
        function SKIN:GetMeasure(name)
            if name=='MeasureBlur' then return {GetStringValue=function() return blurType end} end
            return origMeasure(self,name)
        end
        function SKIN:Bang(cmd,a,b,c)
            if cmd=='!SetOption' and a=='MeasureBlur' and b=='Type' then blurType=c end
            return origBang(self,cmd,a,b,c)
        end
        values.measureBattStatus=0; Update()
        assert(blurType=='None','Hiding desktop battery did not suppress MeasureBlur')
        values.measureBattStatus=4; values.measureBattPct=88; Update()
        assert(blurType=='Acrylic','Restoring battery did not restore MeasureBlur')
        SKIN.GetVariable,SKIN.GetMeasure,SKIN.Bang=origVar,origMeasure,origBang
    end
    print('PASS: Unchanged battery silence and immediate charging/discharging color transitions')
end

function TestVisualizer(root,scratch)
    local function check(v,m) if not v then error(m,2) end end
    local vars={ROOTCONFIG='SlateHUD',VisualMode='0',VisualizerBatterySaver='1',
        VisualizerGradient='270 | 255,255,255,255 ; 0.0 | 80,80,80,140 ; 1.0'}
    local peak,ac,clock=0,1,100
    local calls={}
    SKIN={GetVariable=function(_,k,d) return vars[k] or d end}
    function SKIN:GetMeasure(k) return {GetValue=function() return k=='MeasureAudioPeak' and peak or ac end} end
    function SKIN:Bang(...) calls[#calls+1]={...} end
    local realTime=os.time;os.time=function() return clock end
    dofile(root..'/@Resources/Visualizer.lua');Setup();Update();clock=103;Update()
    local dimmed=false
    for _,call in ipairs(calls) do
        if call[1]=='!SetOption' and call[2]=='MeterStaticBaseline' and call[3]=='Grad' then
            dimmed=call[4]=='270 | 255,255,255,64 ; 0.0 | 80,80,80,35 ; 1.0'
        end
    end
    check(dimmed,'Idle baseline did not preserve theme colors with reduced alpha')
    check(calls[#calls][1]=='!ActivateConfig' and calls[#calls][3]=='Idle.ini','Silence did not select slow idle skin')
    vars.VisualMode='1';peak=0.5;ac=0
    dofile(root..'/@Resources/Visualizer.lua');Setup();Update()
    check(calls[#calls][3]=='Economy.ini','Battery wake did not select reduced animation')
    vars.VisualMode='2';ac=1
    dofile(root..'/@Resources/Visualizer.lua');Update()
    check(calls[#calls][3]=='Visualizer.ini','AC did not restore full animation')
    local store=dofile(root..'/@Resources/FileStore.lua')
    vars['@'],vars.MonitorSnapshotFile,vars.VisualizerModeFile=root..'/@Resources/',scratch..'/visual-displays.txt',scratch..'/visual-mode.txt'
    local function sample(occupied)
        check(store.write(vars.MonitorSnapshotFile,('UPDATED=%d\nAA\texternal\t1\t100\t0\t0\t1920\t1080\t%d\nSKINS=1\nSKIN\tVisualizer\t0\n')
            :format(clock,occupied and 1 or 0)),'Display fixture failed')
        Update()
    end
    vars.VisualMode='2';ac=0
    dofile(root..'/@Resources/Visualizer.lua')
    for time=104,106 do clock=time; sample(true) end
    check(calls[#calls][3]=='Suspended.ini' and store.read(vars.VisualizerModeFile)=='2\nHIDE=Suspended.ini',
        'Fullscreen did not suspend and remember battery mode and visibility')
    vars.VisualMode='3'
    function SKIN:GetMeasure() error('Suspended visualizer sampled an audio measure') end
    dofile(root..'/@Resources/Visualizer.lua'); Setup()
    check(calls[#calls][1]=='!Hide','Suspended variant showed the hidden visualizer')
    for time=107,109 do clock=time; sample(false) end
    check(calls[#calls][3]=='Economy.ini','Fullscreen exit did not restore battery mode')
    check(store.read(vars.VisualizerModeFile)=='2\nHIDE=Economy.ini','Resuming lost the hidden state')
    vars.BlurFile='#@#Blur.inc'; vars.AcrylicBlur='Acrylic'; vars.VisualizerHideIdle='1'
    local blurType,origBang='Acrylic',SKIN.Bang
    peak=0
    function SKIN:GetMeasure(name)
        if name=='MeasureBlur' then return {GetStringValue=function() return blurType end} end
        if vars.VisualMode=='3' then error('Suspended visualizer sampled an audio measure') end
        return {GetValue=function() return name=='MeasureAudioPeak' and peak or ac end}
    end
    function SKIN:Bang(cmd,a,b,c)
        if cmd=='!SetOption' and a=='MeasureBlur' and b=='Type' then blurType=c end
        return origBang(self,cmd,a,b,c)
    end
    vars.VisualMode='1'; dofile(root..'/@Resources/Visualizer.lua'); Setup()
    Update()
    check(blurType=='None','Hidden idle visualizer did not suppress MeasureBlur')
    vars.BlurFile=''; vars.VisualizerHideIdle='0'; SKIN.Bang=origBang
    do
        -- Standalone laptop (no external display) must still suspend on fullscreen and restore on exit.
        local function sampleLaptop(occupied)
            check(store.write(vars.MonitorSnapshotFile,('UPDATED=%d\nBB\tlaptop\t1\t100\t0\t0\t1920\t1080\t%d\nSKINS=1\nSKIN\tVisualizer\t1\n')
                :format(clock,occupied and 1 or 0)),'Laptop display fixture failed')
            Update()
        end
        vars.VisualMode='0'; ac=1
        dofile(root..'/@Resources/Visualizer.lua')
        for time=110,112 do clock=time; sampleLaptop(true) end
        check(calls[#calls][3]=='Suspended.ini','Standalone laptop fullscreen did not suspend visualizer')
        vars.VisualMode='3'
        dofile(root..'/@Resources/Visualizer.lua'); Setup()
        for time=113,115 do clock=time; sampleLaptop(false) end
        check(calls[#calls][3]=='Visualizer.ini','Standalone laptop fullscreen exit did not restore visualizer')
    end
    do
        vars.VisualMode='0'; vars.MediaCoverAccent='1'
        local barGrad, baseGrad
        local origBangAcc = SKIN.Bang
        function SKIN:Bang(cmd,a,b,c)
            if cmd=='!SetOption' and a=='MeterBars' and b=='Grad' then barGrad=c end
            if cmd=='!SetOption' and a=='MeterStaticBaseline' and b=='Grad' then baseGrad=c end
            return origBangAcc(self,cmd,a,b,c)
        end
        local origMeasureAcc = SKIN.GetMeasure
        function SKIN:GetMeasure(name)
            if name=='MeasureMediaBridge' then
                return {GetStringValue=function() return 'STATE=1||PLAYER=Spotify||ACCENT=100,150,255' end}
            end
            return origMeasureAcc(self,name)
        end
        dofile(root..'/@Resources/Visualizer.lua'); Setup()
        check(barGrad and barGrad:find('100,150,255,255',1,true) and baseGrad and baseGrad:find('100,150,255,64',1,true),
            'Setup did not apply cover accent gradient from MeasureMediaBridge')
        SetCoverAccent('')
        check(barGrad == vars.VisualizerGradient, 'Clearing cover accent did not restore VisualizerGradient')
        SetCoverAccent('200,80,120')
        check(barGrad and barGrad:find('200,80,120,255',1,true), 'SetCoverAccent did not update MeterBars gradient')
        vars.MediaCoverAccent='0'; SKIN.Bang=origBangAcc; SKIN.GetMeasure=origMeasureAcc
    end
    os.time=realTime
    print('PASS: Silent idle, audio wake-up, battery animation and AC recovery')
end

function TestDisks(root, scratch)
    local function check(v, m) if not v then error(m, 2) end end
    dofile(root..'/@Resources/Disks.lua')
    local function severity(total,free,percent)
        return DiskSeverity(total,free,percent,85,95,20,5)
    end
    assert(severity(0,0,100)=='missing','Disconnected disk reported low capacity')
    assert(severity(100e9,5e9,45)=='critical','Critical remaining-GB boundary failed')
    assert(severity(100e9,20e9,45)=='warning','Warning remaining-GB boundary failed')
    assert(severity(1000e9,21e9,95)=='critical','Percentage warning did not take precedence')
    assert(severity(100e9,21e9,84)=='normal','Safe drive triggered a warning')
    assert(DiskSeverity(100e9,1,1,85,95,0,0)=='normal','Disabled thresholds triggered a warning')

    check(FormatDiskSize(10 * 1073741824, true) == '10.0 GB', 'Binary GB formatting failed')
    check(FormatDiskSize(1024 * 1073741824, true) == '1.00 TB', 'Binary TB rollover failed')
    check(FormatDiskSize(12 * 1024 * 1073741824, true) == '12.0 TB', 'Binary large TB formatting failed')
    check(FormatDiskSize(10e9, false) == '10.0 GB', 'Decimal GB formatting failed')
    check(FormatDiskSize(1000e9, false) == '1.00 TB', 'Decimal TB rollover failed')
    check(FormatDriveLabel('D:', 'Local Disk') == 'D:\\', 'Local Disk noise was not stripped')
    check(FormatDriveLabel('D:', '  local disk ') == 'D:\\', 'Case-insensitive Local Disk noise was not stripped')
    check(FormatDriveLabel('C:', '') == 'C:\\', 'Empty label did not produce bare drive')
    check(FormatDriveLabel('E:', 'Games [SSD] #1') == 'E:\\ Games \239\188\187SSD\239\188\189 \239\188\1311',
        'Drive label did not sanitize Rainmeter syntax characters')
    check(FormatDiskValue(48, 271.5 * 1073741824, 'both', true) == '48% (271.5 GB free)',
        'Combined disk value formatting failed')
    check(FormatDiskValue(48, 271.5 * 1073741824, 'free', true) == '271.5 GB free',
        'Free-only disk value formatting failed')

    local store = dofile(root .. '/@Resources/FileStore.lua')
    local diskUsageFile = scratch .. '/disk-usage-test.txt'
    local vars = {
        ['@'] = scratch .. '/',
        DiskUsageFile = diskUsageFile,
        WarnDisk = '85', CritDisk = '95', WarnDiskFreeGB = '20', CritDiskFreeGB = '5',
        DiskDisplayMode = 'both', DiskBinaryUnits = '1', DiskLogScale = '1',
        StatCardStyle = 'classic',
        disk1 = 'C:', disk2 = 'D:', disk3 = 'E:',
        PreferredUiScale = '1.125', CurrentTheme = 'TokyoNight',
        CardOpacity = '110', LayoutPlacement = 'auto', AcrylicBlur = 'None'
    }
    local measures = {
        measureTotalDiskC = {value = 500 * 1073741824, text = ''},
        measureFreeDiskC = {value = 250 * 1073741824},
        measurePercentDiskC = {value = 50},
        measureTotalDiskD = {value = 2000 * 1073741824, text = 'Local Disk'},
        measureFreeDiskD = {value = 1024 * 1073741824},
        measurePercentDiskD = {value = 49},
        measureTotalDiskE = {value = 0, text = ''},
        measureFreeDiskE = {value = 0},
        measurePercentDiskE = {value = 0}
    }
    local options, calls = {}, {}
    SKIN = {
        GetVariable = function(_, k, d) return vars[k] ~= nil and vars[k] or d end,
        GetMeasure = function(_, k)
            local m = measures[k] or {value = 0, text = ''}
            return {
                GetValue = function() return m.value end,
                GetStringValue = function() return m.text or '' end
            }
        end,
        Bang = function(_, cmd, a, b, c, d)
            calls[#calls + 1] = {cmd, a, b, c, d}
            if cmd == '!SetOption' then
                options[a] = options[a] or {}; options[a][b] = c
            elseif cmd == '!SetVariable' then
                vars[a] = tostring(b)
            end
        end
    }
    local function hasCall(cmd, a, b)
        for _, c in ipairs(calls) do
            if c[1] == cmd and (not a or c[2] == a) and (not b or c[3] == b) then return true end
        end
        return false
    end

    Update()
    check(options.meterLabelDiskC.FontColor == '#ColorSecondary#', 'Drive C label did not use #ColorSecondary#')
    check(options.meterLabelDiskD.Text == 'D:\\', 'Drive D did not strip Local Disk')
    check(options.meterValueDiskC.Text == '50% (250.0 GB free)', 'Drive C combined text incorrect')
    check(options.meterValueDiskD.Text == '49% (1.00 TB free)', 'Drive D binary TB rollover incorrect')
    check(options.meterValueDiskE.Text == 'Not present' and options.meterLabelDiskE.FontColor == '#ColorMuted#',
        'Missing Drive E state incorrect')
    for _, m in ipairs({'meterLabelDiskE', 'meterValueDiskE', 'meterBarDiskE'}) do
        check(hasCall('!DisableMouseAction', m, 'LeftMouseUpAction') and options[m].MouseActionCursor == '0',
            'Missing Drive E click action not disabled on ' .. m)
    end
    for _, m in ipairs({'meterLabelDiskC', 'meterValueDiskC', 'meterBarDiskC'}) do
        check(hasCall('!EnableMouseAction', m, 'LeftMouseUpAction') and options[m].MouseActionCursor == '1',
            'Active Drive C click action not enabled on ' .. m)
    end
    check(options.Rainmeter.ContextTitle2 == '* Size: Readable' and
        options.Rainmeter.ContextTitle13 == 'Disk display: % + free' and
        options.Rainmeter.ContextTitle14 == 'Disk units: Binary (GiB)' and
        options.Rainmeter.ContextTitle15 == 'Disk I/O scale: Log',
        'Disks context menu sync or titles incorrect')

    local unchanged = #calls
    Update()
    check(#calls == unchanged, 'Unchanged Disks update reissued bangs')

    ToggleDisplayMode()
    check(vars.DiskDisplayMode == 'free' and options.meterValueDiskC.Text == '250.0 GB free' and
        options.meterLabelDiskC.W == '(100*#UiScale#)' and options.meterValueDiskC.W == '(84*#UiScale#)' and
        options.Rainmeter.ContextTitle13 == 'Disk display: Free only',
        'ToggleDisplayMode did not switch to free-only layout')
    ToggleUnits()
    check(vars.DiskBinaryUnits == '0' and options.meterValueDiskC.Text == '268.4 GB free' and
        options.Rainmeter.ContextTitle14 == 'Disk units: Decimal (GB)',
        'ToggleUnits did not switch to decimal GB')
    ToggleIoScale()
    check(vars.DiskLogScale == '0' and vars.DiskIoScaleText == 'Linear' and
        options.Rainmeter.ContextTitle15 == 'Disk I/O scale: Linear' and
        hasCall('!UpdateMeasure', 'measureDiskReadBar') and hasCall('!UpdateMeasure', 'measureDiskWriteBar'),
        'ToggleIoScale did not switch to linear scale and update I/O bar measures')
    local writtenKeys = {}
    for _, c in ipairs(calls) do
        if c[1] == '!WriteKeyValue' and c[5] == scratch .. '/UserSettings.inc' then writtenKeys[c[3]] = c[4] end
    end
    check(writtenKeys.DiskDisplayMode == 'free' and writtenKeys.DiskBinaryUnits == '0' and writtenKeys.DiskLogScale == '0',
        'Disks toggles did not persist to UserSettings.inc')
    check((store.read(scratch .. '/UserSettings.inc') or ''):find('[Variables]', 1, true),
        'Disks toggles did not seed UserSettings.inc')
    ToggleDisplayMode()
    vars.StatCardStyle = 'modern'
    ApplyStyle()
    check(vars.StatCardStyle == 'modern' and options.meterIoSectionLabel.Hidden == '0' and
        options.meterSubDiskC.Hidden == '0' and options.meterValueDiskC.Text == '50%' and
        options.meterSubDiskC.Text == '268.4 GB free',
        'Disks modern ApplyStyle did not switch to split layout')
    vars.StatCardStyle = 'classic'
    ApplyStyle()
    ToggleDisplayMode()
    check(vars.StatCardStyle == 'classic' and options.meterIoSectionLabel.Hidden == '1' and
        options.meterSubDiskC.Hidden == '1',
        'Disks ApplyStyle did not return to classic layout')

    -- Session / daily disk written accumulation and reset (DiskBinaryUnits is '0' after ToggleUnits)
    check(UsageDay(4, {year=2026, month=12, day=15, hour=3}) == '2026-12-14', 'UsageDay before reset hour did not roll to previous day')
    check(UsageDay(4, {year=2026, month=12, day=15, hour=4}) == '2026-12-15', 'UsageDay at reset hour did not stay on current day')
    check(UsageDay(4, {year=2026, month=1, day=1, hour=2}) == '2025-12-31', 'UsageDay did not roll across year boundary')
    check(UsageDay(4, {year=2024, month=3, day=1, hour=1}) == '2024-02-29', 'UsageDay did not handle leap-year Feb 29')
    check(FormatDiskIO(10485760, true) == '10.0 MB', 'Binary DiskIO MB formatting failed')
    check(FormatDiskIO(10000000, false) == '10.0 MB', 'Decimal DiskIO MB formatting failed')
    check(FormatDiskIO(512, true) == '< 1 KB', 'Small non-zero DiskIO formatting failed')
    measures.measureDiskRead = {value = 5000000}
    measures.measureDiskWrite = {value = 10000000}
    Update()
    check(vars.DiskWrittenText == '10.0 MB / 10.0 MB' and options.meterValueWritten.Text == '10.0 MB / 10.0 MB',
        'DiskWrittenText did not accumulate write bytes: ' .. tostring(vars.DiskWrittenText))
    vars.StatCardStyle = 'modern'
    ApplyStyle()
    check(options.meterValueWritten.Text == '10.0 MB', 'Disks modern meterValueWritten.Text froze instead of showing resolved session write')
    vars.StatCardStyle = 'classic'
    ApplyStyle()
    check(options.meterValueWritten.Text == '10.0 MB / 10.0 MB', 'Disks classic meterValueWritten.Text did not restore resolved total')
    ToggleIoScale()
    check(vars.DiskWrittenText == '10.0 MB / 10.0 MB', 'ToggleIoScale double-counted disk I/O: ' .. tostring(vars.DiskWrittenText))
    ToggleIoScale()
    check(vars.DiskWrittenText == '10.0 MB / 10.0 MB', 'Second ToggleIoScale double-counted disk I/O: ' .. tostring(vars.DiskWrittenText))
    check(vars.DiskWrittenTooltip:find('10.0 MB write', 1, true) and vars.DiskWrittenTooltip:find('5.0 MB read', 1, true),
        'DiskWrittenTooltip missing read/write breakdown: ' .. tostring(vars.DiskWrittenTooltip))
    check(options.Rainmeter.ContextTitle16 == 'Reset session disk I/O', 'Disks ContextTitle16 missing')
    check(options.Rainmeter.ContextTitle17 == "Reset today's disk I/O", 'Disks ContextTitle17 missing')
    ResetSessionIO()
    check(vars.DiskWrittenText:find('^0%.0 MB / 10%.0 MB$'), 'ResetSessionIO did not zero session counter: ' .. tostring(vars.DiskWrittenText))
    ResetDailyIO()
    check(vars.DiskWrittenText == '0.0 MB / 0.0 MB', 'ResetDailyIO did not zero both counters: ' .. tostring(vars.DiskWrittenText))
    local resetDiskRaw = store.read(diskUsageFile) or ''
    check(resetDiskRaw:find('READ=0', 1, true) ~= nil and resetDiskRaw:find('WRITE=0', 1, true) ~= nil,
        'ResetDailyIO did not persist READ=0 and WRITE=0')

    -- Dirty-gating: 0-byte idle ticks must not write disk-usage.txt; FlushUsage persists deltas immediately.
    local diskHistoryFile = scratch .. '/disk-history.csv'
    os.remove(diskUsageFile)
    os.remove(diskHistoryFile)
    local realDiskTime = os.time
    local diskClock = 20000
    os.time = function(tbl)
        if tbl then return realDiskTime(tbl) end
        return diskClock
    end
    measures.measureDiskRead = {value = 0}
    measures.measureDiskWrite = {value = 0}
    Initialize()
    for t = 1, 360, 60 do
        diskClock = 20000 + t
        Update()
    end
    check(store.read(diskUsageFile) == nil, 'Idle 0-byte Disks ticks unexpectedly wrote disk-usage.txt')
    check(store.read(diskHistoryFile) == nil, 'Idle 0-byte Disks ticks unexpectedly wrote disk-history.csv')
    measures.measureDiskRead = {value = 1024}
    measures.measureDiskWrite = {value = 1024}
    diskClock = 20361
    Update()
    check(store.read(diskUsageFile) ~= nil, 'Dirty Disks delta >= 1 KiB did not save after 300s')
    check((store.read(diskHistoryFile) or ''):find('^Date,ReadBytes,WriteBytes,ReadGiB,WriteGiB\n') ~= nil,
        'Dirty Disks flush did not write disk-history.csv with header and GiB columns')
    measures.measureDiskWrite = {value = 500}
    diskClock = 20362
    Update()
    FlushUsage()
    check((store.read(diskUsageFile) or ''):find('WRITE=1524', 1, true) ~= nil, 'FlushUsage did not persist pending Disks delta')

    -- Multi-day CSV history: 7 days, 30 days, and all-time totals + ResetDailyIO preservation + OpenUsageLog
    os.time = realDiskTime
    os.remove(diskUsageFile)
    local d2 = os.date('%Y-%m-%d', os.time() - 2 * 86400)
    local d15 = os.date('%Y-%m-%d', os.time() - 15 * 86400)
    local d60 = os.date('%Y-%m-%d', os.time() - 60 * 86400)
    local todayStr = UsageDay(4)
    check(store.write(diskHistoryFile, string.format(
        'Date,ReadBytes,WriteBytes\n%s,1000000,2000000\n%s,3000000,4000000\n%s,5000000,6000000\n',
        d60, d15, d2)), 'Failed to seed disk-history.csv')
    measures.measureDiskRead = {value = 1000000}
    measures.measureDiskWrite = {value = 1000000}
    Initialize()
    Update()
    -- DiskBinaryUnits is '0' (decimal): 7d=(7.0MB w / 6.0MB r), 30d=(11.0MB w / 9.0MB r), all=(13.0MB w / 10.0MB r)
    check(vars.DiskWrittenTooltip:find('7 days: 7.0 MB write / 6.0 MB read', 1, true) ~= nil,
        'DiskWrittenTooltip 7-day total incorrect: ' .. tostring(vars.DiskWrittenTooltip))
    check(vars.DiskWrittenTooltip:find('30 days: 11.0 MB write / 9.0 MB read', 1, true) ~= nil,
        'DiskWrittenTooltip 30-day total incorrect: ' .. tostring(vars.DiskWrittenTooltip))
    check(vars.DiskWrittenTooltip:find('All time: 13.0 MB write / 10.0 MB read', 1, true) ~= nil,
        'DiskWrittenTooltip all-time total incorrect: ' .. tostring(vars.DiskWrittenTooltip))
    ResetDailyIO()
    local afterResetCsv = store.read(diskHistoryFile) or ''
    check(afterResetCsv:find(todayStr .. ',0,0', 1, true) ~= nil and
        afterResetCsv:find(d60 .. ',1000000,2000000', 1, true) ~= nil,
        'ResetDailyIO did not zero today while preserving past days in disk-history.csv: ' .. afterResetCsv)
    check(vars.DiskWrittenTooltip:find('All time: 12.0 MB write / 9.0 MB read', 1, true) ~= nil,
        'ResetDailyIO did not preserve all-time totals: ' .. tostring(vars.DiskWrittenTooltip))
    check(options.Rainmeter.ContextTitle18 == 'Open disk usage log', 'Disks ContextTitle18 missing')
    OpenUsageLog()
    check(hasCall('["' .. diskHistoryFile .. '"]'), 'OpenUsageLog did not launch disk-history.csv')

    -- Helper MeasureUsageBridge path: persistent session, per-drive tooltip, AutoScale sync, and pipe commands
    local nowDisk = os.time()
    measures.MeasureUsageBridge = {
        value = 1,
        text = string.format(
            'UPDATED=%d\nDATE=%s\nSESS_DISK_R=1000000\nSESS_DISK_W=2000000\nDAY_DISK_R=5000000\nDAY_DISK_W=10000000\n' ..
            'DRIVES=C:4000000,9000000;D:1000000,1000000\n' ..
            'HIST_DISK_7R=1000000\nHIST_DISK_7W=2000000\nHIST_DISK_30R=3000000\nHIST_DISK_30W=4000000\nHIST_DISK_ALLR=5000000\nHIST_DISK_ALLW=6000000',
            nowDisk, todayStr)
    }
    vars.DiskBinaryUnits = '0'
    Initialize()
    Update()
    check(vars.DiskWrittenText == '2.0 MB / 10.0 MB', 'Helper MeasureUsageBridge DiskWrittenText mismatch: ' .. tostring(vars.DiskWrittenText))
    check(vars.DiskWrittenTooltip:find('By drive: C: 9.0 MB w / 4.0 MB r | D: 1.0 MB w / 1.0 MB r', 1, true) ~= nil,
        'Helper MeasureUsageBridge per-drive breakdown missing: ' .. tostring(vars.DiskWrittenTooltip))
    check(options.meterValueRead.AutoScale == '1' and options.meterValueWrite.AutoScale == '1',
        'Disks decimal mode did not set AutoScale=1')
    ToggleUnits()
    check(options.meterValueRead.AutoScale == '1k' and options.meterValueWrite.AutoScale == '1k',
        'Disks binary mode did not set AutoScale=1k')
    OpenUsageMenu()
    check(options.Rainmeter.ContextTitle == 'Reset session disk I/O' and
        options.Rainmeter.ContextTitle2 == "Reset today's disk I/O" and
        options.Rainmeter.ContextTitle3 == 'Open disk usage log',
        'Disks OpenUsageMenu items incorrect')
    ResetSessionIO()
    check(hasCall('!CommandMeasure', 'MeasureUsageBridge', 'usagereset disk session'),
        'Disks ResetSessionIO did not dispatch usagereset disk session')
    ResetDailyIO()
    check(hasCall('!CommandMeasure', 'MeasureUsageBridge', 'usagereset disk daily'),
        'Disks ResetDailyIO did not dispatch usagereset disk daily')
    FlushUsage()
    check(hasCall('!CommandMeasure', 'MeasureUsageBridge', 'usageflush'),
        'Disks FlushUsage did not dispatch usageflush')
    OpenUsageLog()
    check(hasCall('!CommandMeasure', 'MeasureUsageBridge', 'usageopen disk'),
        'Disks OpenUsageLog did not dispatch usageopen disk')
    measures.MeasureUsageBridge = nil
    print('PASS: Decimal disk thresholds, highest severity, size/label formatting, menu sync and toggles')
end
