local root = arg[1] or "."
local addon, hidden = {}, {}
function canaccessvalue(value) return value ~= hidden end
function CreateFrame() return { RegisterEvent = function() end, SetScript = function() end } end
function UnitClass() return "Warrior", "WARRIOR" end
C_LFGList = {}
for _, name in ipairs({ "Data", "Locales", "Appearance", "Finder" }) do
    assert(loadfile(root .. "/" .. name .. ".lua"))("PartyFinderForever", addon)
end
addon.InitializeSettings()
local slot, points = 1, 15
local groups = {
    { groupID = 30, orderIndex = 2, displayName = "Protection" },
    { groupID = 10, orderIndex = 0, displayName = "Arms" },
    { groupID = 20, orderIndex = 1, displayName = "Fury" },
}
C_SpecializationInfo = {
    GetActiveSpecGroup = function() return slot end,
    GetCombatConfigIDForSpecGroup = function(index) assert(index == 1); return 42 end,
}
C_Traits = {
    GetConfigInfo = function() return { treeIDs = { 12 } } end,
    GetGroupDisplayInfoByTreeID = function() return groups end,
    GetGroupCurrencyInfo = function(_, ids)
        assert(ids[1] == 10 and ids[3] == 30)
        return {
            { traitNodeGroupID = 10, currencyInfos = { { spent = 1 } } },
            { traitNodeGroupID = 20, currencyInfos = {} },
            { traitNodeGroupID = 30, currencyInfos = { { spent = points } } },
        }
    end,
}
local role, spec = addon.PreferredRole()
assert(role == "tank" and spec == "Protection")
points = hidden
local fallback, name, uncertain = addon.PreferredRole()
assert(fallback == "dps" and name == nil, "unreadable points cannot identify a specialization")
assert(uncertain and select(2, addon.ListingRoles()), "an uncertain hybrid role is not a confirmed damage preference")
assert(not addon.HasAnyRole(addon.EffectiveListingRoles(false, false)), "do not register a temporary fallback")
addon.SetListingRole("healer", true)
assert(addon.db.listingRoles.healer and not addon.db.listingRoles.dps)
addon.db.listingRoles = nil
points, slot = 15, hidden
assert(addon.ListingRoles().dps, "a restricted slot cannot be passed to another API")
slot = 1
assert(groups[1].groupID == 30, "role inference must not reorder the client's list")
groups[2].orderIndex = hidden
assert(addon.ListingRoles().dps)
groups[2].orderIndex = 0
assert(addon.ListingRoles().tank, "a later read recovers without saving the fallback")
local fetch = C_Traits.GetGroupCurrencyInfo
C_Traits.GetGroupCurrencyInfo = function(...)
    local rows = fetch(...)
    return { rows[3] }
end
assert(select(2, addon.PreferredRole()) == "Protection", "zero-point branches may be omitted")
for _, kind in ipairs({ "duplicate", "negative", "fractional" }) do
    C_Traits.GetGroupCurrencyInfo = function(...)
        local rows = fetch(...)
        if kind == "duplicate" then rows[3] = rows[1]
        else rows[3].currencyInfos[1].spent = kind == "negative" and -1 or 1.5 end
        return rows
    end
    assert(select(2, addon.PreferredRole()) == nil, kind .. " talent points cannot identify a different spec")
end
C_Traits.GetGroupCurrencyInfo = fetch
assert(select(2, addon.PreferredRole()) == "Protection")
C_Traits.GetGroupCurrencyInfo = function() return {} end
assert(addon.ListingRoles().dps and not select(2, addon.ListingRoles()), "zero spent points still default to damage")
C_Traits.GetGroupCurrencyInfo = fetch
C_Traits.GetConfigInfo = function() error("configuration no longer active") end
assert(addon.ListingRoles().dps)
function UnitClass() return "Rogue", "ROGUE" end
assert(not select(2, addon.ListingRoles()), "single-role classes do not need talent data to default to damage")
function UnitClass() return "Warrior", "WARRIOR" end
addon.db.listingRoles = { healer = true }
assert(not select(2, addon.ListingRoles()), "manual choices do not depend on talents")
assert(addon.ListingRoles().healer, "manual preferences stay independent of unavailable talents")
print("Passed talent role detection, unavailable data and recovery")
