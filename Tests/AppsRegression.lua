function RunAppsTests(root,scratch)
    local function check(value,message) if not value then error(message,2) end end
    local function key(i) return string.rep('0',62)..string.format('%02x',i) end
    local preferenceFile=scratch..'/AppsPreferences.txt'
    local vars={['@']=root..'/@Resources/',CURRENTPATH=scratch..'/',ROOTCONFIG='SlateHUD',
        ColorSecondary='white',ColorAccent='10,120,240,255',ColorMuted='muted',UiScale='1.125',
        AppCount='22',AppPreferencesFile=preferenceFile,AppShortcutFolder='C:/Fixtures/Apps',AppHubStyle='classic'}
    for i=1,22 do
        local id=string.format('App%02d',i)
        vars[id..'Key']=key(i); vars[id..'Name']='Application '..i; vars[id..'Label']='App '..i
        vars[id..'Path']='C:/Fixtures/Apps/Application '..i..'.lnk'
        vars[id..'Favorite']=i<=8 and '1' or '0'
        vars[id..'Category']=i==9 and 'Communication' or (i<=11 and 'Development' or (i<=14 and 'Creative' or 'Utilities'))
    end
    vars.App01SecondaryAction='["C:/Fixtures/Personal - Brave.lnk"]'
    local options,visible,meters,calls={},{},{},{}
    local output,query,acPower='','',1
    local function visibleSlotFor(label)
        for slot=1,16 do
            local prefix='AppTile'..slot
            if visible[prefix] and options[prefix..'Label'] and options[prefix..'Label'].Text==label then
                return slot
            end
        end
        return nil
    end
    local function isAppVisible(label)
        return visibleSlotFor(label)~=nil
    end
    local function visibleCount()
        local count=0
        for slot=1,16 do if visible['AppTile'..slot] then count=count+1 end end
        return count
    end
    local function slotHit(label)
        local slot=assert(visibleSlotFor(label),'App not visible: '..label)
        return options['AppTile'..slot..'Hit']
    end
    local function slotLabel(label)
        local slot=assert(visibleSlotFor(label),'App not visible: '..label)
        return options['AppTile'..slot..'Label']
    end
    local function hasTint(hit, rgba)
        return hit and hit.Shape and hit.Shape:find('Fill Color '..rgba,1,true)~=nil
    end
    SKIN={}
    function SKIN:GetVariable(name,fallback) return vars[name] or fallback end
    function SKIN:ReplaceVariables(value) return value end
    function SKIN:ParseFormula(value) return tonumber(value) end
    function SKIN:GetMeasure(name)
        if name=='MeasureAnimPower' then return {GetValue=function() return acPower end} end
        return {GetStringValue=function() return name=='MeasureSearchValue' and query or output end}
    end
    function SKIN:Bang(command,a,b,c,d)
        calls[#calls+1]={command,a,b,c,d}
        if command=='!SetOption' then options[a]=options[a] or {}; options[a][b]=c end
        if command=='!SetVariable' then vars[a]=b end
        if command=='!WriteKeyValue' then vars[b]=tostring(c) end
        if command=='!ShowMeterGroup' then
            visible[a]=true
            for _,p in ipairs({'Hit','Back','Mask','Icon','Label','Profile'}) do meters[a..p]=true end
        end
        if command=='!HideMeterGroup' then
            visible[a]=false
            for _,p in ipairs({'Hit','Back','Mask','Icon','Label','Profile'}) do meters[a..p]=false end
        end
        if command=='!ShowMeter' then meters[a]=true end
        if command=='!HideMeter' then meters[a]=false end
    end
    local function load()
        options,visible,meters={},{},{}
        dofile(root..'/@Resources/Apps.lua'); Setup()
    end
    load()
    local count=visibleCount()
    check(count==8,'Default view should show eight favorites')
    local compactHeight=vars.AppCardH
    check(compactHeight<=400,'Collapsed launcher is no longer compact')
    check(options.MeterFavorites.Text=='FAVORITES  8 / 8','Favorites limit is not visible')
    check(options.MeterCategory1.Y==options.MeterCategory2.Y,'Category controls lost their two-column layout')
    check(options.MeterCategory5.Y==options.MeterCategory6.Y and
        tonumber(options.MeterCategory5.Y)>tonumber(options.MeterCategory3.Y),'Six categories did not use three rows')
    Toggle('Utilities')
    check(vars.AppCardH==compactHeight+152,'Eight utility apps should use two extra rows')
    check(isAppVisible('App 15') and isAppVisible('App 22'),'Expanded utility apps missing')
    Toggle('Development')
    check(not isAppVisible('App 15') and isAppVisible('App 10'),'Switching groups did not hide previous apps')
    check(tonumber(options.AppTile16Hit.Y)==102*1.125,'Hidden meters retain expanded bounds')
    Toggle('Development'); check(vars.AppCardH==compactHeight,'Collapsed card did not shrink')

    OpenMenu('App09'); ToggleFavorite()
    check(options.MeterHint.Text:find('full',1,true),'Ninth favorite was not refused')
    check(options.MeterFavorites.Text=='FAVORITES  8 / 8','Pin limit was exceeded')
    OpenTileMenu(visibleSlotFor('App 1'))
    check(options.Rainmeter.ContextTitle=='Unpin from favorites','Pinned app menu is incorrect')
    check(options.Rainmeter.ContextTitle9=='Open Personal profile','Profile action missing or overlaps new category actions')
    check(options.Rainmeter.ContextTitle7=='Move to System' and options.Rainmeter.ContextTitle8=='Move to Productivity','New categories missing from app menu')
    check(options.Rainmeter.ContextTitle12=='Hide app' and options.Rainmeter.ContextTitle13=='','Hide action misplaced or Show hidden leaked into app menu')
    LaunchSecondaryTile(visibleSlotFor('App 1'))
    check(calls[#calls][1]==vars.App01SecondaryAction,'Profile shortcut arguments were lost')
    LaunchTile(visibleSlotFor('App 1'))
    check(calls[#calls][1]=='["C:/Fixtures/Apps/Application 1.lnk"]','LaunchTile did not launch mapped app')
    ToggleFavorite()
    check(options.MeterFavorites.Text=='FAVORITES  7 / 8','Unpin did not update favorites')
    OpenMenu('App09'); ToggleFavorite(); MoveTo('Creative')
    check(options.MeterFavorites.Text=='FAVORITES  8 / 8','Available favorite slot could not be filled')
    local file=assert(io.open(preferenceFile,'rb')); local saved=file:read('*a'); file:close()
    check(saved:find(key(9)..'\t1\tCreative',1,true),'Pin/category changes were not saved by stable identity')
    OpenShortcutLocation()
    check(calls[#calls][1]=='["explorer.exe" /select,"C:/Fixtures/Apps/Application 9.lnk"]','Shortcut location targets the wrong file')
    SuiteMenu()
    check(options.Rainmeter.ContextTitle=='Size: Compact' and options.Rainmeter.ContextTitle11=='Blur: Off' and options.Rainmeter.ContextTitle12=='---' and
        options.Rainmeter.ContextTitle13:find('Tidy',1,true) and options.Rainmeter.ContextTitle13:find('Off',1,true) and
        options.Rainmeter.ContextTitle14:find('Auto-import',1,true) and options.Rainmeter.ContextTitle14:find('Off',1,true) and
        options.Rainmeter.ContextTitle15=='' and calls[#calls][1]=='!SkinMenu',
        'Background menu retained app actions or misplaced Apps toggles')
    check(#options.Rainmeter.ContextTitle13+2<=30 and #options.Rainmeter.ContextTitle14+2<=30,'Apps menu labels exceed 30-char limit with prefix')
    check(not options.Rainmeter.ContextTitle13:find('[^\32-\126]') and not options.Rainmeter.ContextTitle14:find('[^\32-\126]'),'Apps menu labels must be ASCII only')

    local function checkNoRefresh(fromIdx, msg)
        for i=fromIdx,#calls do check(calls[i][1]~='!Refresh',msg) end
    end
    local function findWriteKey(fromIdx, keyName)
        for i=fromIdx,#calls do
            if calls[i][1]=='!WriteKeyValue' and calls[i][3]==keyName then return calls[i] end
        end
        return nil
    end

    -- Auto-import toggle writes to UserSettings.inc without !Refresh and updates RESCAN hover hint.
    local aiStart=#calls+1
    ToggleAutoImport()
    local aiWrite=findWriteKey(aiStart,'AppsAutoImport')
    check(aiWrite and aiWrite[4]=='1' and aiWrite[5] and aiWrite[5]:find('UserSettings.inc',1,true),'ToggleAutoImport did not write AppsAutoImport=1 to UserSettings.inc')
    check(options.MeterHint.Text:lower():find('auto%-import') and options.MeterHint.Text:lower():find('on'),'ToggleAutoImport on hint mismatch')
    checkNoRefresh(aiStart,'ToggleAutoImport must not issue !Refresh')
    HoverControl('MeterRescan')
    check(options.MeterHint.Text:lower():find('import',1,true) and options.MeterHint.Text:lower():find('shortcut',1,true),'RESCAN hover hint did not reflect auto-import on')
    LeaveControl('MeterRescan')
    aiStart=#calls+1
    ToggleAutoImport()
    aiWrite=findWriteKey(aiStart,'AppsAutoImport')
    check(aiWrite and aiWrite[4]=='0' and aiWrite[5] and aiWrite[5]:find('UserSettings.inc',1,true),'ToggleAutoImport did not write AppsAutoImport=0 to UserSettings.inc')
    check(options.MeterHint.Text:lower():find('auto%-import') and options.MeterHint.Text:lower():find('off'),'ToggleAutoImport off hint mismatch')
    checkNoRefresh(aiStart,'ToggleAutoImport off must not issue !Refresh')

    -- Desktop tidy toggle: strict bang order, concurrency guard, TIDY:FAILED, Hide -> Show.
    local tidyStart=#calls+1
    ToggleDesktopTidy()
    local seq={}
    for i=tidyStart,#calls do
        if calls[i][1]=='!SetVariable' and calls[i][2]=='DesktopTidyMode' then seq[#seq+1]='set:'..calls[i][3]
        elseif calls[i][1]=='!UpdateMeasure' and calls[i][2]=='MeasureDesktopTidy' then seq[#seq+1]='upd'
        elseif calls[i][1]=='!CommandMeasure' and calls[i][2]=='MeasureDesktopTidy' and calls[i][3]=='Run' then seq[#seq+1]='run' end
    end
    check(#seq==3 and seq[1]=='set:Hide' and seq[2]=='upd' and seq[3]=='run','ToggleDesktopTidy Hide bang order invalid')
    check(options.MeterHint.Text:lower():find('tidy',1,true),'ToggleDesktopTidy Hide hint invalid')
    SuiteMenu(); check(options.Rainmeter.ContextTitle13:find('Tidy',1,true) and options.Rainmeter.ContextTitle13:find('On',1,true),'SuiteMenu did not show pending On state')
    local beforeDup=#calls; ToggleDesktopTidy(); check(#calls==beforeDup,'Concurrent ToggleDesktopTidy was not ignored')
    local failStart=#calls+1
    output='TIDY:FAILED access denied'; FinishDesktopTidy()
    check(not findWriteKey(failStart,'DesktopTidy'),'TIDY:FAILED must not write DesktopTidy')
    check(options.MeterHint.Text:lower():find('fail',1,true),'TIDY:FAILED hint mismatch')
    checkNoRefresh(tidyStart,'Desktop tidy failure must not issue !Refresh')

    local hideStart=#calls+1
    ToggleDesktopTidy()
    output='TIDY:OK'; FinishDesktopTidy()
    local tidyWrite=findWriteKey(hideStart,'DesktopTidy')
    check(tidyWrite and tidyWrite[4]=='1' and tidyWrite[5] and tidyWrite[5]:find('UserSettings.inc',1,true),'FinishDesktopTidy did not write DesktopTidy=1 to UserSettings.inc')
    for i=hideStart,#calls do
        check(not (calls[i][1]=='!CommandMeasure' and calls[i][2]=='MeasureLayout'),'FinishDesktopTidy On must not shift layout')
    end
    check(options.MeterHint.Text:lower():find('tidied',1,true),'FinishDesktopTidy On hint mismatch')
    checkNoRefresh(hideStart,'FinishDesktopTidy On must not issue !Refresh')

    local showStart=#calls+1
    ToggleDesktopTidy()
    seq={}
    for i=showStart,#calls do
        if calls[i][1]=='!SetVariable' and calls[i][2]=='DesktopTidyMode' then seq[#seq+1]='set:'..calls[i][3]
        elseif calls[i][1]=='!UpdateMeasure' and calls[i][2]=='MeasureDesktopTidy' then seq[#seq+1]='upd'
        elseif calls[i][1]=='!CommandMeasure' and calls[i][2]=='MeasureDesktopTidy' and calls[i][3]=='Run' then seq[#seq+1]='run' end
    end
    check(#seq==3 and seq[1]=='set:Show' and seq[2]=='upd' and seq[3]=='run','ToggleDesktopTidy Show bang order invalid')
    check(options.MeterHint.Text:lower():find('restor',1,true),'ToggleDesktopTidy Show hint invalid')
    SuiteMenu(); check(options.Rainmeter.ContextTitle13:find('Tidy',1,true) and options.Rainmeter.ContextTitle13:find('Off',1,true),'SuiteMenu did not show pending Off state')
    output='TIDY:OK'; FinishDesktopTidy()
    tidyWrite=findWriteKey(showStart,'DesktopTidy')
    check(tidyWrite and tidyWrite[4]=='0' and tidyWrite[5] and tidyWrite[5]:find('UserSettings.inc',1,true),'FinishDesktopTidy did not write DesktopTidy=0 to UserSettings.inc')
    for i=showStart,#calls do
        check(not (calls[i][1]=='!CommandMeasure' and calls[i][2]=='MeasureLayout'),'FinishDesktopTidy Off must not shift layout')
    end
    check(options.MeterHint.Text:lower():find('restor',1,true),'FinishDesktopTidy Off hint mismatch')
    checkNoRefresh(showStart,'FinishDesktopTidy Off must not issue !Refresh')

    -- Empty-state hint retains click REFRESH and mentions Auto-import shortcuts.
    vars.AppCount='0'; load()
    check(options.MeterHint.Text:lower():find('refresh',1,true) and options.MeterHint.Text:lower():find('auto-import',1,true),'Empty-state hint missing auto-import or refresh guidance')
    vars.AppCount='22'; load()

    -- Reordering the generated catalog must not transfer a pin to a different app.
    for _,field in ipairs({'Key','Name','Label','Path','Favorite','Category','SecondaryAction'}) do
        vars['App09'..field],vars['App10'..field]=vars['App10'..field],vars['App09'..field]
    end
    load()
    OpenMenu('App10')
    check(options.Rainmeter.ContextTitle=='Unpin from favorites','Pin was lost or attached to catalog position')
    check(options.Rainmeter.ContextTitle5=='* Creative','Category override was lost after reload')
    OpenMenu('App01'); check(options.Rainmeter.ContextTitle=='Pin to favorites','Unpin was not durable')

    -- A failed preference write must not mutate the visible configuration.
    vars.AppPreferencesFile=scratch..'/missing/folder/Preferences.txt'
    load(); OpenMenu('App01'); ToggleFavorite()
    check(options.MeterHint.Text:find('Could not save',1,true),'Persistence failure has no feedback')
    OpenMenu('App01'); check(options.Rainmeter.ContextTitle=='Unpin from favorites','Failed save changed the in-memory pin')
    vars.AppPreferencesFile=preferenceFile

    vars.AppCount='32'
    for i=23,32 do
        local id=string.format('App%02d',i)
        vars[id..'Key']=key(i); vars[id..'Name']='Application '..i; vars[id..'Label']='App '..i
        vars[id..'Favorite']='0'; vars[id..'Category']='Utilities'
    end
    vars.AppsOpenCategory='Utilities'; vars.AppsPageUtilities='1'
    load()
    local expanded,footer=vars.AppCardH,options.MeterPrev.Y
    check(isAppVisible('App 15') and not isAppVisible('App 23') and options.MeterPage.Text=='1 / 3','Large category was not paged')
    ChangePage(1)
    check(not isAppVisible('App 15') and isAppVisible('App 23') and isAppVisible('App 30') and not isAppVisible('App 31'),'Second page has wrong apps')
    ChangePage(1)
    check(isAppVisible('App 31') and isAppVisible('App 32') and not isAppVisible('App 23'),'Last page is missing apps')
    check(vars.AppCardH==expanded and options.MeterPrev.Y==footer,'Last page moved the card or navigation controls')
    ChangePage(1); check(options.MeterPage.Text=='3 / 3','Paging exceeded the last page')
    Toggle('Development'); Toggle('Utilities')
    check(options.MeterPage.Text=='3 / 3','Category did not remember its page')
    load(); check(options.MeterPage.Text=='3 / 3','Page was lost after skin reload')

    query='  APPLICATION 31  '; Filter()
    check(isAppVisible('App 31') and not isAppVisible('App 32') and options.MeterFavorites.Text=='RESULTS  1','Case-insensitive search failed')
    check(options.MeterSearch.FontColor=='255,255,255,255','Active search did not use primary color')
    check(tonumber(options.MeterSearch.W)==236*1.125 and meters.MeterClearSearch,'Active search did not shrink width for clear button')
    check(meters.MeterCategory1==false,'Search results retained category controls')
    query='Application 1'; Filter()
    check(isAppVisible('App 1'),'Search omitted a favorite or used the category filter')
    query='['; Filter()
    check(options.MeterFavorites.Text=='RESULTS  0' and meters.MeterEmpty,'Search interpreted a Lua pattern or omitted empty feedback')
    query='#ColorAccent#'; Filter(); EditSearch()
    check(options.MeasureSearch.DefaultValue=='＃coloraccent＃','EditSearch did not escape # in DefaultValue')
    ClearSearch(); check(options.MeterPage.Text=='3 / 3','Clearing search did not restore the category page')
    check(options.MeterSearch.FontColor=='muted' and tonumber(options.MeterSearch.W)==260*1.125,'Cleared search did not restore placeholder color and full width')

    local hoverStart=#calls+1
    Hover('App02')
    check(slotLabel('App 2').FontColor=='10,120,240,255' and hasTint(slotHit('App 2'),'10,120,240,20'),'Hover ignores configured accent')
    Hover('App03'); Leave('App02')
    check(slotLabel('App 2').FontColor=='white' and slotLabel('App 3').FontColor=='10,120,240,255','Fast hover left the previous tile highlighted')
    check(options.MeterHint.Text:find('Application 3',1,true),'Delayed leave cleared the current app hint')
    for i=1,100 do
        HoverTile(i%8+1); LeaveTile((i+7)%8+1)
    end
    HoverControl('MeterCategory5'); HoverControl('MeterCategory6'); LeaveControl('MeterCategory5')
    check(options.MeterHint.Text:find('Productivity',1,true),'Stale control leave cleared the latest hint')
    LeaveControl('MeterCategory6')
    HoverControl('MeterCategory4')
    check(options.MeterCatBg4.Shape:find('Fill Color 10,120,240,44',1,true)~=nil,'Hovering active category did not brighten rounded pill fill')
    LeaveControl('MeterCategory4')
    check(options.MeterCategory4.FontColor=='10,120,240,255' and options.MeterCatBg4.Shape:find('Fill Color 10,120,240,32',1,true)~=nil,'Leaving the active category lost its accent or pill fill')
    ResetHover()
    for i=hoverStart,#calls do
        local call=calls[i]
        check(call[1]~='!ShowMeterGroup' and call[1]~='!HideMeterGroup','Hover rebuilds app visibility')
        check(not (call[1]=='!UpdateMeter' and call[2]=='*'),'Hover updates the entire widget')
        check(not (call[1]=='!SetOption' and (call[3]=='X' or call[3]=='Y' or call[3]=='ToolTipText')),'Hover repositions meters or recreates popup tooltips')
    end
    HoverTile(1)
    LeaveTile(1); check(options.AppTile1Label.FontColor=='white','Hover accent not cleared')
    local realTime, clock = os.time, 1000
    os.time = function() return clock end
    vars.UiAnimations='1'; vars.UiAnimationsBatterySaver='1'; acPower=1
    local animStart=#calls+1
    HoverTile(1)
    check(hasTint(options.AppTile1Hit,'10,120,240,4'),'Animated hover did not start from soft tint alpha')
    local firedTimer=false
    for i=animStart,#calls do
        if calls[i][1]=='!CommandMeasure' and calls[i][2]=='MeasureHoverAnim' and calls[i][3]=='Execute 1' then firedTimer=true end
    end
    check(firedTimer,'Animated hover did not start ActionTimer')
    for _,expectedAlpha in ipairs({8,12,16,20}) do
        AnimStep()
        check(hasTint(options.AppTile1Hit,'10,120,240,'..expectedAlpha),'Hover animation step did not ramp alpha to '..expectedAlpha)
    end
    for i=animStart,#calls do
        check(not (calls[i][1]=='!UpdateMeter' and calls[i][2]=='*'),'Animated hover triggered full skin meter update')
    end
    LeaveTile(1)
    acPower=0; clock=clock+10
    HoverTile(2)
    check(hasTint(options.AppTile2Hit,'10,120,240,20'),'Battery saver did not bypass animated hover timer')
    LeaveTile(2)
    os.time = realTime
    vars.UiAnimations='0'; acPower=1
    OpenFolder(); check(calls[#calls][1]=='["C:/Fixtures/Apps"]','Shortcut folder link did not open')
    local savedFolder=vars.AppShortcutFolder; vars.AppShortcutFolder=''
    OpenFolder(); check(options.MeterHint.Text:find('Click REFRESH',1,true),'Empty shortcut folder gave no hint')
    vars.AppShortcutFolder=savedFolder
    Scan(); local before=#calls; Scan(); check(#calls==before,'Concurrent refresh started')
    check(math.abs(tonumber(options.MeterRescan.X)-276*1.125)<0.01 and options.MeterRescan.StringAlign=='CenterCenter',
        'SCANNING text was not centered inside MeterRescanBg')
    output='APPS:FAILED bad category'; FinishScan()
    check(options.MeterRescan.Text=='RETRY' and math.abs(tonumber(options.MeterRescan.X)-276*1.125)<0.01 and
        options.MeterHint.Text:find('bad category',1,true),'Refresh failure did not center RETRY or surface detail in MeterHint')
    HoverControl('MeterRescan')
    check(options.MeterHint.Text:find('bad category',1,true),'Hovering RETRY lost failure detail')
    LeaveControl('MeterRescan')
    Scan(); output='APPS:PUBLISHED 32 WARNINGS 1'; FinishScan(); check(calls[#calls][1]=='!Refresh','Successful scan did not reload')

    -- Additional configured favorites are demoted into categories, never extra rows.
    vars.AppCount='32'; vars.AppPreferencesFile=scratch..'/NoPreferences.txt'
    for i=1,32 do vars[string.format('App%02dFavorite',i)]='1' end
    vars.AppsOpenCategory=''
    load(); count=visibleCount()
    check(count==8 and vars.AppCardH==compactHeight,'Configured favorite overflow escaped the eight-slot cap')

    vars.AppCount='34'
    for i,category in ipairs({'System','Productivity'}) do
        local id=string.format('App%02d',32+i)
        vars[id..'Key']=key(32+i); vars[id..'Name']=category..' fixture'; vars[id..'Label']=category
        vars[id..'Favorite']='0'; vars[id..'Category']=category
    end
    load(); Toggle('System')
    check(isAppVisible('System') and not isAppVisible('Productivity') and tonumber(slotHit('System').Y)>tonumber(options.MeterCategory6.Y),'System group overlaps the third category row')
    Toggle('Productivity'); check(isAppVisible('Productivity') and not isAppVisible('System'),'Productivity group did not switch exclusively')
    OpenMenu('App34'); MoveTo('System')
    load(); Toggle('System')
    check(isAppVisible('System') and isAppVisible('Productivity'),'New category overrides did not persist')

    dofile(root..'/@Resources/Layout.lua')
    for _,case in ipairs({{1920,1080},{1536,864},{1280,720}}) do
        local w,h=unpack(case)
        local p,_,s=PlanLayout({x=0,y=0,w=w,h=h},1.125,false,false)
        check(p.Apps.x==p[''].x,'Launcher lost music alignment')
        check(p.Apps.y>=p.Visualizer.y+60*s,'Launcher overlaps visualizer')
        check(p.Apps.y+(expanded+24)*s<=h,'Expanded launcher exceeds supported monitor height')
    end
    -- Viewport fitting clamps expanded category page size and reclaims favorites shelf when vertically constrained.
    vars.AppsPageUtilities='1'; load()
    vars.LayoutWorkY='0'; vars.LayoutWorkHeight='820'
    SKIN.GetY=function() return 256 end
    Toggle('Utilities')
    check((tonumber(vars.AppCardH)+24)*1.125<=820-256,'Viewport fitting did not clamp Apps card height inside work area')
    check(isAppVisible('App 1') and isAppVisible('App 15') and not isAppVisible('App 19'),'Constrained viewport did not reduce category page size while keeping favorites')
    vars.LayoutWorkHeight='720'
    Render()
    check((tonumber(vars.AppCardH)+24)*1.125<=720-256,'Compact-favorites viewport fitting exceeded work area')
    check(not isAppVisible('App 1') and options.MeterFavorites.Text:find('COLLAPSE GROUP',1,true),'Tight viewport did not reclaim favorites shelf')
    vars.LayoutWorkHeight='560'
    Render()
    check(not isAppVisible('App 1') and isAppVisible('App 15') and not isAppVisible('App 19'),'Sub-314px viewport did not keep single compact category row without favorites')
    vars.LayoutWorkHeight=nil; vars.LayoutWorkY=nil; SKIN.GetY=nil; Toggle('Utilities')
    for i=9,32 do vars[string.format('App%02dFavorite',i)]='0' end
    load()
    local left = tonumber(slotHit('App 2').X)
    OpenMenu('App02'); MoveFavorite(1)
    check(tonumber(slotHit('App 2').X)>left,'Favorite move did not change displayed order')
    load()
    check(tonumber(slotHit('App 2').X)>left,'Favorite order was lost on refresh')
    OpenMenu('App02'); ToggleAppHidden()
    check(not isAppVisible('App 2'),'Hidden favorite remained visible')
    query='Application 2'; Filter()
    check(not isAppVisible('App 2'),'Hidden app leaked into search results')
    load(); ToggleHidden()
    check(isAppVisible('App 2'),'Hidden app was not available to restore after refresh')
    OpenMenu('App02'); ToggleAppHidden(); ToggleHidden()
    check(isAppVisible('App 2'),'Restored favorite was not visible')
    local normalX=tonumber(slotHit('App 1').X)
    vars.BlurTightFrame='1'; Render()
    check(math.abs(tonumber(slotHit('App 1').X)-(normalX-8*1.125))<0.01,'Tight blur frame did not shift App tile coordinates')
    vars.BlurTightFrame='0'; Render()

    -- Empty favorites + empty category must not overwrite each other.
    for i=1,8 do vars[string.format('App%02dFavorite',i)]='0' end
    vars.App33Category='Utilities'
    vars.AppPreferencesFile=scratch..'/EmptyPref.txt'
    vars.AppsOpenCategory='System'
    load()
    check(meters.MeterEmptyFavorites and meters.MeterEmpty,'Empty favorites and empty category collided on one meter')
    vars.App33Category='System'

    -- Shape hit hover + dynamic SecondaryLabel + Refit() + hidden search placeholder.
    vars.App01Favorite='1'; vars.App01SecondaryLabel='Work - Brave'
    vars.AppsOpenCategory=''
    load()
    local app1Slot=assert(visibleSlotFor('App 1'),'App 1 not visible')
    check(hasTint(options['AppTile'..app1Slot..'Hit'],'0,0,0,1'),'Shape hit meter was not initialized')
    HoverTile(app1Slot)
    check(hasTint(options['AppTile'..app1Slot..'Hit'],'10,120,240,20'),'Shape hit hover did not tint fill')
    HoverSecondaryTile(app1Slot)
    check(options.MeterHint.Text:find('Open Work - Brave',1,true),'HoverSecondary did not display custom secondary label')
    LeaveTile(app1Slot)
    OpenMenu('App01')
    check(options.Rainmeter.ContextTitle9=='Open Work - Brave','App menu did not use custom SecondaryLabel')
    ToggleHidden()
    check(options.MeterSearch.Text=='Search hidden apps...' and options.MeterSearch.FontColor=='muted','Hidden apps view showed blank or wrong search placeholder')
    ToggleHidden()
    vars.LayoutWorkY='0'; vars.LayoutWorkHeight='820'; SKIN.GetY=function() return 256 end
    Toggle('Utilities')
    local beforeRefit=#calls; Refit(); check(#calls==beforeRefit,'Refit re-rendered when height limit did not change')
    vars.LayoutWorkHeight='650'; Refit()
    check(#calls>beforeRefit,'Refit did not re-render when height limit shrank')
    vars.LayoutWorkHeight=nil; vars.LayoutWorkY=nil; SKIN.GetY=nil; vars.AppCatalogShapeHit=nil
    print('PASS: Apps layout, categories, paging, search, menus, scan recovery, durable hiding and favorite order')

    -- Modern Shelf (default) layout: rounded masks, icon-only pinned dock, Profile badge outside mask,
    -- 1-row tabs, slot-reuse meterCache sync, filtering inline pager, compact Pinned fold, live ToggleStyle().
    do
        vars.AppHubStyle = nil
        vars.AppPreferencesFile = scratch .. '/ShelfAppsPrefs.txt'
        vars.AppCount = '18'
        vars.AppsOpenCategory = 'Utilities'
        for i = 1, 18 do
            local id = string.format('App%02d', i)
            vars[id .. 'Key'] = key(i); vars[id .. 'Name'] = 'Shelf App ' .. i; vars[id .. 'Label'] = 'App ' .. i
            vars[id .. 'Path'] = 'C:/Fixtures/Apps/Shelf' .. i .. '.lnk'
            vars[id .. 'Icon'] = (i == 1 or i >= 9) and ('C:/icons/app' .. i .. '.png') or ''
            vars[id .. 'Favorite'] = i <= 8 and '1' or '0'
            vars[id .. 'Category'] = i <= 10 and 'Communication' or 'Utilities'
            vars[id .. 'SecondaryAction'] = (i == 1 or i == 9) and '["C:/Fixtures/Profile.lnk"]' or ''
        end
        local savedAt = vars['@']
        load()
        check(meters.MeterCountBadge == true and options.MeterCountBadge.Text == '18', 'Apps Shelf count badge wrong')
        check(meters.MeterTabRule == true and meters.MeterTabIndicator == true and meters.MeterCatBg1 == false, 'Apps Shelf tab strip or hidden Classic bgs wrong')
        check(options.MeterCategory1.Text == 'Comm' and options.MeterCategory2.Text == 'Dev' and
            options.MeterCategory3.Text == 'Creative' and options.MeterCategory4.Text == 'Utilities' and
            options.MeterCategory5.Text == 'System' and options.MeterCategory6.Text == 'Prod', 'Apps Shelf tab labels mismatch')
        check(meters.AppTile1Label == false and meters.AppTile1Mask == true and meters.AppTile1Profile == true,
            'Shelf pinned app with icon & profile should hide label and keep Profile badge outside mask')
        check(options.AppTile1Hit.Shape:find('Rectangle 0,0,58.50,56.25,13.50', 1, true) ~= nil and
            math.abs(tonumber(options.AppTile1Hit.X) - 34 * 1.125) < 0.01,
            'Shelf pinned hover box should be tight centered 52x50 around 44x44 icon')
        check(math.abs(tonumber(options.AppTile1Profile.X) - 87 * 1.125) < 0.01,
            'Shelf Profile badge should sit cleanly outside the right rim of the rounded icon')
        HoverTile(1)
        check(options.AppTile1Hit.Shape:find('Rectangle 0,0,58.50,56.25,13.50 | Fill Color 10,120,240,20', 1, true) ~= nil,
            'Shelf pinned hover state did not retain tight 52x50 shape')
        LeaveTile(1)
        check(options.AppTile1Back.Shape:find('Fill Color 0,0,0,0', 1, true) ~= nil,
            'Shelf app icon should use transparent hairline rim')
        check(meters.AppTile2Label == false and meters.AppTile2Mask == false and meters.AppTile2Profile == false,
            'Shelf pinned app without icon should hide mask and profile')
        check(options.AppTile2Back.Shape:find('Fill Color 255,245,220,12', 1, true) ~= nil,
            'Shelf missing-icon app should keep filled pill backdrop')
        check(tonumber(vars.AppCardH) <= 500, 'Apps Shelf 2-row height exceeded 500: ' .. tostring(vars.AppCardH))
        -- Slot-reuse check: switching from 2-item tab (Communication) to 8-item tab (Utilities) must keep Profile badge hidden on slots without secondary
        Toggle('Communication')
        check(meters.AppTile9Profile == true and meters.AppTile10Profile == false, 'Communication tab Profile badge wrong')
        Toggle('Utilities')
        for slot = 9, 16 do
            check(meters['AppTile' .. slot .. 'Profile'] == false, 'Reused slot ' .. slot .. ' leaked stale Profile badge')
            check(meters['AppTile' .. slot .. 'Icon'] == true and meters['AppTile' .. slot .. 'Mask'] == true,
                'Reused slot ' .. slot .. ' lost icon or rounded mask')
        end
        -- Search filtering reclaims pinned dock/tabs and places inline pager at Y=96
        query = 'Shelf App'; Filter()
        check(meters.MeterTabRule == false and meters.AppTile1Hit == false, 'Apps Shelf filtering did not reclaim pinned dock/tabs')
        check(options.MeterFavorites.Text == 'RESULTS  18' and meters.MeterNext == true and tonumber(options.MeterNext.Y) == 96 * 1.125,
            'Apps Shelf filtering did not show inline pager at Y=96')
        ClearSearch()
        -- Compact Shelf with 8 pinned games folds Pinned into MeterCategory7
        vars.LayoutWorkY = '0'; vars.LayoutWorkHeight = '620'; SKIN.GetY = function() return 256 end
        Render()
        check((tonumber(vars.AppCardH) + 24) * 1.125 <= 620 - 256, 'Compact Apps Shelf exceeded constrained viewport')
        check(meters.MeterFavorites == false and meters.MeterCategory7 == true and options.MeterCategory7.Text == 'Pinned',
            'Compact Apps Shelf did not fold Pinned into MeterCategory7')
        vars.LayoutWorkHeight = nil; vars.LayoutWorkY = nil; SKIN.GetY = nil; Render()
        -- Live ToggleStyle() writes AppHubStyle to UserSettings.inc and resets Category alignment explicitly in Classic
        vars['@'] = scratch .. '/'
        local startToggle = #calls
        ToggleStyle()
        local wrote = findWriteKey(startToggle, 'AppHubStyle')
        check(wrote and wrote[4] == 'classic' and wrote[5]:find('UserSettings.inc', 1, true), 'Apps ToggleStyle did not write AppHubStyle=classic')
        check(meters.MeterTabRule == false and meters.MeterCatBg1 == true and meters.AppTile1Label == true,
            'Apps live switch to Classic did not restore rounded pills and pinned labels')
        check(options.MeterCategory1.StringAlign == 'LeftCenter' and options.MeterCategory1.Padding == '0,0,0,0' and
            math.abs(tonumber(options.MeterCategory1.Y) - (tonumber(options.MeterCatBg1.Y) + 12 * 1.125)) < 0.01,
            'Apps Shelf->Classic did not center category text inside MeterCatBg1')
        ToggleStyle()
        check(vars.AppHubStyle == 'shelf' and meters.MeterTabRule == true and meters.AppTile1Label == false,
            'Apps live switch back to Shelf failed')
        vars['@'] = savedAt
        print('PASS: Apps Modern Shelf layout, rounded masks, Profile badge outside mask, tab strip, slot-reuse sync, filtering, compact fold and live Shelf/Classic toggle')
    end
end
