local _, addon = ...

addon.dungeonCategory = 2
addon.roles = {
    { key = "tank", token = "TANK", label = "Tank", icon = "groupfinder-icon-role-large-tank" },
    { key = "healer", token = "HEALER", label = "Healer", icon = "groupfinder-icon-role-large-heal" },
    { key = "dps", token = "DAMAGER", label = "Damage", icon = "groupfinder-icon-role-large-dps" },
}
addon.classOrder = { "WARRIOR", "PALADIN", "HUNTER", "SHAMAN", "ROGUE", "DRUID", "PRIEST", "MAGE", "WARLOCK", "UNKNOWN" }
addon.knownClasses = {}
for _, class in ipairs(addon.classOrder) do
    if class ~= "UNKNOWN" then addon.knownClasses[class] = true end
end

local entrances = {
    [33] = {1421}, [34] = {1453}, [36] = {1436}, [43] = {1413}, [47] = {1413}, [48] = {1440},
    [70] = {1418}, [90] = {1426}, [109] = {1435}, [129] = {1413}, [189] = {1420}, [209] = {1446},
    [229] = {1427, 1428}, [230] = {1427, 1428}, [289] = {1422}, [329] = {1423}, [349] = {1443},
    [389] = {1454}, [429] = {1444}, [2784] = {1440}, [2875] = {1430},
    [2959] = {1416, 1421}, [2970] = {1434}, [2974] = {1447},
    [2994] = {1445}, [2998] = {1437}, [2999] = {1420, 1458}, [3001] = {1449}, [3039] = {2548},
    [3065] = {1455},
}

-- Area IDs cover names that differ from the instance or its surrounding map.
local nearbyAreas = {
    [34] = { [717] = 1 }, -- The Stockade
    [36] = { [1581] = 1, [20] = 2 }, -- The Deadmines and Moonbrook
    [48] = { [414] = 2 }, -- The Zoram Strand
    [229] = { [25] = 2 }, -- Blackrock Mountain
    [230] = { [25] = 2 },
    [349] = { [607] = 2 }, -- Valley of Spears
    [2959] = { [279] = 1, [16558] = 1, [267] = 3 }, -- Dalaran and Hillsbrad Foothills
    [2994] = { [2079] = 2 }, -- Alcaz Island
    [2998] = { [118] = 2, [16876] = 2 }, -- Whelgar's Excavation Site
    [3065] = { [1] = 3 }, -- Dun Morogh approach outside Ironforge
}

local function readable(value)
    return canaccessvalue(value) and (not issecretvalue or not issecretvalue(value))
end
addon.IsReadable = readable

function addon.Read(value, kind)
    if readable(value) and type(value) == kind then
        if kind == "string" and value == "" then return end
        if kind == "number" and (value ~= value or math.abs(value) == math.huge) then return end
        return value
    end
end

local read = addon.Read

-- Ignore formatting only for the blank check. Keep joiners in the original message.
local invisibleChars = {
    ["\194\160"] = true, ["\225\154\128"] = true, ["\226\160\128"] = true, -- includes Braille blank
    ["\216\156"] = true, -- Arabic letter mark
    ["\205\143"] = true, -- combining grapheme joiner
    ["\225\133\159"] = true, ["\225\133\160"] = true, -- Hangul fillers
    ["\227\133\164"] = true, ["\239\190\160"] = true,
    ["\226\129\159"] = true, ["\227\128\128"] = true,
    ["\194\173"] = true, ["\239\187\191"] = true, -- soft hyphen and BOM
}
for byte = 128, 159 do invisibleChars[string.char(194, byte)] = true end -- C1 controls
for byte = 185, 187 do invisibleChars[string.char(239, 191, byte)] = true end -- interlinear annotations
for byte = 179, 186 do invisibleChars[string.char(240, 157, 133, byte)] = true end -- musical format controls
for byte = 139, 143 do invisibleChars[string.char(225, 160, byte)] = true end -- Mongolian selectors and vowel separator
for byte = 128, 143 do invisibleChars[string.char(226, 128, byte)] = true end -- U+2000..200F spaces, joiners and marks
for byte = 168, 175 do invisibleChars[string.char(226, 128, byte)] = true end -- U+2028..202F separators and bidi controls
for byte = 160, 175 do invisibleChars[string.char(226, 129, byte)] = true end -- U+2060..206F formatting controls
for byte = 128, 143 do invisibleChars[string.char(239, 184, byte)] = true end -- U+FE00..FE0F variation selectors

function addon.HasVisibleText(value)
    local text = read(value, "string")
    if not text then return false end
    local visible = text:gsub("[\194-\244][\128-\191]+", function(char)
        -- Supplementary tags and variation selectors. Match bytes, independent of locale.
        if invisibleChars[char] or char:match("^\243\160[\128-\129\132-\134][\128-\191]$")
            or char:match("^\243\160\135[\128-\175]$") then return "" end
    end)
    return visible:find("[^%z\1-\32\127]") ~= nil
end

function addon.ActivityZones(activity, faction)
    local zones = {}
    local function add(value, rank)
        local name = read(value, "string")
        if name and (not zones[name] or rank < zones[name]) then zones[name] = rank end
    end

    add(activity.fullName, 1)
    local mapID = read(activity.mapID, "number")
    if not mapID or mapID <= 0 then return zones end
    add(GetRealZoneText(mapID), 1)
    for _, id in ipairs(entrances[mapID] or {}) do
        local map = read(C_Map.GetMapInfo(id), "table")
        if map then add(map.name, 2) end
    end
    if nearbyAreas[mapID] then
        for areaID, rank in pairs(nearbyAreas[mapID]) do
            add(C_Map.GetAreaInfo(areaID), rank)
        end
    end
    if mapID == 90 and faction == "Horde" then
        add(C_Map.GetAreaInfo(35), 3) -- Scooty's transporter in Booty Bay
    end
    return zones
end

function addon.Proximity(activityIDs, area, selected)
    local best, matches, complete = nil, false, true
    if not activityIDs then return nil, true, false end
    local sawActivity = false
    for _, value in ipairs(activityIDs) do
        sawActivity = true
        local id = read(value, "number")
        if not id or id <= 0 or id % 1 ~= 0 then complete = false end
        local activity = id and selected[id]
        if activity then
            matches = true
            local rank = area and activity.zones[area]
            if rank and (not best or rank < best) then best = rank end
        end
    end
    return best, matches, complete and sawActivity
end

-- Display history only. A party can change leaders or be listed again with a
-- different GUID. Never use these aliases to authorize an action or save them.
local hidden, hiddenCount, contacts = {}, 0, {}

local function ListingKeys(entry)
    if entry.own then return end
    local leader = entry.listingLeader or entry.target
    if entry.count == 1 then return leader and "player:" .. leader end
    return leader and "leader:" .. leader, entry.partyGUID and "party:" .. entry.partyGUID
end

function addon.LookupListing(index, entry)
    local key, party = ListingKeys(entry)
    return index[key] or index[party]
end

function addon.RememberListing(index, entry, value)
    local key, party = ListingKeys(entry)
    if not key then return false end
    index[key] = value
    if party then index[party] = value end
    return true
end

function addon.ContactHistory(entry)
    local key, party = ListingKeys(entry)
    local byName, byParty = contacts[key], contacts[party]
    if byParty and (not byName or byParty.time > byName.time) then return byParty end
    return byName
end

function addon.RecordContact(entry, action, now)
    addon.RememberListing(contacts, entry, { action = action, time = now })
end

function addon.IsHidden(entry)
    return addon.LookupListing(hidden, entry)
end

function addon.HideListing(entry)
    if not addon.IsHidden(entry) and addon.RememberListing(hidden, entry, true) then
        hiddenCount = hiddenCount + 1
    end
end

function addon.RestoreHidden()
    hidden, hiddenCount = {}, 0
end

function addon.HiddenCount()
    return hiddenCount
end

function addon.PlayerMatchesFilters(player, filters, excludedClasses, missing, confirmedOnly)
    if hiddenCount > 0 and addon.IsHidden(player) then return false end
    if excludedClasses and excludedClasses[player.class] then return false end
    -- Partial rows stay visible, but a sound requires proof of the active filters.
    if confirmedOnly and excludedClasses and next(excludedClasses) and not addon.knownClasses[player.class] then return false end
    if missing then
        local manual = next(filters) ~= nil
        for key in pairs(missing) do
            if (not manual or filters[key]) and player.roles and player.roles[key] == true then return true end
        end
        return false
    end
    if not next(filters) then return true end
    for key in pairs(filters) do
        local assigned = player.roles and player.roles[key]
        if assigned == true or (assigned == nil and not confirmedOnly) then return true end
    end
    return false
end

local function MatchesGroupClasses(group, excludedClasses)
    if not excludedClasses or not next(excludedClasses) then return true end
    if not group.hasCompleteClasses then return false end
    for class in pairs(excludedClasses) do
        if group.memberClasses[class] then return false end
    end
    return true
end

function addon.FilterGroups(groups, wantedRoles, myRoles, excludedClasses, styleID)
    local filterByRole = next(wantedRoles) ~= nil
    local priority, regular, unknown, uncertain = {}, {}, {}, {}
    for _, group in ipairs(groups) do
        local hasRole = not filterByRole
        for key in pairs(wantedRoles) do
            if group.filledRoles and group.filledRoles[key] then hasRole = true; break end
        end
        if hasRole and (not styleID or group.playstyleID == styleID)
            and not addon.IsHidden(group) and MatchesGroupClasses(group, excludedClasses) then
            local fits, possible = false, false
            for key, selected in pairs(myRoles or {}) do
                if selected and group.openRoles and group.openRoles[key] then fits = true end
                if selected and group.unknownRoles and group.unknownRoles[key] then possible = true end
            end
            if fits and group.activity and group.activity.capacity == group.count + 1 then
                priority[#priority + 1] = group
            elseif not myRoles or fits then
                regular[#regular + 1] = group
            elseif possible then
                unknown[#unknown + 1] = group
                uncertain[group] = true
            end
        end
    end
    -- Stable buckets keep Blizzard's order within each tier and never mutate a search.
    for _, group in ipairs(regular) do priority[#priority + 1] = group end
    for _, group in ipairs(unknown) do priority[#priority + 1] = group end
    return priority, uncertain
end

local function CollectPlayers(players, filters, excludedClasses, nearby, others, missing)
    local total, nearbyCount = 0, 0
    for _, player in ipairs(players) do
        if addon.PlayerMatchesFilters(player, filters, excludedClasses, missing) then
            total = total + 1
            if player.rank then nearbyCount = nearbyCount + 1 end

            local buckets = player.rank and nearby or others
            if buckets then
                local key = addon.knownClasses[player.class] and player.class or "UNKNOWN"
                if not buckets[key] then buckets[key] = {} end
                table.insert(buckets[key], player)
            end
        end
    end
    return total, nearbyCount
end

local function SortPlayerBuckets(buckets)
    for _, bucket in pairs(buckets) do
        table.sort(bucket, function(a, b)
            local left, right = a.rank or 4, b.rank or 4
            if left ~= right then return left < right end
            if a.name ~= b.name then return a.name < b.name end
            return a.id < b.id
        end)
    end
end

function addon.CountPlayers(players, filters, excludedClasses, missing)
    return CollectPlayers(players, filters, excludedClasses, nil, nil, missing)
end

function addon.DungeonCounts(activities, players, groups, filters, excludedClasses, nearbyOnly, missing)
    local totals = {}
    for _, dungeon in ipairs(activities) do totals[dungeon.id] = {players=0, groups=0} end
    local function count(entry, kind)
        -- listedDungeons is already deduplicated when building the search snapshot.
        for _, dungeon in ipairs(entry.listedDungeons or {}) do
            local total = totals[dungeon.id]
            if total and (not nearbyOnly or kind ~= "players" or not dungeon.zones or dungeon.zones[entry.area]) then
                total[kind] = total[kind] + 1
            end
        end
    end
    for _, player in ipairs(players) do
        if (not nearbyOnly or player.rank) and addon.PlayerMatchesFilters(player, filters, excludedClasses, missing) then
            count(player, "players")
        end
    end
    for _, group in ipairs(groups) do count(group, "groups") end
    return totals
end

function addon.GroupPlayers(players, filters, excludedClasses, nearbyOnly, missing)
    local nearby, others = {}, {}
    local total, nearbyCount = CollectPlayers(players, filters, excludedClasses, nearby, not nearbyOnly and others or nil, missing)
    SortPlayerBuckets(nearby)
    SortPlayerBuckets(others)
    return nearby, others, total, nearbyCount
end
