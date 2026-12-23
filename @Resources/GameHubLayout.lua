-- Layout planner for Modern Shelf (tab strip + icon-only pinned dock + utility rail)
-- and Classic (2x4 accordion category pills). All dimensions are logical pixels.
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
local function tabPositions(keys, y)
    local count = #keys
    if count == 0 then return {} end
    local base = hasKey(keys, 'Recent') and
        {Pinned=48, Recent=48, All=34, RPG=38, Action=48, Strategy=56, Other=42} or
        {Pinned=52, Recent=52, All=46, RPG=52, Action=60, Strategy=64, Other=50}
    local gap = count > 6 and 2 or 4
    local rawTotal = 0
    for _, key in ipairs(keys) do rawTotal = rawTotal + (base[key] or 44) end
    local avail = 288 - gap * (count - 1)
    local positions, x = {}, 24
    for i, key in ipairs(keys) do
        local w
        if i == count then
            w = math.max(24, 312 - x)
        else
            w = math.max(24, math.floor((base[key] or 44) * avail / math.max(1, rawTotal)))
        end
        positions[#positions + 1] = {key = key, x = x, y = y, w = w}
        x = x + w + gap
    end
    return positions
end
local function planShelf(s)
    local favorites, count = s.favorites or 0, s.count or 0
    local railCount = s.railCount or 0
    local maximum = s.maximum or 540
    local filtering = s.filtering and true or false
    local selected = s.selected and true or false
    local minimumRows = (count > 0 or selected) and 1 or 0
    if filtering then
        local gridY, rowHeight, footer = 114, 80, 30
        local compact = false
        if gridY + minimumRows * 80 + 30 > maximum then
            rowHeight, footer, compact = 60, 26, true
        end
        local rows = math.max(1, math.min(2, math.floor((maximum - gridY - footer) / rowHeight)))
        local size = rows * 4
        local pages = math.max(1, math.ceil(count / size))
        local page = math.max(1, math.min(pages, math.floor(s.page or 1)))
        local bottom = gridY + math.max(minimumRows, math.ceil(math.min(count, size) / 4)) * rowHeight
        local footerDividerY = bottom + (compact and 2 or 5)
        local hintY = footerDividerY + (compact and 5 or 7)
        return {
            style = 'shelf', compact = compact, hidePinned = true,
            pinY = 114, pinRowH = 44, pinIconSize = 36, pinIconR = 8, pinHitH = 40,
            tabY = 92, tabH = 0, tabRuleY = 92, tabPositions = {},
            sectionY = nil, gridY = gridY, rowHeight = rowHeight,
            iconSize = compact and 36 or 42, iconR = compact and 8 or 9,
            categoryY = 92, categoryStep = 26, categoryPositions = {},
            pageSize = size, page = page, pages = pages,
            first = (page - 1) * size + 1, last = math.min(count, page * size),
            showRail = false, railY = nil, footerDividerY = footerDividerY,
            footerY = 96, hintY = hintY, height = hintY + (compact and 18 or 22)
        }
    end
    local keys = {}
    for _, key in ipairs(s.categoryKeys or {}) do keys[#keys + 1] = key end
    local favRows = favorites > 0 and math.ceil(favorites / 4) or 0
    local pinY = 114
    local pinRowH, pinIconSize, pinIconR, pinHitH = 54, 44, 10, 50
    local tabH, sectionH, rowHeight = 26, selected and 20 or 0, 80
    local showRail = railCount > 0
    local footer = (showRail and 30 or 0) + 28
    local pinBottom = favRows > 0 and (pinY + favRows * pinRowH) or 140
    local tabY = pinBottom + 6
    local gridY = tabY + tabH + 4 + sectionH
    local compact = (gridY + minimumRows * rowHeight + footer > maximum)
    local hidePinned = false
    if compact then
        pinRowH, pinIconSize, pinIconR, pinHitH = 44, 36, 8, 40
        tabH, rowHeight = 24, 60
        showRail = railCount > 0 and maximum >= 360
        footer = (showRail and 30 or 0) + 24
        pinBottom = favRows > 0 and (pinY + favRows * pinRowH) or 134
        tabY = pinBottom + 4
        gridY = tabY + tabH + 2 + sectionH
        if favorites > 0 and (gridY + minimumRows * rowHeight + footer > maximum) then
            hidePinned = true
            tabY = 92
            gridY = tabY + tabH + 2 + sectionH
            if hasKey(keys, 'Recent') then
                for i = #keys, 1, -1 do
                    if keys[i] == 'All' then table.remove(keys, i); break end
                end
            end
            table.insert(keys, 1, 'Pinned')
        end
    end
    local tabs = tabPositions(keys, tabY)
    local rows = math.max(1, math.min(2, math.floor((maximum - gridY - footer) / rowHeight)))
    local size = rows * 4
    local pages = math.max(1, math.ceil(count / size))
    local page = math.max(1, math.min(pages, math.floor(s.page or 1)))
    local activeRows = math.max(minimumRows, math.ceil(math.min(count, size) / 4))
    local bottom = gridY + activeRows * rowHeight
    local footerDividerY = bottom + (compact and 3 or 6)
    local railY = showRail and (footerDividerY + (compact and 5 or 7)) or nil
    local hintY = showRail and (railY + 28) or (footerDividerY + (compact and 5 or 7))
    return {
        style = 'shelf', compact = compact, hidePinned = hidePinned,
        pinY = pinY, pinRowH = pinRowH, pinIconSize = pinIconSize, pinIconR = pinIconR, pinHitH = pinHitH,
        tabY = tabY, tabH = tabH, tabRuleY = tabY + tabH, tabPositions = tabs,
        sectionY = selected and (tabY + tabH + (compact and 2 or 4)) or nil,
        gridY = gridY, rowHeight = rowHeight,
        iconSize = compact and 36 or 42, iconR = compact and 8 or 9,
        categoryY = tabY, categoryStep = tabH, categoryPositions = tabs,
        pageSize = size, page = page, pages = pages,
        first = (page - 1) * size + 1, last = math.min(count, page * size),
        showRail = showRail, railY = railY, footerDividerY = footerDividerY,
        footerY = selected and (tabY + tabH + (compact and 2 or 4)) or hintY,
        hintY = hintY, height = hintY + (compact and 18 or 22)
    }
end
function Layout.plan(s)
    if s and s.style == 'shelf' then return planShelf(s) end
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
    return {
        style = 'classic', compact = compact, hidePinned = compact,
        categoryY = categoryY, categoryStep = step, categoryPositions = positions, gridY = gridY,
        rowHeight = rowHeight, iconSize = tight and 32 or 34, iconR = tight and 6 or 7,
        pageSize = size, page = page, pages = pages,
        first = (page - 1) * size + 1, last = math.min(count, page * size),
        footerDividerY = bottom + (tight and 1 or 3),
        footerY = bottom + (tight and 4 or 8), hintY = bottom + (tight and 20 or 26), height = bottom + footer
    }
end
return Layout
