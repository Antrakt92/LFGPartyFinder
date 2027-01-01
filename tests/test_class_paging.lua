-- Run with Lua 5.1 and pass the addon directory as the first argument.
local fixturePath = (arg[0]:match("^(.*[/\\])") or "") .. "window_fixture.lua"
local addon, frames = assert(loadfile(fixturePath))(arg[1] or ".")
local scroll
for _, frame in ipairs(frames) do
    if frame.kind == "ScrollFrame" then scroll = frame end
end
local panel = assert(scroll).parent
panel:SetSize(454, 507)

local function seedPlayers(classCount)
    addon.players = {}
    for index = 1, classCount do
        addon.players[index] = {
            class = addon.classOrder[index], count = 1, id = index,
            name = "Player " .. index, target = "Player " .. index,
        }
    end
    addon.groups = {}
    addon.Refresh()
end

local function findLabel(kind, label)
    for _, frame in ipairs(frames) do
        if frame.kind == kind and frame.label == label and frame:IsVisible() then return frame end
    end
    error("Missing " .. label)
end

local function assertPage(first, count, width, height, spacing)
    local visibleCards = 0
    for _, frame in ipairs(frames) do
        if frame.entry and frame.action then assert(frame:IsVisible(), "off-page cards release the old player") end
        if frame.kind == "FontString" and type(frame.label) == "string"
            and frame.label:match("^Player %d+$") and frame:IsVisible() then
            visibleCards = visibleCards + 1
        end
    end
    assert(visibleCards == count, "only the current page's cards are visible")
    for index = 0, count - 1 do
        local card = findLabel("FontString", "Player " .. (first + index)).parent
        assert(card.width == width and card.height == height, "cards keep the same size on every page")
        assert(card.parent.width == width and card.parent.TOPLEFT[1] == index * spacing)
        local atlas = "groupfinder-icon-class-" .. addon.classOrder[first + index]:lower()
        local header
        for _, frame in ipairs(frames) do
            if frame.atlas == atlas and frame.parent.kind == "Frame" and frame:IsVisible() then
                header = frame.parent
                break
            end
        end
        assert(header and header.width == width and header.TOPLEFT[1] == index * spacing,
            "class header stays aligned with its cards")
    end
end

local filterCalls = 0
local matchesPlayer = addon.PlayerMatchesFilters
addon.PlayerMatchesFilters = function(...)
    filterCalls = filterCalls + 1
    return matchesPlayer(...)
end
seedPlayers(9)
assert(filterCalls == 9, "player cards and tab counts share one filter pass")
panel.scripts.OnSizeChanged(panel)
assert(filterCalls == 9, "resizing only lays out the already filtered players")
local firstCard = findLabel("FontString", "Player 1").parent
local secondCard = findLabel("FontString", "Player 2").parent
local width, height = firstCard.width, firstCard.height
local spacing = secondCard.parent.TOPLEFT[1]
local nextPage = findLabel("Button", "›")
local previousPage = findLabel("Button", "‹")
local inset = scroll.TOPLEFT[1]
assert(inset == -scroll.BOTTOMRIGHT[1] and 3 * spacing + width == panel.width - 2 * inset,
    "the four columns fill the area between equal side margins")
assertPage(1, 4, width, height, spacing)
do
    local range, moves, barRange = 90, 0, 0
    function scroll:GetVerticalScrollRange() return range end
    function ScrollFrame_OnScrollRangeChanged(frame, _, value)
        assert(frame == scroll)
        barRange = value
    end
    panel.scripts.OnSizeChanged(panel)
    assert(barRange == 90, "a long list enables the scrollbar even if the native range event is delayed")
    function ScrollFrameTemplate_OnMouseWheel(frame, delta)
        assert(frame == scroll)
        moves = moves + delta
    end
    local wheel = scroll.scripts.OnMouseWheel
    wheel(scroll, -1)
    assert(moves == -1)
    assertPage(1, 4, width, height, spacing)
    range = 0
    panel.scripts.OnSizeChanged(panel)
    assert(barRange == 0, "a short list releases the old scrollbar range")
    wheel(scroll, 0)
    assertPage(1, 4, width, height, spacing)
    wheel(scroll, -1)
    assertPage(5, 4, width, height, spacing)
    wheel(scroll, 1)
    assert(moves == -1)
    assertPage(1, 4, width, height, spacing)
end
nextPage.scripts.OnClick(nextPage)
assertPage(5, 4, width, height, spacing)
nextPage.scripts.OnClick(nextPage)
assertPage(9, 1, width, height, spacing)
previousPage.scripts.OnClick(previousPage)
assertPage(5, 4, width, height, spacing)
assert(filterCalls == 9, "changing pages only lays out the already filtered players")
addon.PlayerMatchesFilters = matchesPlayer
seedPlayers(6)
assertPage(5, 2, width, height, spacing)
seedPlayers(7)
assertPage(5, 3, width, height, spacing)
seedPlayers(2)
assertPage(1, 2, width, height, spacing)
do
    local entry = addon.players[1]
    local wide = { path = "Wide.ttf" }
    local slim = { path = "Condensed.ttf" }
    local measurements, writes = 0, 0
    local name, set = firstCard.name, firstCard.name.SetFont
    function name:GetUnboundedStringWidth()
        measurements = measurements + 1
        local n = #self:GetText()
        return n * (self:GetFont() == wide.path and 12 or self:GetFont() == slim.path and 4 or 6)
    end
    function name:SetFont(...)
        writes = writes + 1
        return set(self, ...)
    end
    addon.Refresh()
    assert(measurements == 0, "native names should not require any extra measurements")
    addon.SetAppearancePreview(nil, wide)
    entry.comment, entry.rank = "Looking for a healer", 1
    addon.Refresh()
    assert(name:GetFont() == "Blizzard.ttf", "leave a recognizable name between nearby and comment markers")
    local samples, paints = measurements, writes
    for _ = 1, 25 do addon.Refresh() end
    assert(samples == measurements and paints == writes, "no font churn on unchanged cards")
    entry.name = "Ash"
    addon.Refresh()
    assert(name:GetFont() == wide.path, "a short new name restores the chosen face")
    addon.SetAppearancePreview(nil, slim)
    entry.name = "Stormwind Legend"
    addon.Refresh()
    assert(name:GetFont() == slim.path, "never replace a condensed face with a wider one")
    name.SetFont, name.GetUnboundedStringWidth = nil, nil
    addon.SetAppearancePreview(nil)
    entry.name, entry.comment, entry.rank = "Player 1", nil, nil
    addon.Refresh()
end
panel:SetWidth(474)
panel.scripts.OnSizeChanged(panel)
assertPage(1, 2, width + 5, height, spacing + 5)
local nativeFont = GameFontHighlightSmall
GameFontHighlightSmall = { GetFont = function() return "Fonts\\ARKai_T.ttf", 15 end }
addon.players[3] = {
    class = addon.classOrder[1], count = 1, id = 3,
    name = "Player 3", target = "Player 3", level = 40, roles = { healer = true },
}
addon.Refresh()
local grownCard = findLabel("FontString", "Player 3").parent
assert(grownCard.height > height, "15px native font needs taller player cards")
assert(grownCard.name.TOPLEFT[2] - grownCard.detail.TOPLEFT[2] >= 15)
assert(grownCard.detail.TOPLEFT[2] - grownCard.dungeon.TOPLEFT[2] >= 15)
assert(grownCard.dungeon.TOPLEFT[2] - grownCard.zone.TOPLEFT[2] >= 15)
assert(grownCard.height + grownCard.zone.TOPLEFT[2] > 15, "the last line has room above the card's edge")
assert(grownCard.action.height == grownCard.height - 2 and grownCard.action:IsVisible())
assert(grownCard.TOPLEFT[2] == -grownCard.height - 2, "the lower player card begins after the taller first card")
assert(grownCard.parent.parent.parent.height == grownCard.height - grownCard.TOPLEFT[2],
    "tall player rows contribute their full height to the scroll range")
addon.status = "Dungeon information is loading. Click Search to refresh."
addon.Refresh()
local status = findLabel("FontString", addon.status)
assert(status.maxLines == 1 and status.wordWrap == false,
    "long search status must stay above the class headers at larger font sizes")
local statusHover
for _, frame in ipairs(frames) do
    if frame.allPoints == status then statusHover = frame; break end
end
assert(statusHover)
local savedPlayers = addon.players
seedPlayers(5)
statusHover.scripts.OnMouseWheel(statusHover, -1)
assert(findLabel("FontString", "2 / 2") and findLabel("FontString", "Player 5"),
    "the status hover forwards the header's horizontal class paging")
statusHover.scripts.OnMouseWheel(statusHover, 1)
assert(status.TOPRIGHT[1] < findLabel("FontString", "1 / 2").TOPRIGHT[1], "reserve space for a visible page counter")
addon.players = savedPlayers
addon.Refresh()
local owner, message
GameTooltip = {
    GetOwner = function() return owner end,
    SetOwner = function(_, value) owner = value end,
    SetText = function(_, value) message = value end,
    Show = function() end,
}
function GameTooltip_Hide() owner = nil end
statusHover.scripts.OnEnter(statusHover)
assert(not owner, "a fully visible status needs no tooltip")
status.truncated = true
statusHover.scripts.OnEnter(statusHover)
assert(owner == statusHover and message == addon.status, "the entire clipped status is available on hover")
for _, frame in ipairs(frames) do
    if frame.kind == "Button" and frame.label == "Settings" then frame.scripts.OnClick(); break end
end
assert(not owner and not statusHover:IsVisible(), "leaving search hides its status tooltip and hit area")
assert(not grownCard.entry, "opening Settings releases player rows")
for _, frame in ipairs(frames) do
    if frame.kind == "Button" and frame.label and frame.label:match("^Players") then frame.scripts.OnClick(); break end
end
GameFontHighlightSmall = nativeFont
addon.Refresh()
assert(grownCard.entry == addon.players[3] and grownCard.height == height and grownCard.TOPLEFT[2] == -height - 2,
    "the pooled row and its layout return to the default size")

addon.status = nil
addon.searchResultState = "complete"
addon.openedBefore = true
seedPlayers(9)
nextPage.scripts.OnEnter(nextPage)
assert(owner == nextPage)
previousPage.scripts.OnLeave(previousPage)
assert(owner == nextPage, "a late leave event must not dismiss another control's tooltip")
nextPage:Hide()
assert(not owner, "hiding a hovered page control releases its tooltip even without OnLeave")
nextPage:Show()
addon.players[1].rank, addon.players[5].rank = 1, 2
addon.Refresh()
local nearby = findLabel("Button", "2 nearby")
assert(not nearby.tick:IsShown() and findLabel("FontString", "9 players found"))
nearby.scripts.OnMouseWheel(nearby, -1)
assert(findLabel("FontString", "2 / 3") and findLabel("FontString", "Player 5"),
    "hovering the nearby control keeps the header class paging")
function scroll:SetVerticalScroll(offset) self.offset = offset end
scroll:SetVerticalScroll(35)
nearby.scripts.OnClick()
assert(addon.db.nearbyOnly and nearby.tick:IsShown() and scroll.offset == 0)
assert(not nextPage:IsVisible() and findLabel("Button", "Players (2)")
    and findLabel("FontString", "Player 1") and findLabel("FontString", "Player 5"),
    "only nearby players remain and the grid returns to its first page")
addon.InitializeSettings()
assert(addon.db.nearbyOnly, "the toggle survives SavedVariables initialization")
findLabel("Button", "Groups (0)").scripts.OnClick()
assert(not nearby:IsVisible() and addon.db.nearbyOnly, "the player-only control leaves group filtering independent")
findLabel("Button", "Players (2)").scripts.OnClick()
assert(nearby:IsVisible() and nearby.tick:IsShown())
addon.db.excludedClasses[addon.players[1].class] = true
addon.Refresh()
assert(nearby.label == "1 nearby" and findLabel("Button", "Players (1)")
    and findLabel("FontString", "Player 5"), "class filtering also applies to the nearby result count")
addon.db.excludedClasses = {}

addon.players[1].rank, addon.players[5].rank = nil, nil
addon.Refresh()
assert(nearby.label == "0 nearby" and nearby:IsVisible() and nearby.tick:IsShown()
    and findLabel("FontString", "No nearby players match your filters."), "zero nearby listings can still be bypassed")
findLabel("Button", "Reset filters").scripts.OnClick()
assert(not addon.db.nearbyOnly and not nearby.tick:IsShown() and findLabel("Button", "Players (9)"))

addon.players, addon.searchResultState = nil, nil
addon.Refresh()
assert(nearby.label == "Nearby only", "no result snapshot does not report a known count")
local filter = findLabel("FontString", "Find roles")
local roles = findLabel("FontString", "My roles").parent
local flag = roles.RIGHT[1]
function filter:GetUnboundedStringWidth() return 54.2 end
addon.Refresh()
assert(filter.width >= 56, "leave a pixel for label rounding at fractional scale")
function filter:GetUnboundedStringWidth() return 90 end
addon.Refresh()
for _, panelWidth in ipairs({ 474, 454, 474 }) do
    panel:SetWidth(panelWidth)
    panel.scripts.OnSizeChanged(panel)
    local rolesLeft = panelWidth + flag.TOPRIGHT[1] - flag.width + roles.RIGHT[3] - roles.width
    local buttonRight = nearby.parent.LEFT[3] + nearby.LEFT[1] + nearby.width
    assert(buttonRight + 4 <= rolesLeft, "long translated role filters must not overlap My roles")
    if panelWidth == 474 then assert(filter.width == 72, "wide panels retain space for the translated label") end
end
print("Passed fixed card and header sizes on full and partial pages, including pooled cards")
