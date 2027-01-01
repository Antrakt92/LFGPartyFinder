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
do
    local info = C_LFGList.GetSearchResultPlayerInfo
    local panel = find("FontString", "Find roles").parent
    local healer
    for _, frame in ipairs(frames) do
        if frame.parent == panel and frame.icon and frame.icon.atlas == addon.roles[2].icon then healer = frame end
    end
    local function filter(active)
        healer:SetChecked(active)
        healer.scripts.OnClick(healer)
    end
    C_LFGList.GetSearchResultPlayerInfo = function(id)
        if id == 2 then return {classFilename="MAGE", lfgRoles={dps=true}} end
        if id == 3 then return {lfgRoles={healer=true}} end
        return {classFilename="PRIEST", lfgRoles={healer=true}}
    end
    filter(true)
    receive(1,2)
    assert(sounds == 0 and find("Button", "Players (2)"),
        "sparse roles stay visible but cannot confirm the selected healer filter")
    filter(false)
    addon.db.excludedClasses.MAGE = true
    receive(1,2,3)
    assert(sounds == 0 and find("Button", "Players (2)"),
        "an unknown class cannot confirm a match while any class is excluded")
    filter(true)
    receive(1,2,3,5)
    assert(sounds == 1, "an identified new healer still triggers the match sound")
    filter(false)
    addon.db.excludedClasses.MAGE = nil
    C_LFGList.GetSearchResultPlayerInfo = info
    receive(1)
    sounds = 0
end
do
    local info, isGrouped, members = C_LFGList.GetSearchResultPlayerInfo, IsInGroup, GetNumGroupMembers
    local role = "DAMAGER"
    function IsInGroup() return true end
    function IsInRaid() return false end
    function GetNumGroupMembers() return 3 end
    function UnitIsGroupLeader() return false end
    function UnitGroupRolesAssigned() return role end
    C_LFGList.GetSearchResultPlayerInfo = function(id)
        return {classFilename="MAGE", lfgRoles={dps=id ~= 1, tank=id == 1}}
    end
    addon.db.missingRoles = true
    receive(1)
    role = "NONE"
    receive(1,2)
    assert(sounds == 0 and find("Button", "Players (2)"),
        "a paused Missing filter cannot confirm a new damage match")
    role = "DAMAGER"
    events.scripts.OnEvent(events, "PLAYER_ROLES_ASSIGNED")
    assert(sounds == 0 and find("Button", "Players (1)"))
    local size = GetNumGroupMembers
    function GetNumGroupMembers() end
    receive(1,2,3)
    assert(sounds == 0, "an unreadable party size cannot turn off Missing for an alert")
    GetNumGroupMembers = size
    local data = C_LFGList.GetActivityInfoTable(1)
    data.maxNumPlayers = 0
    receive(1,2,3,5)
    data.maxNumPlayers = 5
    assert(sounds == 0, "a placeholder capacity cannot turn off Missing for an alert")
    receive(1,2)
    addon.db.missingRoles = false
    role = "NONE"
    receive(1,2,3)
    assert(sounds == 1, "an intentionally disabled filter must still allow new listing sounds")
    IsInGroup, C_LFGList.GetSearchResultPlayerInfo = isGrouped, info
    IsInRaid, GetNumGroupMembers, UnitIsGroupLeader, UnitGroupRolesAssigned = nil, members, nil, nil
    receive(1)
    sounds = 0
end
do
    Enum = { SendReportResult = { Success = 0 }, ReportType = { GroupFinderPosting = 4 } }
    local function receiveAndReport(withOtherMatch)
        ids = withOtherMatch and {1,2,3} or {1,2}
        assert(search())
        events.scripts.OnEvent(events, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
        ids = withOtherMatch and {1,3} or {1}
        events.scripts.OnEvent(events, "REPORT_PLAYER_RESULT", 0, 4)
        table.remove(deferred)()
        assert(#addon.players == #ids)
    end
    receiveAndReport(false)
    assert(sounds == 0, "a reported row removed in the same frame cannot trigger an alert")
    receiveAndReport(true)
    assert(sounds == 1 and addon.IsNewListing(addon.players[2]), "a surviving match still alerts once")
    receive(1)
    sounds = 0
end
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
do
    local active, entry, counts = C_LFGList.HasActiveEntryInfo, C_LFGList.GetActiveEntryInfo, C_LFGList.GetSearchResultMemberCounts
    local tank = {tank=true, healer=false, dps=false}
    local roles = tank
    C_LFGList.HasActiveEntryInfo = function() return true end
    C_LFGList.GetActiveEntryInfo = function() return {activityIDs={1}} end
    C_LFGListRoles = { GetRoles=function() return roles end }
    C_LFGList.GetSearchResultMemberCounts = function(id)
        return {TANK_REMAINING=id == 1 and 1 or 0, HEALER_REMAINING=0, DAMAGER_REMAINING=id == 1 and 0 or 1}
    end
    receive(1)
    roles = nil
    receive(1,2)
    assert(sounds == 2 and find("Button", "Groups (2)"),
        "a paused Fits me filter cannot confirm a match from stale saved roles")
    roles = tank
    events.scripts.OnEvent(events, "LFG_LIST_ROLE_UPDATE")
    assert(sounds == 2 and find("Button", "Groups (1)"))
    roles = {tank=false, healer=false, dps=false}
    receive(1,2,3)
    assert(sounds == 3, "an explicitly empty selection does not imply unavailable role data")
    local preferred = addon.PreferredRole
    C_LFGList.HasActiveEntryInfo = function() return false end
    addon.db.listingRoles = nil
    addon.PreferredRole = function() return "tank" end
    receive(1)
    addon.PreferredRole = function() return "dps", nil, true end
    receive(1,2)
    assert(sounds == 3 and find("Button", "Groups (2)"),
        "a fallback while talent data is missing does not prove a role match")
    addon.db.listingRoles = {dps=true}
    receive(1,2,3)
    assert(sounds == 4 and find("Button", "Groups (2)"), "an explicit damage preference still matches")
    addon.PreferredRole = preferred
    C_LFGList.HasActiveEntryInfo, C_LFGList.GetActiveEntryInfo, C_LFGList.GetSearchResultMemberCounts = active, entry, counts
    C_LFGListRoles = nil
    receive(1)
    sounds = 2
end
do
    local originalCounts = C_LFGList.GetSearchResultMemberCounts
    C_LFGList.GetSearchResultMemberCounts = function(id)
        if id == 2 then
            return { TANK=1, HEALER=0, DAMAGER=3, TANK_REMAINING=0, HEALER_REMAINING=1, DAMAGER_REMAINING=1 }
        end
        return originalCounts(id)
    end
    receive(1,2)
    assert(sounds == 2, "two reported openings in a 4/5 party must not trigger a new match sound")
    local group = addon.groups[2]
    local matches, uncertain = addon.FilterGroups(addon.groups, {tank=true}, {dps=true})
    assert(#matches == 1 and matches[1] == group and uncertain[group],
        "known members stay filterable while the open roles are inconsistent")
    assert(not group.openRoles.dps and not group.openRoles.healer)
    addon.db.fitsMe = false
    receive(1)
    receive(1,2)
    assert(sounds == 2 and find("Button", "Groups (2)"),
        "turning off Fits me must not turn impossible openings into alerts")
    addon.db.fitsMe = true
    local info, leader = C_LFGList.GetSearchResultInfo, C_LFGList.GetSearchResultLeaderInfo
    local catalog = C_LFGList.GetActivityInfoTable
    local saved, manual = addon.db.activities, addon.db.manualDungeonSelection
    addon.db.activities, addon.db.manualDungeonSelection = {[1]=true, [2]=true}, true
    C_LFGList.GetSearchResultInfo = function(id)
        local row = info(id)
        row.activityIDs = {2,1}
        return row
    end
    C_LFGList.GetSearchResultLeaderInfo = function() return { areaName="Scarlet Graveyard" } end
    for _, capacity in ipairs({false, 5, 10}) do
        C_LFGList.GetActivityInfoTable = function(id)
            local data = catalog(id)
            if id ~= 2 then return data end
            local other = {}
            for k, v in pairs(data) do other[k] = v end
            other.maxNumPlayers = capacity or nil
            return other
        end
        receive(1)
        receive(1,2)
        local second = addon.groups[2]
        local _, uncertain = addon.FilterGroups(addon.groups, {}, {dps=true})
        assert(second.activity.id == 1 and not second.openRoles.dps and uncertain[second] and sounds == 2,
            "a second dungeon cannot validate two vacancies in the displayed 4/5 party")
    end
    C_LFGList.GetActivityInfoTable = catalog
    C_LFGList.GetSearchResultInfo, C_LFGList.GetSearchResultLeaderInfo = info, leader
    addon.db.activities, addon.db.manualDungeonSelection = saved, manual
    C_LFGList.GetSearchResultMemberCounts = originalCounts
    C_LFGList.GetSearchResultInfo = function(id)
        local row = info(id)
        row.numMembers = 3
        return row
    end
    receive(1)
    receive(1,2)
    assert(sounds == 3, "a confirmed damage opening still matches when the other roles are missing")
    C_LFGList.GetSearchResultInfo = info
    sounds = 2
    receive(1)
end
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
do
    local info, access, restricted = C_LFGList.GetSearchResultInfo, canaccessvalue, {}
    canaccessvalue = function(value) return value ~= restricted and access(value) end
    for _, field in ipairs({"leaderName", "partyGUID", "activityIDs"}) do
        C_LFGList.GetSearchResultInfo = function(id)
            local data = info(id)
            if id == 2 or id == 3 then
                -- Keep the original party identity even after a change of search IDs.
                data.partyGUID = "p" .. id
                if field == "leaderName" then data.leaderName = nil else data[field] = restricted end
            end
            return data
        end
        receive(1,2,3,5,6,7)
        local hidden, contacted = addon.groups[2], addon.groups[3]
        assert(not hidden.target and not contacted.target and sounds == 3, "partial identities never authorize actions or alerts")
        assert(addon.IsHidden(hidden) and find("Button", "Groups (5)"), "an available alias keeps a hidden party out: " .. field)
        assert(addon.ContactHistory(contacted).action == "request", "retain the previous action: " .. field)
    end
    C_LFGList.GetSearchResultInfo, canaccessvalue = info, access
    receive(1,2,3,5,6)
end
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
do
    local info, access, restricted = C_LFGList.GetSearchResultInfo, canaccessvalue, {}
    Enum = Enum or {}
    Enum.AddOnRestrictionType, Enum.AddOnRestrictionState = { Chat=1 }, { Inactive=2 }
    canaccessvalue = function(value) return value ~= restricted and access(value) end
    local function recover(...)
        local before = sounds
        C_LFGList.GetSearchResultInfo = function() return restricted end
        receive(...)
        assert(addon.searchResultState == "unavailable")
        C_LFGList.GetSearchResultInfo = info
        events.scripts.OnEvent(events, "ADDON_RESTRICTION_STATE_CHANGED", 1, 2)
        assert(addon.searchResultState == "complete" and sounds == before)
        for _, group in ipairs(addon.groups) do assert(not addon.IsNewListing(group)) end
    end
    local before = sounds
    addon.db.searchLanguages = {frFR=true}
    recover(1)
    receive(1,2)
    assert(sounds == before + 1 and addon.IsNewListing(addon.groups[2]),
        "the first complete recovery supplies a baseline for the next search")
    events.scripts.OnEvent(events, "ADDON_RESTRICTION_STATE_CHANGED", 1, 2)
    assert(addon.IsNewListing(addon.groups[2]), "a normal repaint preserves a recent match")
    recover(1,2,7)
    receive(1,2,7)
    assert(sounds == before + 1 and not addon.IsNewListing(addon.groups[3]),
        "a recovered match must not be announced as new on the next search")
    C_LFGList.GetSearchResultInfo = function(id)
        if id ~= 7 then return info(id) end
    end
    receive(1,2,7)
    assert(#addon.groups == 2 and addon.searchResultState == "complete")
    C_LFGList.GetSearchResultInfo = info
    events.scripts.OnEvent(events, "ADDON_RESTRICTION_STATE_CHANGED", 1, 2)
    assert(#addon.groups == 3)
    receive(1,2,7)
    assert(sounds == before + 1 and not addon.IsNewListing(addon.groups[3]),
        "temporary nil details for a listed ID must not reannounce the same party")
    canaccessvalue = access
end
print("Passed query-scoped new cards, expiration, sound, partial searches and filters")
