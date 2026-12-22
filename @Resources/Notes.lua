-- Durable per-page edits and opt-in daily checkboxes. Daily resets preserve the
-- task text and undo history; old undo snapshots are normalized before restoring.
local store, data, ctxMenu, page, undo, ready, initializing, initFailed, checkedDay, retryAt, selected
local cachedPageBytes, cachedUndoExists, cachedPages = nil, nil, {}
local defaultHint = 'Right-click a task for options'
local fields = {'Note', 'Status', 'Daily', 'DailyDay'}
local confirmMeters = {'meterConfirmLabel', 'meterConfirmDone', 'meterConfirmAll', 'meterConfirmCancel'}
local function contextMenu()
    if not ctxMenu then ctxMenu = dofile(SKIN:GetVariable('@') .. 'ContextMenu.lua') end
    return ctxMenu
end
local function menuAction(call)
    return '[!CommandMeasure MeasureNotes "' .. call .. '"]'
end
local function display(text)
    return tostring(text or ''):gsub('[\r\n\t]', ' '):gsub('#', '＃'):gsub('%[', '［'):gsub('%]', '］')
end
local function cleanInput(text)
    return tostring(text or ''):gsub('[\r\n\t]', ' '):gsub('"', "'"):gsub('^%s+', ''):gsub('%s+$', '')
end
local function default(field)
    return (field == 'Status' or field == 'Daily') and '0' or ''
end
local function hint(text)
    SKIN:Bang('!SetOption', 'meterHint', 'Text', display(text))
    SKIN:Bang('!UpdateMeter', 'meterHint'); SKIN:Bang('!Redraw')
end
local function blocked()
    if initFailed then
        hint('Notes unavailable; click here or refresh to retry')
        return true
    end
    return initializing == true
end
local function validRow(row)
    row = tonumber(row)
    return row and row == math.floor(row) and row >= 1 and row <= 5 and row or nil
end
local function fallbackTitle()
    return 'Page ' .. tostring(SKIN:GetVariable('CurrentPage', '1'))
end
local function day()
    local hour = tonumber(SKIN:GetVariable('DailyResetHour', '4')) or 4
    return data.day(math.max(0, math.min(23, math.floor(hour))))
end
local function hideConfirm()
    for _, name in ipairs(confirmMeters) do SKIN:Bang('!HideMeter', name) end
    SKIN:Bang('!ShowMeter', 'meterHint')
end
local function updateTabs()
    local active = tonumber(SKIN:GetVariable('CurrentPage', '1')) or 1
    for i = 1, 3 do
        local isCurrent = (i == active)
        SKIN:Bang('!SetOption', 'meterTab' .. i, 'FontColor', isCurrent and '#ColorAccent#' or '#ColorMuted#')
        SKIN:Bang('!SetOption', 'meterTab' .. i, 'FontWeight', isCurrent and '700' or '400')
    end
end
local function apply(changes, skipMirrors)
    for key, value in pairs(changes) do
        SKIN:Bang('!SetVariable', key, value)
        if not skipMirrors then
            if key == 'PageTitle' then
                local shown = cleanInput(value) == '' and fallbackTitle() or display(value)
                SKIN:Bang('!SetVariable', 'PageDisplayTitle', shown)
            else
                local row = key:match('^Note([1-5])$')
                if row then SKIN:Bang('!SetVariable', 'NoteDisplay' .. row, display(value)) end
            end
        end
    end
end
local function styleRow(row, text)
    if text == nil then text = SKIN:GetVariable('Note' .. row, '') end
    local checkMeter, textMeter = 'meterCheck' .. row, 'meterText' .. row
    if text == '' then
        SKIN:Bang('!SetOption', checkMeter, 'Text', '[\\xE710]')
        SKIN:Bang('!SetOption', checkMeter, 'FontColor', '#ColorCheckboxEmpty#')
        SKIN:Bang('!SetOption', textMeter, 'FontColor', '#ColorMuted#')
        SKIN:Bang('!SetOption', textMeter, 'InlineSetting', 'None')
        SKIN:Bang('!SetOption', textMeter, 'FontWeight', '400')
    elseif SKIN:GetVariable('Status' .. row, '0') == '1' then
        SKIN:Bang('!SetOption', checkMeter, 'Text', '[\\xE73E]')
        SKIN:Bang('!SetOption', checkMeter, 'FontColor', '#ColorAccent#')
        SKIN:Bang('!SetOption', textMeter, 'FontColor', '#ColorSecondary#')
        SKIN:Bang('!SetOption', textMeter, 'InlineSetting', 'Strikethrough')
        SKIN:Bang('!SetOption', textMeter, 'InlinePattern', '.*')
        SKIN:Bang('!SetOption', textMeter, 'FontWeight', '400')
    else
        SKIN:Bang('!SetOption', checkMeter, 'Text', '[\\xE739]')
        SKIN:Bang('!SetOption', checkMeter, 'FontColor', '#ColorSecondary#')
        SKIN:Bang('!SetOption', textMeter, 'FontColor', '#colorText#')
        SKIN:Bang('!SetOption', textMeter, 'InlineSetting', 'None')
        SKIN:Bang('!SetOption', textMeter, 'FontWeight', '600')
    end
end
local function render()
    local total, done, daily = 0, 0, 0
    local rawTitle = SKIN:GetVariable('PageTitle', '')
    local title = cleanInput(rawTitle) == '' and fallbackTitle() or display(rawTitle)
    SKIN:Bang('!SetVariable', 'PageDisplayTitle', title)
    SKIN:Bang('!SetOption', 'meterTitle', 'Text', title)
    updateTabs()
    for row = 1, 5 do
        local text = SKIN:GetVariable('Note' .. row, '')
        local shown = display(text)
        local recurring = text ~= '' and SKIN:GetVariable('Daily' .. row, '0') == '1'
        SKIN:Bang('!SetVariable', 'NoteDisplay' .. row, shown)
        SKIN:Bang('!SetOption', 'meterText' .. row, 'Text', text == '' and 'Add task' or shown)
        local width = recurring and '(152*#UiScale#)' or '(172*#UiScale#)'
        SKIN:Bang('!SetOption', 'meterText' .. row, 'W', width)
        SKIN:Bang('!SetOption', 'MeasureInput' .. row, 'W', width)
        SKIN:Bang(recurring and '!ShowMeter' or '!HideMeter', 'meterDaily' .. row)
        styleRow(row, text)
        if text ~= '' then
            total = total + 1
            if recurring then daily = daily + 1 end
            if SKIN:GetVariable('Status' .. row, '0') == '1' then done = done + 1 end
        end
    end
    local progress = total == 0 and 'Click a row to add a task' or done .. '/' .. total .. ' done'
    if daily > 0 then progress = progress .. '  |  ' .. daily .. ' daily' end
    SKIN:Bang('!SetOption', 'meterProgress', 'Text', progress)
end
local function refresh()
    render()
    SKIN:Bang('!UpdateMeter', '*'); SKIN:Bang('!Redraw')
end
function Initialize()
    store = dofile(SKIN:GetVariable('@') .. 'FileStore.lua')
    data = dofile(SKIN:GetVariable('@') .. 'NotesData.lua')
    page, ready, initializing, initFailed, checkedDay, retryAt, selected = SKIN:GetVariable('PageFile'), false, false, false, nil, 0, nil
    undo = page .. '.undo'
    cachedPageBytes = store.recover(page)
    cachedUndoExists = store.exists(undo)
    cachedPages = {}
    SKIN:Bang(cachedUndoExists and '!ShowMeter' or '!HideMeter', 'meterBtnUndo')
end
local function notesFilesExist()
    if not page or not store.exists then return false end
    local prefix = page:match('^(.*[/\\])Page[123]%.inc$')
    if not prefix then return false end
    local currentPath = SKIN:GetVariable('CURRENTPATH', '')
    local settingsPath = currentPath ~= '' and (currentPath .. 'Settings.inc') or (prefix:gsub('Data[/\\]$', '') .. 'Settings.inc')
    if not store.exists(settingsPath) then return false end
    cachedPages = {}
    for number = 1, 3 do
        local path = prefix .. 'Page' .. number .. '.inc'
        if path == page and cachedPageBytes then
            cachedPages[path] = cachedPageBytes
        else
            local bytes = store.recover(path)
            if not bytes then
                cachedPages = {}
                return false
            end
            cachedPages[path] = bytes
        end
    end
    return true
end
function BeginInit()
    if notesFilesExist() then
        Ready()
        return
    end
    cachedPageBytes, cachedUndoExists, cachedPages = nil, nil, {}
    initializing, ready, initFailed = true, false, false
    SKIN:Bang('!DisableMouseAction', 'LeftMouseUpAction', '*')
    SKIN:Bang('!SetOption', 'meterHint', 'MouseActionCursor', '0')
    SKIN:Bang('!SetOption', 'meterHint', 'LeftMouseUpAction', '')
    hint('Preparing notes...')
    SKIN:Bang('!CommandMeasure', 'MeasureInitNotes', 'Run')
end
local function rollover(force, suppressRefresh, activeDoc, activeBytes)
    local today = day()
    if checkedDay == today then return true end
    if not force and os.time() < retryAt then return true end
    local paths, prefix = {page}, page:match('^(.*[/\\])Page[123]%.inc$')
    if prefix then paths = {}; for number = 1, 3 do paths[#paths + 1] = prefix .. 'Page' .. number .. '.inc' end end
    local prefetched = cachedPages
    cachedPages = {}
    local allOk, activeOk, changed = true, true, false
    for _, path in ipairs(paths) do
        local doc = (path == page and activeDoc) or data.parse(prefetched[path] or store.recover(path))
        if not doc then
            allOk = false
            if path == page then activeOk = false end
        else
            local changes = data.rollover(doc, today)
            if next(changes) then
                local updated = data.patch(doc, changes)
                if updated and store.write(path, updated) then
                    if path == page then apply(changes); changed = true end
                else
                    allOk = false
                    if path == page then activeOk = false end
                end
            end
        end
    end
    checkedDay = allOk and today or nil
    retryAt = allOk and 0 or os.time() + 60
    if changed and not suppressRefresh then refresh() end
    if not activeOk or (not force and not allOk) then
        hint('Daily reset could not save. Retrying in one minute.')
    end
    return force and activeOk or allOk
end
local function loadPage(doRollover)
    local bytes = cachedPageBytes
    cachedPageBytes = nil
    if not bytes then bytes = store.recover(page) end
    local doc = data.parse(bytes)
    if not doc then
        cachedPages = {}
        cachedUndoExists = nil
        hint('Could not read this page. Refresh to retry.')
        return false
    end
    local rawTitle = data.get(doc, 'PageTitle', '')
    local values = {PageTitle = cleanInput(rawTitle) == '' and fallbackTitle() or rawTitle}
    for row = 1, 5 do
        for _, field in ipairs(fields) do
            values[field .. row] = data.get(doc, field .. row, default(field))
        end
    end
    apply(values, true); ready = true
    local hasUndo = cachedUndoExists
    cachedUndoExists = nil
    if hasUndo == nil then hasUndo = store.exists(undo) end
    SKIN:Bang(hasUndo and '!ShowMeter' or '!HideMeter', 'meterBtnUndo')
    if doRollover then rollover(true, true, doc, bytes) end
    refresh()
    return true
end
function Ready()
    -- Initialization completes after all personal pages and meters exist. Read the
    -- recovered page too: Rainmeter may have loaded defaults before recovery ran.
    if initFailed then
        SKIN:Bang('!SetOption', 'meterHint', 'MouseActionCursor', '0')
        SKIN:Bang('!SetOption', 'meterHint', 'LeftMouseUpAction', '')
    end
    initializing, initFailed = false, false
    SKIN:Bang('!SetOption', 'meterHint', 'Text', defaultHint)
    loadPage(true)
end
function FailReady()
    initializing, initFailed, ready = false, true, false
    SKIN:Bang('!SetOption', 'meterHint', 'MouseActionCursor', '1')
    SKIN:Bang('!SetOption', 'meterHint', 'LeftMouseUpAction', '[!Refresh]')
    hint('Notes unavailable; click here or refresh to retry')
end
function ResetHint()
    if initFailed then hint('Notes unavailable; click here or refresh to retry')
    elseif not initializing and ready then hint(defaultHint) end
end
local function commit(changes)
    local bytes = store.recover(page)
    local doc = data.parse(bytes)
    local updated = doc and data.patch(doc, changes)
    if not updated then hint('Could not read this page. Your tasks were left unchanged.'); return false end
    if updated == bytes then return true end
    if not store.write(undo, bytes) then hint('Could not save recovery copy. Your page was left unchanged.'); return false end
    SKIN:Bang('!ShowMeter', 'meterBtnUndo')
    if not store.write(page, updated) then hint('Could not save. Your previous tasks were retained.'); return false end
    apply(changes); refresh(); return true
end
function SwitchPage(target)
    if blocked() then return end
    target = tonumber(target)
    if not target or target ~= math.floor(target) or target < 1 or target > 3 then return end
    local current = tonumber(SKIN:GetVariable('CurrentPage', '1')) or 1
    if target == current then
        hideConfirm(); ResetHint(); return
    end
    local prefix = page:match('^(.*[/\\])Page[123]%.inc$')
    if not prefix then return end
    local currentPath = SKIN:GetVariable('CURRENTPATH', '')
    local settingsPath = currentPath ~= '' and (currentPath .. 'Settings.inc') or (prefix:gsub('Data[/\\]$', '') .. 'Settings.inc')
    local sdoc = data.parse(store.recover(settingsPath)) or data.parse('[Variables]\r\nCurrentPage=1\r\n')
    local updated = sdoc and data.patch(sdoc, {CurrentPage = tostring(target)})
    if not updated or not store.write(settingsPath, updated) then
        hint('Could not switch page. Please try again.')
        return
    end
    hideConfirm()
    page = prefix .. 'Page' .. target .. '.inc'
    undo = page .. '.undo'
    selected = nil
    SKIN:Bang('!SetVariable', 'CurrentPage', tostring(target))
    SKIN:Bang('!SetVariable', 'PageFile', page)
    if loadPage(false) then ResetHint() end
end
function OpenNotepad()
    if blocked() then return end
    SKIN:Bang('"' .. page .. '"')
end
function PromptClear()
    if blocked() then return end
    SKIN:Bang('!HideMeter', 'meterHint')
    for _, name in ipairs(confirmMeters) do
        SKIN:Bang('!UpdateMeter', name)
        SKIN:Bang('!ShowMeter', name)
    end
    SKIN:Bang('!Redraw')
end
function CancelClear()
    hideConfirm()
    ResetHint()
end
function Edit(row)
    if blocked() then return end
    row = tonumber(row)
    if row ~= 0 and not validRow(row) then return end
    local measure = row == 0 and 'MeasureInputTitle' or ('MeasureInput' .. row)
    local key = row == 0 and 'PageTitle' or ('Note' .. row)
    local value = display(SKIN:GetVariable(key, '')):gsub('"', "'")
    SKIN:Bang('!SetOption', measure, 'DefaultValue', value)
    SKIN:Bang('!CommandMeasure', measure, 'ExecuteBatch 1')
end
function Save(row)
    if blocked() then return end
    row = tonumber(row)
    if row ~= 0 and not validRow(row) then return end
    if ready and not rollover(true) then return end
    local text = cleanInput(SKIN:GetMeasure('MeasureCommit'):GetStringValue())
    local key = row == 0 and 'PageTitle' or 'Note' .. row
    if row == 0 and text == '' then text = fallbackTitle() end
    if text == SKIN:GetVariable(key, '') then return end
    local changes = {[key] = text}
    if row > 0 and text == '' then
        changes['Status' .. row], changes['Daily' .. row], changes['DailyDay' .. row] = '0', '0', ''
    end
    commit(changes)
end
function Toggle(row)
    if blocked() then return end
    row = validRow(row); if not row then return end
    if ready and not rollover(true) then return end
    if SKIN:GetVariable('Note' .. row, '') == '' then
        SKIN:Bang('!SetOption', 'MeasureInput' .. row, 'DefaultValue', '')
        SKIN:Bang('!CommandMeasure', 'MeasureInput' .. row, 'ExecuteBatch 1'); return
    end
    commit({['Status' .. row] = SKIN:GetVariable('Status' .. row, '0') == '1' and '0' or '1'})
end
function ToggleDaily(row)
    if blocked() then return end
    row = validRow(row or selected); if not row or SKIN:GetVariable('Note' .. row, '') == '' then return end
    if ready and not rollover(true) then return end
    local enabled = SKIN:GetVariable('Daily' .. row, '0') ~= '1'
    if commit({['Daily' .. row] = enabled and '1' or '0', ['DailyDay' .. row] = enabled and day() or ''}) then
        hint(enabled and ('Daily task: resets at ' .. SKIN:GetVariable('DailyResetHour', '4') .. ':00 local time.') or 'One-time task: no automatic reset.')
    end
end
function SuiteMenu()
    selected = nil
    contextMenu().openSuite(SKIN)
end
function MoveTask(delta)
    if blocked() then return end
    local row = validRow(selected)
    if not ready or not row or (delta ~= -1 and delta ~= 1) then return end
    local other = validRow(row + delta)
    if not other or SKIN:GetVariable('Note' .. row, '') == '' or not rollover(true) then return end
    local changes = {}
    for _, field in ipairs(fields) do
        changes[field .. row] = SKIN:GetVariable(field .. other, default(field))
        changes[field .. other] = SKIN:GetVariable(field .. row, default(field))
    end
    if commit(changes) then
        selected = other
        hint(delta == -1 and 'Task moved up.' or 'Task moved down.')
    end
end
function OpenMenu(row)
    if blocked() then return end
    row = validRow(row); if not row then return end
    if SKIN:GetVariable('Note' .. row, '') == '' then SuiteMenu(); return end
    selected = row
    local items = {
        {SKIN:GetVariable('Daily' .. row, '0') == '1' and 'Make one-time' or 'Repeat daily', menuAction('ToggleDaily()')},
        {'Edit task', menuAction('Edit(' .. row .. ')')},
        {'Delete task (undo available)', menuAction("Clear('" .. row .. "')")}
    }
    for _, delta in ipairs({-1, 1}) do
        if validRow(row + delta) then
            items[#items + 1] = {delta == -1 and 'Move up' or 'Move down', menuAction('MoveTask(' .. delta .. ')')}
        end
    end
    contextMenu().openCustom(SKIN, items)
end
function HoverControl(message)
    if blocked() then return end
    hint(message)
end
function HoverDaily(row)
    if blocked() then return end
    row = validRow(row); if not row then return end
    hint('Daily: resets at ' .. SKIN:GetVariable('DailyResetHour', '4') .. ':00  |  Click: options')
end
function HoverCheck(row)
    if blocked() then return end
    row = validRow(row); if not row then return end
    local empty = SKIN:GetVariable('Note' .. row, '') == ''
    SKIN:Bang('!SetOption', 'meterCheck' .. row, 'FontColor', '#ColorAccent#')
    SKIN:Bang('!UpdateMeter', 'meterCheck' .. row)
    if empty then
        SKIN:Bang('!SetOption', 'meterText' .. row, 'FontColor', '#ColorAccent#')
        SKIN:Bang('!UpdateMeter', 'meterText' .. row)
        hint('Click to add a task')
    else
        hint('Click: toggle done  |  Right-click: options')
    end
end
function Hover(row)
    if blocked() then return end
    row = validRow(row); if not row then return end
    local text = SKIN:GetVariable('Note' .. row, '')
    SKIN:Bang('!SetOption', 'meterText' .. row, 'FontColor', '#ColorAccent#')
    SKIN:Bang('!UpdateMeter', 'meterText' .. row)
    if text == '' then
        SKIN:Bang('!SetOption', 'meterCheck' .. row, 'FontColor', '#ColorAccent#')
        SKIN:Bang('!UpdateMeter', 'meterCheck' .. row)
        hint('Click to add a task')
        return
    end
    local recurring = SKIN:GetVariable('Daily' .. row, '0') == '1'
    hint((recurring and 'Daily | ' or '') .. text)
end
function LeaveRow(row)
    row = validRow(row); if not row then return end
    styleRow(row)
    SKIN:Bang('!UpdateMeter', 'meterCheck' .. row)
    SKIN:Bang('!UpdateMeter', 'meterText' .. row)
    SKIN:Bang('!Redraw')
end
function LeaveTab(tab)
    updateTabs()
    SKIN:Bang('!UpdateMeter', 'meterTab' .. tostring(tab))
    SKIN:Bang('!Redraw')
end
function Clear(which)
    if blocked() then return end
    if ready and not rollover(true) then return end
    local changes = {}
    for row = 1, 5 do
        local completed = SKIN:GetVariable('Status' .. row, '0') == '1' and SKIN:GetVariable('Daily' .. row, '0') ~= '1'
        if (which == 'all' or which == tostring(row) or which == 'done' and completed) and SKIN:GetVariable('Note' .. row, '') ~= '' then
            changes['Note' .. row], changes['Status' .. row], changes['Daily' .. row], changes['DailyDay' .. row] = '', '0', '0', ''
        end
    end
    local hadChanges = next(changes) ~= nil
    if hadChanges and not commit(changes) then return end
    selected = nil
    hideConfirm()
    if which == 'done' then
        hint(hadChanges and 'Cleared completed tasks. Daily kept.' or 'No completed one-time tasks to clear.')
    elseif which == 'all' then
        hint(hadChanges and 'Cleared all tasks (undo available).' or 'Page is already empty.')
    else
        hint(hadChanges and 'Task deleted (undo available).' or defaultHint)
    end
end
function Undo()
    if blocked() then return end
    if ready and not rollover(true) then return end
    local history, current = store.recover(undo), store.read(page)
    local doc = data.parse(history)
    if not doc or not current then hint('No recovery copy available.'); return end
    -- An old snapshot must not bring yesterday's checkmarks into today's list.
    local changes = data.rollover(doc, day())
    if next(changes) then history = data.patch(doc, changes) end
    if not history or not store.write(page, history) then hint('Could not restore. Recovery copy retained.'); return end
    if not store.write(undo, current) then
        SKIN:Bang('!Log', 'Notes: restored page, but could not save redo history.', 'Warning')
    end
    hideConfirm()
    selected = nil
    if loadPage(false) then hint('Restored previous version.') end
end
function Update()
    if ready then rollover(false) end
    return 0
end
