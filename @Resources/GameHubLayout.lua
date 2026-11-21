-- Pure Apps-style tile planning; all dimensions are logical pixels.
local Layout = {}
local function hasKey(list, target)
    if not list then return false end
    for _, key in ipairs(list) do if key == target then return true end end
    return false
end
local function sectionOf(key)
    if key == 'Recent' or key == 'Favorites' or key == 'All' then return 'quick' end
    if key == 'Platforms' or key == 'Utilities' then return 'tools' end
    return 'genres'
end
local function categoryPositions(s, compact, y, step)
    local keys = {}
    local foldAll = compact and (s.favorites or 0) > 0 and hasKey(s.categoryKeys, 'Recent')
    if compact and (s.favorites or 0) > 0 then keys[#keys + 1] = 'Favorites' end
    for _, key in ipairs(s.categoryKeys or {}) do
        if not (foldAll and key == 'All') then keys[#keys + 1] = key end
    end
    if not s.categoryKeys then
        for i = 1, (s.categories or 0) do keys[#keys + 1] = 'RPG' end
    end
    local positions, previous, column = {}, nil, 0
    for index, key in ipairs(keys) do
        local section = sectionOf(key)
        if previous and section ~= previous then
            if column > 0 then y = y + step end
            y = y + (compact and 2 or 4); column = 0
        end
        local nextKey = keys[index + 1]
        local lone = (column == 0) and (not nextKey or sectionOf(nextKey) ~= section)
        positions[#positions + 1] = {x = 24 + column * 148, y = y, w = lone and 288 or 140}
        if lone then
            y = y + step; column = 0
        else
            column = column + 1
            if column == 2 then column = 0; y = y + step end
        end
        previous = section
    end
    if column > 0 then y = y + step end
    return positions, y + 4
end
function Layout.plan(s)
    local favorites, categories, count = s.favorites or 0, s.categories or 0, s.count or 0
    local maximum = s.maximum or 540
    local filtering = s.filtering and true or false
    local minimumRows = (count > 0 or s.selected) and 1 or 0
    local positions, gridY, categoryY, compact, rowHeight, step, footer
    if filtering then
        categoryY, gridY, positions, compact = 104, 108, {}, false
        rowHeight, step, footer = 72, 28, 48
        if gridY + minimumRows * 72 + 48 > maximum then
            rowHeight, footer = 60, 26
        end
    else
        local favRows = favorites > 0 and math.ceil(favorites / 4) or 0
        categoryY = favorites > 0 and (108 + favRows * 72 + 6) or 140
        positions, gridY = categoryPositions(s, false, categoryY, 28)
        compact = gridY + minimumRows * 72 + 48 > maximum
        rowHeight, step, footer = 72, 28, 48
        if compact then
            if favorites > 0 then categories = categories + 1 end
            categoryY, rowHeight, step, footer = 88, 60, 24, 26
            positions, gridY = categoryPositions(s, true, categoryY, step)
        end
    end
    local rows = math.max(1, math.min(2, math.floor((maximum - gridY - footer) / rowHeight)))
    local size = rows * 4
    local pages = math.max(1, math.ceil(count / size))
    local page = math.max(1, math.min(pages, math.floor(s.page or 1)))
    local bottom = gridY + math.max(minimumRows, math.ceil(math.min(count, size) / 4)) * rowHeight
    local tight = (footer == 26)
    return {compact = compact, categoryY = categoryY, categoryStep = step, categoryPositions = positions, gridY = gridY,
        rowHeight = rowHeight, pageSize = size, page = page, pages = pages,
        first = (page - 1) * size + 1, last = math.min(count, page * size),
        footerY = bottom + (tight and 4 or 8), hintY = bottom + (tight and 20 or 26), height = bottom + footer}
end
return Layout
