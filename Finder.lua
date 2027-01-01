local addonName, addon = ...
local read, isReadable, L = addon.Read, addon.IsReadable, addon.TranslateCommitted
local category = addon.dungeonCategory
local activeQuery, activeResults, pending, nextAction = {}, {}, nil, 0
local settlingSearch, searchWait, foreignSearch, callingSearch, drainingSearch, selectionUncertain
local backgroundSearchBlocked, possibleInlineReply
local ProcessSearchCompletion, searchEvents, searchReceivedAt, deferredOwnedCompletions
-- The live service can return successful dungeon searches well after six seconds.
local searchTimeout, searchDrainGrace = 30, 1
local listingPending, preparingListing, uncertainCreate, deferredQuickRoleRestore
local observedComment
local listingRoleRevision, listingFailureRevision = 0, 0
local cardAttempt
addon.partyRevision, addon.listingRevision = 0, 0
addon.nativeEditRevisions = setmetatable({}, { __mode = "k" })

addon.defaults = {
    inviteWhisper = true,
    activities = {},
    favorites = {},
    excludedClasses = {},
    searchLanguages = {},
    showAllLevels = false,
    nearbyOnly = false,
    missingRoles = false,
    matchSound = false,
    fitsMe = true,
    listingPlaystyle = "FunRelaxed",
    listingVoice = "None",
    listingNewPlayerFriendly = false,
}

local messageDefaults = {
    inviteText = "Hey! Invited you for %dungeon%. %party% %needed%",
    askText = "Hey! Got room for a level %level% %talents% %class%?",
}

function addon.ListingMessage(key)
    local saved = addon.db[key]
    return type(saved) == "string" and saved or L(messageDefaults[key])
end

addon.searchLocales = {
    { "enUS", "English" }, { "deDE", "Deutsch" }, { "frFR", "Français" },
    { "itIT", "Italiano" }, { "esES", "Español (España)" }, { "esMX", "Español (América Latina)" },
    { "ptBR", "Português (Brasil)" }, { "ruRU", "Русский" }, { "koKR", "한국어" },
    { "zhCN", "简体中文" }, { "zhTW", "繁體中文" },
}

function addon.InitializeSettings()
    if type(PartyFinderForeverDB) ~= "table" then PartyFinderForeverDB = {} end
    addon.db = PartyFinderForeverDB
    if not addon.HasVisibleText(addon.db.listingComment) then addon.db.listingComment = nil end
    for key, legacyDefault in pairs(messageDefaults) do
        -- Earlier versions wrote the two English defaults into every profile.
        local value = addon.db[key]
        if type(value) ~= "string" or (addon.db.localizedMessageDefaults ~= true and value == legacyDefault) then
            addon.db[key] = nil
        end
    end
    addon.db.localizedMessageDefaults = true
    if addon.translations and not addon.translations[addon.db.interfaceLanguage] then addon.db.interfaceLanguage = nil end
    for key, value in pairs(addon.defaults) do
        if type(addon.db[key]) ~= type(value) then
            addon.db[key] = type(value) == "table" and {} or value
        end
    end
    local playstyles = Enum and Enum.LFGEntryGeneralPlaystyle
    local voices = Enum and Enum.LFGEntryVoiceMode
    if playstyles and (addon.db.listingPlaystyle == "None" or not read(playstyles[addon.db.listingPlaystyle], "number")) then
        addon.db.listingPlaystyle = addon.defaults.listingPlaystyle
    end
    if voices and not read(voices[addon.db.listingVoice], "number") then
        addon.db.listingVoice = addon.defaults.listingVoice
    end
    local savedRoles = read(addon.db.listingRoles, "table")
    local roles, hasSavedRole = {}, false
    for _, role in ipairs(addon.roles) do
        local enabled = savedRoles and read(savedRoles[role.key], "boolean")
        if enabled ~= nil then hasSavedRole = true end
        roles[role.key] = enabled == true
    end
    addon.db.listingRoles = hasSavedRole and roles or nil
    if type(addon.db.manualDungeonSelection) ~= "boolean" then addon.db.manualDungeonSelection = nil end
    for _, ids in ipairs({addon.db.activities, addon.db.favorites}) do
        for id, selected in pairs(ids) do
            if type(id) ~= "number" or id <= 0 or id == math.huge or id % 1 ~= 0 or selected ~= true then
                ids[id] = nil
            end
        end
    end
    for class, excluded in pairs(addon.db.excludedClasses) do
        if not addon.knownClasses[class] or excluded ~= true then addon.db.excludedClasses[class] = nil end
    end
    local selectedLanguages = {}
    for _, locale in ipairs(addon.searchLocales) do
        local code = locale[1]
        if addon.db.searchLanguages[code] == true then selectedLanguages[code] = true end
    end
    addon.db.searchLanguages = selectedLanguages
end

local function SearchLanguageFilter()
    local selected = addon.db.searchLanguages
    local all = not next(selected)
    local filter = {}
    for _, locale in ipairs(addon.searchLocales) do
        local code = locale[1]
        filter[code] = all or selected[code] == true
    end
    return filter
end

local function ReadCount(value)
    local number = read(value, "number")
    if number and number >= 0 and number % 1 == 0 then return number end
end

local function ReadPositiveInteger(value)
    local count = ReadCount(value)
    if count and count > 0 then return count end
end

function addon.Activities()
    local entries, seen = {}, {}
    local groups = {}
    local level = read(UnitLevel("player"), "number")
    local rawActiveEntry = not addon.db.showAllLevels and C_LFGList.GetActiveEntryInfo()
    local activeEntry = read(rawActiveEntry, "table")
    local complete = level ~= nil and level > 0 and isReadable(rawActiveEntry)
    if not addon.db.showAllLevels then
        local hasActiveEntry = read(C_LFGList.HasActiveEntryInfo(), "boolean")
        if hasActiveEntry == nil or (hasActiveEntry and not activeEntry) then complete = false end
    end
    local activeIDs = activeEntry and read(activeEntry.activityIDs, "table")
    if activeEntry and not activeIDs then complete = false end
    local listed = {}
    for _, value in ipairs(activeIDs or {}) do
        local id = ReadPositiveInteger(value)
        if id then listed[id] = true else complete = false end
    end
    local availableIDs = read(C_LFGList.GetAvailableActivities(category), "table")
    if not availableIDs then complete = false end
    for _, value in ipairs(availableIDs or {}) do
        local id = ReadPositiveInteger(value)
        local info = id and not seen[id] and read(C_LFGList.GetActivityInfoTable(id), "table")
        local name = info and read(info.fullName, "string")
        if name then
            seen[id] = true
            local min = read(info.minLevelSuggestion, "number")
            local max = read(info.maxLevelSuggestion, "number")
            if not min or not max then complete = false end
            min = min or 0
            -- A missing upper bound is not the explicit zero used for an open-ended range.
            local recommended = level and level > 0 and (min <= 0 or level >= min) and (not max or max <= 0 or level <= max)
            if recommended or listed[id] or addon.db.showAllLevels then
                local groupID = read(info.groupFinderActivityGroupID, "number")
                local order = read(info.orderIndex, "number")
                local shortName = info.shortName
                local hasShortName = isReadable(shortName) and type(shortName) == "string"
                if not groupID or not order or not hasShortName then complete = false end
                groupID = groupID or 0
                local group = groups[groupID]
                if not group then
                    local groupName, groupOrder = "", 0
                    if groupID ~= 0 then
                        groupName, groupOrder = C_LFGList.GetActivityGroupInfo(groupID)
                        if not isReadable(groupName) or type(groupName) ~= "string" then groupName = nil end
                        groupOrder = read(groupOrder, "number")
                        if not groupName or not groupOrder then complete = false end
                    end
                    group = { id = groupID, name = groupName or "", order = groupOrder or 0 }
                    groups[groupID] = group
                end
                entries[#entries + 1] = { id = id, name = hasShortName and shortName ~= "" and shortName or name,
                    fullName = name, min = min, max = max, order = order or 0, group = group,
                    recommended = recommended, capacity = ReadCount(info.maxNumPlayers) }
            end
        elseif not seen[id] then
            complete = false
        end
    end
    table.sort(entries, function(a, b)
        if a.group ~= b.group then
            if a.group.id == 0 or b.group.id == 0 then return a.group.id == 0 end
            if a.group.order ~= b.group.order then return a.group.order < b.group.order end
            local groupOrder = strcmputf8i(a.group.name, b.group.name)
            if groupOrder ~= 0 then return groupOrder < 0 end
            return a.group.id < b.group.id
        end
        if a.order ~= b.order then
            return a.group.id ~= 0 and a.order > b.order or a.group.id == 0 and a.order < b.order
        end
        local aMax, bMax = a.max or 0, b.max or 0
        if aMax ~= bMax then return aMax == 0 or (bMax ~= 0 and aMax > bMax) end
        if a.min ~= b.min then return a.min > b.min end
        local nameOrder = strcmputf8i(a.name, b.name)
        if nameOrder ~= 0 then return nameOrder < 0 end
        return a.id < b.id
    end)
    return entries, complete
end

local function ComesBeforeOriginalDefault(a, b)
    if not b then return true end
    if a.recommended ~= b.recommended then return a.recommended == true end
    if a.order ~= b.order then return a.order > b.order end
    if a.max ~= b.max then return a.max > b.max end
    if a.fullName ~= b.fullName then return a.fullName < b.fullName end
    return a.id < b.id
end

local function ComesBeforePreviousDefault(a, b)
    if not b then return true end
    if a.order ~= b.order then return a.order < b.order end
    local nameOrder = strcmputf8i(a.name, b.name)
    if nameOrder ~= 0 then return nameOrder < 0 end
    return a.id < b.id
end

function addon.SelectedActivities(available, complete)
    if not available then available, complete = addon.Activities() end
    local saved = addon.db.activities
    local manual = addon.db.manualDungeonSelection
    if manual == nil then
        local only = next(saved)
        -- Retain any visible saved choices while the catalog is incomplete.
        manual = only ~= nil
        if complete and #available > 0 then
            -- Older versions saved the auto-selected entry as a regular checkbox.
            local legacyFirst, previousFirst
            for _, entry in ipairs(available) do
                if ComesBeforeOriginalDefault(entry, legacyFirst) then legacyFirst = entry end
                if ComesBeforePreviousDefault(entry, previousFirst) then previousFirst = entry end
            end
            manual = only ~= nil
                and (next(saved, only) ~= nil or (only ~= legacyFirst.id and only ~= previousFirst.id))
            addon.db.manualDungeonSelection = manual
            if only and not manual then saved[only] = nil end
        end
    end
    if not manual then
        for _, entry in ipairs(available) do
            if entry.recommended then return { entry }, true, complete end
        end
        return {}, true, complete
    end
    local result = {}
    for _, entry in ipairs(available) do
        if saved[entry.id] == true then result[#result + 1] = entry end
    end
    return result, false, complete
end

-- Display order can change as the catalog refreshes. Compare selections
-- independently of that order and preserve it in calls to Blizzard.
function addon.ActivitySetKey(entries, includeCapacity)
    local ids = {}
    for i, entry in ipairs(entries) do
        ids[i] = includeCapacity and (entry.id .. ":" .. (entry.capacity or "?")) or entry.id
    end
    table.sort(ids)
    return table.concat(ids, ",")
end

function addon.SetAutomaticDungeonSelection(enabled)
    local available, complete = addon.Activities()
    local before = addon.SelectedActivities(available, complete)
    if addon.db.manualDungeonSelection == (not enabled) then return end
    addon.db.manualDungeonSelection = not enabled

    local after = addon.SelectedActivities(available, complete)
    if addon.ActivitySetKey(before) ~= addon.ActivitySetKey(after) then addon.SelectionChanged(); return end
    if addon.Refresh then addon.Refresh() end
end

function addon.ToggleActivity(id)
    local available, complete = addon.Activities()
    local visible
    for _, entry in ipairs(available) do
        if entry.id == id then visible = true; break end
    end
    if not visible then return end
    local selected, automatic = addon.SelectedActivities(available, complete)
    if automatic then
        addon.db.activities = {}
        if selected[1] then addon.db.activities[selected[1].id] = true end
    end
    local saved = addon.db.activities
    saved[id] = not saved[id] or nil
    addon.db.manualDungeonSelection = true
    addon.SelectionChanged()
end

local function QuerySnapshot(entries)
    local ids, activities = {}, {}
    local faction = read(UnitFactionGroup("player"), "string")
    for index, entry in ipairs(entries) do
        local info = read(C_LFGList.GetActivityInfoTable(entry.id), "table")
        if info then
            local mapID = ReadPositiveInteger(info.mapID)
            ids[#ids + 1] = entry.id
            activities[entry.id] = { id = entry.id, name = entry.name, fullName = entry.fullName, order = index,
                zones = addon.ActivityZones({ fullName = entry.fullName, mapID = mapID }, faction),
                capacity = ReadPositiveInteger(info.maxNumPlayers), mapID = mapID, faction = faction }
        end
    end
    return ids, activities
end

local function RefreshQueryMetadata(query, entries)
    local _, latest = QuerySnapshot(entries)
    local updated = false
    for id, activity in pairs(latest) do
        local existing = query[id]
        local changedLocation = activity.fullName ~= existing.fullName
            or (activity.mapID and existing.mapID and activity.mapID ~= existing.mapID)
            or (activity.faction and existing.faction and activity.faction ~= existing.faction)
        if changedLocation then
            existing.zones = {}
            updated = true
        end
        for area, rank in pairs(activity.zones) do
            if existing.zones[area] ~= rank then
                existing.zones[area] = rank
                updated = true
            end
        end
        local capacity = activity.capacity or existing.capacity
        if activity.name ~= existing.name or activity.order ~= existing.order or capacity ~= existing.capacity then
            existing.name, existing.order, existing.capacity = activity.name, activity.order, capacity
            updated = true
        end
        existing.fullName = activity.fullName
        existing.mapID = activity.mapID or existing.mapID
        existing.faction = activity.faction or existing.faction
    end
    return updated
end

local function changed()
    if addon.Refresh then addon.Refresh() end
end

local function ResetSearchResults(status)
    selectionUncertain = nil
    if settlingSearch then settlingSearch.discard = true end
    searchWait = nil
    activeQuery, activeResults = {}, {}
    addon.players, addon.groups = {}, {}
    addon.searchResultState = nil
    searchReceivedAt = nil
    addon.status = status
end

local function WaitForSearch(onInterrupted, readyStatus)
    searchWait = { onInterrupted = onInterrupted, readyStatus = readyStatus }
    addon.status = "Waiting for the previous search to finish…"
end

local function SearchBusy()
    return (foreignSearch and not foreignSearch.manualRetry) or drainingSearch or (pending and pending.discard)
        or (settlingSearch and settlingSearch.discard)
end

local function InvalidateSelection()
    if pending then pending.discard = true end
    ResetSearchResults("Selection changed. Search again.")
    if SearchBusy() then WaitForSearch(nil, addon.status) end
end

function addon.SelectionChanged()
    InvalidateSelection()
    changed()
end

local catalogLoadingStatus = "Dungeon information is loading. Click Search to refresh."

local function PreviousResultsStatus()
    local hasPreviousResults = #(addon.players or {}) > 0 or #(addon.groups or {}) > 0
    return hasPreviousResults and "Showing previous results. Click Search to refresh." or "Click Search to refresh."
end

local function ClearResultTargets()
    for _, entry in ipairs(addon.players or {}) do entry.target = nil end
    for _, entry in ipairs(addon.groups or {}) do entry.target = nil end
end

local function MarkSelectionUncertain()
    selectionUncertain = true
    if not addon.status then addon.status = catalogLoadingStatus end
    ClearResultTargets()
end

function addon.SearchReceivedAt()
    if not selectionUncertain and not addon.status and addon.searchResultState == "complete" then
        return searchReceivedAt
    end
end

local function SameSelection(query, activities)
    -- SelectedActivities only returns unique IDs.
    local count = 0
    for _ in pairs(query) do count = count + 1 end
    if count ~= #activities then return false end
    for _, entry in ipairs(activities) do
        if not query[entry.id] then return false end
    end
    return true
end

-- A catalog change can predate its event. Check the actual selection again
-- before painting or using cards, even when unrelated listing data is loading.
function addon.ValidateResultSelection(activities, complete)
    if not next(activeQuery) or SameSelection(activeQuery, activities) then return true end
    if complete then
        InvalidateSelection()
    else
        MarkSelectionUncertain()
    end
    return false
end

local function ReconcileQuerySelection(refreshMetadata)
    local query = pending and not pending.discard and pending.activities or activeQuery
    local hasQuery = next(query) ~= nil
    local awaitingChoice = addon.status == "Choose a dungeon to search."
    if not hasQuery and addon.status ~= catalogLoadingStatus and not awaitingChoice then return true end
    local selectedActivities, _, complete = addon.SelectedActivities()
    if not complete then
        MarkSelectionUncertain()
        changed()
        return false
    end
    local recovered = selectionUncertain == true
    selectionUncertain = nil
    if not hasQuery then
        if awaitingChoice and #selectedActivities == 0 then return true end
        addon.status = PreviousResultsStatus()
        return true
    end
    if not SameSelection(query, selectedActivities) then addon.SelectionChanged(); return false end
    if recovered and addon.status == catalogLoadingStatus then
        if activeResults.ids then addon.status = nil else addon.status = PreviousResultsStatus() end
    end
    local updated = (refreshMetadata or recovered) and RefreshQueryMetadata(query, selectedActivities)
    return true, recovered or updated
end

local function FinishSearchWait()
    local request = searchWait
    if not request then return end
    C_Timer.After(0, function()
        if searchWait ~= request or pending or SearchBusy() then return end
        if InCombatLockdown() then
            addon.status = "Finish combat before searching."
            changed()
            return
        end
        searchWait = nil
        -- A timer may release the wait, but cannot reuse a click for a restricted search.
        addon.status = request.readyStatus or "Click Search to refresh."
        if request.onInterrupted then request.onInterrupted() end
        changed()
    end)
end

local replayingEvents
local function FlushSearchEvents()
    local events = searchEvents
    if not events then return end
    local previous = replayingEvents
    replayingEvents = events
    searchEvents = nil
    for _, run in ipairs(events) do run() end
    replayingEvents = previous
    -- A report can remove the only new listing later in the same event batch.
    if events.notify then events.notify() end
end

local function BeginSearchDrain(remainingCompletions, opening)
    -- Native search events have no request ID. Wait briefly for the
    -- outstanding retired or overlapping requests before dispatching again.
    local alreadyDraining = drainingSearch and drainingSearch.remainingCompletions or 0
    local drain = { remainingCompletions = alreadyDraining + remainingCompletions,
        opening = opening or (drainingSearch and drainingSearch.opening) }
    drainingSearch = drain
    C_Timer.After(searchDrainGrace, function()
        if drainingSearch ~= drain then return end
        FlushSearchEvents()
        if drainingSearch ~= drain then return end
        drainingSearch = nil
        FinishSearchWait()
    end)
end

local function ConsumeUnownedSearchCompletion()
    if foreignSearch then
        foreignSearch.remainingCompletions = foreignSearch.remainingCompletions - 1
        -- The first completion can belong to the older request. Keep the
        -- newer native search's deadline until all expected replies arrive.
        if foreignSearch.remainingCompletions > 0 then return true end
        foreignSearch = nil
    elseif drainingSearch then
        drainingSearch.remainingCompletions = drainingSearch.remainingCompletions - 1
        if drainingSearch.remainingCompletions > 0 then return true end
        drainingSearch = nil
    else
        return false
    end
    FinishSearchWait()
    return true
end

function addon.SearchFromClick()
    return addon.Search()
end

function addon.Search(isViewOpen, onInterrupted)
    local background = isViewOpen ~= nil
    -- A manual click supersedes an earlier wait even if the catalog is unavailable.
    if not background then searchWait = nil end
    if backgroundSearchBlocked and background then return false end
    if InCombatLockdown() then
        local olderRequest = pending or settlingSearch
        if olderRequest then olderRequest.keepStatus = true end
        addon.status = "Finish combat before searching."
        changed()
        return false
    end
    -- Retire replies already observed for this native call before a retry
    -- can transfer their reservations to a later, unrelated search.
    if not pending and not drainingSearch and not settlingSearch
        and (not foreignSearch or (not background and foreignSearch.manualRetry)) then FlushSearchEvents() end
    -- Keep native ownership through catalog checks and synchronous refusals.
    local manualRetry = not background and foreignSearch and foreignSearch.manualRetry and foreignSearch
    if (foreignSearch and not manualRetry) or drainingSearch or pending then
        if foreignSearch or drainingSearch or (pending and pending.discard) then
            WaitForSearch(onInterrupted)
            if not SearchBusy() then FinishSearchWait() end
            changed()
            if not background then return false, true end
        elseif pending.keepStatus then
            pending.keepStatus = nil
            addon.status = "Searching…"
            changed()
        end
        return true
    end
    local selected, _, complete = addon.SelectedActivities()
    local ids, activities
    if complete then ids, activities = QuerySnapshot(selected) end
    if not ids or #ids ~= #selected then
        if not background and settlingSearch then settlingSearch.discard = true end
        MarkSelectionUncertain()
        addon.status = catalogLoadingStatus
        changed()
        return false
    end
    if #ids == 0 then
        ResetSearchResults("Choose a dungeon to search.")
        changed()
        return false
    end

    -- A second reply may still follow an empty opening response. Keep its original
    -- deadline even when the user changes languages during this short window.
    if settlingSearch then
        if not settlingSearch.discard then return true end
        WaitForSearch(onInterrupted)
        changed()
        return background, true
    end
    local languages = SearchLanguageFilter()
    local scope = { addon.ActivitySetKey(selected) }
    for _, locale in ipairs(addon.searchLocales) do
        if languages[locale[1]] then scope[#scope + 1] = locale[1] end
    end
    local request = { activities = activities, isViewOpen = isViewOpen, onInterrupted = onInterrupted,
        scope = table.concat(scope, "/") }
    possibleInlineReply = nil
    ResetSearchResults("Searching…")
    pending, callingSearch = request, request
    local ok, result = pcall(C_LFGList.Search, category, 0, 0, languages, false, nil, ids)
    callingSearch = nil
    if request.blocked then
        pending = nil
        addon.status = background and PreviousResultsStatus() or "Group Finder refused the search."
        changed()
        return false
    end
    if request.failed then
        ProcessSearchCompletion(false, request, nil, true)
        return false
    end
    if pending == request and (not ok or read(result, "boolean") == false) then
        pending, addon.status = nil, "Group Finder refused the search."
        changed()
        return false
    end
    if manualRetry and foreignSearch == manualRetry then foreignSearch = nil end
    if request.received then ProcessSearchCompletion(true, request, request.received, true) end
    changed()
    if pending == request then
        C_Timer.After(searchTimeout, function()
            if pending ~= request then return end
            FlushSearchEvents()
            if pending ~= request then return end
            pending = nil
            BeginSearchDrain(1, request.isViewOpen ~= nil)
            if not request.discard and not request.keepStatus then
                WaitForSearch(nil, "No response. Click Search to try again.")
            end
            if not request.discard and request.onInterrupted then request.onInterrupted() end
            changed()
        end)
    end
    return true
end

if type(C_LFGList.Search) == "function" then
    hooksecurefunc(C_LFGList, "Search", function()
        if callingSearch then return end
        local keepGrace = settlingSearch and not settlingSearch.settledReply
            and not (deferredOwnedCompletions and deferredOwnedCompletions[settlingSearch])
        local outstanding = pending and 1 or 0
        if deferredOwnedCompletions then
            for request, count in pairs(deferredOwnedCompletions) do
                -- The pending request already reserves its first completion above.
                outstanding = outstanding + (request == pending and count - 1 or count)
            end
            deferredOwnedCompletions = nil
        end
        local opening = (pending and pending.isViewOpen ~= nil) or (foreignSearch and foreignSearch.opening)
            or (drainingSearch and drainingSearch.opening)
        if foreignSearch then outstanding = outstanding + foreignSearch.remainingCompletions end
        if drainingSearch then
            outstanding = outstanding + drainingSearch.remainingCompletions
            drainingSearch = nil
        end
        local token = { remainingCompletions = outstanding + 1, opening = opening }
        if possibleInlineReply and outstanding == 0 then possibleInlineReply.owner = token end
        possibleInlineReply = nil
        foreignSearch = token
        if pending or settlingSearch or next(activeQuery) then
            local interrupted = pending or settlingSearch
            local notify = interrupted and not interrupted.discard and interrupted.onInterrupted
            pending = nil
            -- A foreign call cannot shorten the opening grace period. Do not
            -- reserve an additional reply, as a second result is optional.
            if keepGrace then settlingSearch.discard = true else settlingSearch = nil end
            activeResults = {}
            ClearResultTargets()
            if not searchWait then WaitForSearch(nil, PreviousResultsStatus()) end
            if notify then notify() end
            C_Timer.After(0, changed)
        end
        C_Timer.After(searchTimeout, function()
            if foreignSearch ~= token then return end
            FlushSearchEvents()
            if foreignSearch ~= token then return end
            foreignSearch = nil
            BeginSearchDrain(token.remainingCompletions, token.opening)
        end)
    end)
end

local function rolesFrom(record)
    local roles = record and read(record.lfgRoles, "table")
    if not roles then return nil end
    local tank, healer, dps = read(roles.tank, "boolean"), read(roles.healer, "boolean"), read(roles.dps, "boolean")
    if tank == nil and healer == nil and dps == nil then return nil end
    return { tank = tank, healer = healer, dps = dps }
end

local function ListingSpecialization(member, class)
    local spec = member and read(member.specName, "string")
    if not spec then return end
    spec = spec:match("^%s*(.-)%s*$")
    if spec == "" then return end

    -- Forever may return the class name in specName when it has no talent branch.
    local className = read(member.className, "string")
    if not class and not className then return end
    local male = class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]
    local female = class and LOCALIZED_CLASS_NAMES_FEMALE and LOCALIZED_CLASS_NAMES_FEMALE[class]
    for _, name in pairs({className, class, male, female}) do
        if name and strcmputf8i(spec, name) == 0 then return end
    end
    return spec
end

local roleIndex = {}
for index, role in ipairs(addon.roles) do roleIndex[role.token] = index end

local function RosterMember(info, index)
    if not info then return end
    local name, class = read(info.name, "string"), read(info.classFilename, "string")
    local className = read(info.className, "string")
    local role = roleIndex[read(info.assignedRole, "string") or ""]
    if name or class or className or role then
        return { index = index, name = name, class = class, className = className, role = role,
            specName = ListingSpecialization(info, class), leader = read(info.isLeader, "boolean") }
    end
end

local function MayBeLeader(member, leader)
    return member.leader ~= false and (not member.name or not leader.name or member.name == leader.name)
        and (not member.class or not leader.class or member.class == leader.class)
end

local function GroupRoster(entry, counts, leader)
    local members, knownRoles = {}, {}
    local count, limit = entry.count, math.min(entry.count, 10)
    local details = leader and read(leader.isLeader, "boolean") == true and RosterMember(leader)
    local identified, missingLeader = nil, details
    for index = 1, limit do
        local member = RosterMember(read(C_LFGList.GetSearchResultPlayerInfo(entry.id, index), "table"), index)
        if member then
            members[#members + 1] = member
            if member.leader ~= false then missingLeader = false end
            if member.leader then
                if identified then
                    -- A leadership transfer can temporarily flag both players.
                    identified.leader, member.leader, counts, details = nil, nil, nil, nil
                else
                    identified = member
                end
            end
        end
    end
    if missingLeader and #members < limit then
        -- Every known row is a non-leader. There is room for the separate record.
        members[#members + 1] = details
    elseif identified and details then
        if not MayBeLeader(identified, details) or (identified.role and details.role and identified.role ~= details.role) then
            counts, details = nil, nil
        else
            identified.role = identified.role or details.role
            identified.class = identified.class or details.class
            identified.name = identified.name or details.name
            identified.className = identified.className or details.className
            identified.specName = identified.specName or details.specName
        end
    end
    local assigned, unplacedRole = 0, details and details.role
    for _, member in ipairs(members) do
        if member.role then
            if member.role == unplacedRole and MayBeLeader(member, details) then unplacedRole = nil end
            knownRoles[member.role] = (knownRoles[member.role] or 0) + 1
            assigned = assigned + 1
        end
    end

    -- Roster and totals can update in separate events. Conflicting totals
    -- cannot establish vacancies or fill in missing members' roles.
    local noRole = counts and read(counts.NOROLE, "number") or 0
    -- Reserve a slot for a known leader without guessing which anonymous row is theirs.
    local unassigned = count - assigned - noRole - (unplacedRole and 1 or 0)
    if noRole < 0 or noRole % 1 ~= 0 or unassigned < 0 then counts = nil end
    if counts then
        for index, role in ipairs(addon.roles) do
            local total = read(counts[role.token], "number")
            local known = (knownRoles[index] or 0) + (unplacedRole == index and 1 or 0)
            if total then
                unassigned = unassigned - (total - known)
                if total < known or unassigned < 0 or total % 1 ~= 0 then
                    counts = nil
                    break
                end
            end
        end
    end
    if #members < limit and counts then
        for index, role in ipairs(addon.roles) do
            local total = read(counts[role.token], "number") or 0
            local missing = math.min(limit - #members, total - (knownRoles[index] or 0))
            for _ = 1, missing do members[#members + 1] = { role = index } end
        end
    end
    for index = #members + 1, limit do members[index] = {} end
    table.sort(members, function(a, b)
        if a.role ~= b.role then return (a.role or 4) < (b.role or 4) end
        return (a.index or 11) < (b.index or 11)
    end)
    local filled, open, unknown, reported = {}, {}, {}, 0
    for index, role in ipairs(addon.roles) do
        local total = counts and read(counts[role.token], "number") or 0
        local remaining = counts and read(counts[role.token .. "_REMAINING"], "number")
        filled[role.key] = total > 0 or knownRoles[index] ~= nil or (assigned < count and unplacedRole == index)
        if remaining and remaining >= 0 and remaining % 1 == 0 then
            open[role.key] = remaining > 0
            reported = reported + remaining
        else
            unknown[role.key] = true
        end
    end
    entry.members, entry.filledRoles, entry.openRoles = members, filled, open
    return counts, unknown, reported
end

local standardPartySize = 5
local standardRoleLimits = { TANK = 1, HEALER = 1, DAMAGER = 3 }

local function PartyAssignments(size, raid)
    local totals, units = { TANK = 0, HEALER = 0, DAMAGER = 0 }, {}
    local reliable = true
    for i = 1, size do
        local unit = raid and "raid" .. i or i == 1 and "player" or "party" .. (i - 1)
        local token = read(UnitGroupRolesAssigned(unit), "string")
        units[i] = { unit = unit, token = token }
        if totals[token] then totals[token] = totals[token] + 1 end
        if not totals[token] or totals[token] > standardRoleLimits[token] then reliable = false end
    end
    return totals, units, reliable
end

function addon.PartyNeeds(grouped, activities)
    -- Distinguish a filter paused by unavailable data from an inapplicable one.
    if not grouped then return nil, grouped == nil end
    if not GetNumGroupMembers or not IsInRaid or not UnitGroupRolesAssigned then return end
    local raid = read(IsInRaid(LE_PARTY_CATEGORY_HOME), "boolean")
    if raid ~= false then return nil, raid == nil end
    local missingCapacity = false
    for _, activity in ipairs(activities) do
        if not activity.capacity or activity.capacity == 0 then missingCapacity = true
        elseif activity.capacity ~= standardPartySize then return end
    end
    local size = ReadPositiveInteger(GetNumGroupMembers(LE_PARTY_CATEGORY_HOME))
    if size and size > standardPartySize then return end
    if missingCapacity or not size then return nil, true end
    local assigned, _, reliable = PartyAssignments(size, false)
    if not reliable then return { size = size }, true end
    local slots, missing = {}, {}
    for index, role in ipairs(addon.roles) do
        for i = 1, standardRoleLimits[role.token] do
            local vacant = i > assigned[role.token]
            slots[#slots + 1] = { role = index, vacant = vacant }
            if vacant then missing[role.key] = true end
        end
    end
    return { size = size, slots = slots, missing = missing }
end

local function StandardRoster(members, count, activity, counts)
    if not counts or not activity or activity.capacity ~= standardPartySize or count > standardPartySize then return end
    if (read(counts.NOROLE, "number") or 0) ~= 0 then return end
    local buckets = { {}, {}, {} }
    for _, member in ipairs(members) do
        local bucket = buckets[member.role]
        if bucket then
            bucket[#bucket + 1] = member
        elseif addon.knownClasses[member.class] then
            -- Keep the known class in the unslotted roster if its role is unknown.
            return
        end
    end

    -- Publish a role placeholder only when the native vacancy count and the
    -- occupied totals agree on all five standard dungeon slots.
    local slots, occupied = {}, 0
    for index, role in ipairs(addon.roles) do
        local limit = standardRoleLimits[role.token]
        local bucket = buckets[index]
        local total = read(counts[role.token], "number")
        local remaining = read(counts[role.token .. "_REMAINING"], "number")
        if not total or total < #bucket or total > limit or total % 1 ~= 0 or remaining ~= limit - total then return end
        occupied = occupied + total
        for i = 1, total do slots[#slots + 1] = bucket[i] or { role = index } end
        for _ = 1, remaining do slots[#slots + 1] = { role = index, vacant = true } end
    end
    if occupied == count then return slots end
end

local function GroupHasSpace(count, activities)
    for _, activity in ipairs(activities) do
        local capacity = activity.capacity
        if not capacity or capacity <= 0 or count < capacity then return true end
    end
    return #activities == 0
end

local function GroupClassSummary(members, counts, memberCount, leaderClass)
    local classes, observed, knownMembers = {}, {}, 0
    local leaderAccountedFor = not addon.knownClasses[leaderClass]
    for _, member in ipairs(members) do
        local class = member.class
        if addon.knownClasses[class] then
            if member.leader and addon.knownClasses[leaderClass] and class ~= leaderClass then return classes, false end
            if class == leaderClass and member.leader ~= false then leaderAccountedFor = true end
            classes[class] = true
            observed[class] = (observed[class] or 0) + 1
            knownMembers = knownMembers + 1
        end
    end
    if knownMembers == memberCount then return classes, leaderAccountedFor end
    if not counts then return classes, false end
    -- Count the leader separately only if none of the visible members can be them.
    if not leaderAccountedFor then observed[leaderClass] = (observed[leaderClass] or 0) + 1 end

    local countedMembers, consistent = 0, true
    for class in pairs(addon.knownClasses) do
        local raw = counts[class]
        local count = read(raw, "number")
        if count == nil then
            if not isReadable(raw) or raw ~= nil then consistent = false end
            count = 0
        elseif count < 0 or count > memberCount or count % 1 ~= 0 then
            consistent = false
            count = 0
        end
        -- Aggregate data only fills gaps in a partial roster if it includes
        -- each visible member's class.
        if count < (observed[class] or 0) then consistent = false end
        if count > 0 then classes[class] = true end
        countedMembers = countedMembers + count
    end
    return classes, consistent and countedMembers == memberCount
end

local function ResultSnapshot(receivedAt)
    local _, raw = C_LFGList.GetFilteredSearchResults()
    local results = read(raw, "table")
    local ids, seen = {}, {}
    local complete = results ~= nil
    for _, value in ipairs(results or {}) do
        local id = read(value, "number")
        if not id then
            complete = false
        elseif not seen[id] then
            ids[#ids + 1], seen[id] = id, true
        end
    end
    return { ids = ids, seen = seen, complete = complete, receivedAt = receivedAt }
end

local function CollectResults(query, snapshot)
    local players, groups = {}, {}
    local unavailable = not snapshot.complete
    snapshot.missingDetails = false
    local foundMatchingActivity, foundOtherActivity = false, false
    for _, id in ipairs(snapshot.ids) do
        local rawResult = C_LFGList.GetSearchResultInfo(id)
        local result = read(rawResult, "table")
        -- A removed ID can return nil. Omit it from the view without treating
        -- a temporary gap as proof that a known listing left and came back.
        if not result then snapshot.missingDetails = true end
        local delisted = result and read(result.isDelisted, "boolean")
        local count = result and ReadPositiveInteger(result.numMembers)
        if not isReadable(rawResult) or (result and delisted ~= true and not count) then unavailable = true end
        if count and delisted ~= true then
            local rawMember
            if count == 1 then
                rawMember = C_LFGList.GetSearchResultPlayerInfo(id, 1)
            else
                rawMember = C_LFGList.GetSearchResultLeaderInfo(id)
            end
            local member = read(rawMember, "table")
            local area = member and read(member.areaName, "string")
            local activities = read(result.activityIDs, "table")
            local rank, matches, activitiesComplete = addon.Proximity(activities, area, query)
            if not activitiesComplete then unavailable = true end
            if activities then
                if matches then
                    foundMatchingActivity = true
                elseif activitiesComplete and read(activities[1], "number") then
                    foundOtherActivity = true
                end
            end
            if matches then
                local leader = read(result.leaderName, "string")
                if not addon.HasVisibleText(leader) then leader = nil end
                local name = leader or (member and read(member.name, "string"))
                if not leader and not addon.HasVisibleText(name) then name = nil end
                local own = read(result.hasSelf, "boolean")
                -- Either readable alias can preserve display history. Actions and
                -- new-match comparisons still require a fully usable identity.
                local external = own == false and delisted == false
                local listingLeader = external and leader or nil
                local listedDungeons, seen = {}, {}
                for _, activityID in ipairs(activities or {}) do
                    local key = read(activityID, "number")
                    local activity = key and query[key]
                    if activity and not seen[key] then
                        listedDungeons[#listedDungeons + 1] = activity
                        seen[key] = true
                    end
                end
                table.sort(listedDungeons, function(a, b)
                    local aRank = area and a.zones[area] or math.huge
                    local bRank = area and b.zones[area] or math.huge
                    if aRank ~= bRank then return aRank < bRank end
                    return a.order < b.order
                end)
                local comment = read(result.comment, "string")
                local class = member and read(member.classFilename, "string")
                local entry = { id = id, name = name or (count == 1 and "Unnamed player" or "Unnamed group"), nameMissing = not name,
                    listingLeader = listingLeader,
                    target = activities and not selectionUncertain and isReadable(result.partyGUID) and listingLeader or nil,
                    partyGUID = external and read(result.partyGUID, "string") or nil, count = count, own = own,
                    class = class, specName = ListingSpecialization(member, class),
                    area = area, activity = listedDungeons[1], listedDungeons = listedDungeons,
                    comment = addon.HasVisibleText(comment) and comment or nil }
                if count == 1 then
                    entry.level = member and read(member.level, "number")
                    entry.roles = rolesFrom(member)
                    entry.rank = rank
                else
                    local counts = C_LFGList.GetSearchResultMemberCounts and read(C_LFGList.GetSearchResultMemberCounts(id), "table")
                    entry.newPlayerFriendly = read(result.newPlayerFriendly, "boolean")
                    local consistent, unknown, reported = GroupRoster(entry, counts, member)
                    entry.memberClasses, entry.hasCompleteClasses = GroupClassSummary(entry.members, counts, count, class)
                    entry.rosterSlots = StandardRoster(entry.members, count, entry.activity, consistent)
                    if not GroupHasSpace(count, listedDungeons) then
                        entry.openRoles = {}
                    elseif entry.activity and entry.activity.capacity and count + reported > entry.activity.capacity then
                        -- A larger secondary dungeon cannot establish a vacancy
                        -- for the dungeon shown on this card.
                        entry.openRoles = {}
                        entry.unknownRoles = { tank = true, healer = true, dps = true }
                    elseif next(unknown) and GroupHasSpace(count + reported, listedDungeons) then
                        entry.unknownRoles = unknown
                    end
                    local playstyle = read(result.generalPlaystyle, "number")
                    entry.playstyleID = playstyle
                    if playstyle and GetGeneralPlaystyleString then
                        entry.playstyle = read(GetGeneralPlaystyleString(playstyle), "string")
                    end
                end
                local list = count == 1 and players or groups
                list[#list + 1] = entry
            end
        end
    end
    return players, groups, unavailable, foundOtherActivity and not foundMatchingActivity
end

local function StoreResults(players, groups, unavailable)
    addon.players, addon.groups = players, groups
    addon.searchResultState = unavailable and "unavailable" or "complete"
end

-- Compare only complete searches. A repaint, member update or change to a
-- local filter must never start another alert.
local previousScope, previousKeys, freshKeys
local function TrackListings(compare)
    local scope = activeResults.comparisonScope
    if not scope or activeResults.missingDetails or selectionUncertain or addon.searchResultState ~= "complete" then return end
    local current, additions = {}, nil
    for _, list in ipairs({addon.players, addon.groups}) do
        for _, entry in ipairs(list) do
            if not entry.target or not addon.RememberListing(current, entry, true) then
                -- Own listings are never comparable. A temporarily unreadable
                -- identity must not drop a known row from the comparison set.
                if not entry.own then return end
            elseif compare and previousScope == scope and not addon.LookupListing(previousKeys, entry) then
                additions = additions or {}
                addon.RememberListing(additions, entry, true)
            end
        end
    end
    activeResults.comparisonScope = nil
    freshKeys = additions
    previousScope, previousKeys = scope, current
end

function addon.IsNewListing(entry)
    local received = addon.SearchReceivedAt()
    return received and freshKeys and entry.target and GetTime() - received < 15 and addon.LookupListing(freshKeys, entry) == true
end

local function ShowResults(request, players, groups, unavailable)
    StoreResults(players, groups, unavailable)
    searchReceivedAt = request.receivedAt
    if not request.keepStatus then addon.status = selectionUncertain and catalogLoadingStatus or nil end
    freshKeys = nil
    if not request.keepStatus then activeResults.comparisonScope = request.scope end
    TrackListings(true)
    changed()
    if freshKeys and addon.db.matchSound and addon.NotifyNewMatch then
        if replayingEvents then replayingEvents.notify = addon.NotifyNewMatch else addon.NotifyNewMatch() end
    end
end

local function RebuildOwnedResults()
    StoreResults(CollectResults(activeQuery, activeResults))
    -- If the original response was incomplete, record its first complete
    -- recovery silently. Later repaints must leave existing highlights alone.
    TrackListings(false)
end

local function PruneReportedResults(filtered)
    if not activeResults.ids or settlingSearch then return end
    filtered = filtered or ResultSnapshot()
    if not filtered.complete then return end
    -- A native report can hide a row without removing its detail record.
    -- Only remove IDs from the snapshot this addon already owns.
    local ids, seen = {}, {}
    for _, id in ipairs(activeResults.ids) do
        if filtered.seen[id] then
            ids[#ids + 1], seen[id] = id, true
        end
    end
    if #ids == #activeResults.ids then return end
    activeResults = { ids = ids, seen = seen, complete = activeResults.complete,
        comparisonScope = activeResults.comparisonScope }
    RebuildOwnedResults()
    changed()
end

local function SameResultIDs(left, right)
    if not left or not left.complete or not right.complete or #left.ids ~= #right.ids then return false end
    for _, id in ipairs(left.ids) do
        if not right.seen[id] then return false end
    end
    return true
end

local function SettleOpeningSearch(request)
    -- A second reply can arrive even if the player changed languages or
    -- closed the view before the first empty event was processed.
    settlingSearch = request
    if not request.discard and not request.keepStatus and request.isViewOpen() then
        addon.status = "Checking for listings…"
    end
    changed()
    C_Timer.After(1, function()
        if settlingSearch ~= request then return end
        FlushSearchEvents()
        if settlingSearch ~= request then return end
        settlingSearch = nil
        if request.discard then FinishSearchWait(); return end
        local updated = ResultSnapshot()
        local updatedPlayers, updatedGroups, unavailable, unrelatedActivities = CollectResults(request.activities, updated)
        if unrelatedActivities then
            updated = activeResults
            updatedPlayers, updatedGroups, unavailable = CollectResults(request.activities, updated)
        elseif SameResultIDs(request.settledReply, updated) then
            request.receivedAt = request.settledReply.receivedAt
        end
        activeResults = updated
        ShowResults(request, updatedPlayers, updatedGroups, unavailable)
    end)
end

local function FinishSearch(request, snapshot)
    local players, groups, unavailable, otherActivities = CollectResults(request.activities, snapshot)
    -- Received supplies no request ID. A response known to cover only other
    -- activities cannot complete this request, even if it arrived after a timeout.
    if otherActivities then return end
    pending = nil
    request.receivedAt = snapshot.receivedAt
    activeQuery, activeResults = request.activities, snapshot
    if request.isViewOpen and not unavailable and #players == 0 and #groups == 0 then
        SettleOpeningSearch(request)
    else
        ShowResults(request, players, groups, unavailable)
    end
end

local function EmptyOpeningReply(snapshot)
    if not snapshot or not snapshot.complete then return false end
    for _, id in ipairs(snapshot.ids) do
        local raw = C_LFGList.GetSearchResultInfo(id)
        if not isReadable(raw) then return false end
        local info = read(raw, "table")
        if info and read(info.isDelisted, "boolean") ~= true then return false end
    end
    return true
end

ProcessSearchCompletion = function(received, request, snapshot, inline)
    local owner = foreignSearch or drainingSearch
    if not inline and ConsumeUnownedSearchCompletion() then
        -- The secure hook may have taken ownership between the event and
        -- this replay. Keep the optional reply window just once.
        if owner.opening and EmptyOpeningReply(snapshot) then
            owner.opening = nil
            SettleOpeningSearch({ discard = true })
        end
        return
    end
    if received and request and settlingSearch == request then
        request.settledReply = snapshot
        return
    end
    if not request or pending ~= request then return end
    if received and not request.discard then
        FinishSearch(request, snapshot)
        return
    end
    pending = nil
    if request.isViewOpen and EmptyOpeningReply(snapshot) then
        SettleOpeningSearch(request)
        return
    end
    if not received and not request.discard then
        if not request.keepStatus then addon.status = "Search failed. Try again." end
        if not inline and request.onInterrupted then request.onInterrupted() end
    end
    changed()
    FinishSearchWait()
end

local function DeferSearchEvent(callback)
    if searchEvents then
        searchEvents[#searchEvents + 1] = callback
        return
    end
    -- A native call can emit events before its secure post-hook identifies the owner.
    local events = { callback }
    searchEvents = events
    C_Timer.After(0, function()
        if searchEvents == events then FlushSearchEvents() end
    end)
end

local deferredCompletions = 0
local function ObserveSearchCompletion(received)
    if callingSearch then
        -- Wait for the direct API call's final outcome before treating inline rows as a success.
        if received then callingSearch.received = ResultSnapshot(GetTime()) else callingSearch.failed = true end
        return
    end
    local request = pending or (not foreignSearch and settlingSearch or nil)
    local owner = foreignSearch or drainingSearch
    local snapshot = received and (request or (owner and owner.opening)) and ResultSnapshot(GetTime())
    local deferred
    if request then
        -- The native post-hook can run before a deferred completion is replayed.
        deferred = deferredOwnedCompletions or {}
        deferred[request] = (deferred[request] or 0) + 1
        deferredOwnedCompletions = deferred
    else
        -- Surplus completions predate any new search started before replay.
        if received and not owner then
            -- A synchronous native reply precedes the secure post-hook. Only
            -- pair an isolated event with a single call in this frame. Never
            -- use these rows or release an automatic search on this evidence.
            if not searchEvents then
                local reply = {}
                possibleInlineReply = reply
                DeferSearchEvent(function()
                    if possibleInlineReply == reply then possibleInlineReply = nil end
                    if reply.owner and reply.owner == foreignSearch then
                        reply.owner.manualRetry = true
                        FinishSearchWait()
                    end
                end)
            else
                possibleInlineReply = nil
            end
            return
        end
        -- Without an owner, keep one possible synchronous refusal for the
        -- native post-hook. Never spend extra failures on later searches.
        if deferredCompletions >= (owner and owner.remainingCompletions or 1) then return end
    end
    deferredCompletions = deferredCompletions + 1
    DeferSearchEvent(function()
        deferredCompletions = deferredCompletions - 1
        if deferred then
            local remaining = deferred[request] - 1
            deferred[request] = remaining > 0 and remaining or nil
        end
        ProcessSearchCompletion(received, request, snapshot)
    end)
end

local treeRoles = { WARRIOR = {"dps", "dps", "tank"}, PALADIN = {"healer", "tank", "dps"},
    PRIEST = {"healer", "healer", "dps"}, SHAMAN = {"dps", "dps", "healer"}, DRUID = {"dps", "dps", "healer"} }

local function TalentTreeRole(class)
    local slot = ReadPositiveInteger(C_SpecializationInfo.GetActiveSpecGroup())
    local config = slot and read(C_SpecializationInfo.GetCombatConfigIDForSpecGroup(slot), "number")
    local info = config and read(C_Traits.GetConfigInfo(config), "table")
    local trees = info and read(info.treeIDs, "table")
    local tree = trees and read(trees[1], "number")
    local source = tree and read(C_Traits.GetGroupDisplayInfoByTreeID(tree), "table")
    if not source or #source == 0 then return end

    -- Sort a private copy. WoW can omit branches with zero spent points.
    local groups, ids, spent = {}, {}, {}
    for i, raw in ipairs(source) do
        local group = read(raw, "table")
        local id = group and read(group.groupID, "number")
        local order = group and read(group.orderIndex, "number")
        if not id or not order then return end
        groups[i] = { id = id, order = order, name = read(group.displayName, "string") }
    end
    table.sort(groups, function(a, b) return a.order < b.order end)
    for i, group in ipairs(groups) do ids[i] = group.id end
    local totals = read(C_Traits.GetGroupCurrencyInfo(config, ids), "table")
    if not totals then return end
    for _, raw in ipairs(totals) do
        local group = read(raw, "table")
        local id = group and read(group.traitNodeGroupID, "number")
        local currencies = group and read(group.currencyInfos, "table")
        if not id or not currencies or spent[id] ~= nil then return end
        local points = 0
        if #currencies > 0 then
            local currency = read(currencies[1], "table")
            points = currency and ReadCount(currency.spent)
            if not points then return end
        end
        spent[id] = points
    end
    local winner, best, talent = 0, 0, nil
    for index, group in ipairs(groups) do
        local points = spent[group.id] or 0
        if points > best then
            winner, best, talent = index, points, group.name
        end
    end
    local roles = treeRoles[class]
    return (roles and roles[winner]) or "dps", talent
end

function addon.PreferredRole()
    local _, classToken = UnitClass("player")
    -- The active config can disappear between reads. Never persist this fallback.
    local class = read(classToken, "string")
    local ok, role, talent = pcall(TalentTreeRole, class)
    if ok and role then return role, talent end
    return "dps", nil, not class or treeRoles[class] ~= nil
end

function addon.ListingRoles()
    local saved = type(addon.db.listingRoles) == "table" and addon.db.listingRoles
    local preferred, _, uncertain
    if not saved then preferred, _, uncertain = addon.PreferredRole() end
    local roles = {}
    for _, role in ipairs(addon.roles) do
        local key = role.key
        roles[key] = (saved and saved[key] == true) or key == preferred
    end
    return roles, uncertain
end

function addon.NativeListingRoles()
    if not C_LFGListRoles or type(C_LFGListRoles.GetRoles) ~= "function" then return end
    local ok, value = pcall(C_LFGListRoles.GetRoles)
    local raw = ok and read(value, "table")
    if not raw then return end
    local roles = {}
    for _, role in ipairs(addon.roles) do
        local enabled = read(raw[role.key], "boolean")
        if enabled == nil then return end
        roles[role.key] = enabled
    end
    return roles
end

-- A solo listing can have different roles than the saved preferences.
function addon.EffectiveListingRoles(grouped, active)
    if grouped == true or active == false then
        local roles, uncertain = addon.ListingRoles()
        -- A missing talent read is not a request to list as damage.
        if uncertain then roles.dps = false end
        return roles, uncertain
    end
    if grouped == false and active == true then return addon.NativeListingRoles() end
end

function addon.HasAnyRole(roles)
    return roles ~= nil and (roles.tank == true or roles.healer == true or roles.dps == true)
end

function addon.SetListingRole(key, checked, displayed)
    -- Talents can be unavailable between painting the buttons and the first manual edit.
    local roles = displayed or addon.EffectiveListingRoles(false, false)
    if roles[key] == nil then return end
    local updated = { tank = roles.tank, healer = roles.healer, dps = roles.dps }
    updated[key] = checked
    addon.db.listingRoles = updated
    changed()
end

function addon.ListingState()
    local grouped = read(IsInGroup(LE_PARTY_CATEGORY_HOME), "boolean")
    return grouped, read(C_LFGList.HasActiveEntryInfo(), "boolean"), listingPending
end

-- Match the stock voice menu without losing a saved preference when
-- Discord is temporarily unavailable on this client.
function addon.ListingVoice()
    local query = C_Discord and C_Discord.IsVoiceEnabled
    local available = false
    if type(query) == "function" then
        local ok, enabled = pcall(query)
        available = ok and read(enabled, "boolean") == true
    end
    local voice = addon.db.listingVoice
    if voice == "Discord" and not available then voice = "None" end
    return voice, available
end

function addon.ListingData(activities)
    local ids = {}
    for _, entry in ipairs(activities) do ids[#ids + 1] = entry.id end
    local playstyles = Enum.LFGEntryGeneralPlaystyle
    local voices = Enum.LFGEntryVoiceMode
    return { activityIDs = ids, generalPlaystyle = playstyles[addon.db.listingPlaystyle] or playstyles.FunRelaxed,
        voiceMode = voices[addon.ListingVoice()] or voices.None,
        newPlayerFriendly = addon.db.listingNewPlayerFriendly == true }
end

local function SetNativeListingRoles(roles)
    if not C_LFGListRoles or type(C_LFGListRoles.SetRoles) ~= "function" then return false end
    local ok, success = pcall(C_LFGListRoles.SetRoles, roles, false)
    return ok and read(success, "boolean") == true
end

local function NativeListingEdit()
    local view = LFGListingFrame and LFGListingFrame.ActivityView
    local owner = view and view.Comment
    return owner and owner.EditBox, owner
end

function addon.ObserveNativeListingComment(edit, fromUser, value)
    local current, owner = NativeListingEdit()
    if current ~= edit then return end
    if not fromUser then
        local entry = read(C_LFGList.GetActiveEntryInfo(), "table")
        value = entry and read(entry.comment, "string")
        if value == nil or addon.NativeListingComment() ~= value then return end
    end
    observedComment = { edit = edit, owner = owner, revision = addon.nativeEditRevisions[edit],
        fromUser = fromUser, text = value }
end

function addon.NativeListingComment()
    local edit = NativeListingEdit()
    if not edit then return end
    local ok, value = pcall(edit.GetText, edit)
    if ok and isReadable(value) and type(value) == "string" then return value end
end

function addon.SaveListingComment(value)
    addon.db.listingComment = addon.HasVisibleText(value) and value or nil
    changed()
end

local function HomePartySize(grouped)
    if not GetNumGroupMembers then return end
    local count = ReadCount(GetNumGroupMembers(LE_PARTY_CATEGORY_HOME))
    if count and (count > 0) == grouped then return count end
end

function addon.CanManageListing(grouped)
    return grouped == false or (grouped == true and
        read(UnitIsGroupLeader("player", LE_PARTY_CATEGORY_HOME), "boolean") == true)
end

function addon.CanCreateListing(activities, catalogComplete, ownPending)
    if InCombatLockdown() then return nil, "Finish combat before listing." end
    local grouped, active, waiting = addon.ListingState()
    if (waiting and waiting ~= ownPending) or active ~= false then
        return nil, "A listing is already active or being created."
    end
    if not addon.CanManageListing(grouped) then
        return nil, "Only the party leader can list the group."
    end
    if not catalogComplete then return nil, "Wait for the dungeon list to load before listing." end
    if #activities == 0 then return nil, "Choose a dungeon first." end
    local max = Constants and Constants.LFGConstsExposed and Constants.LFGConstsExposed.GROUP_FINDER_MAX_ACTIVITY_CAPACITY
    if max and #activities > max then return nil, "Too many dungeons selected." end
    local count = HomePartySize(grouped)
    if not count then return nil, "Could not verify an open slot in your party." end
    if grouped then
        for _, activity in ipairs(activities) do
            local capacity = activity.capacity
            if not capacity then return nil, "Wait for the dungeon list to load before listing." end
            if capacity > 0 and count >= capacity then
                return nil, "Your party is full for %s.", activity.name
            end
        end
    end
    return true
end

function addon.ListingRolesMatch(left, right)
    return left and right and left.tank == right.tank and left.healer == right.healer and left.dps == right.dps
end

function addon.ApplyListingRoleDraft(roles, requirePrior)
    deferredQuickRoleRestore = nil
    local selected = { tank = roles.tank == true, healer = roles.healer == true, dps = roles.dps == true }
    if not addon.HasAnyRole(selected) then return false end
    local prior = addon.NativeListingRoles()
    if requirePrior and not prior then return false end
    if not SetNativeListingRoles(selected) then return false end
    local current = addon.NativeListingRoles()
    if current and not addon.ListingRolesMatch(current, selected) then return false end
    if prior and not addon.ListingRolesMatch(prior, selected) then
        return true, { prior = prior, applied = selected, revision = listingRoleRevision }
    end
    return true
end

function addon.HasUnreadableListingRoleDraft(change)
    return change ~= nil and listingRoleRevision == change.revision and addon.NativeListingRoles() == nil
end

function addon.RestoreListingRoleDraft(change)
    if not change or listingRoleRevision ~= change.revision then return end
    local grouped, active = addon.ListingState()
    if grouped ~= false or active ~= false then return end
    local current = addon.NativeListingRoles()
    if not current then return nil, true end
    if not addon.ListingRolesMatch(current, change.applied) then return end
    local restored = SetNativeListingRoles(change.prior)
    if listingRoleRevision ~= change.revision then return restored or nil end
    local after = addon.NativeListingRoles()
    if after and not addon.ListingRolesMatch(after, change.applied) then return restored or nil end
    -- A positive result is inconclusive while the same owned choices are still present.
    return restored and after == nil
end

function addon.CancelQuickRoleRestore()
    deferredQuickRoleRestore = nil
end

local function FinishQuickRoleRestore(change)
    if not change or deferredQuickRoleRestore ~= change then return end
    deferredQuickRoleRestore = nil
    if not listingPending and not InCombatLockdown() then addon.RestoreListingRoleDraft(change) end
end

local function RestoreQuickListingRoles(change)
    if not change or listingPending or InCombatLockdown() then return end
    local refusal = addon.nativeRestoreRefusal
    local restored, unreadable = addon.RestoreListingRoleDraft(change)
    if refusal ~= addon.nativeRestoreRefusal or (restored ~= false and not unreadable) then return end
    -- Retry once if WoW could not read or restore roles still owned by this attempt.
    deferredQuickRoleRestore = change
    C_Timer.After(0, function() FinishQuickRoleRestore(change) end)
end

local function ScheduleListingTimeout(request)
    C_Timer.After(5, function()
        if listingPending ~= request then return end
        listingPending = nil
        if request.active then uncertainCreate = true end
        changed()
    end)
end

local listingRefusedMessage = "WoW declined the listing. Check the selected dungeons and roles."

function addon.ListingFailureRevision()
    return listingFailureRevision
end

function addon.ObserveNativeListingPost(previousFailureRevision, kind, onRefused)
    deferredQuickRoleRestore = nil
    kind = kind or "create"
    if kind == "create" and previousFailureRevision and previousFailureRevision ~= listingFailureRevision then
        return false, listingRefusedMessage
    end
    local _, active, waiting = addon.ListingState()
    local desiredActive = kind == "create"
    if active == desiredActive or waiting then return true end
    -- The stock Post handler just ran. Share its wait with direct addon listing
    -- actions so another click cannot clear the text before the outcome.
    local request = { kind = kind, active = desiredActive, onRefused = onRefused }
    listingPending = request
    ScheduleListingTimeout(request)
    changed()
    return true
end

local function RequestListingChange(kind, action, roleChange, ...)
    deferredQuickRoleRestore = nil
    local request = { kind = kind, active = kind == "create", dispatching = true }
    listingPending = request
    local ok, success = pcall(action, ...)
    request.dispatching = false
    local accepted = ok and read(success, "boolean")
    if request.failed or not ok or accepted == false or (request.active and accepted ~= true) then
        if listingPending == request then listingPending = nil end
        if request.failed or (ok and accepted == false) then
            RestoreQuickListingRoles(roleChange)
        elseif request.active then
            uncertainCreate = true
        end
        changed()
        return false
    end
    if listingPending == request then ScheduleListingTimeout(request) end
    changed()
    return true
end

function addon.RemoveListing()
    local grouped, active, waiting = addon.ListingState()
    if waiting or active ~= true then return false, "No active listing is ready to remove." end
    if InCombatLockdown() then return false, "Finish combat before unlisting." end
    if not addon.CanManageListing(grouped) then return false, "Only the party leader can unlist the group." end
    if not HomePartySize(grouped) then return false, "Listing selections changed." end
    if not RequestListingChange("remove", C_LFGList.RemoveListing, nil) then
        return false, "WoW could not remove the listing. Try again."
    end
    return true
end

if type(C_LFGList.RemoveListing) == "function" then
    hooksecurefunc(C_LFGList, "RemoveListing", function()
        -- The queue-status menu calls the API without using the native Post or Back buttons.
        if not listingPending and read(C_LFGList.HasActiveEntryInfo(), "boolean") == true then
            addon.ObserveNativeListingPost(nil, "remove")
        end
    end)
end

local function SameListingOptions(a, b)
    return a.generalPlaystyle == b.generalPlaystyle and a.voiceMode == b.voiceMode
        and a.newPlayerFriendly == b.newPlayerFriendly
end

local function NeedsDraftReview(listing, edit, draft)
    if not listing or draft == "" then return false end
    if draft == nil then return true end
    -- Stock may recompute dirty on reopening, or retain posted text after Unlist.
    local observed = observedComment
    if observed and observed.edit == edit then
        if observed.owner ~= listing.ActivityView.Comment or observed.revision ~= addon.nativeEditRevisions[edit] then
            return true
        end
        if observed.text == nil or draft == observed.text then return observed.fromUser end
    end
    return not isReadable(listing.dirty) or listing.dirty or not listing.IsAnyActivitySelected
        or read(listing:IsAnyActivitySelected(), "boolean") ~= false
end

function addon.CreateListing(intent)
    if preparingListing then return false, "A listing is already active or being created." end
    local activities, _, catalogComplete = addon.SelectedActivities()
    local allowed, reason, detail = addon.CanCreateListing(activities, catalogComplete)
    if not allowed then return false, detail and L(reason, detail) or reason end
    local create = C_LFGList.CreateListing
    local clear = C_LFGList.ClearCreationTextFields
    if type(create) ~= "function" or type(clear) ~= "function" then
        return false, "WoW's listing controls are unavailable."
    end
    local listing = LFGListingFrame
    local edit, owner = NativeListingEdit()
    local revision = addon.nativeEditRevisions[edit]
    local draft = addon.NativeListingComment()
    local reviewDraft = "Review the open Blizzard listing draft before listing."
    if NeedsDraftReview(listing, edit, draft) then return false, reviewDraft end
    local data = addon.ListingData(activities)
    local grouped = addon.ListingState()
    local selection = addon.ActivitySetKey(activities, grouped)
    local roles = not grouped and addon.EffectiveListingRoles(grouped, false)
    local changedSelection = "Listing selections changed."
    if intent and (selection ~= intent.selection or not SameListingOptions(data, intent.options)
        or (not grouped and not addon.ListingRolesMatch(roles, intent.roles))) then return false, changedSelection end
    if not grouped and not addon.HasAnyRole(roles) then return false, "Choose at least one listing role." end
    local partyRevision = addon.partyRevision
    -- Both native writes may synchronously run callbacks that change the draft,
    -- the selected dungeons or who is allowed to list the party.
    local function conflict(expected)
        local current, currentOwner = NativeListingEdit()
        if listing ~= LFGListingFrame or current ~= edit or currentOwner ~= owner
            or (expected ~= "" and revision ~= addon.nativeEditRevisions[edit])
            or addon.NativeListingComment() ~= expected or NeedsDraftReview(listing, edit, expected) then return reviewDraft end
        if grouped ~= addon.ListingState() or partyRevision ~= addon.partyRevision then return changedSelection end
        if roles then
            local native = addon.NativeListingRoles()
            if (native and not addon.ListingRolesMatch(native, roles))
                or not addon.ListingRolesMatch(roles, addon.EffectiveListingRoles(grouped, false)) then return changedSelection end
        end
        local current, _, complete = addon.SelectedActivities()
        local ready, message, value = addon.CanCreateListing(current, complete)
        if not ready then return value and L(message, value) or message end
        if addon.ActivitySetKey(current, grouped) ~= selection or not SameListingOptions(data, addon.ListingData(current)) then
            return changedSelection
        end
    end
    local roleChange
    if roles then
        local applied
        preparingListing = {}
        applied, roleChange = addon.ApplyListingRoleDraft(roles)
        local refused = preparingListing.blocked
        preparingListing = nil
        if not applied then
            return false, "Choose at least one role the game accepts."
        end
        local issue = refused and listingRefusedMessage or conflict(draft)
        if issue then
            RestoreQuickListingRoles(roleChange)
            return false, issue
        end
    end
    preparingListing = {}
    local cleared, result = pcall(clear)
    local refused = preparingListing.blocked
    preparingListing = nil
    local clearFailed = refused or not cleared or read(result, "boolean") == false
    local issue = clearFailed and "WoW could not clear the listing text. Open the comment form to review it."
        or conflict(edit and "" or nil)
    if issue then
        RestoreQuickListingRoles(roleChange)
        return false, issue
    end
    if not RequestListingChange("create", create, roleChange, data) then
        return false, listingRefusedMessage
    end
    return true
end

local function defaultRoster(capacity, count)
    local raid = read(IsInRaid(LE_PARTY_CATEGORY_HOME), "boolean")
    if not count or raid == nil then return "", "" end
    local size, roster = math.max(count, 1), {}
    local _, talent = addon.PreferredRole()
    local roles = { TANK = L("Tank"), HEALER = L("Healer"), DAMAGER = L("Damage") }
    if addon.InterfaceLanguage() == "enUS" then roles = { TANK = "tank", HEALER = "healer", DAMAGER = "DPS" } end
    local assigned, units = { TANK = 0, HEALER = 0, DAMAGER = 0 }, { { unit = "player" } }
    if count > 0 then assigned, units = PartyAssignments(math.min(size, 4), raid) end
    for _, member in ipairs(units) do
        local unit = member.unit
        local class = read(UnitClass(unit), "string")
        local role = member.token
        if count == 0 and unit == "player" then
            local active = read(C_LFGList.HasActiveEntryInfo(), "boolean")
            local chosen = addon.EffectiveListingRoles(false, active)
            if chosen then
                for _, candidate in ipairs(addon.roles) do
                    if read(chosen[candidate.key], "boolean") == true then
                        if role then role = nil; break end
                        role = candidate.token
                    end
                end
            end
            if role then assigned[role] = 1 end
        end
        if class then
            local tag = unit == "player" and talent
            if tag then class = tag .. " " .. class end
            if not tag and roles[role] then class = class .. " (" .. roles[role] .. ")" end
            roster[#roster + 1] = class
        end
    end
    if #roster > 0 and #roster < size then roster[#roster + 1] = L("+%d more", size - #roster) end
    local missing = capacity and capacity - size or 0
    local needed = ""
    if missing > 0 then
        if capacity == standardPartySize and assigned.TANK + assigned.HEALER + assigned.DAMAGER == size
            and assigned.TANK <= standardRoleLimits.TANK and assigned.HEALER <= standardRoleLimits.HEALER
            and assigned.DAMAGER <= standardRoleLimits.DAMAGER then
            local wanted = {}
            if assigned.TANK < standardRoleLimits.TANK then wanted[#wanted + 1] = L("a tank") end
            if assigned.HEALER < standardRoleLimits.HEALER then wanted[#wanted + 1] = L("a healer") end
            local damageNeeded = standardRoleLimits.DAMAGER - assigned.DAMAGER
            if damageNeeded > 0 then wanted[#wanted + 1] = L("%d DPS", damageNeeded) end
            needed = L("Need %s.", table.concat(wanted, ", "))
        else
            needed = L(missing == 1 and "%d spot left." or "%d spots left.", missing)
        end
    end
    local party = #roster > 0 and L(size == 1 and "I'm %s." or "We have %s.", table.concat(roster, ", ")) or ""
    return party, needed
end

function addon.RenderTemplate(template, tokens)
    local message = template:gsub("%%([a-z]+)%%", function(key) return tokens[key] end)
    message = message:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    local length = math.min(#message, 255)
    while length > 0 and length < #message do
        local following = message:byte(length + 1)
        if following < 128 or following >= 192 then break end
        length = length - 1
    end
    message = message:sub(1, length)
    return addon.HasVisibleText(message) and message or ""
end

local function TryCardAction(callback, ...)
    local previous, attempt = cardAttempt, {}
    cardAttempt = attempt
    local ok = pcall(callback, ...)
    cardAttempt = previous
    return ok and not attempt.blocked, attempt.needsConfirmation
end

local function whisper(target, text)
    if text == "" then return true end
    if read(C_ChatInfo.InChatMessagingLockdown(), "boolean") ~= false then return false end
    return TryCardAction(C_ChatInfo.SendChatMessage, text, "WHISPER", nil, target)
end

local function ActionTarget(entry)
    if selectionUncertain or not entry or not entry.target or entry.own then return end
    local destination = entry.activity and entry.activity.id
    if not destination or not activeQuery[destination] or not activeResults.seen or not activeResults.seen[entry.id] then return end
    local selected, _, complete = addon.SelectedActivities()
    if not addon.ValidateResultSelection(selected, complete) then changed(); return end
    local current = read(C_LFGList.GetSearchResultInfo(entry.id), "table")
    if not current or read(current.leaderName, "string") ~= entry.target or read(current.hasSelf, "boolean") ~= false
        or read(current.numMembers, "number") ~= entry.count or read(current.isDelisted, "boolean") ~= false then return end
    if not isReadable(current.partyGUID) or read(current.partyGUID, "string") ~= entry.partyGUID then return end
    for _, activity in ipairs(read(current.activityIDs, "table") or {}) do
        if read(activity, "number") == destination then return entry.target end
    end
end

addon.staleListingMessage = "This listing changed. Search again to refresh it."

function addon.OpenWhisper(entry)
    local target = ActionTarget(entry)
    if not target then return false, addon.staleListingMessage end
    if not TryCardAction(ChatFrameUtil.SendTell, target) then
        return false, "WoW could not open the whisper field."
    end
end

function addon.ResolveCardAction(entry)
    if entry.count == 1 then
        local grouped = read(IsInGroup(LE_PARTY_CATEGORY_HOME), "boolean")
        if grouped == false then return "invite", nil, false end
        if grouped then
            local leader = read(UnitIsGroupLeader("player", LE_PARTY_CATEGORY_HOME), "boolean")
            if leader then return "invite", nil, true end
            if leader == false then
                local assistant = read(UnitIsGroupAssistant("player"), "boolean")
                if assistant ~= nil then return assistant and "invite" or "suggest", nil, true end
            end
        end
        return "unavailable"
    end
    local _, talent = addon.PreferredRole()
    local level = read(UnitLevel("player"), "number")
    local message = addon.RenderTemplate(addon.ListingMessage("askText"), { level = level and tostring(level) or "", talents = talent or "",
        class = read(UnitClass("player"), "string") or "" })
    return message == "" and "request" or "joinMessage", message
end

local function ActionChanged()
    -- Some role and party changes reach the API before the UI event.
    changed()
    return false, "The listing action changed. Try again."
end

function addon.Act(entry, expectedAction, context)
    if InCombatLockdown() then return false, "Finish combat before inviting or asking to join." end
    local now = GetTime()
    local target = ActionTarget(entry)
    if not target then return false, addon.staleListingMessage end
    local action, message, inParty = addon.ResolveCardAction(entry)
    if action == "unavailable" then return false, "You cannot invite players right now." end
    if (expectedAction and action ~= expectedAction) or (context and (context.grouped ~= inParty
        or context.revision ~= addon.partyRevision or context.message ~= message)) then
        return ActionChanged()
    end
    if now < nextAction then return nil, "Please wait two seconds between actions." end

    if entry.count == 1 then
        local count = HomePartySize(inParty)
        local capacity = entry.activity and entry.activity.capacity
        local suggest = action == "suggest"
        if not suggest and read(C_PartyInfo.CanInvite(), "boolean") ~= true then
            return false, "You cannot invite players right now."
        end
        local full = read(C_PartyInfo.IsPartyFull(LE_PARTY_CATEGORY_HOME), "boolean")
        if count == nil or full == nil then
            return false, "Could not verify an open slot in your party."
        end
        if inParty then
            -- The catalog can change while a result card is still visible.
            local info = read(C_LFGList.GetActivityInfoTable(entry.activity.id), "table")
            capacity = info and ReadPositiveInteger(info.maxNumPlayers)
            if not capacity then return false, "Could not verify an open slot in your party." end
        end
        if full or (capacity and capacity > 0 and count >= capacity) then
            return false, "Your party has no room for this dungeon."
        end
        nextAction = now + 2
        local ok, needsConfirmation = TryCardAction(C_PartyInfo.InviteUnit, target)
        if not ok then
            return false, suggest and "WoW could not suggest the invite to your leader." or "WoW could not send the party invite."
        end
        if needsConfirmation then return end
        addon.RecordContact(entry, action, now)
        if not suggest and addon.db.inviteWhisper and entry.activity then
            local party, needed = defaultRoster(capacity, count)
            local text = addon.RenderTemplate(addon.ListingMessage("inviteText"), { dungeon = entry.activity.name, party = party, needed = needed })
            if not whisper(target, text) then
                changed()
                return false, "Invite requested. WoW could not send the follow-up whisper."
            end
        end
    else
        local roles = action == "request" and addon.EffectiveListingRoles(addon.ListingState())
        if action == "request" and context and roles ~= context.roles and not addon.ListingRolesMatch(roles, context.roles) then
            return ActionChanged()
        end
        nextAction = now + 2
        if action == "request" then
            if not addon.HasAnyRole(roles) then roles = nil end
            local ok, confirm = TryCardAction(C_PartyInfo.RequestInviteFromUnit, target,
                roles and roles.tank, roles and roles.healer, roles and roles.dps)
            if not ok then return false, "WoW could not request an invite to the group." end
            if confirm then return end
        elseif not whisper(target, message) then
            return false, "WoW could not send the join whisper."
        end
        addon.RecordContact(entry, action, now)
    end
    changed()
end

local events = CreateFrame("Frame")
events:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
events:RegisterEvent("LFG_LIST_SEARCH_FAILED")
events:RegisterEvent("LFG_LIST_SEARCH_RESULT_UPDATED")
events:RegisterEvent("REPORT_PLAYER_RESULT")
events:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
events:RegisterEvent("PLAYER_TALENT_UPDATE")
events:RegisterEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
events:RegisterEvent("LFG_LIST_AVAILABILITY_UPDATE")
events:RegisterEvent("LFG_LIST_ENTRY_CREATION_FAILED")
events:RegisterEvent("LFG_LIST_ROLE_UPDATE")
events:RegisterEvent("INVITE_TO_PARTY_CONFIRMATION")
events:RegisterEvent("INVITE_TRAVEL_PASS_CONFIRMATION")
events:RegisterEvent("REQUEST_INVITE_CONFIRMATION")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_ROLES_ASSIGNED")
events:RegisterEvent("PARTY_LEADER_CHANGED")
events:RegisterEvent("GROUP_JOINED")
events:RegisterEvent("GROUP_LEFT")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
events:RegisterEvent("ADDON_ACTION_BLOCKED")
events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
local repaintPending
events:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        -- A protection refusal can return normally without raising a Lua error.
        if read((...), "string") ~= addonName then return end
        local api = read(select(2, ...), "string")
        if api == "UNKNOWN()" or api == "C_LFGList.ClearCreationTextFields" or api == "C_LFGList.ClearCreationTextFields()"
            or api == "C_LFGListRoles.SetRoles" or api == "C_LFGListRoles.SetRoles()" then
            addon.nativeRestoreRefusal = (addon.nativeRestoreRefusal or 0) + 1
        end
        if cardAttempt then
            cardAttempt.blocked = true
        elseif preparingListing then
            preparingListing.blocked = true
        elseif listingPending and listingPending.dispatching then
            listingPending.failed = true
        elseif callingSearch then
            callingSearch.blocked = true
            backgroundSearchBlocked = true
        else
            -- The stock click can be refused synchronously, before our OnClick
            -- hook starts observing the post. Only its PreClick revision is compared.
            if api == "C_LFGList.CreateListing()" or api == "C_LFGList.CreateListing" or api == "UNKNOWN()" then
                listingFailureRevision = listingFailureRevision + 1
            end
        end
    elseif event == "INVITE_TO_PARTY_CONFIRMATION" or event == "INVITE_TRAVEL_PASS_CONFIRMATION"
        or event == "REQUEST_INVITE_CONFIRMATION" then
        if cardAttempt then cardAttempt.needsConfirmation = true end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if addon.status == "Finish combat before searching." then
            if SearchBusy() then
                if not searchWait then WaitForSearch() end
                addon.status = "Waiting for the previous search to finish…"
            elseif pending or settlingSearch then
                local request = pending or settlingSearch
                request.keepStatus = nil
                addon.status = pending and "Searching…" or "Checking for listings…"
            else
                addon.status = "Click Search to refresh."
            end
            changed()
        end
        FinishSearchWait()
    elseif event == "PLAYER_LOGOUT" then
        FinishQuickRoleRestore(deferredQuickRoleRestore)
    elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
        local restriction, state = ...
        if read(restriction, "number") == Enum.AddOnRestrictionType.Chat
            and read(state, "number") == Enum.AddOnRestrictionState.Inactive then
            if not ReconcileQuerySelection() then return end
            if not pending and not settlingSearch and activeResults.ids then
                RebuildOwnedResults()
            end
            changed()
        end
    elseif event == "LFG_LIST_ROLE_UPDATE" then
        listingRoleRevision = listingRoleRevision + 1
        changed()
    elseif event == "LFG_LIST_ENTRY_CREATION_FAILED" then
        listingFailureRevision = listingFailureRevision + 1
        if listingPending and listingPending.kind == "create" then
            local request = listingPending
            -- A delayed failure can belong to an earlier attempt. Only an
            -- in-call refusal can safely undo changes to the native roles.
            if not request.dispatching and uncertainCreate then return end
            listingPending = nil
            request.failed = true
            if not request.dispatching then
                if request.onRefused then request.onRefused() end
                changed()
                UIErrorsFrame:AddMessage(L(listingRefusedMessage), 1, 0.32, 0.24)
            end
        end
    elseif event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" or event == "LFG_LIST_SEARCH_FAILED" then
        ObserveSearchCompletion(event == "LFG_LIST_SEARCH_RESULTS_RECEIVED")
    elseif event == "REPORT_PLAYER_RESULT" then
        local outcome, reportType = ...
        if read(outcome, "number") == Enum.SendReportResult.Success
            and read(reportType, "number") == Enum.ReportType.GroupFinderPosting then
            if searchEvents then
                local query = pending and pending.activities or activeQuery
                local filtered = ResultSnapshot()
                DeferSearchEvent(function()
                    if activeQuery == query then PruneReportedResults(filtered) end
                end)
            else
                PruneReportedResults()
            end
        end
    elseif event == "LFG_LIST_SEARCH_RESULT_UPDATED" then
        local resultID = read((...), "number")
        if pending or settlingSearch or repaintPending == activeResults or not activeResults.seen or not resultID
            or not activeResults.seen[resultID] then return end
        local query, snapshot = activeQuery, activeResults
        repaintPending = snapshot
        C_Timer.After(0.2, function()
            if repaintPending == snapshot then repaintPending = nil end
            if not pending and not settlingSearch and activeQuery == query and activeResults == snapshot then
                RebuildOwnedResults()
                changed()
            end
        end)
    elseif event == "PLAYER_LEVEL_UP" or event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" or event == "LFG_LIST_AVAILABILITY_UPDATE" then
        if not addon.db then return end
        if event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" then
            addon.listingRevision = addon.listingRevision + 1
            deferredQuickRoleRestore = nil
            local active = read(C_LFGList.HasActiveEntryInfo(), "boolean")
            if listingPending and listingPending.active == active then
                -- An active update could be a belated create. Start trusting
                -- untagged failures again only after tracking its removal.
                if listingPending.kind == "remove" then uncertainCreate = nil end
                listingPending = nil
            end
            if active == true and addon.EndNativeDraft then addon.EndNativeDraft() end
        end
        local matched, refreshResults = ReconcileQuerySelection(event == "LFG_LIST_AVAILABILITY_UPDATE")
        if not matched then return end
        if refreshResults and not pending and not settlingSearch and activeResults.ids then
            RebuildOwnedResults()
        end
        changed()
    else
        -- The listing belongs to the home group. A separate instance
        -- group may come and go without changing that draft.
        local membership = event == "GROUP_JOINED" or event == "GROUP_LEFT"
        local category = membership and read((...), "number")
        if event == "PARTY_LEADER_CHANGED" or (membership and (not category or category ~= LE_PARTY_CATEGORY_INSTANCE)) then
            addon.partyRevision = addon.partyRevision + 1
            deferredQuickRoleRestore = nil
        elseif event == "GROUP_ROSTER_UPDATE" then
            deferredQuickRoleRestore = nil
        end
        changed()
    end
end)
