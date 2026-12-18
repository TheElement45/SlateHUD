local M = {}

function M.historyPath(usagePath, customPath, fileName)
    if type(customPath) == 'string' and customPath ~= '' then
        return customPath
    end
    local dir = type(usagePath) == 'string' and usagePath:match('^(.*[/\\])[^/\\]+$') or ''
    return dir .. (fileName or 'usage-history.csv')
end

function M.dayIndex(dateStr)
    if type(dateStr) ~= 'string' then return nil end
    local y, m, d = dateStr:match('^(%d%d%d%d)%-(%d%d)%-(%d%d)$')
    if not y then return nil end
    local t = os.time({year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12, min = 0, sec = 0})
    if not t then return nil end
    return math.floor(t / 86400)
end

function M.load(path, store)
    local entries = {}
    if not path or path == '' or not store or not store.read then return entries end
    local raw = store.read(path)
    if not raw or raw == '' then return entries end
    for line in raw:gmatch('[^\r\n]+') do
        local d, a, b = line:match('^(%d%d%d%d%-%d%d%-%d%d),([%d.]+),([%d.]+)')
        if d then
            entries[d] = {
                a = math.max(0, tonumber(a) or 0),
                b = math.max(0, tonumber(b) or 0)
            }
        end
    end
    return entries
end

function M.save(path, header, entries, store)
    if not path or path == '' or not store or not store.write then return false end
    local dates = {}
    for d, _ in pairs(entries or {}) do
        if type(d) == 'string' and d:match('^%d%d%d%d%-%d%d%-%d%d$') then
            dates[#dates + 1] = d
        end
    end
    table.sort(dates)
    local lines = {(header or 'Date,A,B') .. '\n'}
    for i = 1, #dates do
        local d = dates[i]
        local e = entries[d]
        lines[#lines + 1] = string.format('%s,%.0f,%.0f\n', d, math.max(0, tonumber(e.a) or 0), math.max(0, tonumber(e.b) or 0))
    end
    return store.write(path, table.concat(lines))
end

function M.pastTotals(entries, todayStr)
    local totals = {d7a = 0, d7b = 0, d30a = 0, d30b = 0, alla = 0, allb = 0}
    local todayIdx = M.dayIndex(todayStr)
    for d, e in pairs(entries or {}) do
        if d ~= todayStr then
            local a = math.max(0, tonumber(e.a) or 0)
            local b = math.max(0, tonumber(e.b) or 0)
            totals.alla = totals.alla + a
            totals.allb = totals.allb + b
            if todayIdx then
                local idx = M.dayIndex(d)
                if idx then
                    local diff = todayIdx - idx
                    if diff >= 1 and diff <= 6 then
                        totals.d7a = totals.d7a + a
                        totals.d7b = totals.d7b + b
                    end
                    if diff >= 1 and diff <= 29 then
                        totals.d30a = totals.d30a + a
                        totals.d30b = totals.d30b + b
                    end
                end
            end
        end
    end
    return totals
end

return M
