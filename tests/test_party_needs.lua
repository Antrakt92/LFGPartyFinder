local fixture = (arg[0]:match("^(.*[/\\])") or "") .. "window_fixture.lua"
local addon, frames, _, events = assert(loadfile(fixture))(arg[1] or ".")
local function find(label)
    for _, frame in ipairs(frames) do
        if frame.label == label and frame:IsVisible() then return frame end
    end
end
local roles = {player="DAMAGER", party1="DAMAGER", party2="DAMAGER"}
local raid, size = false, 3
function IsInGroup() return size > 0 end
function IsInRaid() return raid end
function GetNumGroupMembers() return size end
function UnitGroupRolesAssigned(unit) return roles[unit] end
function UnitIsGroupLeader() return false end
local function update() events.scripts.OnEvent(events, "GROUP_ROSTER_UPDATE") end
addon.players = {}
addon.searchResultState = "complete"
for i, role in ipairs(addon.roles) do
    addon.players[i] = { id=i, name=role.token, class="MAGE", count=1,
        roles={ tank=i==1, healer=i==2, dps=i==3 } }
end
update()
local toggle = assert(find("Missing"), "a grouped player can select missing roles")
assert(find("Players (3)") and toggle.enabled)
toggle.scripts.OnClick(toggle)
assert(find("Players (2)") and find("TANK") and find("HEALER") and not find("DAMAGER"))
addon.players[3].roles = {dps=true}
update()
assert(find("Players (2)") and not find("DAMAGER"), "sparse DPS data cannot fill a healer or tank vacancy")
assert(not addon.PlayerMatchesFilters(addon.players[1], {healer=true}, nil, {tank=true, healer=true}))
assert(addon.PlayerMatchesFilters(addon.players[2], {healer=true}, nil, {tank=true, healer=true}))
addon.InitializeSettings()
assert(addon.db.missingRoles)
roles.party1 = "HEALER"
events.scripts.OnEvent(events, "PLAYER_ROLES_ASSIGNED")
assert(find("TANK") and not find("HEALER") and find("DAMAGER"))
roles.party1 = "NONE"
update()
assert(not toggle.enabled and find("Players (3)"), "unknown party roles suspend automatic filtering")
addon.db.excludedClasses = { MAGE=true }
update()
assert(find("Reset filters")).scripts.OnClick()
assert(addon.db.missingRoles and not next(addon.db.excludedClasses),
    "clearing an exclusion cannot switch off the paused Missing preference")
roles.party1, roles.party3, roles.party4, size = "DAMAGER", "TANK", "HEALER", 5
update()
assert(find("Players (0)") and find("Reset filters"))
raid = true
update()
assert(not toggle:IsVisible() and find("Players (3)"))
raid, size = false, 0
update()
assert(not toggle:IsVisible() and find("Players (3)") and addon.db.missingRoles)
size = 3
update()
assert(find("Players (2)"))
roles.party3, roles.party4, size = "TANK", "HEALER", 5
update()
assert(find("Reset filters")).scripts.OnClick()
assert(not addon.db.missingRoles and find("Players (3)"), "an active Missing filter can still be cleared")
for _, sizeLimit in ipairs({ 5, 10 }) do
    local known, unknown = { capacity=sizeLimit }, {}
    for _, pair in ipairs({ { known, unknown }, { unknown, known } }) do
        local needs, paused = addon.PartyNeeds(true, pair)
        assert(not needs and (paused == true) == (sizeLimit == 5),
            "a known nonstandard dungeon rules out Missing in either catalog order")
    end
end
print("Passed party role changes, missing slots, unknown roles, raids and saved preference")
