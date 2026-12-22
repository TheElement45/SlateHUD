local Display = {}
local lastText, lastUpdated, lastMonitors, lastSkins

local function copyMonitors(src)
    if not src then return nil end
    local copy = {}
    for i = 1, #src do
        local m = src[i]
        copy[i] = {id=m.id, role=m.role, primary=m.primary, dpi=m.dpi, x=m.x, y=m.y, w=m.w, h=m.h, occupancy=m.occupancy}
    end
    return copy
end

local function localSnapshotPath(source, fileName)
    if type(source) == 'string' and source:find('.scratch-', 1, true) then return nil end
    local localApp = os.getenv('LOCALAPPDATA')
    if not localApp or localApp == '' then return nil end
    return localApp .. '\\SlateHUD\\Cache\\' .. fileName
end

function Display.read(path, now)
    local text
    local customPath = (SKIN and SKIN.GetVariable) and SKIN:GetVariable('MonitorSnapshotFile', '') or ''
    if SKIN and SKIN.GetMeasure and customPath == '' then
        local bridge = SKIN:GetMeasure('MeasureMonitorsBridge')
        local bridged = bridge and bridge.GetStringValue and bridge:GetStringValue() or ''
        if bridged ~= '' then text = bridged end
    end
    if not text then
        local file
        if customPath == '' then
            local localPath = localSnapshotPath(path, 'monitors.txt')
            file = localPath and io.open(localPath, 'r') or nil
        end
        if not file then file = io.open(path, 'r') end
        if not file then return end
        text = file:read('*a')
        file:close()
    end
    now = now or os.time()
    if text == lastText and lastUpdated and lastMonitors then
        if lastUpdated > now + 1 then return end
        local copy = copyMonitors(lastMonitors)
        if now - lastUpdated > 4 then return nil, nil, lastSkins, copy end
        return copy, lastUpdated, lastSkins
    end
    local updated = tonumber(text:match('^UPDATED=(%d+)\r?\n'))
    if not updated or updated > now + 1 then return end

    local monitors, skins = {}, nil
    for line in text:gmatch('[^\r\n]+') do
        local id, role, primary, dpi, x, y, w, h, occupied =
            line:match('^(%x+)\t(%a+)\t([01])\t(%d+)\t(-?%d+)\t(-?%d+)\t(%d+)\t(%d+)\t([012?])$')
        if id and tonumber(w) > 0 and tonumber(h) > 0 then
            monitors[#monitors + 1] = {id=id, role=role, primary=primary=='1', dpi=tonumber(dpi),
                x=tonumber(x), y=tonumber(y), w=tonumber(w), h=tonumber(h), occupancy=occupied}
        elseif line == 'SKINS=1' then
            skins = {}
        elseif not line:match('^UPDATED=%d+$') then
            local config, visible = line:match('^SKIN\t([^\t]+)\t([01])$')
            if not skins or not config then return end
            skins[config:lower()] = visible == '1'
        end
    end
    if #monitors == 0 then return end
    table.sort(monitors, function(a, b)
        if a.primary ~= b.primary then return a.primary end
        return a.id < b.id
    end)
    lastText, lastUpdated, lastMonitors, lastSkins = text, updated, monitors, skins
    local copy = copyMonitors(monitors)
    if now - updated > 4 then return nil, nil, skins, copy end
    return copy, updated, skins
end

function Display.roles(monitors, externalId, laptopId)
    local external, laptop
    for _, monitor in ipairs(monitors) do
        if monitor.id == externalId then external = monitor end
        if monitor.id == laptopId then laptop = monitor end
    end
    for _, monitor in ipairs(monitors) do
        if not external and monitor.role == 'external' and monitor ~= laptop then external = monitor end
        if not laptop and monitor.role == 'laptop' and monitor ~= external then laptop = monitor end
    end
    if not external then
        for _, monitor in ipairs(monitors) do
            if monitor.role == 'unknown' and monitor ~= laptop then external = monitor; break end
        end
    end
    return external, laptop, monitors[1]
end

-- Require new samples spanning the delay. Re-reading the same file, including
-- after the helper stalls, must never settle a pending transition.
function Display.stabilize(state, external, updated, includeMaximized)
    local value
    if updated then
        if not external then value = false
        elseif external.occupancy ~= '?' then
            value = external.occupancy == '1' or (includeMaximized and external.occupancy == '2') or false
        end
    end
    local identity = external and external.id or ''
    if value == nil or value == state.active then
        state.pending, state.since = nil, nil
    elseif state.pending ~= value or state.identity ~= identity or updated < state.since or updated - state.last > 2 then
        state.pending, state.since = value, updated
    elseif updated - state.since >= 2 then
        state.active, state.pending = value, nil
    end
    state.last, state.identity = updated, identity
    return state.active
end

return Display
