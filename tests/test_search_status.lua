local fixturePath = (arg[0]:match("^(.*[/\\])") or "") .. "window_fixture.lua"
local addon, frames, deferred, events, search = assert(loadfile(fixturePath))(arg[1] or ".")

local now, resultIDs = 100, { 1 }
function GetTime() return now end
function UnitFactionGroup() return "Horde" end
C_LFGList.Search = function() end
C_LFGList.GetFilteredSearchResults = function() return #resultIDs, resultIDs end
C_LFGList.GetSearchResultInfo = function()
    return { leaderName = "Fresh player", numMembers = 1, activityIDs = { 1 }, hasSelf = false, isDelisted = false }
end
C_LFGList.GetSearchResultPlayerInfo = function() return { classFilename = "MAGE" } end

local function find(kind, label)
    for _, frame in ipairs(frames) do
        if frame.kind == kind and frame.label == label and frame:IsVisible() then return frame end
    end
    error("Missing " .. label)
end

local function receive()
    events.scripts.OnEvent(events, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
    table.remove(deferred)()
end

local owner, tooltip
GameTooltip = {
    GetOwner = function() return owner end,
    SetOwner = function(_, frame) owner = frame end,
    SetText = function(_, value) tooltip = value end,
    Show = function() end,
}
function GameTooltip_Hide() owner, tooltip = nil, nil end

assert(search())
receive()
local status = find("FontString", "1 player found  ·  Updated 0s ago")
local statusHover
for _, frame in ipairs(frames) do
    if frame.kind == "Frame" and frame.allPoints == status then statusHover = frame; break end
end
assert(statusHover and statusHover.scripts.OnUpdate)
local playerName = find("FontString", "Fresh player")
playerName:SetText("unchanged since render")
now = 102
statusHover.scripts.OnUpdate(statusHover, 2)
assert(status:GetText() == "1 player found  ·  Updated 2s ago" and playerName:GetText() == "unchanged since render")
find("Button", "Settings").scripts.OnClick()
assert(not statusHover:IsVisible())
now = 160
find("Button", "Players (1)").scripts.OnClick()
assert(status:GetText() == "1 player found  ·  Updated 1m ago")

statusHover.scripts.OnEnter(statusHover)
assert(not owner, "a short status needs no tooltip before results change")
status.truncated = true
addon.status = "Dungeon information is loading. Click Search to refresh and inspect the longer status text."
addon.Refresh()
assert(owner == statusHover and tooltip == addon.status,
    "an async status update can show a tooltip without requiring the mouse to move")
statusHover.scripts.OnLeave(statusHover)
addon.status = "Search is still loading."
addon.Refresh()
assert(not owner, "an update does not reopen a tooltip after the mouse leaves")
statusHover.scripts.OnEnter(statusHover)
local unrelated = {}
owner = unrelated
addon.Refresh()
statusHover.scripts.OnLeave(statusHover)
assert(owner == unrelated, "status changes and mouse exit preserve an unrelated tooltip")
owner, addon.status, status.truncated = nil, nil, nil

assert(search() and not statusHover.scripts.OnUpdate)
now, resultIDs = 162, {}
receive()
assert(status:GetText():find("^No players found") and statusHover.scripts.OnUpdate)
assert(status.TOPRIGHT[1] == -status.TOPLEFT[1], "empty results can use the space of the hidden page counter")
do
    local original, measurements = status:GetText(), 0
    function status:GetUnboundedStringWidth()
        measurements = measurements + 1
        return self:GetFont() == "Wide.ttf" and 455 or 236
    end
    addon.SetAppearancePreview(nil, { path = "Wide.ttf" })
    status:SetWidth(500)
    addon.Refresh()
    assert(status:GetFont() == "Wide.ttf")
    status:SetWidth(270)
    addon.Refresh()
    assert(status:GetFont() == "Blizzard.ttf" and status:GetText() == original,
        "make the full next step readable when the status line narrows")
    local settled = measurements
    for _ = 1, 10 do statusHover.scripts.OnUpdate(statusHover, 1) end
    assert(measurements == settled, "an unchanged status must not be remeasured on every tick")
    status.width = nil
    addon.Refresh()
    status:SetWidth(270)
    addon.Refresh()
    assert(status:GetFont() == "Blizzard.ttf", "fit again once the anchors settle")
    status:SetWidth(500)
    addon.Refresh()
    assert(status:GetFont() == "Wide.ttf", "restore the selected font when there is room")
    addon.SetAppearancePreview(nil)
    status.GetUnboundedStringWidth, status.width = nil, nil
end
statusHover.scripts.OnEnter(statusHover)
assert(owner == statusHover and tooltip:find("Updated 0s ago", 1, true))
now = 165
statusHover.scripts.OnUpdate(statusHover, 3)
assert(tooltip:find("Updated 3s ago", 1, true))
addon.SelectionChanged()
assert(status:GetText() == "Selection changed. Search again." and not statusHover.scripts.OnUpdate and not owner)
addon.ToggleActivity(1)
assert(status:GetText() == "Choose a dungeon to search.", "clearing the final selection must not prompt a useless search")
addon.ToggleActivity(1)
assert(status:GetText() == "Selection changed. Search again.")
assert(search())
addon.ToggleActivity(1)
search()
receive()
table.remove(deferred)()
assert(status:GetText() == "Choose a dungeon to search.", "a late reply cannot suggest a search without a dungeon")
function InCombatLockdown() return true end
assert(not search() and status:GetText() == "Finish combat before searching.")
function InCombatLockdown() return false end
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
assert(status:GetText() == "Choose a dungeon to search.", "leaving combat must account for empty selection")
print("Passed search age display, tooltip fallback, and status-only refresh")
