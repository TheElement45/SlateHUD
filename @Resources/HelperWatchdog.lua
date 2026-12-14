-- Only launch recovery when the daemon's independent heartbeat is stale.
local attemptedAt
local function localSnapshotPath(source, fileName)
    if type(source) == 'string' and source:find('.scratch-', 1, true) then return nil end
    local localApp = os.getenv('LOCALAPPDATA')
    if not localApp or localApp == '' then return nil end
    return localApp .. '\\SlateHUD\\Cache\\' .. fileName
end
function Check()
    local now = os.time()
    local customPath = SKIN:GetVariable('HelperHealthFile', '')
    local text = ''
    if customPath == '' and SKIN and SKIN.GetMeasure then
        local bridge = SKIN:GetMeasure('MeasureHealthBridge')
        text = bridge and bridge.GetStringValue and bridge:GetStringValue() or ''
    end
    if text == '' then
        local source = SKIN:GetVariable('@', '')
        if customPath ~= '' then
            local file = io.open(customPath, 'r')
            text = file and file:read('*a') or ''
            if file then file:close() end
        else
            local localPath = localSnapshotPath(source, 'helper-health.txt')
            local file = localPath and io.open(localPath, 'r') or nil
            if not file then file = io.open(source .. 'Cache/helper-health.txt', 'r') end
            text = file and file:read('*a') or ''
            if file then file:close() end
        end
    end
    local updated = tonumber(text:match('^UPDATED=(%d+)%s*$'))
    if updated and updated <= now + 1 and now - updated <= 15 then return end
    if attemptedAt and now >= attemptedAt and now - attemptedAt < 15 then return end
    attemptedAt = now
    SKIN:Bang('!CommandMeasure', 'MeasureHelper', 'Run')
end
function Update()
    Check()
    return 0
end
