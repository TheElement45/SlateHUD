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
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if m < 1 or m > 12 or d < 1 or d > 31 then return nil end
    -- Howard Hinnant's Gregorian civil-day formula (DST/timezone independent).
    if m <= 2 then y = y - 1 end
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local mp = m > 2 and (m - 3) or (m + 9)
    local doy = math.floor((153 * mp + 2) / 5) + d - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
    return era * 146097 + doe - 719468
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
    local includeGiB = type(header) == 'string' and header:find('GiB', 1, true) ~= nil
    local lines = {(header or 'Date,A,B') .. '\n'}
    for i = 1, #dates do
        local d = dates[i]
        local e = entries[d]
        local a = math.max(0, tonumber(e.a) or 0)
        local b = math.max(0, tonumber(e.b) or 0)
        if includeGiB then
            lines[#lines + 1] = string.format('%s,%.0f,%.0f,%.3f,%.3f\n', d, a, b, a / 1073741824, b / 1073741824)
        else
            lines[#lines + 1] = string.format('%s,%.0f,%.0f\n', d, a, b)
        end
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
