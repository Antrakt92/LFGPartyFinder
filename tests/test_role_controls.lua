local fixturePath = (arg[0]:match("^(.*[/\\])") or "") .. "window_fixture.lua"
local addon, frames, _, events = assert(loadfile(fixturePath))(arg[1] or ".")

local function visible(kind, label)
    for _, frame in ipairs(frames) do
        if frame.kind == kind and frame.label == label and frame:IsVisible() then return frame end
    end
end

local function rosterUpdated()
    events.scripts.OnEvent(events, "GROUP_ROSTER_UPDATE")
end

local grouped, active = false, false
function IsInGroup() return grouped end
function UnitIsGroupLeader() return true end
C_LFGList.HasActiveEntryInfo = function() return active end
local nativeRoles = { tank = true, healer = false, dps = false }
C_LFGListRoles = { GetRoles = function() return nativeRoles end }
addon.SetListingRole("healer", true)
addon.SetListingRole("dps", false)
addon.groups = {
    { id = 1, name = "Tank needed", count = 4, openRoles = { tank = true }, hasCompleteClasses=true, memberClasses={MAGE=true} },
    { id = 2, name = "Healer needed", count = 4, openRoles = { healer = true }, hasCompleteClasses=true, memberClasses={MAGE=true} },
}
addon.Refresh()
assert(visible("Button", "Groups (1)")).scripts.OnClick()
local groupFilter = assert(visible("FontString", "Has roles")).parent
local room = assert(visible("Button", "Fits me"))
assert(room.parent == groupFilter and room.tick:IsVisible())
assert(visible("Button", "Groups (1)") and visible("FontString", "Healer needed"))

grouped = true
rosterUpdated()
local myRoles = assert(visible("FontString", "My roles"), "party members can see the roles used for the group filter")
local tank, healer
for _, control in ipairs(frames) do
    if control.parent == myRoles.parent and control.icon then
        if control.icon.atlas == addon.roles[1].icon then tank = control end
        if control.icon.atlas == addon.roles[2].icon then healer = control end
    end
end
assert(tank.enabled and healer:GetChecked() and visible("FontString", "Healer needed"))
tank:SetChecked(true)
tank.scripts.OnClick(tank)
assert(visible("Button", "Groups (2)"), "the group filter follows the visible role choices")
tank:SetChecked(false)
tank.scripts.OnClick(tank)

grouped, active = false, true
rosterUpdated()
assert(visible("FontString", "Listed") and tank:GetChecked() and not healer:GetChecked())
assert(tank.enabled == false and visible("FontString", "Tank needed"))
assert(not visible("FontString", "Healer needed") and addon.db.listingRoles.healer)
nativeRoles = nil
addon.Refresh()
assert(not room.enabled and not room.tick:IsVisible() and visible("Button", "Groups (2)"),
    "uncertain active roles suspend the room filter rather than hiding groups")
addon.db.excludedClasses = { MAGE=true }
addon.searchResultState = "complete"
addon.Refresh()
assert(visible("Button", "Reset filters")).scripts.OnClick()
assert(addon.db.fitsMe and not next(addon.db.excludedClasses),
    "resetting a class exclusion preserves a paused Fits me preference")
for _, unknown in ipairs({ "group", "listing" }) do
    grouped, active = false, true
    if unknown == "group" then grouped = nil else active = nil end
    rosterUpdated()
    assert(not room.enabled and not healer:GetChecked() and not healer.enabled and visible("Button", "Groups (2)"),
        "uncertain " .. unknown .. " state cannot substitute saved roles for listed roles")
end
grouped = false

active = false
rosterUpdated()
do
    local detail, tooltip = nil, GameTooltip
    GameTooltip = {GetOwner=function() end, SetOwner=function() end, SetText=function() end, Show=function() end,
        AddLine=function(_, value) detail = value end}
    addon.SetListingRole("healer", false)
    room.scripts.OnEnter(room)
    assert(detail:find("My roles", 1, true), "explain how to enable Fits me when no role is selected")
    active = true
    rosterUpdated()
    room.scripts.OnEnter(room)
    assert(detail:find("paused", 1, true), "do not suggest editing locked native roles")
    GameTooltip, active = tooltip, false
    addon.SetListingRole("healer", true)
end
assert(room.enabled and room.tick:IsVisible() and healer:GetChecked() and healer.enabled)
assert(visible("FontString", "Healer needed") and not visible("FontString", "Tank needed"))
grouped = true
local leader = false
function UnitIsGroupLeader() return leader end
rosterUpdated()
local submit = assert(visible("Button", "List Party"))
assert(submit.enabled == false, "only the group leader can start a listing")
local tooltip, owner
GameTooltip = {
    GetOwner = function() return owner end,
    SetOwner = function(_, control) owner = control end,
    SetText = function(_, value) tooltip = value end,
    Show = function() end,
}
function GameTooltip_Hide() owner = nil end
submit.scripts.OnEnter(submit)
assert(tooltip == "Only the party leader can list or unlist the party.")
leader = true
assert(events.events.PARTY_LEADER_CHANGED, "the addon listens for the native leadership event")
events.scripts.OnEvent(events, "PARTY_LEADER_CHANGED")
assert(submit.enabled == true and owner == nil, "promotion enables listing and dismisses the old tooltip")
active, leader = true, false
rosterUpdated()
assert(visible("Button", "Listed") == submit and submit.enabled == false)
assert(owner == submit, "losing leadership under a stationary pointer explains the newly disabled button")
submit.scripts.OnLeave(submit)
rosterUpdated()
assert(not owner, "updates after leaving the listing button must not reopen its tooltip")
submit.scripts.OnEnter(submit)
local unrelated = {}
owner = unrelated
rosterUpdated()
assert(owner == unrelated, "listing refresh must not replace another control's tooltip")
submit.scripts.OnHide(submit)
owner = nil
rosterUpdated()
assert(not owner, "closing the listing button ends the hover")
grouped, active, addon.db.listingRoles = false, false, nil
local inferred = "tank"
addon.PreferredRole = function() return inferred end
for _, checked in ipairs({true, false}) do
    addon.db.listingRoles = nil
    rosterUpdated()
    assert(tank:GetChecked() and not healer:GetChecked())
    inferred = "dps"
    local check = checked and healer or tank
    check:SetChecked(checked)
    check.scripts.OnClick(check)
    inferred = "tank"
    addon.InitializeSettings()
    local saved = addon.ListingRoles()
    assert(saved.tank == checked and saved.healer == checked and not saved.dps,
        "a manual edit starts from the displayed choices, even if talents become unreadable at click time")
end
print("Passed visible filter roles, native role readback, and party listing permissions")
