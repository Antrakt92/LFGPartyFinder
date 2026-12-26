local fixture = (arg[0]:match("^(.*[/\\])") or "") .. "window_fixture.lua"
local addon, frames, deferred, events, search = assert(loadfile(fixture))(arg[1] or ".")
local now, sounds, ids = 100, 0, {}
function GetTime() return now end
function UnitFactionGroup() return "Horde" end
SOUNDKIT = { MAP_PING = 12 }
function PlaySound(id) assert(id == 12); sounds = sounds + 1 end
local names = {"A", "B", "C", "A", "E", "F", "G", "H"}
C_LFGList.Search = function() end
C_LFGList.GetFilteredSearchResults = function() return #ids, ids end
C_LFGList.GetSearchResultInfo = function(id)
    if not names[id] then return {} end
    return {leaderName=names[id], activityIDs={1}, numMembers=1, hasSelf=false, isDelisted=false}
end
C_LFGList.GetSearchResultPlayerInfo = function(id) return {classFilename=id == 5 and "ROGUE" or "MAGE"} end
local function receive(...)
    ids = {...}
    assert(search())
    events.scripts.OnEvent(events, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
    table.remove(deferred)()
end
local function find(kind, name)
    for _, frame in ipairs(frames) do
        if frame.kind == kind and frame.label == name and frame:IsVisible() then return frame end
    end
    error(name)
end
assert(addon.db.matchSound == false)
find("Button", "Settings").scripts.OnClick()
local sound = find("FontString", "New match sound").parent
sound:SetChecked(true)
sound.scripts.OnClick(sound)
find("Button", "Players").scripts.OnClick()
receive(1)
assert(sounds == 0 and not find("FontString", "A").parent.fresh:IsVisible())
receive(4, 2, 3)
local b = find("FontString", "B").parent
assert(sounds == 1 and b.fresh:IsVisible() and not find("FontString", "A").parent.fresh:IsVisible())
addon.Refresh()
assert(sounds == 1)
now = now + 16
for _, frame in ipairs(frames) do
    if frame.receivedAt and frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, 16) end
end
assert(not b.fresh:IsVisible(), "new listing marks expire without another request")
addon.db.excludedClasses.ROGUE = true
receive(4, 2, 3, 5)
assert(sounds == 1, "hidden classes do not alert")
addon.db.excludedClasses = {}
receive(4, 2, 3, 5, 6, 99)
assert(sounds == 1, "incomplete searches never alert")
receive(4, 2, 3, 5, 6)
assert(sounds == 2, "partial data does not replace the previous complete set")
addon.db.searchLanguages.ruRU = true
receive(7)
assert(sounds == 2 and not find("FontString", "G").parent.fresh:IsVisible())
find("Button", "Settings").scripts.OnClick()
receive(8)
assert(sounds == 2, "do not play a result sound outside the browser")
find("Button", "Groups (0)").scripts.OnClick()
addon.db.listingRoles = {dps=true}
local groupPrefix = "p"
C_LFGList.GetSearchResultInfo = function(id)
    return {leaderName=names[id], activityIDs={1}, numMembers=4, partyGUID=groupPrefix..id, hasSelf=false, isDelisted=false}
end
C_LFGList.GetSearchResultLeaderInfo = function() return {classFilename="MAGE"} end
C_LFGList.GetSearchResultMemberCounts = function(id)
    if id ~= 1 then return {DAMAGER_REMAINING=1} end
end
receive(1)
assert(sounds == 2 and find("Button", "Groups (1)"), "an unconfirmed vacancy stays visible without a match sound")
addon.HideListing({count=4, target="B", partyGUID="p2"})
addon.RecordContact({count=4, target="C", partyGUID="p3"}, "request", now)
receive(1,2,3)
assert(sounds == 2 and find("Button", "Groups (2)"), "hidden and previously contacted groups stay silent")
receive(1,2,3,5,6)
assert(sounds == 3 and find("Button", "Groups (4)"), "two new group matches play one sound")
names[5] = "Changed leader"
receive(1,2,3,5,6)
assert(sounds == 3 and not find("FontString", "Changed leader").parent.fresh:IsVisible(),
    "the same party with a new leader is not a new listing")
groupPrefix = "new-"
receive(1,2,3,5,6)
assert(sounds == 3 and find("Button", "Groups (4)"), "an unchanged search may recycle all party identifiers")
assert(addon.IsHidden(addon.groups[2]) and addon.HiddenCount() == 1)
assert(addon.ContactHistory(addon.groups[3]).action == "request")
assert(not find("FontString", "Changed leader").parent.fresh:IsVisible())
assert(not addon.IsHidden({target="B",count=1}), "a group leader's solo listing has separate history")
addon.RestoreHidden()
assert(not addon.IsHidden(addon.groups[2]) and addon.HiddenCount() == 0)
names[2], groupPrefix = "New party", "next-"
receive(1,2,3,5,6)
assert(sounds == 4 and find("FontString", "New party").parent.fresh:IsVisible(),
    "a different party with a different leader still triggers one sound")
do
    local info = C_LFGList.GetSearchResultInfo
    for _, field in ipairs({"leaderName", "hasSelf", "isDelisted"}) do
        receive(1,2,3,5,6)
        local before = sounds
        C_LFGList.GetSearchResultInfo = function(id)
            local data = info(id)
            if id == 2 then data[field] = nil end
            return data
        end
        receive(7,1,2,3,5,6)
        assert(sounds == before and not addon.IsNewListing(addon.groups[1]),
            "an incomplete identity must not produce partial alerts: " .. field)
        C_LFGList.GetSearchResultInfo = info
        receive(1,2,3,5,6)
        assert(sounds == before and not addon.IsNewListing(addon.groups[2]),
            "recovering an existing identity must not announce it as new: " .. field)
        receive(1,2,3,5,6,7)
        assert(sounds == before + 1 and addon.IsNewListing(addon.groups[6]))
    end
end
print("Passed query-scoped new cards, expiration, sound, partial searches and filters")
