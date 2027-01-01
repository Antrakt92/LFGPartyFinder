-- Run with Lua 5.1 and pass the addon directory as the first argument.
local root = arg[1] or "."
local addon = {}
local requests, timers, visibleIDs, results = {}, {}, {}, {}
local level, combat, clock = 32, false, 0
local searchDeadline = 30
local function canContinueAutomaticSearch() return true end
local searchRejected, searchFailedInline, searchReceivedInline = false, false, false
local blockedSearchEvent, blockedAddon
local activities = {
    [10] = { shortName = "", groupFinderActivityGroupID = 0, orderIndex = 0, fullName = "Eligible dungeon", minLevelSuggestion = 20, maxLevelSuggestion = 60, maxNumPlayers = 5 },
    [20] = { shortName = "", groupFinderActivityGroupID = 0, orderIndex = 0, fullName = "Higher dungeon", minLevelSuggestion = 33, maxLevelSuggestion = 60 },
    [30] = { shortName = "", groupFinderActivityGroupID = 0, orderIndex = 0, fullName = "Lower dungeon", minLevelSuggestion = 20, maxLevelSuggestion = 32 },
}

function canaccessvalue() return true end
function GetTime() return clock end
function UnitLevel() return level end
function UnitFactionGroup() return "Horde" end
function InCombatLockdown() return combat end
function strcmputf8i(a, b)
    a, b = a:lower(), b:lower()
    return a == b and 0 or (a < b and -1 or 1)
end
function hooksecurefunc(owner, method, hook)
    local original = assert(owner[method])
    owner[method] = function(...)
        local result = original(...)
        hook(...)
        return result
    end
end

local events = { registered = {} }
function events:RegisterEvent(event) self.registered[event] = true end
function events:SetScript(_, handler) self.handler = handler end
function CreateFrame() return events end
local function fire(event, ...)
    assert(events.registered[event])
    events.handler(events, event, ...)
end

C_Timer = { After = function(delay, callback) timers[#timers + 1] = { clock + delay, callback } end }
local function advance(seconds)
    local untilTime = clock + seconds
    while true do
        local nextTimer
        for index, timer in ipairs(timers) do
            if timer[1] <= untilTime and (not nextTimer or timer[1] < timers[nextTimer][1]) then nextTimer = index end
        end
        if not nextTimer then break end
        local timer = table.remove(timers, nextTimer)
        clock = timer[1]
        local count = #requests
        timer[2]()
        assert(#requests == count, "a timer dispatched a protected search")
    end
    clock = untilTime
end

C_LFGList = {
    GetAvailableActivities = function() return { 10, 20, 30 } end,
    GetActivityInfoTable = function(id) return activities[id] end,
    GetActiveEntryInfo = function() end,
    HasActiveEntryInfo = function() return false end,
    GetFilteredSearchResults = function() return #visibleIDs, visibleIDs end,
    GetSearchResultInfo = function(id) return results[id] end,
    GetSearchResultPlayerInfo = function() return { classFilename = "MAGE" } end,
    Search = function(category, _, _, languages, _, _, ids)
        requests[#requests + 1] = { category = category, ids = ids, languages = languages }
        if blockedSearchEvent then
            fire(blockedSearchEvent, blockedAddon or "PartyFinderForever", "UNKNOWN()")
            return
        end
        if searchRejected then return false end
        if searchReceivedInline then fire("LFG_LIST_SEARCH_RESULTS_RECEIVED") end
        if searchFailedInline then fire("LFG_LIST_SEARCH_FAILED") end
    end,
}

for _, name in ipairs({ "Data", "Locales", "Appearance", "Finder" }) do
    assert(loadfile(root .. "/" .. name .. ".lua"))("PartyFinderForever", addon)
end

local function selectDungeons(...)
    local selected = {}
    for _, id in ipairs({...}) do selected[id] = true end
    addon.db.manualDungeonSelection = true
    addon.db.activities = selected
    addon.SelectionChanged()
end

local function result(id, name, ...)
    results[id] = { numMembers = 1, leaderName = name, activityIDs = {...}, isDelisted = false, hasSelf = false }
end

local function receive(...)
    visibleIDs = {...}
    fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    advance(0)
end

local function searchFailed()
    fire("LFG_LIST_SEARCH_FAILED")
    advance(0)
end

PartyFinderForeverDB = { manualDungeonSelection = "false", activities = { [10] = false, [20] = true, ["30"] = true } }
addon.InitializeSettings()
assert(addon.db.manualDungeonSelection == nil and addon.db.activities[20] == true)
assert(next(addon.db.activities) == 20 and next(addon.db.activities, 20) == nil)
assert(addon.db.fitsMe == true, "Fits me defaults to enabled for an existing profile without the preference")
addon.db.fitsMe = false
addon.InitializeSettings()
assert(addon.db.fitsMe == false, "Fits me remembers an explicitly disabled preference")

selectDungeons(10, 20)
result(1, "Original", 10)
result(2, "Different activity", 30)
result(3, "Matching but foreign", 10)
result(4, "New selection", 20)
result(5, "Unknown ownership", 10)
results[5].hasSelf = nil
result(6, "Unknown activity", 10)
results[6].activityIDs = nil
result(7, "Unknown listing state", 10)
results[7].isDelisted = nil
assert(addon.SearchFromClick() and requests[#requests].ids[1] == 10 and #requests[#requests].ids == 1)
local languages = requests[#requests].languages
local count = 0
for _, enabled in pairs(languages) do assert(enabled == true); count = count + 1 end
assert(count == 11, "search explicitly requests every available language by default")
receive(1)
assert(#addon.players == 1 and addon.players[1].name == "Original")
do
    local available = C_LFGList.GetAvailableActivities
    C_LFGList.GetAvailableActivities = function() return {10,10,20,30} end
    assert(#addon.SelectedActivities() == 1, "duplicate dungeon IDs cannot duplicate the selection")
    assert(addon.SearchFromClick() and #requests[#requests].ids == 1)
    receive(1)
    C_LFGList.GetAvailableActivities = available
end
addon.db.searchLanguages = { deDE = true, ruRU = true, fake = true }
addon.InitializeSettings()
assert(addon.SearchFromClick())
languages = requests[#requests].languages
assert(languages.deDE and languages.ruRU and languages.enUS == false and languages.fake == nil)
receive(1)
addon.db.searchLanguages = {}
assert(addon.SearchFromClick())
receive(1, 5, 6, 7)
assert(#addon.players == 4 and addon.players[1].target == "Original")
for index = 2, 4 do assert(addon.players[index].name and addon.players[index].target == nil) end

level = 33
fire("PLAYER_LEVEL_UP")
assert(#addon.SelectedActivities() == 2 and #addon.players == 0 and addon.status:find("Selection changed", 1, true))
level = 32
selectDungeons(10)
assert(addon.SearchFromClick())
receive(1)

visibleIDs = {3}
fire("LFG_LIST_SEARCH_RESULT_UPDATED", 3)
advance(0.2)
assert(#addon.players == 1 and addon.players[1].id == 1, "an unowned result-update event must not replace the current rows")
result(1, "Updated", 10)
fire("LFG_LIST_SEARCH_RESULT_UPDATED", 1)
advance(0.2)
assert(#addon.players == 1 and addon.players[1].name == "Updated", "owned rows repaint without reading a different global result list")
local function resumeWithClick(count)
    assert(#requests == count, "a timer cannot reuse the original click")
    assert(addon.status == "Click Search to refresh.", tostring(addon.status))
    assert(addon.SearchFromClick() and #requests == count + 1)
end

C_LFGList.Search(2, 0, 0, nil, false, nil, {30})
assert(#addon.players == 1 and not addon.players[1].target, "previous results can be read while the foreign search owns the cache")
local before = #requests
assert(addon.Search(canContinueAutomaticSearch) and #requests == before, "an automatic opening request waits for the native search to settle")
receive(2)
advance(0)
resumeWithClick(before)
assert(#requests == before + 1 and requests[#requests].ids[1] == 10)
receive(2)
assert(#addon.players == 0 and addon.status == "Searching…", "a late response for a different dungeon cannot complete the request")
receive(1)
assert(#addon.players == 1 and addon.players[1].id == 1)

assert(addon.SearchFromClick())
level = 33
selectDungeons(20)
assert(addon.status == "Waiting for the previous search to finish…")
before = #requests
assert(addon.Search(canContinueAutomaticSearch) and #requests == before)
searchFailed()
advance(0)
resumeWithClick(before)
assert(#requests == before + 1 and requests[#requests].ids[1] == 20, "an explicit search uses the changed selection after a discarded failure")
receive(4)
assert(#addon.players == 1 and addon.players[1].id == 4)

do
    selectDungeons(10, 20)
    result(81, "Two dungeons", 20, 10, 20)
    assert(addon.SearchFromClick())
    receive(81)
    local list = addon.players[1].listedDungeons
    assert(#list == 2 and list[1].order < list[2].order, "deduplicate and use the selected order for equal distances")
    local zone = C_LFGList.GetSearchResultPlayerInfo
    C_LFGList.GetSearchResultPlayerInfo = function() return { classFilename = "MAGE", areaName = "Test zone" } end
    local zones = addon.ActivityZones
    local preferred = list[2].fullName
    addon.ActivityZones = function(activity) return { ["Test zone"] = activity.fullName == preferred and 1 or 2 } end
    assert(addon.SearchFromClick())
    receive(81)
    assert(addon.players[1].activity.fullName == preferred, "the nearest listed dungeon must be first")
    addon.ActivityZones, C_LFGList.GetSearchResultPlayerInfo = zones, zone

    local oldOrder, firstID = activities[20].orderIndex, requests[#requests].ids[1]
    activities[20].orderIndex = 1
    fire("LFG_LIST_AVAILABILITY_UPDATE")
    assert(addon.SearchFromClick() and requests[#requests].ids[1] ~= firstID)
    receive(81, 1)
    assert(not addon.IsNewListing(addon.players[1]) and addon.IsNewListing(addon.players[2]),
        "reordering the same dungeons preserves the previous search for new listing alerts")
    activities[20].orderIndex = oldOrder
    selectDungeons(20)
end

assert(addon.SearchFromClick())
selectDungeons(10)
assert(addon.Search(canContinueAutomaticSearch))
C_LFGList.Search(2, 0, 0, nil, false, nil, {10})
before = #requests
receive(4)
advance(0)
assert(#requests == before, "the older local reply cannot unblock dispatch while a native reply may still follow")
receive(3)
advance(0)
resumeWithClick(before)
assert(#requests == before + 1 and requests[#requests].ids[1] == 10, "a fresh click uses the chosen dungeon after a native search")
assert(#addon.players == 0, "the native reply matching the queued dungeon must not become addon results")
receive(1)
assert(addon.players[1].id == 1)

assert(addon.SearchFromClick())
C_LFGList.Search(2, 0, 0, nil, false, nil, {10})
before = #requests
assert(addon.Search(canContinueAutomaticSearch))
receive(3)
advance(0)
assert(#requests == before)
advance(1)
assert(#requests == before, "one ambiguous completion retains the original native deadline")
advance(searchDeadline - 1)
assert(#requests == before, "the native search deadline leaves one final grace interval")
advance(1)
resumeWithClick(before)
assert(#requests == before + 1, "a missing second completion cannot block beyond the native deadline and grace")
receive(1)

assert(addon.SearchFromClick())
C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
before = #requests
assert(addon.Search(canContinueAutomaticSearch))
searchFailed()
advance(2)
receive(3)
resumeWithClick(before)
assert(#requests == before + 1 and #addon.players == 0 and addon.status == "Searching…",
    "a delayed same-dungeon native reply must be drained before a fresh addon search can accept results")
receive(1)
assert(#addon.players == 1 and addon.players[1].id == 1, "only the fresh addon's reply populates the results")

selectDungeons(20)
assert(addon.SearchFromClick())
receive(4)
fire("LFG_LIST_SEARCH_RESULT_UPDATED", 4)
selectDungeons(10)
assert(addon.SearchFromClick())
receive(1)
result(1, "Updated again", 10)
fire("LFG_LIST_SEARCH_RESULT_UPDATED", 1)
advance(0.2)
assert(addon.players[1].name == "Updated again", "a repaint for an old search does not swallow a new search's updates")

local function assertTimedOutSearchDrains(finishOldSearch)
    addon.db.searchLanguages = { enUS = true }
    assert(addon.SearchFromClick() and requests[#requests].languages.enUS)
    advance(searchDeadline)
    assert(addon.status == "Waiting for the previous search to finish…")
    local sent = #requests
    addon.db.searchLanguages = { ruRU = true }
    addon.SelectionChanged()
    assert(addon.Search(canContinueAutomaticSearch) and #requests == sent)
    finishOldSearch()
    advance(0)
    resumeWithClick(sent)
    assert(#addon.players == 0 and addon.status == "Searching…")
    assert(#requests == sent + 1 and requests[#requests].languages.ruRU)
    receive(1)
    assert(addon.players[1].id == 1)
    advance(1)
    assert(#requests == sent + 1 and addon.players[1].id == 1, "the old drain timer cannot affect a new search")
end

assertTimedOutSearchDrains(function() receive(3) end)
assertTimedOutSearchDrains(function() receive() end)
assertTimedOutSearchDrains(searchFailed)

assert(addon.SearchFromClick())
advance(searchDeadline)
before = #requests
assert(addon.Search(canContinueAutomaticSearch) and #requests == before)
advance(1)
resumeWithClick(before)
assert(#requests == before + 1, "missing completions delay a queued search only until the drain expires")
receive(1)

assert(addon.SearchFromClick())
advance(searchDeadline)
C_LFGList.Search(2, 0, 0, nil, false, nil, {30})
before = #requests
assert(addon.Search(canContinueAutomaticSearch))
receive(3)
advance(0)
assert(#requests == before, "one completion cannot release both the native search and the local drain")
receive(2)
advance(0)
resumeWithClick(before)
assert(#requests == before + 1)
receive(1)
assert(addon.players[1].id == 1)

C_LFGList.Search(2, 0, 0, nil, false, nil, {30})
before = #requests
assert(addon.Search(canContinueAutomaticSearch))
advance(searchDeadline)
assert(#requests == before, "a native timeout starts a drain before the queued search")
searchFailed()
advance(0)
resumeWithClick(before)
assert(#requests == before + 1)
receive(1)
assert(addon.players[1].id == 1)

assert(addon.SearchFromClick())
C_LFGList.Search(2, 0, 0, nil, false, nil, {10})
before = #requests
assert(addon.Search(canContinueAutomaticSearch))
advance(searchDeadline)
searchFailed()
advance(0)
assert(#requests == before, "an overlapped native timeout can drain two unowned completions in one grace interval")
receive(3)
advance(0)
resumeWithClick(before)
assert(#requests == before + 1 and #addon.players == 0)
receive(1)
assert(addon.players[1].id == 1)

C_LFGList.Search(2, 0, 0, nil, false, nil, {20})
C_LFGList.Search(2, 0, 0, nil, false, nil, {10})
C_LFGList.Search(2, 0, 0, nil, false, nil, {10})
before = #requests
assert(addon.Search(canContinueAutomaticSearch))
receive(4)
advance(0)
assert(#requests == before, "successive native dispatches also leave room for a second completion")
receive(3)
advance(0)
assert(#requests == before, "two replies cannot release three observed native dispatches")
receive(3)
resumeWithClick(before)
assert(#requests == before + 1 and #addon.players == 0,
    "the third matching native reply cannot populate the queued addon's results")
receive(1)
assert(addon.players[1].id == 1)

for _ = 1, 4 do C_LFGList.Search(2, 0, 0, nil, false, nil, {10}) end
before = #requests
assert(addon.Search(canContinueAutomaticSearch))
advance(searchDeadline)
searchFailed()
receive(3)
receive(3)
assert(#requests == before, "the grace interval retains all expected completions after several native calls time out")
advance(1)
resumeWithClick(before)
assert(#requests == before + 1 and #addon.players == 0,
    "missing native replies cannot delay dispatch beyond the timeout and grace interval")
receive(1)

before = #requests
assert(addon.Search(function() return true end))
receive()
advance(1)
assert(#requests == before + 1 and not addon.status and addon.searchResultState == "complete",
    "an empty opening reply settles locally without a protected timer search")
assert(addon.SearchFromClick())
receive()
advance(1)
assert(#requests == before + 2 and #addon.players == 0 and not addon.status)

do
    selectDungeons(10)
    assert(addon.Search(function() return true end))
    receive()
    local sent = #requests
    visibleIDs = { 2 } -- Blizzard's shared result list switched to a different dungeon.
    advance(1)
    assert(not addon.status and #addon.players == 0 and #requests == sent,
        "unrelated listings cannot replace an empty response while it settles")
end

local function settleDuringCombat(canRetry, onInterrupted)
    selectDungeons(10)
    local sent = #requests
    assert(addon.Search(canRetry, onInterrupted))
    receive()
    assert(addon.status == "Checking for listings…")
    combat = true
    advance(1)
    assert(#requests == sent + 1 and not addon.status and addon.searchResultState == "complete")
    combat = false
    return sent
end

local settled = settleDuringCombat(function() return true end)
fire("PLAYER_REGEN_ENABLED")
advance(0)
assert(#requests == settled + 1, "combat exit must not trigger a protected retry")
assert(addon.SearchFromClick())
receive()
advance(1)
assert(#requests == settled + 2 and not addon.status, "the click is the only retry")

settled = settleDuringCombat(canContinueAutomaticSearch)
combat = true
assert(not addon.SearchFromClick())
combat = false
fire("PLAYER_REGEN_ENABLED")
advance(0)
assert(#requests == settled + 1 and addon.status == "Click Search to refresh.",
    "a rejected click in combat must prompt a fresh click after combat")

do
    local available = C_LFGList.GetAvailableActivities
    for _, stage in ipairs({ "settled", "settling" }) do
        if stage == "settled" then
            settled = settleDuringCombat(canContinueAutomaticSearch)
        else
            settled = #requests
            assert(addon.Search(canContinueAutomaticSearch))
            receive()
        end
        C_LFGList.GetAvailableActivities = function() end
        assert(not addon.SearchFromClick() and addon.status:find("Dungeon information is loading", 1, true))
        C_LFGList.GetAvailableActivities = available
        fire("PLAYER_REGEN_ENABLED")
        advance(1)
        assert(#requests == settled + 1, "catalog loss must not restart a " .. stage .. " search")
    end
end

local stillOpen = true
settled = settleDuringCombat(function() return stillOpen end)
stillOpen = false
fire("PLAYER_REGEN_ENABLED")
advance(0)
assert(#requests == settled + 1, "a closed view never starts a new search")

settled = settleDuringCombat(function() return true end)
selectDungeons(20)
assert(addon.SearchFromClick())
fire("PLAYER_REGEN_ENABLED")
advance(0)
assert(#requests == settled + 2 and requests[#requests].ids[1] == 20,
    "the next click uses the new selection")
receive(4)
selectDungeons(10)

local postCombatInterruptions = 0
settled = settleDuringCombat(function() return true end, function() postCombatInterruptions = postCombatInterruptions + 1 end)
searchFailedInline = true
fire("PLAYER_REGEN_ENABLED")
advance(0)
assert(#requests == settled + 1 and not addon.SearchFromClick())
searchFailedInline = false
assert(#requests == settled + 2 and postCombatInterruptions == 0 and addon.status == "Search failed. Try again.",
    "a new failed click does not interrupt an already settled search")

settled = settleDuringCombat(function() return true end, function() postCombatInterruptions = postCombatInterruptions + 1 end)
C_LFGList.Search(2, 0, 0, nil, false, nil, {30})
fire("PLAYER_REGEN_ENABLED")
receive(2)
advance(1)
assert(#requests == settled + 2 and postCombatInterruptions == 0, "a native search cannot interrupt a settled search")

local function assertInterruptedOpeningSearch(stage)
    local interruptions = 0
    assert(addon.Search(function() return true end, function() interruptions = interruptions + 1 end))
    if stage ~= "pending" then
        receive()
        assert(addon.status == "Checking for listings…")
    end
    if stage == "retry" then
        advance(1)
        assert(not addon.status and addon.searchResultState == "complete")
        assert(addon.Search(function() return true end, function() interruptions = interruptions + 1 end))
        assert(addon.status == "Searching…")
    end
    C_LFGList.Search(2, 0, 0, nil, false, nil, {10})
    local dispatched = #requests
    assert(interruptions == 1, "the window can try its first search on the next open")
    assert(addon.status == "Waiting for the previous search to finish…", "an interrupted opener waits for native replies")
    receive(3)
    if stage ~= "settling" then receive(1) end -- The interrupted request can still complete.
    advance(1)
    assert(interruptions == 1 and #requests == dispatched and #addon.players == 0,
        "the interrupted opener neither dispatches behind the native view nor adopts its results")
end

assertInterruptedOpeningSearch("pending")
assertInterruptedOpeningSearch("settling")
assertInterruptedOpeningSearch("retry")

local interruptions = 0
assert(addon.Search(function() return true end, function() interruptions = interruptions + 1 end))
searchFailed()
assert(interruptions == 1, "an asynchronous failure makes the first search eligible on reopen")
assert(addon.Search(function() return true end, function() interruptions = interruptions + 1 end))
advance(searchDeadline)
assert(interruptions == 2, "a timed-out first search is eligible on reopen")
advance(1)
before = #requests
assert(addon.Search(function() return true end, function() interruptions = interruptions + 1 end))
receive()
advance(1)
assert(#requests == before + 1 and addon.searchResultState == "complete")
assert(addon.Search(function() return true end, function() interruptions = interruptions + 1 end))
assert(#requests == before + 2)
searchFailed()
assert(interruptions == 3, "failure of the single opening retry also restores opening eligibility")
assert(addon.Search(function() return true end, function() interruptions = interruptions + 1 end))
addon.SelectionChanged()
searchFailed()
assert(interruptions == 3, "an explicitly changed selection does not become an automatic opening retry")

combat = true
before = #requests
assert(not addon.SearchFromClick() and #requests == before)
combat = false
searchRejected = true
assert(not addon.SearchFromClick())
assert(addon.status:find("refused", 1, true))
searchRejected = false
searchFailedInline = true
assert(not addon.SearchFromClick() and addon.status == "Search failed. Try again.",
    "a failure delivered inside the request must not count as an accepted opening search")
searchFailedInline = false

C_LFGList.Search(2, 0, 0, nil, false, nil, {10})
local sent = #requests
assert(addon.Search(function() return true end) and #requests == sent)
combat = true
receive()
advance(0)
assert(#requests == sent and addon.status == "Finish combat before searching.")
combat = false
fire("PLAYER_REGEN_ENABLED")
advance(0)
resumeWithClick(sent)
assert(#requests == sent + 1, "a fresh click resumes the search after combat")
receive(1)
assert(addon.players[1].id == 1)

local windowOpen = true
C_LFGList.Search(2, 0, 0, nil, false, nil, {10})
sent = #requests
assert(addon.Search(function() return windowOpen end))
combat = true
receive()
advance(0)
windowOpen = false
combat = false
fire("PLAYER_REGEN_ENABLED")
advance(0)
assert(#requests == sent, "closing the window still cancels a queued automatic search")

local getAvailableActivities = C_LFGList.GetAvailableActivities
C_LFGList.GetAvailableActivities = function() return {} end
C_LFGList.Search(2, 0, 0, nil, false, nil, {10})
sent = #requests
local failedOpeningDispatches = 0
assert(addon.Search(function() return true end, function()
    failedOpeningDispatches = failedOpeningDispatches + 1
end))
receive()
advance(0)
assert(#requests == sent and failedOpeningDispatches == 1, "the opener is notified when a queued search could not start")
C_LFGList.GetAvailableActivities = getAvailableActivities
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(addon.SearchFromClick() and #requests == sent + 1)
receive(1)

local assignedRoles = {
    [101] = { "DAMAGER", "TANK", "DAMAGER", "DAMAGER" },
    [102] = { "DAMAGER", "TANK", "DAMAGER" },
    [103] = { "TANK", "TANK", "DAMAGER", "DAMAGER" },
    [104] = { "TANK", "DAMAGER", "DAMAGER", "NONE" },
    [105] = { "TANK", "DAMAGER", "DAMAGER", "DAMAGER" },
    [106] = { "TANK", "HEALER", "DAMAGER", "DAMAGER", "DAMAGER" },
}
local roleCounts = {
    [101] = { TANK = 1, HEALER = 0, DAMAGER = 3, TANK_REMAINING = 0, HEALER_REMAINING = 1, DAMAGER_REMAINING = 0 },
    [102] = { TANK = 1, HEALER = 0, DAMAGER = 2, TANK_REMAINING = 0, HEALER_REMAINING = 1, DAMAGER_REMAINING = 1 },
    [103] = { TANK = 2, HEALER = 0, DAMAGER = 2, TANK_REMAINING = 0, HEALER_REMAINING = 1, DAMAGER_REMAINING = 0 },
    [104] = { TANK = 1, HEALER = 0, DAMAGER = 3, TANK_REMAINING = 0, HEALER_REMAINING = 1, DAMAGER_REMAINING = 0 },
    [105] = { TANK = 1, HEALER = 0, DAMAGER = 3, TANK_REMAINING = 0, DAMAGER_REMAINING = 0 },
    [106] = { TANK = 1, HEALER = 1, DAMAGER = 3, TANK_REMAINING = 0, HEALER_REMAINING = 1, DAMAGER_REMAINING = 0 },
}
local originalPlayerInfo = C_LFGList.GetSearchResultPlayerInfo
C_LFGList.GetSearchResultPlayerInfo = function(id, index)
    if not assignedRoles[id] then return originalPlayerInfo(id, index) end
    return { classFilename = "MAGE", assignedRole = assignedRoles[id][index], name = "Member " .. index }
end
C_LFGList.GetSearchResultLeaderInfo = function(id)
    return { areaName = id == 102 and activities[10].fullName or "Elsewhere" }
end
C_LFGList.GetSearchResultMemberCounts = function(id) return roleCounts[id] end
function GetGeneralPlaystyleString(style) return ({ "Learning", "Native relaxed label" })[style] or "" end
for id = 101, 106 do
    result(id, "Group " .. id, 10)
    results[id].numMembers = #assignedRoles[id]
end
results[101].generalPlaystyle, results[102].generalPlaystyle, results[105].generalPlaystyle = 2, 1, 99
assert(addon.SearchFromClick())
receive(101, 102, 103, 104, 105, 106)
for index, group in ipairs(addon.groups) do
    assert(group.id == index + 100 and not group.rank, "a leader's location does not reorder or rank groups")
end
local first, second = addon.groups[1], addon.groups[2]
assert(first.playstyle == "Native relaxed label" and second.playstyle == "Learning" and addon.groups[5].playstyle == nil)
assert(#first.rosterSlots == 5 and first.rosterSlots[1] == first.members[1]
    and first.rosterSlots[2].role == 2 and first.rosterSlots[2].vacant
    and first.rosterSlots[3].name == "Member 1", "slots keep the defined role order and preserve member identity")
assert(#second.rosterSlots == 5 and second.rosterSlots[2].vacant and second.rosterSlots[5].vacant
    and second.rosterSlots[5].role == 3, "each confirmed open role keeps its own slot")
for _, index in ipairs({ 3, 5, 6 }) do
    assert(not addon.groups[index].rosterSlots, "incompatible role evidence cannot invent vacancies")
end
local partial = addon.groups[4]
assert(not partial.rosterSlots and not partial.members[4].role and partial.members[4].class == "MAGE",
    "a known class with an unreadable role stays visible without guessing its slot")
local matches = addon.FilterGroups(addon.groups, {}, { tank = true, dps = true })
assert(#matches == 1 and matches[1] == second, "Fits me matches any selected role with a native vacancy")
local uncertain
matches, uncertain = addon.FilterGroups(addon.groups, {}, { healer = true })
assert(#matches == 5 and matches[1] == first and matches[2].id == 103 and matches[3] == partial
    and matches[4] == second and matches[5].id == 105 and uncertain[matches[5]],
    "keep incomplete vacancy data separate at the end and exclude known-full groups")
assert(not uncertain[first] and not uncertain[partial])
do
    local leader, player = C_LFGList.GetSearchResultLeaderInfo, C_LFGList.GetSearchResultPlayerInfo
    local totals = roleCounts[101]
    local tank = {name="Group 101", isLeader=true, assignedRole="TANK", classFilename="WARRIOR"}
    local visible
    C_LFGList.GetSearchResultLeaderInfo = function(id)
        if id == 101 then return tank end
        return leader(id)
    end
    C_LFGList.GetSearchResultPlayerInfo = function(id, index)
        if id ~= 101 then return player(id, index) end
        if index == 2 then return visible end
        return {isLeader=false, assignedRole="DAMAGER", classFilename="MAGE"}
    end
    roleCounts[101] = {TANK=0, HEALER=1, DAMAGER=3, TANK_REMAINING=1, HEALER_REMAINING=0, DAMAGER_REMAINING=0}
    fire("LFG_LIST_SEARCH_RESULT_UPDATED", 101)
    advance(0.2)
    local group = addon.groups[1]
    assert(group.filledRoles.tank and not group.filledRoles.healer and not group.openRoles.tank
        and group.unknownRoles.tank and not group.rosterSlots,
        "a known tank leader missing from the player rows invalidates the stale tank vacancy")
    assert(group.hasCompleteClasses and group.memberClasses.WARRIOR and #group.members == 4)
    assert(#addon.FilterGroups({group}, {healer=true}) == 0 and #addon.FilterGroups({group}, {tank=true}) == 1)
    visible = {name=tank.name, isLeader=true, classFilename="WARRIOR"}
    fire("LFG_LIST_SEARCH_RESULT_UPDATED", 101)
    advance(0.2)
    group = addon.groups[1]
    assert(group.filledRoles.tank and group.unknownRoles.tank and not group.openRoles.tank,
        "an incomplete leader row cannot make the leader's own tank slot look open")
    visible = {classFilename="WARRIOR"}
    for _, reported in ipairs({true, false}) do
        roleCounts[101].TANK = reported and 0 or nil
        fire("LFG_LIST_SEARCH_RESULT_UPDATED", 101)
        advance(0.2)
        group = addon.groups[1]
        assert(group.filledRoles.tank and not group.filledRoles.healer and not group.openRoles.tank
            and group.unknownRoles.tank and not group.members[4].leader and not group.members[4].role,
            "partial totals must leave space for the known leader without identifying an anonymous player")
    end
    roleCounts[101].TANK = 0
    visible = {name=tank.name, isLeader=true, assignedRole="HEALER", classFilename="WARRIOR"}
    fire("LFG_LIST_SEARCH_RESULT_UPDATED", 101)
    advance(0.2)
    group = addon.groups[1]
    assert(group.unknownRoles.tank and not group.openRoles.tank and not group.rosterSlots,
        "conflicting leader roles cannot confirm a vacancy")
    roleCounts[101] = totals
    visible = {name=tank.name, isLeader=true}
    fire("LFG_LIST_SEARCH_RESULT_UPDATED", 101)
    advance(0.2)
    group = addon.groups[1]
    assert(group.hasCompleteClasses and group.memberClasses.WARRIOR and #group.members == 4
        and #addon.FilterGroups({group}, {}, nil, {PRIEST=true}) == 1
        and #addon.FilterGroups({group}, {}, nil, {WARRIOR=true}) == 0,
        "complete a partial leader row from the matching leader exactly once")
    local rows = C_LFGList.GetSearchResultPlayerInfo
    C_LFGList.GetSearchResultPlayerInfo = function(id, index)
        if id == 101 and index == 1 then return {isLeader=true, classFilename="WARRIOR"} end
        return rows(id, index)
    end
    roleCounts[101] = {TANK=2, HEALER=0, DAMAGER=2, TANK_REMAINING=0, HEALER_REMAINING=1, DAMAGER_REMAINING=0}
    fire("LFG_LIST_SEARCH_RESULT_UPDATED", 101)
    advance(0.2)
    group = addon.groups[1]
    local copies = 0
    for _, member in ipairs(group.members) do
        if member.name == tank.name then copies = copies + 1 end
    end
    assert(copies == 1 and not group.openRoles.healer and group.unknownRoles.healer,
        "two leader flags during a transfer cannot duplicate a leader or confirm an opening")
    visible = {classFilename="WARRIOR"}
    roleCounts[101] = totals
    for _, class in ipairs({"DRUID", "WARRIOR"}) do
        C_LFGList.GetSearchResultPlayerInfo = function(id, index)
            if id == 101 and index == 1 then return {assignedRole="TANK", classFilename=class} end
            return rows(id, index)
        end
        fire("LFG_LIST_SEARCH_RESULT_UPDATED", 101)
        advance(0.2)
        group = addon.groups[1]
        assert((group.openRoles.healer == true) == (class == "WARRIOR"),
            "an anonymous tank can account for the known leader only if their classes agree")
    end
    C_LFGList.GetSearchResultPlayerInfo = rows
    for _, present in ipairs({false, true}) do
        visible = present and tank or nil
        fire("LFG_LIST_SEARCH_RESULT_UPDATED", 101)
        advance(0.2)
        group = addon.groups[1]
        assert(#group.members == 4 and group.members[1].leader and group.members[2].role == 3)
        assert(group.rosterSlots[2].vacant and group.openRoles.healer, "count the leader once on recovery")
    end
    C_LFGList.GetSearchResultLeaderInfo, C_LFGList.GetSearchResultPlayerInfo = leader, player
end
do
    -- Individual roles update before the aggregate counts when a member changes roles.
    assignedRoles[101][2] = "HEALER"
    fire("LFG_LIST_SEARCH_RESULT_UPDATED", 101)
    advance(0.2)
    local changed = addon.groups[1]
    assert(not changed.filledRoles.tank and changed.filledRoles.healer,
        "a confirmed roster change takes precedence over stale role totals")
    local possible, unconfirmed = addon.FilterGroups({ changed }, {}, { tank=true })
    assert(#possible == 1 and unconfirmed[changed], "a conflicting vacancy must not be treated as confirmed")
    assert(not changed.openRoles.healer, "stale vacancy data must not prioritize the group")
    assignedRoles[101][2] = "TANK"
    local totals = roleCounts[104]
    roleCounts[104] = { TANK=1, HEALER=1, DAMAGER=3, DAMAGER_REMAINING=1 }
    fire("LFG_LIST_SEARCH_RESULT_UPDATED", 104)
    advance(0.2)
    assert(not addon.groups[4].filledRoles.healer and not addon.groups[4].openRoles.dps,
        "two different roles cannot both fill one unidentified member")
    roleCounts[104] = totals
    local fetch = C_LFGList.GetSearchResultPlayerInfo
    C_LFGList.GetSearchResultPlayerInfo = function(id, index)
        if id == 101 and index == 2 then return nil end
        return fetch(id, index)
    end
    roleCounts[101].NOROLE = 1
    fire("LFG_LIST_SEARCH_RESULT_UPDATED", 101)
    advance(0.2)
    local team = addon.groups[1]
    assert(team.filledRoles.dps and not team.filledRoles.tank and team.unknownRoles and team.unknownRoles.healer,
        "a no-role member cannot also be counted as the party's tank")
    roleCounts[101].NOROLE = nil
    C_LFGList.GetSearchResultPlayerInfo = fetch
end
results[103].isDelisted = true
fire("LFG_LIST_SEARCH_RESULT_UPDATED", 103)
advance(0.2)
local retainedGroupIDs = { 101, 102, 104, 105, 106 }
assert(#addon.groups == #retainedGroupIDs)
for index, group in ipairs(addon.groups) do
    assert(group.id == retainedGroupIDs[index], "unrelated cards do not shuffle when a group disappears")
end

Enum = { SendReportResult = { Success = 0, GeneralError = 1 }, ReportType = { GroupFinderPosting = 4 } }
local reportedGroup = addon.groups[2]
local visibleBeforeReport = addon.groups
result(107, "New native result", 10)
results[107].numMembers = 2
visibleIDs = { 106, 107, 105, 104, 101 }
fire("REPORT_PLAYER_RESULT", Enum.SendReportResult.GeneralError, Enum.ReportType.GroupFinderPosting)
fire("REPORT_PLAYER_RESULT", Enum.SendReportResult.Success, 0)
assert(addon.groups == visibleBeforeReport, "only successful Group Finder posting reports refresh the result snapshot")
visibleIDs[2] = "unreadable ID"
fire("REPORT_PLAYER_RESULT", Enum.SendReportResult.Success, Enum.ReportType.GroupFinderPosting)
assert(addon.groups == visibleBeforeReport, "incomplete filtered IDs cannot prove which owned results were removed")
visibleIDs[2] = 107
fire("REPORT_PLAYER_RESULT", Enum.SendReportResult.Success, Enum.ReportType.GroupFinderPosting)
local groupsAfterReport = { 101, 104, 105, 106 }
assert(#addon.groups == #groupsAfterReport)
for index, group in ipairs(addon.groups) do
    assert(group.id == groupsAfterReport[index], "report refresh removes owned results without adding or reordering native entries")
end
ChatFrameUtil = { SendTell = function() error("Reported listings cannot start a whisper") end }
addon.OpenWhisper(reportedGroup)
fire("LFG_LIST_SEARCH_RESULT_UPDATED", reportedGroup.id)
advance(0.2)
assert(#addon.groups == #groupsAfterReport, "later per-result updates cannot restore a reported listing")

Enum.AddOnRestrictionType = { Chat = 5, Combat = 0 }
Enum.AddOnRestrictionState = { Inactive = 0, Active = 2 }
local readableResultInfo = C_LFGList.GetSearchResultInfo
local accessibleValue = canaccessvalue
local restrictedResult = {}
canaccessvalue = function(value) return value ~= restrictedResult end
C_LFGList.GetSearchResultInfo = function() return restrictedResult end
fire("LFG_LIST_SEARCH_RESULT_UPDATED", 101)
advance(0.2)
assert(#addon.groups == 0, "restricted result data cannot be decoded or used for actions")
assert(addon.searchResultState == "unavailable", "a restricted result refresh cannot confirm an empty list")
visibleIDs = { 101, 105, 106, 107 }
fire("REPORT_PLAYER_RESULT", Enum.SendReportResult.Success, Enum.ReportType.GroupFinderPosting)
groupsAfterReport = { 101, 105, 106 }
C_LFGList.GetSearchResultInfo = readableResultInfo
canaccessvalue = accessibleValue
before = #requests
fire("ADDON_RESTRICTION_STATE_CHANGED", Enum.AddOnRestrictionType.Combat, Enum.AddOnRestrictionState.Inactive)
fire("ADDON_RESTRICTION_STATE_CHANGED", Enum.AddOnRestrictionType.Chat, Enum.AddOnRestrictionState.Active)
assert(#addon.groups == 0)
combat = true
assert(not addon.SearchFromClick())
combat = false
local retainedStatus = addon.status
fire("ADDON_RESTRICTION_STATE_CHANGED", Enum.AddOnRestrictionType.Chat, Enum.AddOnRestrictionState.Inactive)
assert(#requests == before and #addon.groups == #groupsAfterReport and addon.status == retainedStatus,
    "chat restriction recovery restores owned clean rows without another search")
assert(addon.searchResultState == "complete")
for index, group in ipairs(addon.groups) do
    assert(group.id == groupsAfterReport[index], "restriction recovery cannot resurrect reported or unowned listings")
end
assert(addon.SearchFromClick())
before = #requests
fire("ADDON_RESTRICTION_STATE_CHANGED", Enum.AddOnRestrictionType.Chat, Enum.AddOnRestrictionState.Inactive)
assert(#addon.groups == 0 and addon.status == "Searching…" and #requests == before,
    "restriction recovery cannot complete a pending search")
receive(101, 104, 105, 106)
C_LFGList.Search(2, 0, 0, nil, false, nil, {10})
local retainedGroups = addon.groups
before = #requests
fire("ADDON_RESTRICTION_STATE_CHANGED", Enum.AddOnRestrictionType.Chat, Enum.AddOnRestrictionState.Inactive)
assert(addon.groups == retainedGroups and #requests == before,
    "restriction recovery does not adopt a native search or repaint retired result IDs")
for _, group in ipairs(addon.groups) do assert(not group.target) end
receive(101)
advance(1)

addon.db.activities = {}
addon.db.manualDungeonSelection = false
addon.db.showAllLevels = true
level = 10
assert(#addon.Activities() == 3 and #addon.SelectedActivities() == 0,
    "viewing every level does not automatically choose a dungeon outside the recommended level range")
before = #requests
assert(not addon.SearchFromClick() and #requests == before)
level = 32
fire("PLAYER_LEVEL_UP")
assert(addon.SelectedActivities()[1].id == 10, "a newly recommended dungeon becomes the automatic choice")
assert(addon.status == "Click Search to refresh." and #requests == before,
    "the hint updates when a recommendation becomes available without starting a search")
level = 10
addon.ToggleActivity(20)
assert(addon.db.manualDungeonSelection and addon.SelectedActivities()[1].id == 20,
    "a player can still choose an off-level dungeon explicitly")
assert(addon.SearchFromClick() and requests[#requests].ids[1] == 20)
receive(4)
assert(addon.players[1].id == 4)

level = 32
addon.db.showAllLevels = false
local activeActivityIDs = { 20 }
C_LFGList.GetActiveEntryInfo = function() return { activityIDs = activeActivityIDs } end
selectDungeons(20)
assert(addon.SearchFromClick())
receive(4)
assert(addon.players[1].id == 4 and addon.players[1].target)
local staleEntry = {}
for key, value in pairs(addon.players[1]) do staleEntry[key] = value end
local restrictedActivity = {}
canaccessvalue = function(value) return value ~= restrictedActivity end
local whispered = false
ChatFrameUtil.SendTell = function() whispered = true end
before = #requests
C_LFGList.GetActiveEntryInfo = function() return restrictedActivity end
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(addon.players[1].id == 4 and not addon.players[1].target,
    "an unreadable active listing cannot prove an off-level dungeon was deselected")
assert(addon.status and addon.status:find("Dungeon information is loading", 1, true),
    "temporarily disabled cards explain why their activities cannot be verified")
addon.OpenWhisper(staleEntry)
assert(not whispered, "an older actionable card stays blocked while its selection is unverified")
C_LFGList.GetActiveEntryInfo = function() return { activityIDs = activeActivityIDs } end
activeActivityIDs = { restrictedActivity }
fire("ADDON_RESTRICTION_STATE_CHANGED", Enum.AddOnRestrictionType.Chat, Enum.AddOnRestrictionState.Inactive)
fire("LFG_LIST_SEARCH_RESULT_UPDATED", 4)
advance(0.2)
assert(addon.players[1].id == 4 and not addon.players[1].target and #requests == before,
    "partially readable active activity IDs preserve the query without reactivating targets")
activeActivityIDs = { 20 }
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(addon.players[1].id == 4 and addon.players[1].target and #requests == before and not addon.status,
    "a clean catalog restores owned targets without another search")
local resultReads = 0
C_LFGList.GetSearchResultInfo = function(id)
    resultReads = resultReads + 1
    return readableResultInfo(id)
end
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(resultReads == 0, "ordinary availability updates do not decode every roster again")
C_LFGList.GetSearchResultInfo = readableResultInfo
local completeCatalog = C_LFGList.GetAvailableActivities
C_LFGList.GetAvailableActivities = function() return { 10, restrictedActivity, 30 } end
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(addon.players[1].id == 4 and not addon.players[1].target,
    "an unreadable catalog ID is not definitive removal of the selected dungeon")
C_LFGList.GetAvailableActivities = completeCatalog
fire("ADDON_RESTRICTION_STATE_CHANGED", Enum.AddOnRestrictionType.Chat, Enum.AddOnRestrictionState.Inactive)
assert(addon.players[1].id == 4 and addon.players[1].target)
activeActivityIDs = {}
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(#addon.players == 0 and addon.status == "Selection changed. Search again.",
    "a clean removal of the off-level activity invalidates owned results")
addon.OpenWhisper(staleEntry)
assert(not whispered)

local hasActiveEntry = true
C_LFGList.HasActiveEntryInfo = function() return hasActiveEntry end
activeActivityIDs = { 20 }
selectDungeons(20)
assert(addon.SearchFromClick())
receive(4)
C_LFGList.GetActiveEntryInfo = function() end
fire("LFG_LIST_ACTIVE_ENTRY_UPDATE")
assert(addon.players[1].id == 4 and not addon.players[1].target,
    "a known active listing with missing details cannot remove its off-level activity")
C_LFGList.GetActiveEntryInfo = function() return { activityIDs = activeActivityIDs } end
hasActiveEntry = restrictedActivity
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(addon.players[1].id == 4 and not addon.players[1].target,
    "an unreadable active-state flag leaves the selection unverified")
hasActiveEntry = true
before = #requests
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(addon.players[1].id == 4 and addon.players[1].target and #requests == before,
    "readable active details restore the owned query without another request")
hasActiveEntry = false
C_LFGList.GetActiveEntryInfo = function() end
local _, completeInactiveCatalog = addon.Activities()
assert(completeInactiveCatalog, "a stable absent listing is a complete catalog snapshot")
fire("LFG_LIST_ACTIVE_ENTRY_UPDATE")
assert(#addon.players == 0 and addon.status == "Selection changed. Search again.",
    "a confirmed inactive listing removes its off-level activity from the query")

local fullCatalog = C_LFGList.GetAvailableActivities
do
    local second = activities[30]
    activities[30] = activities[10]
    C_LFGList.GetAvailableActivities = function() return { 30, 10 } end
    for _, id in ipairs({ 10, 30 }) do
        PartyFinderForeverDB = { activities = { [id] = true } }
        addon.InitializeSettings()
        local picked, automatic = addon.SelectedActivities()
        assert(picked[1].id == id and automatic == (id == 10),
            "legacy defaults with the same translated name must keep the manually chosen ID")
    end
    activities[30], C_LFGList.GetAvailableActivities = second, fullCatalog
end

C_LFGList.GetAvailableActivities = function() return { 30, restrictedActivity } end
PartyFinderForeverDB = { activities = { [30] = true } }
addon.InitializeSettings()
local partialActivities, partialComplete = addon.Activities()
local legacySelection, automatic = addon.SelectedActivities(partialActivities, partialComplete)
assert(not partialComplete and legacySelection[1].id == 30 and not automatic)
assert(addon.db.activities[30] and addon.db.manualDungeonSelection == nil,
    "an incomplete catalog must not erase a legacy manual dungeon that temporarily looks like the default")
C_LFGList.GetAvailableActivities = fullCatalog
legacySelection, automatic = addon.SelectedActivities()
assert(legacySelection[1].id == 30 and not automatic and addon.db.manualDungeonSelection == true)

PartyFinderForeverDB = { activities = { [10] = true } }
addon.InitializeSettings()
C_LFGList.GetAvailableActivities = function() return { 30, restrictedActivity } end
legacySelection, automatic = addon.SelectedActivities()
assert(#legacySelection == 0 and not automatic and addon.db.manualDungeonSelection == nil and addon.db.activities[10],
    "a hidden legacy automatic dungeon must wait for the complete catalog")
C_LFGList.GetAvailableActivities = fullCatalog
legacySelection, automatic = addon.SelectedActivities()
assert(legacySelection[1].id == 10 and automatic and not addon.db.manualDungeonSelection
    and not next(addon.db.activities), "a legacy automatic choice migrates once the full catalog is available")

PartyFinderForeverDB = { activities = { [10] = true } }
addon.InitializeSettings()
C_LFGList.GetAvailableActivities = function() return { 30, restrictedActivity } end
addon.ToggleActivity(30)
assert(addon.db.manualDungeonSelection == true and addon.db.activities[10] and addon.db.activities[30],
    "an explicit dungeon click must keep legacy choices hidden during a partial read")
C_LFGList.GetAvailableActivities = fullCatalog

local function assertUnresolvedOrdering()
    PartyFinderForeverDB = { activities = { [30] = true } }
    addon.InitializeSettings()
    local entries, complete = addon.Activities()
    assert(#entries == 2 and not complete)
    local picked, automatic = addon.SelectedActivities(entries, complete)
    assert(picked[1].id == 30 and not automatic and addon.db.manualDungeonSelection == nil and addon.db.activities[30],
        "display fallbacks for incomplete ordering fields must not commit legacy preferences")
end
for _, key in ipairs({ "shortName", "orderIndex", "groupFinderActivityGroupID" }) do
    local old = activities[10][key]
    activities[10][key] = restrictedActivity
    assertUnresolvedOrdering()
    activities[10][key] = old
end
activities[10].groupFinderActivityGroupID = 99
C_LFGList.GetActivityGroupInfo = function() end
assertUnresolvedOrdering()
C_LFGList.GetActivityGroupInfo = function() return "Dungeons", 0 end
local _, completeGroupData = addon.Activities()
assert(completeGroupData, "a populated group and permitted empty short names produce a complete catalog")
do
    local groupInfo = C_LFGList.GetActivityGroupInfo
    activities[30].groupFinderActivityGroupID = 98
    for _, case in ipairs({ {"Z", -1, 30}, {"Z", 1, 10}, {"A", 0, 30}, {"Dungeons", 0, 30} }) do
        C_LFGList.GetActivityGroupInfo = function(id)
            if id == 98 then return case[1], case[2] end
            return groupInfo(id)
        end
        local entries, complete = addon.Activities()
        assert(complete and entries[1].id == case[3], "order dungeon groups by priority, localized name, then ID")
    end
    C_LFGList.GetActivityGroupInfo = groupInfo
    activities[30].groupFinderActivityGroupID = 0
end

hasActiveEntry = true
C_LFGList.GetActiveEntryInfo = function() return { activityIDs = {20} } end
selectDungeons(10, 20)
assert(addon.SearchFromClick() and #requests[#requests].ids == 2)
receive(1, 4)
local previousPlayers, sentBeforeCatalogLoss = addon.players, #requests
C_LFGList.GetActiveEntryInfo = function() end
assert(not addon.SearchFromClick() and #requests == sentBeforeCatalogLoss,
    "a refresh must not drop a selected off-level dungeon while the listing loads")
assert(addon.players == previousPlayers and not addon.players[1].target and not addon.players[2].target
    and addon.status:find("Dungeon information is loading", 1, true))
local loadingStatus, previousName = addon.status, results[1].leaderName
results[1].leaderName = "Updated while catalog loads"
fire("LFG_LIST_SEARCH_RESULT_UPDATED", 1)
advance(0.2)
assert(addon.status == loadingStatus and addon.players[1].name == "Updated while catalog loads" and not addon.players[1].target,
    "an owned result repaint updates the rows without clearing the blocked search status or restoring actions")
results[1].leaderName = previousName
C_LFGList.GetActiveEntryInfo = function() return { activityIDs = {20} } end
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(#requests == sentBeforeCatalogLoss and addon.players[1].target and addon.players[2].target
    and not addon.status, "complete catalog recovery restores the same owned search without a new request")

combat = true
assert(not addon.SearchFromClick())
local combatBlockedStatus = addon.status
visibleIDs = {1}
fire("REPORT_PLAYER_RESULT", Enum.SendReportResult.Success, Enum.ReportType.GroupFinderPosting)
assert(#addon.players == 1 and addon.players[1].id == 1 and addon.status == combatBlockedStatus,
    "pruning a reported listing does not dismiss the latest blocked search status")
combat = false
assert(addon.SearchFromClick() and #requests[#requests].ids == 2 and addon.status == "Searching…")
receive(1, 4)
assert(not addon.status and #addon.players == 2, "a newly completed search clears the blocked status")

for index, settle in ipairs({ function() receive(1) end, searchFailed,
    function() advance(searchDeadline) end }) do
    assert(addon.SearchFromClick())
    combat = true
    assert(not addon.SearchFromClick() and addon.status == combatBlockedStatus)
    settle()
    assert(addon.status == combatBlockedStatus, "an older search cannot replace the newest combat rejection")
    assert(#addon.players == (index == 1 and 1 or 0), "a successful response still publishes its rows")
    combat = false
    advance(1) -- Let a timed-out request drain before the next search.
end

assert(addon.SearchFromClick())
combat = true
assert(not addon.SearchFromClick() and addon.status == combatBlockedStatus)
combat = false
fire("PLAYER_REGEN_ENABLED")
local acceptedClickCount = #requests
assert(addon.status == "Searching…", "an active request resumes after combat without a click")
assert(addon.SearchFromClick() and #requests == acceptedClickCount and addon.status == "Searching…",
    "an accepted click after combat acknowledges the existing search without a duplicate request")
receive(1, 4)
assert(not addon.status and #addon.players == 2, "the reused request clears the superseded combat notice")
do
    assert(addon.SearchFromClick())
    combat = true
    assert(not addon.SearchFromClick())
    combat = false
    local sent = #requests
    assert(addon.SearchFromClick() and #requests == sent and addon.status == "Searching…",
        "a manual click before the combat exit event reuses the pending request")
    receive(1)
    assert(not addon.status and #addon.players == 1)
end

assert(addon.SearchFromClick())
combat = true
assert(not addon.SearchFromClick())
combat = false
fire("PLAYER_REGEN_ENABLED")
receive(1)
assert(not addon.status and #addon.players == 1, "a late answer after combat clears the notice without a click")

assert(addon.SearchFromClick())
combat = true
assert(not addon.SearchFromClick() and addon.status == combatBlockedStatus)
selectDungeons(20)
combat = false
fire("PLAYER_REGEN_ENABLED")
acceptedClickCount = #requests
local acceptedChangedSelection, needsFreshClick = addon.SearchFromClick()
assert(not acceptedChangedSelection and needsFreshClick and #requests == acceptedClickCount)
receive(1)
assert(#requests == acceptedClickCount and addon.status == "Click Search to refresh.",
    "a click for a changed selection cannot dispatch after the discarded old request finishes")
assert(addon.SearchFromClick() and #requests == acceptedClickCount + 1 and requests[#requests].ids[1] == 20)
receive(4)
assert(not addon.status and #addon.players == 1 and addon.players[1].id == 4)
selectDungeons(10, 20)

local requestCount = #requests
assert(addon.Search(function() return true end))
receive()
assert(addon.status == "Checking for listings…")
combat = true
assert(not addon.SearchFromClick())
advance(1)
combat = false
fire("PLAYER_REGEN_ENABLED")
advance(0)
assert(addon.status == "Click Search to refresh." and #requests == requestCount + 1,
    "an older opening retry does not resume a newer search rejected during combat")

assert(addon.SearchFromClick())
selectDungeons(10)
combat = true
assert(not addon.SearchFromClick())
receive(1)
assert(addon.status == combatBlockedStatus and #addon.players == 0,
    "a discarded response does not revive its notice or its rows after a newer rejection")
combat = false
selectDungeons(10, 20)
assert(addon.SearchFromClick())
receive(1, 4)

local activityInfo, offLevelReads = C_LFGList.GetActivityInfoTable, 0
C_LFGList.GetActivityInfoTable = function(id)
    if id == 20 then
        offLevelReads = offLevelReads + 1
        if offLevelReads == 2 then return end
    end
    return activityInfo(id)
end
sentBeforeCatalogLoss = #requests
assert(not addon.SearchFromClick() and #requests == sentBeforeCatalogLoss,
    "a selected activity becoming unavailable before dispatch must not shrink the request")
C_LFGList.GetActivityInfoTable = activityInfo
fire("LFG_LIST_AVAILABILITY_UPDATE")

C_LFGList.Search(2, 0, 0, nil, false, nil, {30})
receive(2)
C_LFGList.GetActiveEntryInfo = function() end
assert(not addon.SearchFromClick())
C_LFGList.GetActiveEntryInfo = function() return { activityIDs = {20} } end
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(not addon.players[1].target and addon.status:find("Showing previous results", 1, true),
    "catalog recovery must not promote previous rows from a foreign search")

selectDungeons(10, 20)
C_LFGList.GetActiveEntryInfo = function() end
assert(not addon.SearchFromClick() and addon.status:find("Dungeon information is loading", 1, true))
C_LFGList.GetActiveEntryInfo = function() return { activityIDs = {20} } end
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(addon.status == "Click Search to refresh.",
    "catalog recovery clears the loading label even when no search has owned the current selection")
hasActiveEntry = false
C_LFGList.GetActiveEntryInfo = function() end

selectDungeons(10)
result(108, "Changing roster", 10)
results[108].numMembers = 3
local classRows, classCounts = { "MAGE" }, { WARRIOR = 3 }
C_LFGList.GetSearchResultLeaderInfo = function() return {} end
C_LFGList.GetSearchResultMemberCounts = function() return classCounts end
C_LFGList.GetSearchResultPlayerInfo = function(_, index)
    if classRows[index] then return { classFilename = classRows[index] } end
end
local function excludesClass(class)
    assert(addon.SearchFromClick())
    receive(108)
    assert(#addon.groups == 1)
    return #addon.FilterGroups(addon.groups, {}, nil, {[class] = true}) == 1
end
assert(not excludesClass("HUNTER"), "contradictory aggregate counts cannot prove class absence with a partial roster")
classCounts = { MAGE = 1, WARRIOR = 2 }
assert(excludesClass("HUNTER") and not excludesClass("WARRIOR"), "consistent aggregate counts fill missing roster data")
for _, invalid in ipairs({ -1, 0.5, 4, math.huge, 0 / 0 }) do
    classCounts.HUNTER = invalid
    assert(not excludesClass("HUNTER"), "invalid class totals cannot establish absence")
end
classCounts.HUNTER = restrictedActivity
assert(not excludesClass("HUNTER"), "an unreadable class count cannot prove class absence")
classRows, classCounts = { "MAGE", "MAGE", "WARRIOR" }, { HUNTER = 1, MAGE = 1, WARRIOR = 1 }
assert(excludesClass("HUNTER") and not excludesClass("MAGE"), "a complete roster determines the classes")
do
    local leaderInfo = C_LFGList.GetSearchResultLeaderInfo
    C_LFGList.GetSearchResultLeaderInfo = function() return {classFilename="MAGE"} end
    classRows, classCounts = {}, { WARRIOR=3 }
    assert(not excludesClass("MAGE"), "a known leader cannot disappear from a partial roster")
    assert(not excludesClass("PRIEST"), "conflicting leader and totals cannot prove other classes absent")
    classCounts = { WARRIOR=2, MAGE=1 }
    assert(excludesClass("PRIEST") and not excludesClass("MAGE"), "consistent totals already include the leader")
    local info = C_LFGList.GetSearchResultPlayerInfo
    C_LFGList.GetSearchResultPlayerInfo = function(_, i)
        if i == 1 then return {classFilename="MAGE", isLeader=false} end
    end
    assert(not excludesClass("PRIEST"), "a known non-leader and the leader cannot be the same mage")
    classCounts = { WARRIOR=1, MAGE=2 }
    assert(excludesClass("PRIEST"), "matching totals count both mages")
    C_LFGList.GetSearchResultPlayerInfo = function(_, i)
        if i == 2 then return {classFilename="WARRIOR", isLeader=true} end
    end
    assert(not excludesClass("PRIEST"), "two different leader classes cannot confirm class exclusions")
    C_LFGList.GetSearchResultPlayerInfo = info
    C_LFGList.GetSearchResultLeaderInfo = leaderInfo
end

selectDungeons(10)
result(201, "Result with temporarily hidden details", 10)
before = #requests
canaccessvalue = function(value) return value ~= restrictedResult end
C_LFGList.GetSearchResultInfo = function() return restrictedResult end
assert(addon.Search(function() return true end) and addon.searchResultState == nil)
receive(201)
assert(addon.searchResultState == "unavailable" and #addon.players == 0)
advance(1)
assert(#requests == before + 1, "an opening search retains owned IDs when only their details are restricted")
C_LFGList.GetSearchResultInfo = readableResultInfo
fire("ADDON_RESTRICTION_STATE_CHANGED", Enum.AddOnRestrictionType.Chat, Enum.AddOnRestrictionState.Inactive)
assert(addon.searchResultState == "complete" and #addon.players == 1 and addon.players[1].id == 201)

results[201].partyGUID = restrictedResult
fire("LFG_LIST_SEARCH_RESULT_UPDATED", 201)
advance(0.2)
assert(addon.players[1].name and not addon.players[1].target, "a restricted GUID keeps the row visible without actions")
results[201].partyGUID = "known-party"
fire("LFG_LIST_SEARCH_RESULT_UPDATED", 201)
advance(0.2)
assert(addon.players[1].target and addon.players[1].partyGUID == "known-party",
    "a clean detail update restores actions without a new search")

result(202, "Known ID in a partial list", 10)
assert(addon.SearchFromClick())
receive(202, restrictedResult)
assert(addon.searchResultState == "unavailable" and #addon.players == 1 and addon.players[1].id == 202)
visibleIDs = { 201, 202 }
fire("ADDON_RESTRICTION_STATE_CHANGED", Enum.AddOnRestrictionType.Chat, Enum.AddOnRestrictionState.Inactive)
assert(addon.searchResultState == "unavailable" and #addon.players == 1 and addon.players[1].id == 202,
    "recovery cannot acquire IDs that were inaccessible in the original response")

local getFilteredResults = C_LFGList.GetFilteredSearchResults
C_LFGList.GetFilteredSearchResults = function() return 0, restrictedResult end
assert(addon.SearchFromClick())
receive()
assert(addon.searchResultState == "unavailable" and #addon.players == 0, "an unreadable ID list is not empty")
C_LFGList.GetFilteredSearchResults = getFilteredResults
assert(addon.SearchFromClick())
receive(2, restrictedResult)
assert(addon.searchResultState == nil and addon.status == "Searching…",
    "an inaccessible ID does not let a known response for another dungeon finish the current request")
receive(201)
assert(addon.searchResultState == "complete" and #addon.players == 1 and addon.players[1].id == 201)

result(203, "Foreign or hidden dungeon", 30, restrictedResult)
assert(addon.SearchFromClick())
receive(203)
assert(addon.searchResultState == "unavailable" and #addon.players == 0 and not addon.status,
    "an unreadable activity within another dungeon's listing cannot prove the response is foreign")
result(204, "Selected with a hidden additional dungeon", 10, restrictedResult)
assert(addon.SearchFromClick())
receive(204)
assert(addon.searchResultState == "unavailable" and #addon.players == 1 and addon.players[1].id == 204,
    "an incomplete set of activities still allows a proven match to be visible")
results[204].activityIDs = restrictedResult
assert(addon.SearchFromClick())
receive(204)
assert(addon.searchResultState == "unavailable" and not addon.players[1].target,
    "an inaccessible activity list cannot lend a candidate an action target")

for _, field in ipairs({ "activityIDs", "numMembers" }) do
    result(205, "Late listing details", 10)
    local original = results[205][field]
    results[205][field] = field == "activityIDs" and {} or 0
    assert(addon.SearchFromClick())
    receive(205)
    assert(addon.searchResultState == "unavailable" and #addon.players == 0,
        "impossible details from a still-listed row are partial: " .. field)
    results[205][field] = original
    fire("LFG_LIST_SEARCH_RESULT_UPDATED", 205)
    advance(0.2)
    assert(addon.searchResultState == "complete" and #addon.players == 1 and addon.players[1].id == 205,
        "the retained result ID becomes displayable once its details arrive")
end

assert(addon.SearchFromClick())
receive(999)
assert(addon.searchResultState == "complete" and #addon.players == 0, "missing details for a removed ID are not restricted")
canaccessvalue = accessibleValue

local interruptionStatus
assert(addon.Search(function() return true end, function() interruptionStatus = addon.status end))
searchFailedInline = true
C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
searchFailedInline = false
assert(interruptionStatus == "Waiting for the previous search to finish…", "the native hook reports ownership loss with no false local failure")
before = #requests
assert(addon.Search(canContinueAutomaticSearch) and #requests == before)
advance(0)
assert(#requests == before, "an inline foreign failure does not consume the overlapping local completion")
receive(201)
advance(0)
resumeWithClick(before)
assert(#requests == before + 1 and #addon.players == 0,
    "an inline foreign failure releases its wait without adopting the displaced local reply")
receive(201)

before = #requests
visibleIDs = { 201 }
searchReceivedInline, searchFailedInline = true, true
assert(not addon.Search(function() return true end), "an inline failure supersedes an earlier inline completion")
searchReceivedInline, searchFailedInline = false, false
advance(1)
assert(#requests == before + 1 and #addon.players == 0 and addon.status == "Search failed. Try again.",
    "a failed direct call neither displays its inline rows nor retries")

assert(addon.SearchFromClick())
advance(searchDeadline)
C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
before = #requests
assert(addon.Search(canContinueAutomaticSearch))
advance(1)
receive(201)
advance(0)
assert(#requests == before, "an overlapping native search retains the timed-out completion even after its old grace expires")
receive(201)
advance(0)
resumeWithClick(before)
assert(#requests == before + 1 and #addon.players == 0)
receive(201)

assert(addon.SearchFromClick())
visibleIDs = { 1, 201 }
fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
visibleIDs = { 201 }
fire("REPORT_PLAYER_RESULT", Enum.SendReportResult.Success, Enum.ReportType.GroupFinderPosting)
advance(0)
assert(#addon.players == 1 and addon.players[1].id == 201,
    "a report arriving before completion replay removes its result even when the detail record still exists")

searchFailedInline = true
C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
searchFailedInline = false
advance(0)
before = #requests
assert(addon.SearchFromClick() and #requests == before + 1,
    "an explicit click immediately after a replayed foreign refusal can start without waiting")
receive(201)

assert(addon.SearchFromClick())
visibleIDs = { 201 }
fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
searchFailedInline = true
C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
searchFailedInline = false
before = #requests
assert(addon.Search(canContinueAutomaticSearch) and #requests == before)
advance(0)
assert(#requests == before and #addon.players == 0,
    "queued completions observed before the native post-hook do not prove that the native search finished")
advance(searchDeadline)
assert(#requests == before, "the ambiguous reply still allows the final native timeout grace")
advance(1)
resumeWithClick(before)
assert(#requests == before + 1, "an ambiguous inline refusal can defer dispatch only through the bounded timeout")
receive(201)

assert(addon.SearchFromClick())
visibleIDs = { 201 }
fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
visibleIDs = { 202 }
fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
advance(0)
assert(#addon.players == 1 and addon.players[1].id == 201,
    "the first delivered reply keeps its captured result IDs when the global list changes before replay")

assert(addon.SearchFromClick())
clock = clock + searchDeadline
visibleIDs = { 201 }
fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
advance(0)
assert(#addon.players == 1 and addon.players[1].id == 201 and not addon.status,
    "an owned reply observed at the deadline is processed before the timeout")

visibleIDs = { 201 }
fire("LFG_LIST_SEARCH_RESULTS_RECEIVED") -- No local request owns this completion.
fire("REPORT_PLAYER_RESULT", Enum.SendReportResult.Success, Enum.ReportType.GroupFinderPosting)
visibleIDs = { 202 }
searchReceivedInline = true
assert(addon.SearchFromClick())
searchReceivedInline = false
advance(0)
assert(#addon.players == 1 and addon.players[1].id == 202,
    "a deferred report cannot prune a newer search that completed inline")

local availableMap
local playerInfo = C_LFGList.GetSearchResultPlayerInfo
local zoneText, maps = GetRealZoneText, C_Map
function GetRealZoneText() end
C_Map = { GetMapInfo = function() return availableMap end, GetAreaInfo = function() end }
C_LFGList.GetSearchResultPlayerInfo = function() return { areaName = "Stormwind City" } end
activities[10].mapID, activities[10].maxNumPlayers = 34, nil
assert(addon.SearchFromClick())
receive(201)
assert(not addon.players[1].activity.capacity and not addon.players[1].rank)
before = #requests
availableMap, activities[10].maxNumPlayers = { name = "Stormwind City" }, 5
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(#requests == before and addon.players[1].activity.capacity == 5 and addon.players[1].rank == 2,
    "an availability event enriches existing search results without dispatching a new query")
availableMap, activities[10].maxNumPlayers = nil, nil
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(addon.players[1].activity.capacity == 5 and addon.players[1].rank == 2,
    "a later partial metadata read cannot erase still-reliable capacity or proximity")
activities[10].mapID, activities[10].maxNumPlayers = 0, 0
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(addon.players[1].activity.capacity == 5 and addon.players[1].rank == 2,
    "zero map and capacity placeholders cannot erase known metadata")
activities[10].mapID = 90
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(not addon.players[1].rank, "a confirmed map change retires the previous map's proximity aliases")
activities[10].mapID, activities[10].maxNumPlayers = nil, 5
GetRealZoneText, C_Map = zoneText, maps
C_LFGList.GetSearchResultPlayerInfo = playerInfo

Enum.LFGEntryGeneralPlaystyle = { None = 0, Learning = 1, FunRelaxed = 2 }
Enum.LFGEntryVoiceMode = { None = 0, Discord = 2 }
local preferred = addon.PreferredRole
addon.PreferredRole = function() return "healer" end
addon.db.listingPlaystyle, addon.db.listingVoice = "removed-style", "removed-voice"
addon.db.listingRoles = { tank = "false", removed = true }
addon.InitializeSettings()
assert(addon.db.listingPlaystyle == "FunRelaxed" and addon.db.listingVoice == "None" and addon.ListingRoles().healer,
    "unknown menu choices and malformed saved roles recover their real defaults")
addon.db.listingPlaystyle = "None"
addon.InitializeSettings()
assert(addon.db.listingPlaystyle == "FunRelaxed", "the native unset playstyle is not an addon menu choice")
addon.db.listingPlaystyle, addon.db.listingVoice = "Learning", "Discord"
addon.db.listingRoles = { tank = false, healer = false, dps = false }
addon.InitializeSettings()
local roles = addon.ListingRoles()
assert(addon.db.listingPlaystyle == "Learning" and addon.db.listingVoice == "Discord"
    and not roles.tank and not roles.healer and not roles.dps,
    "valid stored preferences, including explicitly unchecking every role, are retained")
addon.PreferredRole = preferred

selectDungeons(10)
result(301, "Fresh player", 10)
assert(addon.SearchFromClick())
advance(0.5)
local receivedAt = clock
visibleIDs = { 301 }
local timerCount = #timers
fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
assert(#timers == timerCount + 1)
local deferredResponse = table.remove(timers)
clock = clock + 0.25
deferredResponse[2]()
assert(addon.SearchReceivedAt() == receivedAt,
    "freshness starts when the reply is received, before deferred rendering")
advance(3)
fire("LFG_LIST_SEARCH_RESULT_UPDATED", 301)
advance(0.2)
visibleIDs = {}
fire("REPORT_PLAYER_RESULT", Enum.SendReportResult.Success, Enum.ReportType.GroupFinderPosting)
assert(addon.SearchReceivedAt() == receivedAt, "passive detail updates and reports do not refresh search age")

assert(addon.SearchFromClick() and addon.SearchReceivedAt() == nil, "cleared rows must not carry a previous search age")
advance(0.5)
receive()
assert(addon.SearchReceivedAt() == clock and addon.searchResultState == "complete",
    "a confirmed empty reply is still a successful refresh")

assert(addon.Search(function() return true end))
receive()
assert(addon.SearchReceivedAt() == nil and addon.status == "Checking for listings…")
advance(1)
assert(addon.SearchReceivedAt() == clock - 1 and not addon.status)
assert(addon.SearchFromClick())
assert(addon.SearchReceivedAt() == nil and addon.status == "Searching…")
advance(0.5)
receive(301)
assert(addon.SearchReceivedAt() == clock, "an early empty reply does not age the results of a later retry")

assert(addon.SearchFromClick())
canaccessvalue = function(value) return value ~= restrictedResult end
C_LFGList.GetSearchResultInfo = function() return restrictedResult end
advance(0.5)
receive(301)
receivedAt = clock
assert(addon.searchResultState == "unavailable" and addon.SearchReceivedAt() == nil)
advance(2)
C_LFGList.GetSearchResultInfo = readableResultInfo
fire("ADDON_RESTRICTION_STATE_CHANGED", Enum.AddOnRestrictionType.Chat, Enum.AddOnRestrictionState.Inactive)
assert(addon.searchResultState == "complete" and addon.SearchReceivedAt() == receivedAt,
    "a recovered complete snapshot retains the time of its original reply")
canaccessvalue = accessibleValue
local visibleActivities = C_LFGList.GetAvailableActivities
addon.HideListing(addon.players[1])
assert(addon.IsHidden(addon.players[1]))
C_LFGList.GetAvailableActivities = function() end
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(addon.SearchReceivedAt() == nil, "uncertain activity selections do not claim current search age")
assert(not addon.players[1].target and addon.IsHidden(addon.players[1]),
    "disabling actions during a catalog refresh must not unhide a player")
C_LFGList.GetAvailableActivities = visibleActivities
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(addon.SearchReceivedAt() == receivedAt)
C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
assert(addon.SearchReceivedAt() == nil and #addon.players == 1, "previous results never claim current search age")
assert(not addon.players[1].target and addon.IsHidden(addon.players[1]),
    "stale rows retain their display identity without allowing actions")
addon.RestoreHidden()
receive(301)

level = 33
selectDungeons(20)
assert(addon.SearchReceivedAt() == nil and addon.status == "Selection changed. Search again.")
visibleIDs = { 4 }
searchReceivedInline = true
assert(addon.SearchFromClick() and addon.SearchReceivedAt() == clock, "an accepted inline reply records its receipt age")
searchReceivedInline = false
assert(addon.SearchFromClick())
searchFailed()
assert(addon.SearchReceivedAt() == nil)

selectDungeons(10)
assert(addon.Search(function() return true end))
receive()
advance(0.75)
receive(301)
local settledAt = clock
advance(0.25)
assert(#addon.players == 1 and addon.players[1].id == 301 and addon.SearchReceivedAt() == settledAt,
    "a matching result received during the opening settle keeps its own receipt time")

assert(addon.Search(function() return true end))
receive()
clock = clock + 1
visibleIDs = { 301 }
fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
local deadlineReceipt = clock
advance(0)
assert(#addon.players == 1 and addon.SearchReceivedAt() == deadlineReceipt,
    "an observed result at the settling deadline keeps its receipt time before rendering")

assert(addon.Search(function() return true end))
receive()
local firstEmptyAt = clock
advance(0.75)
visibleIDs = { 301 }
advance(0.25)
assert(#addon.players == 1 and addon.players[1].id == 301 and addon.SearchReceivedAt() == firstEmptyAt,
    "passive changes to the result cache do not become a fresh receipt")

do
    local languages = addon.db.searchLanguages
    for _, scenario in ipairs({ "same search", "changed language", "no late reply" }) do
        addon.db.searchLanguages = { enUS = true }
        addon.SelectionChanged()
        assert(addon.Search(canContinueAutomaticSearch))
        receive()
        advance(0.25)
        if scenario ~= "same search" then
            addon.db.searchLanguages = { ruRU = true }
            addon.SelectionChanged()
        end
        local sent = #requests
        addon.SearchFromClick()
        assert(#requests == sent, "a click cannot overlap the opening search's settling period: " .. scenario)
        if scenario ~= "no late reply" then receive(1) end
        advance(0.75)
        if scenario == "same search" then
            assert(#addon.players == 1 and addon.players[1].id == 1, "the original search can finish normally")
        else
            assert(#addon.players == 0 and not addon.SearchReceivedAt(), "old-language results stay discarded")
        end
        assert(addon.SearchFromClick() and #requests == sent + 1, "the original settling deadline bounds the wait")
        assert(requests[#requests].languages.ruRU == (scenario ~= "same search"))
        receive(301)
        assert(#addon.players == 1 and addon.players[1].id == 301)
    end
    addon.db.searchLanguages = languages
    addon.SelectionChanged()
end

-- The language can change on either side of the event, including while its
-- processing waits for the secure hook. A shared empty response is not final.
do
    local prior = addon.db.searchLanguages
    for _, stage in ipairs({ "before event", "before replay", "hidden", "combat" }) do
        addon.db.searchLanguages = { enUS = true }
        addon.SelectionChanged()
        local open = true
        assert(addon.Search(function() return open end))
        local sent = #requests
        local function change()
            addon.db.searchLanguages = { ruRU = true }
            addon.SelectionChanged()
        end
        if stage == "before event" then change() end
        if stage == "hidden" then open = false end
        if stage == "combat" then combat = true; assert(not addon.SearchFromClick()) end
        visibleIDs = {}
        fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
        if stage == "before replay" then change() end
        advance(0.25)
        if stage == "combat" then combat = false; fire("PLAYER_REGEN_ENABLED") end
        if stage == "hidden" or stage == "combat" then open = true; change() end
        local accepted, retry = addon.SearchFromClick()
        assert(not accepted and retry and #requests == sent, "early dispatch during " .. stage)
        receive(3)
        assert(#addon.players == 0 and not addon.SearchReceivedAt(), "old language visible during " .. stage)
        advance(0.75)
        assert(addon.SearchFromClick() and #requests == sent + 1 and requests[#requests].languages.ruRU)
        receive(1)
        assert(#addon.players == 1 and addon.players[1].id == 1 and addon.players[1].target)
    end
    addon.db.searchLanguages = prior
    addon.SelectionChanged()
end

for _, stage in ipairs({ "native before event", "native before replay", "removed row", "delisted row", "timeout grace" }) do
    local prior = addon.db.searchLanguages
    addon.db.searchLanguages = {enUS=true}
    addon.SelectionChanged()
    assert(addon.Search(canContinueAutomaticSearch))
    addon.db.searchLanguages = {ruRU=true}
    addon.SelectionChanged()
    if stage == "timeout grace" then advance(searchDeadline + 0.5) end
    if stage == "native before event" then C_LFGList.Search(2, 0, 0, nil, false, nil, {30}) end
    result(910, "Gone", 10)
    results[910].isDelisted = true
    visibleIDs = stage == "removed row" and {911} or stage == "delisted row" and {910} or {}
    fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    if stage == "native before replay" then C_LFGList.Search(2, 0, 0, nil, false, nil, {30}) end
    local sent = #requests
    advance(0.125)
    if stage:find("native") then receive(2) end
    advance(0.125)
    assert(not addon.SearchFromClick() and #requests == sent, "late opening reply still possible: " .. stage)
    receive(3)
    advance(0.75)
    assert(#addon.players == 0 and not addon.SearchReceivedAt())
    resumeWithClick(sent)
    receive(1)
    assert(#addon.players == 1 and addon.players[1].id == 1)
    addon.db.searchLanguages = prior
    addon.SelectionChanged()
end

for _, switchLanguage in ipairs({ false, true }) do
    local languages = addon.db.searchLanguages
    assert(addon.Search(canContinueAutomaticSearch))
    receive()
    advance(0.25)
    if switchLanguage then
        addon.db.searchLanguages = { deDE = true }
        addon.SelectionChanged()
    end
    C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
    local sent = #requests
    advance(0.25)
    receive(1) -- Could still be the late opening reply.
    local accepted, retry = addon.SearchFromClick()
    assert(not accepted and retry and #requests == sent,
        "a native call cannot shorten the opening search's settling period")
    receive(3)
    advance(0.5)
    assert(#addon.players == 0 and not addon.SearchReceivedAt(), "neither interrupted reply is current")
    resumeWithClick(sent)
    receive(301)
    assert(#addon.players == 1 and addon.players[1].id == 301)
    addon.db.searchLanguages = languages
    addon.SelectionChanged()
end

for _, event in ipairs({ "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_FAILED" }) do
    assert(addon.Search(canContinueAutomaticSearch))
    receive()
    advance(0.25)
    addon.SelectionChanged()
    visibleIDs = { 1 }
    fire(event)
    C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
    local sent = #requests
    advance(0.75)
    assert(not addon.SearchFromClick() and #requests == sent,
        "a cancelled opening reply cannot retire a later native request: " .. event)
    receive(3)
    resumeWithClick(sent)
    receive(301)
    assert(#addon.players == 1 and addon.players[1].id == 301)
end

for _, replaceSelection in ipairs({ false, true }) do
    assert(addon.Search(function() return true end))
    receive()
    advance(0.5)
    visibleIDs = { 301 }
    fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    if replaceSelection then addon.SelectionChanged() end
    C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
    before = #requests
    assert(addon.Search(canContinueAutomaticSearch) and #requests == before)
    advance(0)
    assert(#requests == before, "a queued settling response does not release a newer native search")
    receive(301)
    resumeWithClick(before)
    assert(#requests == before + 1 and #addon.players == 0 and addon.SearchReceivedAt() == nil,
        "the newer native reply releases the queued search without becoming its result")
    receive(301)
    assert(#addon.players == 1 and addon.SearchReceivedAt() == clock)
end

assert(addon.SearchFromClick())
visibleIDs = { 301 }
fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
before = #requests
assert(addon.Search(canContinueAutomaticSearch) and #requests == before)
advance(0)
assert(#requests == before, "all observed responses to the pending search stay covered after native dispatch")
receive(301)
resumeWithClick(before)
assert(#requests == before + 1 and #addon.players == 0 and addon.SearchReceivedAt() == nil,
    "two observed pending responses cannot cause the next search to adopt native results")
receive(301)
assert(#addon.players == 1 and addon.SearchReceivedAt() == clock)

assert(addon.Search(function() return true end))
receive()
advance(0.75)
visibleIDs = { 301 }
searchReceivedInline = true
C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
searchReceivedInline = false
before = #requests
assert(addon.Search(canContinueAutomaticSearch) and #requests == before)
advance(searchDeadline)
assert(#addon.players == 0 and addon.SearchReceivedAt() == nil,
    "a matching native completion during settlement cannot publish an addon timestamp")
assert(#requests == before, "an ambiguous inline completion keeps the one-second timeout grace")
advance(1)
resumeWithClick(before)
assert(#requests == before + 1, "an ambiguous inline completion never blocks beyond the native timeout and grace")
receive(301)
assert(#addon.players == 1 and addon.SearchReceivedAt() == clock)

assert(addon.SearchFromClick())
C_LFGList.GetAvailableActivities = function() end
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(addon.status == "Searching…", "catalog uncertainty does not overwrite an in-flight status")
receive(301)
local uncertainReceipt = clock
assert(#addon.players == 1 and not addon.players[1].target and addon.SearchReceivedAt() == nil
    and addon.status and addon.status:find("Dungeon information is loading", 1, true),
    "publishing during catalog uncertainty explains why the new cards cannot be used")
C_LFGList.GetAvailableActivities = visibleActivities
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(addon.players[1].target and addon.SearchReceivedAt() == uncertainReceipt and not addon.status,
    "recovering the catalog on owned results restores actions and the actual receipt time")

for _, responseDelay in ipairs({ 9.7, 11.1 }) do
    assert(addon.SearchFromClick())
    local sent = #requests
    advance(6)
    assert(addon.status == "Searching…", "a real search can still be in flight after six seconds")
    assert(addon.SearchFromClick() and #requests == sent, "another click does not replace a slow search")
    advance(responseDelay - 6)
    receive(301)
    assert(#addon.players == 1 and addon.players[1].id == 301 and addon.SearchReceivedAt() == clock,
        "accept a successful reply at the observed client latency")
end

for _, older in ipairs({ "none", "native", "overlap" }) do
    if older == "overlap" then
        assert(addon.SearchFromClick())
        fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    end
    if older ~= "none" then
        C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
        fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    end
    -- This extra success was already observed before the next native search.
    fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
    before = #requests
    assert(addon.Search(canContinueAutomaticSearch))
    advance(0)
    assert(#requests == before, "a surplus unowned success cannot release a later native search")
    receive(301)
    resumeWithClick(before)
    assert(#requests == before + 1 and #addon.players == 0,
        "only the later native reply releases the opener and its rows stay private")
    receive(301)
    assert(#addon.players == 1 and addon.players[1].id == 301)
end

searchReceivedInline = true
C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
searchReceivedInline = false
before = #requests
assert(addon.Search(canContinueAutomaticSearch))
advance(searchDeadline)
assert(#requests == before, "an ambiguous inline success cannot release a newer native search")
advance(1)
resumeWithClick(before)
assert(#requests == before + 1, "an ambiguous success still respects the native timeout and grace")
receive(301)

for _, queued in ipairs({ false, true }) do
    searchReceivedInline = true
    C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
    searchReceivedInline = false
    before = #requests
    if queued then assert(addon.Search(canContinueAutomaticSearch)) end
    advance(0)
    if queued then assert(addon.status == "Click Search to refresh.") end
    assert(#requests == before)
    assert(addon.SearchFromClick() and #requests == before + 1,
        "a fresh click after an inline native success must not wait for the timeout")
    receive(301)
    assert(#addon.players == 1 and addon.players[1].id == 301)
    advance(searchDeadline + 1)
    assert(#requests == before + 1, "the click supersedes any automatic retry")
end

for _, scenario in ipairs({ "duplicate", "later frame", "second call" }) do
    fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    if scenario == "duplicate" then fire("LFG_LIST_SEARCH_RESULTS_RECEIVED") end
    if scenario == "later frame" then advance(0) end
    C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
    if scenario == "second call" then C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 }) end
    advance(0)
    before = #requests
    assert(not addon.SearchFromClick() and #requests == before, "keep native ownership: " .. scenario)
    receive(301)
    if scenario == "second call" then receive(301) end
end

searchReceivedInline = true
C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
searchReceivedInline = false
advance(0)
local availableBeforeRetry = C_LFGList.GetAvailableActivities
C_LFGList.GetAvailableActivities = function() return nil end
assert(not addon.SearchFromClick())
C_LFGList.GetAvailableActivities = availableBeforeRetry
before = #requests
assert(addon.Search(canContinueAutomaticSearch) and #requests == before,
    "a click without a valid catalog cannot release a background search")
searchRejected = true
assert(not addon.SearchFromClick())
searchRejected = false
before = #requests
assert(addon.Search(canContinueAutomaticSearch) and #requests == before,
    "a refused retry cannot release a background search")
assert(addon.SearchFromClick() and #requests == before + 1)
receive(301)

for _, event in ipairs({ "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_FAILED" }) do
    searchReceivedInline = true
    C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
    searchReceivedInline = false
    advance(0)
    fire(event)
    assert(addon.SearchFromClick())
    C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
    before = #requests
    assert(addon.Search(canContinueAutomaticSearch))
    advance(0)
    receive(301)
    assert(#requests == before, "the completion before a manual retry cannot settle a later native request")
    receive(301)
    resumeWithClick(before)
    assert(#requests == before + 1 and #addon.players == 0)
    receive(301)
    assert(#addon.players == 1)
end

for _, event in ipairs({ "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_FAILED" }) do
    C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
    fire(event)
    fire("LFG_LIST_SEARCH_FAILED")
    C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
    before = #requests
    assert(addon.Search(canContinueAutomaticSearch))
    advance(0)
    assert(#requests == before, "a surplus failure cannot release a later native request")
    receive(301)
    resumeWithClick(before)
    assert(#requests == before + 1 and #addon.players == 0)
    receive(301)
    assert(#addon.players == 1)
end

for _, inline in ipairs({ false, true }) do
    result(302, "Earlier player", 10)
    result(303, "Native player", 10)
    assert(addon.SearchFromClick())
    searchFailed()
    fire("LFG_LIST_SEARCH_FAILED") -- A duplicate observed before either new call.
    visibleIDs, searchReceivedInline = { 302 }, inline
    assert(addon.SearchFromClick())
    searchReceivedInline = false
    C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
    before = #requests
    advance(0)
    if not inline then receive(302) end
    local accepted, retry = addon.SearchFromClick()
    assert(not accepted and retry and #requests == before,
        "an older failure cannot release a native search across an intervening addon call")
    receive(303)
    resumeWithClick(before)
    assert(#addon.players == 0 and not addon.SearchReceivedAt())
    receive(301)
    assert(#addon.players == 1 and addon.players[1].id == 301, "only the fresh reply populates the new search")
end

for _, blockedBy in ipairs({ "native search", "timeout drain", "discarded selection" }) do
    selectDungeons(10)
    if blockedBy == "native search" then
        C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
    else
        assert(addon.SearchFromClick())
        if blockedBy == "timeout drain" then
            advance(searchDeadline)
        else
            selectDungeons(10, 20)
        end
    end
    local sent = #requests
    assert(addon.Search(canContinueAutomaticSearch) and #requests == sent,
        "an automatic opening request can wait behind a " .. blockedBy)
    local accepted, needsAnotherClick = addon.SearchFromClick()
    assert(addon.status == "Waiting for the previous search to finish…")
    combat = true
    assert(not addon.SearchFromClick())
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    assert(addon.status == "Waiting for the previous search to finish…")
    assert(not accepted and needsAnotherClick and #requests == sent,
        "a click must decline while blocked by a " .. blockedBy)
    receive(301)
    advance(searchDeadline + 1)
    assert(#requests == sent,
        "the declined click also cancels an older automatic queue behind a " .. blockedBy)
    assert(addon.status == "Click Search to refresh.")
    selectDungeons(10)
    assert(addon.SearchFromClick() and #requests == sent + 1,
        "the next hardware click dispatches after the " .. blockedBy .. " ends")
    receive(301)
end

C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
before = #requests
local acceptedClick, requiresAnotherClick = addon.SearchFromClick()
assert(not acceptedClick and requiresAnotherClick, "an overlapping native search requires another click when it finishes")
receive(301)
advance(1)
assert(#requests == before, "a click during a native search never dispatches from a timer")
assert(addon.SearchFromClick() and #requests == before + 1, "a fresh click sends the search on its own stack")
receive(301)

for _, startOpening in ipairs({ false, true }) do
    C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
    assert(addon.status == "Waiting for the previous search to finish…")
    if startOpening then assert(addon.Search(canContinueAutomaticSearch)) end
    C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
    receive(301)
    assert(addon.status == "Waiting for the previous search to finish…")
    receive(301)
    assert(addon.status == (startOpening and "Click Search to refresh." or "Showing previous results. Click Search to refresh."))
    assert(addon.SearchFromClick())
    receive(301)
end

-- Blizzard can block an opening call and return nil without emitting a search result.
blockedSearchEvent, blockedAddon = "ADDON_ACTION_BLOCKED", "AnotherAddon"
assert(addon.SearchFromClick() and addon.status == "Searching…", "a refusal attributed to another addon does not cancel our search")
blockedSearchEvent, blockedAddon = nil, nil
receive(301)
C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
local interrupted = 0
assert(addon.Search(function() return true end, function() interrupted = interrupted + 1 end))
blockedSearchEvent = "ADDON_ACTION_BLOCKED"
receive(301)
assert(interrupted == 1 and addon.status == "Click Search to refresh.")
assert(not addon.Search(canContinueAutomaticSearch))
blockedSearchEvent = nil
assert(interrupted == 1 and addon.status == "Click Search to refresh.", "a protected call is rejected immediately")
before = #requests
assert(not addon.Search(function() return true end) and #requests == before, "another open cannot repeat the protected call")
C_LFGList.Search(2, 0, 0, nil, false, nil, { 10 })
local acceptedProtectedOverlap, repeatProtectedClick = addon.SearchFromClick()
assert(not acceptedProtectedOverlap and repeatProtectedClick)
receive(301)
advance(searchDeadline + 1)
assert(#requests == before + 1, "a declined click never auto-dispatches after a protected refusal")
assert(addon.SearchFromClick() and #requests == before + 2, "an explicit click can still search")
assert(not addon.Search(function() return true end) and addon.status == "Searching…",
    "an automatic opening attempt does not overwrite the status of an explicit search")
receive(301)
assert(#addon.players == 1 and not addon.status)

blockedSearchEvent = "ADDON_ACTION_FORBIDDEN"
assert(not addon.SearchFromClick() and addon.status == "Group Finder refused the search.", "a blocked explicit click reports failure without timing out")
blockedSearchEvent = nil
assert(not addon.Search(function() return true end) and addon.status == "Group Finder refused the search.",
    "an automatic attempt does not hide an explicit client refusal")

print("Passed search ownership, late results, queued changes, refresh isolation, DB normalization and retry bounds")
