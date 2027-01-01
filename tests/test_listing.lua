-- Run with Lua 5.1 and pass the addon directory as the first argument.
GameFontHighlightSmall = { GetFont = function() return "Small.ttf", 10, "" end }
local fixturePath = (arg[0]:match("^(.*[/\\])") or "") .. "window_fixture.lua"
local addon, frames, deferred, finderEvents, search, loader = assert(loadfile(fixturePath))(arg[1] or ".")

local function find(kind, label)
    for _, frame in ipairs(frames) do
        if frame.kind == kind and frame.label == label and frame:IsVisible() then return frame end
    end
end

local gear
for _, frame in ipairs(frames) do
    if frame.template == "LFGOptionsButton" then gear = frame end
end
assert(gear and gear.width == 28)
local tabWidth = (454 - 2 * 12 - 2 * 8) / 3
for index, label in ipairs({ "Players", "Groups", "Settings" }) do
    local tab = assert(find("Button", label))
    assert(tab.width == tabWidth and tab.TOPLEFT[1] == 12 + (index - 1) * (tabWidth + 8))
    assert(tab.TOPLEFT[1] + tab.width <= 454, "tabs fit the stock Group Finder")
end
local roleButtons = {}
for _, label in ipairs({ "Find roles", "My roles" }) do
    local rolesFrame = assert(find("FontString", label)).parent
    local previousEdge, roleCount = 0, 0
    roleButtons[label] = {}
    for _, frame in ipairs(frames) do
        if frame.parent == rolesFrame and frame.kind == "CheckButton" then
            assert(frame.template ~= "UICheckButtonTemplate" and frame.width == 28)
            assert(frame.tick and frame.tick.BOTTOMLEFT[1] == 0 and frame.tick.width == 13)
            assert(frame.LEFT[1] >= previousEdge)
            previousEdge = frame.LEFT[1] + frame.width
            roleCount = roleCount + 1
            roleButtons[label][roleCount] = frame
        end
    end
    assert(roleCount == 3 and previousEdge <= rolesFrame.width)
end

local active, grouped, leader, publications = false, false, false, {}
local sentRoles, cleared, removals, rejectRemoval = nil, nil, 0, false
local nativeRoles, roleWrites = { tank = false, healer = true, dps = false }, 0
C_LFGList.HasActiveEntryInfo = function() return active end
C_LFGList.removeListingMock = function()
    removals = removals + 1
    if rejectRemoval then return false end
end
local listingError
UIErrorsFrame = { AddMessage = function(_, message) listingError = message end }
C_LFGList.ClearCreationTextFields = function() cleared = true end
C_LFGList.CreateListing = function(data)
    assert(cleared)
    publications[#publications + 1] = data
    return true
end
C_LFGListRoles = { GetRoles = function() return nativeRoles end, SetRoles = function(roles, limitToClassRoles)
    assert(limitToClassRoles == false)
    sentRoles = roles
    nativeRoles = roles
    roleWrites = roleWrites + 1
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ROLE_UPDATE")
    return true
end }
function IsInGroup() return grouped end
function UnitIsGroupLeader() return leader end
local groupSize, combat = 2, false
function GetNumGroupMembers() if grouped then return groupSize end return 0 end
function InCombatLockdown() return combat end
local activityInfo = C_LFGList.GetActivityInfoTable
local partialDungeons = false
function C_LFGList.GetActivityInfoTable(id)
    if partialDungeons and id == 3 then return end
    local info = activityInfo(id)
    if info then info.maxNumPlayers = 5 end
    return info
end
Enum = {
    LFGEntryGeneralPlaystyle = { Learning = 1, FunRelaxed = 2, FunSerious = 3, Expert = 4 },
    LFGEntryVoiceMode = { None = 0, Discord = 1, Legacy = 2, Custom = 3 },
}
local inferred = "healer"
addon.PreferredRole = function() return inferred end
assert(addon.ListingRoles, "the listing must support multi-role preferences")
assert(addon.ListingRoles().healer)
inferred = "dps"
assert(addon.ListingRoles().dps and not addon.ListingRoles().healer)
addon.SetListingRole("healer", true)
inferred = "tank"
local roles = addon.ListingRoles()
assert(roles.healer and roles.dps and not roles.tank)
addon.InitializeSettings()
assert(addon.ListingRoles().healer and addon.ListingRoles().dps)

function UnitGetAvailableRoles(unit)
    assert(unit == "player")
    return false, false, true
end
inferred = "dps"
addon.db.listingRoles = nil
addon.Refresh()
local myRoles = roleButtons["My roles"]
assert(myRoles[1]:IsVisible() and myRoles[2]:IsVisible() and myRoles[3]:IsVisible(), "every class can choose all three roles")
assert(not myRoles[1]:GetChecked() and not myRoles[2]:GetChecked() and myRoles[3]:GetChecked(), "damage is selected by default for a damage spec")
myRoles[1]:SetChecked(true)
myRoles[1].scripts.OnClick(myRoles[1])
assert(addon.ListingRoles().tank and addon.ListingRoles().dps, "listing roles can be combined")
myRoles[3]:SetChecked(false)
myRoles[3].scripts.OnClick(myRoles[3])
addon.InitializeSettings()
assert(addon.ListingRoles().tank and not addon.ListingRoles().dps, "manual tank-only choice survives settings initialization")
assert(roleButtons["Find roles"][1]:IsVisible() and not roleButtons["Find roles"][1]:GetChecked())

assert(not find("Button", "My listing"))
assert(find("Button", "List Me"))
addon.db.manualDungeonSelection = true
addon.db.activities = {}
addon.SelectionChanged()
assert(not find("Button", "List Me"))
assert(not addon.CreateListing() and #publications == 0)
addon.db.activities = { [1] = true, [3] = true }
addon.SelectionChanged()

local submit = assert(find("Button", "List Me"))
local friendly
for _, frame in ipairs(frames) do
    if frame.atlas == "UI-LFG-RoleIcon-Leader" then friendly = frame.parent end
end
assert(friendly and friendly:IsVisible() and friendly.enabled and not friendly:GetChecked())
assert(roleButtons["My roles"][1].parent.RIGHT[1] == friendly)
friendly:SetChecked(true)
friendly.scripts.OnClick(friendly)
addon.InitializeSettings()
assert(addon.db.listingNewPlayerFriendly)
local searchButton = assert(find("Button", "Search"))
assert(searchButton.width == submit.width and searchButton.height == submit.height, "toolbar buttons have equal size")
assert(searchButton.RIGHT[1] == submit and searchButton.RIGHT[2] == "LEFT" and searchButton.RIGHT[4] == 0,
    "search and listing buttons share a vertical center")
local light, pulse
for _, frame in ipairs(frames) do
    if frame.parent == submit and frame.mask then light = frame end
    if frame.kind == "AnimationGroup" and frame.parent == light then pulse = frame end
end
assert(light and pulse and light.mask.texture == "Interface\\CharacterFrame\\TempPortraitAlphaMask")
assert(light.width == light.height and light.LEFT[2] == 0)
local caption = assert(submit:GetFontString())
assert(type(caption.LEFT) == "table" and caption.LEFT[1] >= light.LEFT[1] + light.width + 2,
    "long translated captions leave room for the status dot")
local dungeonPicker = assert(find("DropdownButton", "Scarlet Graveyard +1"))
local rowWidth = searchButton.width + submit.width + dungeonPicker.width
local partyMeasure
for _, frame in ipairs(frames) do
    if frame.kind == "FontString" and frame.label == "List Party" and not frame:IsShown() then partyMeasure = frame end
end
assert(partyMeasure)
function partyMeasure:GetUnboundedStringWidth() return 90 end
addon.Refresh()
assert(submit.width >= 90 + 18 and submit.width == searchButton.width)
assert(submit.width + searchButton.width + dungeonPicker.width == rowWidth)
partyMeasure.GetUnboundedStringWidth = nil
addon.Refresh()
local function redStatus()
    return light:IsVisible() and light.vertexColor[1] > light.vertexColor[2] and not pulse:IsPlaying()
end
local function greenStatus()
    return light:IsVisible() and light.vertexColor[2] > light.vertexColor[1] and pulse:IsPlaying()
end
assert(redStatus())
local createListing = C_LFGList.CreateListing
local clearCreationFields = C_LFGList.ClearCreationTextFields
local writesBeforeMissingCreate = roleWrites
do
    local getActivities, savedRoles = C_LFGList.GetAvailableActivities, addon.db.listingRoles
    local function press()
        listingError = nil
        submit.scripts.OnMouseDown(submit, "LeftButton")
    end
    local function reject(change)
        submit.scripts.OnClick(submit, "LeftButton")
        assert(#publications == 0 and removals == 0 and not cleared and roleWrites == writesBeforeMissingCreate and listingError,
            change .. " during a held click must not alter roles, clear text or publish")
    end
    active = true
    press()
    reject("A List Me label that has not caught up with a new listing")
    active = false
    addon.Refresh()
    grouped, leader = true, true
    press()
    reject("A List Me label that has not caught up with joining a party")
    grouped, leader = false, false
    addon.Refresh()
    press()
    C_LFGList.GetAvailableActivities = function() return {3,4,2,5} end
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
    reject("A dungeon disappearing")
    C_LFGList.GetAvailableActivities = getActivities
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
    addon.db.listingRoles, inferred = nil, "tank"
    for _, notify in ipairs({true, false}) do
        inferred = "tank"
        addon.Refresh()
        press()
        inferred = "healer"
        if notify then finderEvents.scripts.OnEvent(finderEvents, "PLAYER_TALENT_UPDATE") end
        reject("An automatic role change")
        assert(myRoles[2]:GetChecked() and not myRoles[1]:GetChecked(),
            "a rejected click must repaint a silently changed role so the next click can confirm it")
    end
    addon.db.listingRoles, inferred = savedRoles, "dps"
    addon.Refresh()
    press()
    addon.db.listingNewPlayerFriendly = false
    reject("A listing option changing")
    addon.db.listingNewPlayerFriendly = true
    press()
    finderEvents.scripts.OnEvent(finderEvents, "GROUP_JOINED", LE_PARTY_CATEGORY_HOME)
    finderEvents.scripts.OnEvent(finderEvents, "GROUP_LEFT", LE_PARTY_CATEGORY_HOME)
    reject("A different party")
    local count = GetNumGroupMembers
    function GetNumGroupMembers() return 2 end
    press()
    reject("Conflicting party information")
    GetNumGroupMembers = count
    listingError = nil
end
partialDungeons = true
local partialListing, partialReason = addon.CreateListing()
assert(partialListing == false and partialReason == "Wait for the dungeon list to load before listing."
    and #publications == 0 and not cleared and roleWrites == writesBeforeMissingCreate,
    "a partial catalog cannot silently post only the available dungeon or mutate the native form")
partialDungeons = false
C_LFGList.CreateListing = nil
local available, unavailableReason = addon.CreateListing()
assert(available == false and unavailableReason and not cleared and roleWrites == writesBeforeMissingCreate,
    "missing native create control leaves native text and roles alone")
C_LFGList.CreateListing = createListing
local nativeGetRoles = C_LFGListRoles.GetRoles
C_LFGListRoles.GetRoles = function() error("native role read unavailable") end
assert(not addon.ApplyListingRoleDraft(addon.ListingRoles(), true) and roleWrites == writesBeforeMissingCreate,
    "borrowing a native form requires readable previous role preferences")
C_LFGListRoles.GetRoles = nativeGetRoles
do
    local nativeSetRoles = C_LFGListRoles.SetRoles
    local writesBeforeContradiction = roleWrites
    C_LFGListRoles.SetRoles = function(selection, limit)
        nativeSetRoles(selection, limit)
        return nativeSetRoles({ tank = false, healer = false, dps = true }, limit)
    end
    local accepted, reason = addon.CreateListing()
    assert(accepted == false and reason and not cleared and #publications == 0,
        "quick listing cannot post when the readable native roles contradict the accepted write")
    assert(nativeRoles.dps and roleWrites == writesBeforeContradiction + 2,
        "a newer role observed during SetRoles is left intact")
    nativeRoles = { tank = false, healer = true, dps = false }
    C_LFGListRoles.SetRoles = function(selection, limit)
        nativeSetRoles(selection, limit)
        C_LFGListRoles.GetRoles = function() end
        return true
    end
    assert(addon.ApplyListingRoleDraft(addon.ListingRoles()),
        "temporarily unreadable role readback does not contradict a native success")
    nativeRoles = { tank = false, healer = true, dps = false }
    C_LFGListRoles.SetRoles = nativeSetRoles
    C_LFGListRoles.GetRoles = nativeGetRoles
    writesBeforeMissingCreate = roleWrites
end
local nativeDraftBeforeFailure = LFGListingFrame
local previousDraft = "previous native draft"
LFGListingFrame = {
    ActivityView = { Comment = { EditBox = { GetText = function() return previousDraft end } } },
}
C_LFGList.ClearCreationTextFields = function()
    cleared = true
    previousDraft = ""
end
for _, dirty in ipairs({ true, false }) do
    LFGListingFrame.dirty = dirty
    LFGListingFrame.IsAnyActivitySelected = function() return not dirty end
    local accepted, reason = addon.CreateListing()
    assert(accepted == false and reason and not cleared and roleWrites == writesBeforeMissingCreate
        and #publications == 0 and previousDraft == "previous native draft",
        "quick listing preserves an unsent native comment and leaves its roles alone")
end
do
    local access, unreadable = canaccessvalue, {}
    canaccessvalue = function(value) return value ~= unreadable and access(value) end
    for _, dirty in ipairs({true, false}) do
        LFGListingFrame.dirty = dirty and unreadable or false
        LFGListingFrame.IsAnyActivitySelected = function() if dirty then return false end return unreadable end
        assert(not addon.CreateListing() and not cleared and roleWrites == writesBeforeMissingCreate
            and #publications == 0 and previousDraft == "previous native draft",
            "unknown draft ownership must not be interpreted as clean")
    end
    LFGListingFrame.dirty = false
    LFGListingFrame.IsAnyActivitySelected = function() return true end
    canaccessvalue = access
end
previousDraft = nil
assert(not addon.CreateListing() and not cleared and roleWrites == writesBeforeMissingCreate and #publications == 0,
    "quick listing preserves a selected native draft when its comment cannot be read")
LFGListingFrame.dirty = false
LFGListingFrame.IsAnyActivitySelected = function() return false end
local unreadableDraftClears = 0
C_LFGList.ClearCreationTextFields = function()
    unreadableDraftClears = unreadableDraftClears + 1
    previousDraft = ""
end
assert(not addon.CreateListing() and unreadableDraftClears == 0 and roleWrites == writesBeforeMissingCreate
    and #publications == 0,
    "quick listing preserves an unreadable native comment even when the form looks clean")
previousDraft = ""
for _, clearFields in ipairs({
    function() error("native clear failure") end,
    function() return false end,
    function() previousDraft = "concurrent native draft" end,
    function() previousDraft = nil end,
}) do
    previousDraft = ""
    C_LFGList.ClearCreationTextFields = clearFields
    local accepted, reason = addon.CreateListing()
    assert(accepted == false and reason and #publications == 0 and submit.enabled,
        "a failed or ineffective clear never publishes")
    assert(nativeRoles.healer and not nativeRoles.tank, "a failed preflight clear restores the previous native roles")
end
LFGListingFrame = nativeDraftBeforeFailure
C_LFGList.ClearCreationTextFields = clearCreationFields
C_LFGList.CreateListing = function() return false end
submit.scripts.OnMouseDown(submit, "LeftButton")
submit.scripts.OnClick(submit)
assert(nativeRoles.healer and not nativeRoles.tank, "explicit refusal restores the prior native roles")
do
    local setNativeRoles = C_LFGListRoles.SetRoles
    local refusedCreate = C_LFGList.CreateListing
    local function refuseQuickListing(stage, interruption)
        nativeRoles = { tank = false, healer = true, dps = false }
        local rollbackCalls = 0
        C_LFGListRoles.SetRoles = function(selection, limit)
            if selection.tank and nativeRoles.tank then return true end
            if selection.healer then
                rollbackCalls = rollbackCalls + 1
                if rollbackCalls == 1 or interruption == "still refused" then return false end
            end
            return setNativeRoles(selection, limit)
        end
        local before = #deferred
        if stage == "text clear" then C_LFGList.ClearCreationTextFields = function() return false end end
        assert(not addon.CreateListing() and nativeRoles.tank and rollbackCalls == 1)
        C_LFGList.ClearCreationTextFields = clearCreationFields
        assert(#deferred == before + 1, "an explicitly failed quick listing schedules exactly one owned role retry")
        local retryRoles = table.remove(deferred)
        if interruption == "new editor" then
            assert(addon.ApplyListingRoleDraft(addon.ListingRoles(), true))
        elseif interruption == "new post" then
            C_LFGList.CreateListing = function() return true end
            assert(addon.CreateListing() and select(3, addon.ListingState()))
        elseif interruption == "combat" then
            combat = true
        elseif interruption == "different roles" then
            nativeRoles = { tank = false, healer = false, dps = true }
        elseif interruption == "group change" then
            grouped = true
            finderEvents.scripts.OnEvent(finderEvents, "GROUP_ROSTER_UPDATE")
            grouped = false
        end
        local timersBeforeRetry = #deferred
        retryRoles()
        assert(#deferred == timersBeforeRetry, "role recovery attempts never schedule a second retry")
        local expectedCalls = (not interruption or interruption == "still refused") and 2 or 1
        assert(rollbackCalls == expectedCalls, "the failed listing's role retry must retain its original ownership")
        if interruption == "different roles" then
            assert(nativeRoles.dps and not nativeRoles.healer, "changed native roles cannot be overwritten")
        else
            assert(nativeRoles.healer == (interruption == nil), "only a successful owned retry restores the prior role")
        end
        combat = false
        if interruption == "new post" then
            active = true
            finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
            active = false
            finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
        end
        C_LFGList.CreateListing = refusedCreate
        C_LFGListRoles.SetRoles = setNativeRoles
    end
    refuseQuickListing("post")
    refuseQuickListing("text clear")
    for _, interruption in ipairs({ "still refused", "new editor", "new post", "combat", "different roles", "group change" }) do
        refuseQuickListing("post", interruption)
    end
    local getNativeRoles = C_LFGListRoles.GetRoles
    for _, unchanged in ipairs({ true, false }) do
        nativeRoles = { tank = false, healer = true, dps = false }
        local rolesReadable = true
        C_LFGListRoles.GetRoles = function() if rolesReadable then return getNativeRoles() end end
        C_LFGList.CreateListing = function()
            rolesReadable = false
            return false
        end
        local before = #deferred
        assert(not addon.CreateListing() and nativeRoles.tank)
        assert(#deferred == before + 1, "an owned but unreadable role at explicit refusal gets a single retry")
        if not unchanged then nativeRoles = { tank = false, healer = false, dps = true } end
        rolesReadable = true
        table.remove(deferred)()
        assert(nativeRoles.healer == unchanged and #deferred == before,
            "a newly readable role may be restored only if it still matches the attempted listing")
    end
    for _, inCombat in ipairs({ false, true }) do
        nativeRoles = { tank = false, healer = true, dps = false }
        local rolesReadable = true
        C_LFGListRoles.GetRoles = function() if rolesReadable then return getNativeRoles() end end
        C_LFGList.CreateListing = function()
            rolesReadable = false
            return false
        end
        local before = #deferred
        assert(not addon.CreateListing() and nativeRoles.tank and #deferred == before + 1)
        rolesReadable, combat = true, inCombat
        assert(finderEvents.events.PLAYER_LOGOUT, "a queued quick-listing rollback also needs the logout event")
        finderEvents.scripts.OnEvent(finderEvents, "PLAYER_LOGOUT")
        assert(nativeRoles.healer == not inCombat, "logout restores the still-owned quick listing roles outside combat")
        local writesAfterLogout = roleWrites
        combat = false
        table.remove(deferred)()
        assert(roleWrites == writesAfterLogout and #deferred == before,
            "logout consumes the pending rollback without attempting it again")
    end
    C_LFGList.CreateListing = refusedCreate
    C_LFGListRoles.GetRoles = getNativeRoles
    for _, outcome in ipairs({ "unchanged", "new revision", "different roles" }) do
        nativeRoles = { tank = false, healer = true, dps = false }
        local rollbackCalls = 0
        C_LFGListRoles.SetRoles = function(selection, limit)
            if selection.healer then
                rollbackCalls = rollbackCalls + 1
                if rollbackCalls == 1 then
                    if outcome == "new revision" then
                        finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ROLE_UPDATE")
                    elseif outcome == "different roles" then
                        nativeRoles = { tank = false, healer = false, dps = true }
                    end
                    return true
                end
            end
            return setNativeRoles(selection, limit)
        end
        local before = #deferred
        assert(not addon.CreateListing() and rollbackCalls == 1)
        if outcome == "unchanged" then
            assert(nativeRoles.tank and #deferred == before + 1,
                "a native success that leaves the same owned roles must get one rollback retry")
            table.remove(deferred)()
            assert(nativeRoles.healer and rollbackCalls == 2 and #deferred == before)
        else
            assert(#deferred == before and not nativeRoles.healer,
                "a newer role revision or different roles are never retried")
        end
    end
    C_LFGListRoles.SetRoles = setNativeRoles
    nativeRoles = { tank = false, healer = true, dps = false }
end
C_LFGList.CreateListing = function()
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ENTRY_CREATION_FAILED")
    return true
end
submit.scripts.OnClick(submit)
assert(nativeRoles.healer and not nativeRoles.tank and submit.enabled, "synchronous failure restores native roles")
C_LFGList.CreateListing = function() return true end
submit.scripts.OnClick(submit)
assert(not submit.enabled)
addon.db.interfaceLanguage = "ruRU"
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ENTRY_CREATION_FAILED")
assert(submit.enabled and redStatus() and listingError, "server failure immediately enables a retry")
assert(listingError == "WoW отклонил объявление. Проверьте подземелья и роли.",
    "asynchronous listing failures use the committed interface language")
addon.db.interfaceLanguage = nil
addon.Refresh()
assert(nativeRoles.tank, "an untagged asynchronous failure does not rewrite roles")

nativeRoles = { tank = false, healer = true, dps = false }
C_LFGList.CreateListing = function()
    nativeRoles = { tank = false, healer = false, dps = true }
    return false
end
submit.scripts.OnClick(submit)
assert(nativeRoles.dps, "explicit failure leaves a newer native selection intact")

C_LFGList.CreateListing = function()
    C_LFGListRoles.SetRoles({ tank = false, healer = true, dps = false }, false)
    C_LFGListRoles.SetRoles({ tank = true, healer = false, dps = false }, false)
    return false
end
submit.scripts.OnClick(submit)
assert(nativeRoles.tank, "intervening role updates invalidate rollback even when values match")
C_LFGList.CreateListing = function() return true end
nativeRoles = { tank = false, healer = true, dps = false }
submit.scripts.OnClick(submit)
local writesBeforeTimeout = roleWrites
deferred[#deferred]()
assert(nativeRoles.tank and roleWrites == writesBeforeTimeout and submit.enabled, "an unconfirmed timeout does not restore native roles")
nativeRoles = { tank = false, healer = true, dps = false }
C_LFGList.CreateListing = function() error("ambiguous API outcome") end
local timersBeforeAmbiguousCreate = #deferred
submit.scripts.OnClick(submit)
assert(nativeRoles.tank and submit.enabled and #deferred == timersBeforeAmbiguousCreate,
    "an ambiguous API exception neither restores native roles nor schedules a retry")
C_LFGList.CreateListing = createListing
-- The deferred retry timer from the failed request must not release a newer request.
local failedTimer = deferred[#deferred]
submit.scripts.OnClick(submit)
failedTimer()
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ENTRY_CREATION_FAILED")
assert(not submit.enabled and sentRoles.tank, "a late failure cannot complete the newer attempt")
assert(#publications == 1 and publications[1].generalPlaystyle == Enum.LFGEntryGeneralPlaystyle.FunRelaxed)
assert(publications[1].voiceMode == Enum.LFGEntryVoiceMode.None)
assert(publications[1].newPlayerFriendly == true)
assert(#publications[1].activityIDs == 2 and publications[1].activityIDs[1] == 1 and publications[1].activityIDs[2] == 3)
assert(sentRoles.tank and not sentRoles.healer and not sentRoles.dps)
assert(submit.enabled == false and not addon.CreateListing() and #publications == 1)
assert(redStatus(), "pending is not active")

active = true
C_LFGList.GetActiveEntryInfo = function() if active then return { newPlayerFriendly = true } end end
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
assert(find("Button", "Unlist") == submit and submit.enabled and not addon.CreateListing())
assert(friendly:GetChecked() and not friendly.enabled, "active listing displays the published flag")
assert(greenStatus(), "active listing shows a pulsing indicator")
do
    local before = removals
    submit.scripts.OnMouseDown(submit, "LeftButton")
    for _, state in ipairs({false, true}) do
        active = state
        finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
    end
    submit.scripts.OnClick(submit, "LeftButton")
    assert(removals == before and not select(3, addon.ListingState()),
        "a held click cannot remove a replacement listing")
    local count = GetNumGroupMembers
    function GetNumGroupMembers() return 3 end
    assert(not addon.RemoveListing() and removals == before, "conflicting party data cannot authorize unlisting")
    GetNumGroupMembers = count
end
active = false
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
local publish = C_LFGList.CreateListing
C_LFGList.CreateListing = function() return true end
assert(addon.CreateListing())
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ENTRY_CREATION_FAILED")
assert(select(3, addon.ListingState()), "an unowned inactive update does not release older ambiguity")
C_LFGList.CreateListing = publish
active = true
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
do
    local remove = C_LFGList.removeListingMock
    for _, event in ipairs({ "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do
        C_LFGList.removeListingMock = function()
            finderEvents.scripts.OnEvent(finderEvents, event, "PartyFinderForever", "C_LFGList.RemoveListing()")
        end
        local ok, reason = addon.RemoveListing()
        assert(ok == false and reason and not select(3, addon.ListingState()) and submit.enabled and greenStatus(),
            "an in-call protection refusal must not start a removal wait: " .. event)
    end
    C_LFGList.removeListingMock = remove
end
rejectRemoval = true
submit.scripts.OnClick(submit)
assert(listingError and removals == 1 and submit.enabled and greenStatus())
rejectRemoval = false
addon.db.activities = {}
addon.SelectionChanged()
assert(find("Button", "Unlist") == submit, "the active listing can be removed without a search selection")
partialDungeons = true
submit.scripts.OnClick(submit)
assert(removals == 2 and not submit.enabled and greenStatus(), "unlisting does not require the dungeon catalog")
submit.scripts.OnClick(submit)
assert(removals == 2, "pending removal blocks duplicate requests")
active = false
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
assert(not submit:IsVisible())
partialDungeons = false
addon.db.activities = { [1] = true, [3] = true }
addon.SelectionChanged()
assert(find("Button", "List Me") == submit and submit.enabled)
assert(redStatus(), "removal restores the red indicator")
publish = C_LFGList.CreateListing
C_LFGList.CreateListing = function() return true end
assert(addon.CreateListing())
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ENTRY_CREATION_FAILED")
assert(not select(3, addon.ListingState()) and submit.enabled,
    "the next refused creation does not inherit ambiguity after confirmed removal")
C_LFGList.CreateListing = publish
table.remove(deferred, 1)()
local menuItems, menuSelected = {}, {}
local function menuItem(data)
    local options = {}
    menuItems[data] = options
    return { CreateRadio = function(_, _, selected, click, key)
        options[key] = click
        if data == "Voice chat" and selected(key) then menuSelected[key] = true end
    end }
end
local openComment
local function openOptions()
    menuSelected = {}
    gear.generator(nil, {
        CreateButton = function(_, label, click)
            assert(label ~= "Add comment…" and label ~= "Saved comment…")
            if label == "Comment…" then openComment = click end
            return menuItem(label)
        end,
        CreateDivider = function() end,
    })
end
C_Discord = { IsVoiceEnabled = function() return true end }
openOptions()
menuItems.Playstyle.Learning("Learning")
menuItems["Voice chat"].Discord("Discord")
addon.InitializeSettings()
do
    local voiceEnabled = C_Discord
    submit.scripts.OnMouseDown(submit, "LeftButton")
    C_Discord = nil
    cleared = false
    submit.scripts.OnClick(submit)
    assert(not cleared and #publications == 1, "do not submit a different voice mode after a press")
    for _, disabled in ipairs({ false, {}, { IsVoiceEnabled = function() return false end },
        { IsVoiceEnabled = function() error("unavailable") end }, { IsVoiceEnabled = function() end } }) do
        C_Discord = disabled
        openOptions()
        local options = menuItems["Voice chat"]
        assert(options.None and options.Legacy and options.Custom and not options.Discord and menuSelected.None)
        assert(addon.ListingData({}).voiceMode == Enum.LFGEntryVoiceMode.None and addon.db.listingVoice == "Discord",
            "Discord availability affects this listing, not the saved preference")
    end
    C_Discord = voiceEnabled
    openOptions()
    assert(menuItems["Voice chat"].Discord and menuSelected.Discord and not menuSelected.None
        and addon.ListingData({}).voiceMode == Enum.LFGEntryVoiceMode.Discord)
end
grouped = true
assert(not addon.CreateListing() and #publications == 1)
leader = true
finderEvents.scripts.OnEvent(finderEvents, "GROUP_ROSTER_UPDATE")
assert(find("Button", "List Party") == submit)
assert(friendly:IsVisible() and friendly.enabled)
groupSize, cleared = 5, false
local created, reason = addon.CreateListing()
assert(not created and reason:find("Your party is full", 1, true) and not cleared and #publications == 1)
do
    local info, clear = C_LFGList.GetActivityInfoTable, C_LFGList.ClearCreationTextFields
    groupSize = nil
    local ok, message = addon.CreateListing()
    assert(not ok and message == "Could not verify an open slot in your party." and not cleared,
        "unreadable group size must not clear a draft or send a request")
    groupSize = 2
    addon.Refresh()
    submit.scripts.OnMouseDown(submit, "LeftButton")
    groupSize = 5
    local limit = 0
    C_LFGList.GetActivityInfoTable = function(id)
        local row = info(id)
        if row then row.maxNumPlayers = limit end
        return row
    end
    finderEvents.scripts.OnEvent(finderEvents, "GROUP_ROSTER_UPDATE")
    submit.scripts.OnClick(submit, "LeftButton")
    assert(not cleared and #publications == 1, "a five-seat party cannot use a lost limit to post while full")
    groupSize = 2
    local selected = addon.SelectedActivities()
    assert(addon.CanCreateListing(selected, true), "a supplied zero limit is distinct from missing data")
    limit = nil
    assert(not addon.CreateListing() and not cleared and #publications == 1)
    limit = 5
    C_LFGList.ClearCreationTextFields = function()
        clear()
        finderEvents.scripts.OnEvent(finderEvents, "GROUP_LEFT", LE_PARTY_CATEGORY_HOME)
        finderEvents.scripts.OnEvent(finderEvents, "GROUP_JOINED", LE_PARTY_CATEGORY_HOME)
    end
    assert(not addon.CreateListing() and cleared and #publications == 1,
        "a native callback cannot transfer a listing request to a replacement party")
    cleared = false
    C_LFGList.ClearCreationTextFields = function()
        clear()
        groupSize = nil
    end
    assert(not addon.CreateListing() and cleared and #publications == 1,
        "group size must still be known after a native callback")
    C_LFGList.GetActivityInfoTable, C_LFGList.ClearCreationTextFields = info, clear
end
groupSize = 2
friendly:SetChecked(false)
friendly.scripts.OnClick(friendly)
submit.scripts.OnClick(submit)
assert(#publications == 2)
assert(publications[2].generalPlaystyle == Enum.LFGEntryGeneralPlaystyle.Learning)
assert(publications[2].voiceMode == Enum.LFGEntryVoiceMode.Discord)
assert(publications[2].newPlayerFriendly == false)

active = true
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
leader = false
finderEvents.scripts.OnEvent(finderEvents, "GROUP_ROSTER_UPDATE")
assert(find("Button", "Listed") == submit and not submit.enabled and greenStatus())
submit.scripts.OnClick(submit)
assert(removals == 2, "party members cannot remove the leader's listing")
leader = true
finderEvents.scripts.OnEvent(finderEvents, "GROUP_ROSTER_UPDATE")
submit.scripts.OnClick(submit)
assert(removals == 3)
deferred[#deferred]()
assert(find("Button", "Unlist") == submit and submit.enabled and greenStatus(), "unconfirmed removal can be retried")
submit.scripts.OnClick(submit)
assert(removals == 4)
active = false
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
assert(find("Button", "List Party") == submit and redStatus())
active, grouped = false, false
local nativeActivities, focused, style, nativeCategory = {}, false, nil, nil
local nativeComment, commentChanged, nativeHidden, nativeShown = ""
local postedEntryComment = ""
C_LFGList.GetActiveEntryInfo = function()
    if active then return { newPlayerFriendly = true, comment = postedEntryComment } end
end
local viewVisible = true
local enforceStockActivityReads = false
local edit = {
    IsEnabled = function() return true end,
    SetFocus = function() focused = true end,
    ClearFocus = function() focused = false end,
    GetText = function() return nativeComment end,
    HookScript = function(_, event, callback) assert(event == "OnTextChanged"); commentChanged = callback end,
}
local nativeView = {
    IsShown = function() return true end,
    IsVisible = function() return viewVisible end,
    HookScript = function(_, event, callback)
        if event == "OnShow" then nativeShown = callback
        else assert(event == "OnHide"); nativeHidden = callback end
    end,
    Comment = { EditBox = edit },
}
LFGListingFrame = {
    IsVisible = function() return true end,
    LoadActiveEntry = function() if active then nativeComment = postedEntryComment end end,
    LoadSoloRoles = function() end,
    UpdatePostButtonEnableState = function(self)
        if enforceStockActivityReads and grouped and self.dirty then
            for _, id in ipairs(nativeActivities) do
                assert(C_LFGList.GetActivityInfoTable(id).maxNumPlayers,
                    "the stock party Post recheck requires complete selected activity details")
            end
        end
        if self.PostButton then self.PostButton:SetEnabled(self.dirty == true and (active or self:IsAnyActivitySelected())) end
    end,
    UpdateBackButtonEnableState = function(self) self.BackButton:SetEnabled(self.activitiesView == true) end,
    RemoveListing = function() C_LFGList.RemoveListing() end,
    activitiesView = true,
    activities = {},
    selectedActivities = 0,
    IsAnyActivitySelected = function() return #nativeActivities > 0 end,
    IsActivitySelected = function(_, id)
        for _, selected in ipairs(nativeActivities) do if selected == id then return true end end
    end,
    GetCategorySelection = function() return nativeCategory end,
    ClearCategorySelection = function(self) self:SetCategorySelection(nil) end,
    SetDirty = function(self, dirty)
        self.dirty = dirty
        if enforceStockActivityReads then self:UpdatePostButtonEnableState() end
    end,
    SetAllActivities = function(self, selected)
        assert(not selected)
        if enforceStockActivityReads then self:UpdatePostButtonEnableState() end
        self.selectedActivities = self.selectedActivities - #nativeActivities
        nativeActivities = {}
        for id in pairs(self.activities) do self.activities[id] = false end
    end,
    SetCategorySelection = function(self, category)
        if enforceStockActivityReads and category then
            for _, id in ipairs(C_LFGList.GetAvailableActivities(category)) do
                assert(C_LFGList.GetActivityInfoTable(id).minLevelSuggestion,
                    "the stock category change reads each available activity")
            end
        end
        nativeCategory = category
        nativeActivities = {}
        self.activities = {}
        if enforceStockActivityReads and category and C_LFGList.GetAvailableActivityGroups then
            local groups = {}
            for _, group in ipairs(C_LFGList.GetAvailableActivityGroups(category)) do
                local activities = LFGUtil_GetFilteredActivities(category, group)
                if #activities > 0 then
                    local name, order = C_LFGList.GetActivityGroupInfo(group)
                    groups[#groups + 1] = { name = name, order = order }
                    local rows = {}
                    for _, id in ipairs(activities) do rows[#rows + 1] = C_LFGList.GetActivityInfoTable(id) end
                    table.sort(rows, function(left, right) return left.orderIndex < right.orderIndex end)
                end
            end
            table.sort(groups, function(left, right)
                if left.order ~= right.order then return left.order < right.order end
                return left.name < right.name
            end)
        end
    end,
    SetActivity = function(self, id, selected)
        if selected then
            nativeActivities[#nativeActivities + 1] = id
            self.activities[id] = true
            self.selectedActivities = self.selectedActivities + 1
            self.dirty = true
        end
        self:UpdatePostButtonEnableState()
    end,
    ActivityView = nativeView,
    voiceMode = Enum.LFGEntryVoiceMode.Legacy,
    NewPlayerFriendlyButton = { CheckButton = {
        GetChecked = function() return nativeView.friendly == true end,
        SetChecked = function(_, value) nativeView.friendly = value end,
    } },
}
function LFGVanilla_ToggleFrame() end
function LFGParentFrameTab1_OnClick() end
function LFGListingActivityView_UpdateActivities() end
function LFGListingActivityView_OnPlayStyleSelectedInternal(view, value)
    view.generalPlaystyle, style = value, value
end
local actualComment = CreateFrame("ScrollFrame", nil, LFGParentFrame)
actualComment.EditBox = edit
actualComment:SetFrameLevel(8)
actualComment:SetPoint("BOTTOM", 0, 42)
local actualPost = CreateFrame("Button", nil, LFGParentFrame)
actualPost:SetFrameLevel(4)
actualPost:SetPoint("BOTTOMRIGHT", -24, 19)
actualPost:SetText("List Self")
function actualPost:HasScript(name) return name == "PreClick" end
local nativePostClicks = 0
local refuseNativePost = false
local nativePostEffect
local nativePost = function()
    nativePostClicks = nativePostClicks + 1
    if refuseNativePost then finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ENTRY_CREATION_FAILED") end
    if nativePostEffect then nativePostEffect() end
end
actualPost:SetScript("OnClick", nativePost)
local function clickNativePost()
    if actualPost.enabled == false then return end
    if actualPost.scripts.PreClick then actualPost.scripts.PreClick(actualPost) end
    actualPost.scripts.OnClick(actualPost)
end
nativeView.Comment = actualComment
LFGListingFrame.PostButton = actualPost
local actualBack = CreateFrame("Button", nil, LFGParentFrame)
LFGListingFrame.BackButton = actualBack
local backNavigations = 0
actualBack:SetScript("OnClick", function()
    if active then LFGListingFrame:RemoveListing() else backNavigations = backNavigations + 1 end
end)
local function clickNativeBack()
    if actualBack.enabled ~= false then actualBack.scripts.OnClick(actualBack) end
end
C_LFGList.ClearCreationTextFields = function()
    cleared = true
    nativeComment = ""
end

local function assertInline()
    assert(find("FontString", "Listing comment") and not submit:IsVisible())
    assert(actualComment:GetFrameStrata() == "DIALOG" and actualPost:GetFrameStrata() == "DIALOG")
    local composer = actualComment.TOPLEFT[1]
    assert(composer:IsVisible() and actualComment.TOPRIGHT[1] == composer)
    assert(actualComment:GetFrameLevel() > composer:GetFrameLevel())
    assert(actualPost.TOPRIGHT[1] == composer and actualPost.TOPRIGHT[4] == -55)
end

local function assertRestored()
    assert(actualComment:GetFrameLevel() == 8 and actualPost:GetFrameLevel() == 4)
    assert(actualComment:GetFrameStrata() == "MEDIUM" and actualPost:GetFrameStrata() == "MEDIUM")
    local _, commentParent, _, _, commentY = actualComment:GetPoint(1)
    local _, postParent, _, _, postY = actualPost:GetPoint(1)
    assert(commentParent == LFGParentFrame and commentY == 42 and postParent == LFGParentFrame and postY == 19)
end

local settings = assert(find("Button", "Settings"))
nativeView.Comment = nil
LFGListingFrame.BackButton = nil
loader.scripts.OnEvent(loader, "ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
nativeView.Comment = actualComment
LFGListingFrame.BackButton = actualBack
loader.scripts.OnEvent(loader, "ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
assert(commentChanged, "a late comment field gets its own change handler when the Post button is already tracked")
do
    local originalHook = edit.HookScript
    edit.HookScript = function() error("duplicate text hook on a recycled editor") end
    actualComment.EditBox = { HookScript = function() end }
    loader.scripts.OnEvent(loader, "ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
    actualComment.EditBox = edit
    loader.scripts.OnEvent(loader, "ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
    edit.HookScript = originalHook
end
do
    local originalHook = actualPost.HookScript
    actualPost.HookScript = function() error("duplicate click hook on a recycled Post button") end
    LFGListingFrame.PostButton = { HasScript = function() return false end, HookScript = function() end }
    loader.scripts.OnEvent(loader, "ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
    LFGListingFrame.PostButton = actualPost
    loader.scripts.OnEvent(loader, "ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
    actualPost.HookScript = originalHook
end
LFGListingFrame:SetCategorySelection(9)
LFGListingFrame:SetActivity(5, true)
assert(actualPost.enabled)
assert(addon.CreateListing())
local pendingDirectTimer = deferred[#deferred]
assert(not actualPost.enabled, "a direct listing wait disables the stock Post button")
clickNativeBack()
assert(backNavigations == 1, "the native Back button keeps navigation available while there is no active listing")
LFGListingFrame:UpdatePostButtonEnableState()
assert(not actualPost.enabled, "stock enable refresh cannot permit a post during the direct wait")
local nativeBeforePendingClick = nativePostClicks
clickNativePost()
assert(nativePostClicks == nativeBeforePendingClick, "a stock click cannot dispatch a second listing during a direct wait")
LFGParentFrame.ListingTab.scripts.OnMouseUp(LFGParentFrame.ListingTab, "LeftButton", true)
combat = true
local setPostEnabled = actualPost.SetEnabled
actualPost.SetEnabled = function() error("the addon must defer native button changes during combat") end
loader.scripts.OnEvent(loader, "PLAYER_REGEN_DISABLED")
assert(not actualPost.enabled, "closing the addon and entering combat preserve the existing disabled state")
LFGListingFrame:SetDirty(false)
pendingDirectTimer()
assert(not actualPost.enabled, "timeout defers native button restoration until combat ends")
actualPost.SetEnabled = setPostEnabled
combat = false
loader.scripts.OnEvent(loader, "PLAYER_REGEN_ENABLED")
assert(not actualPost.enabled, "combat recovery restores stock dirty-state rules instead of enabling blindly")
SlashCmdList.PARTYFINDERFOREVER("")
LFGListingFrame:SetDirty(true)
LFGListingFrame:UpdatePostButtonEnableState()
assert(actualPost.enabled)
nativeComment = "Already submitted from the Blizzard form"
cleared = false
local stockClicks, directPublications = nativePostClicks, #publications
clickNativePost()
assert(nativePostClicks == stockClicks + 1 and not submit.enabled,
    "a stock post before ever opening the addon editor starts the shared wait")
assert(not actualPost.enabled, "a stock post also disables repeated native posts while waiting")
LFGListingFrame:UpdatePostButtonEnableState()
clickNativePost()
assert(nativePostClicks == stockClicks + 1, "repeated native posting stays blocked across stock refreshes")
assert(not addon.CreateListing() and not cleared and #publications == directPublications
    and nativeComment == "Already submitted from the Blizzard form",
    "quick listing cannot resubmit or erase the stock comment in flight")
active, postedEntryComment = true, nativeComment
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
LFGListingFrame:LoadActiveEntry()
local _, stockActive, stockWaiting = addon.ListingState()
assert(stockActive and not stockWaiting, "a stock success releases the shared wait")
assert(actualPost.enabled, "stock success restores the enabled state from native rules")
LFGListingFrame:SetAllActivities(false)
nativePostEffect = function() C_LFGList.RemoveListing() end
local removalsBeforeNative = removals
clickNativePost()
local _, _, nativeRemovalPending = addon.ListingState()
assert(nativeRemovalPending and nativeRemovalPending.kind == "remove" and not submit.enabled and not actualPost.enabled,
    "a delayed native removal reserves both listing controls")
assert(not addon.RemoveListing() and removals == removalsBeforeNative + 1,
    "addon Unlist cannot send another removal while the native removal is pending")
local firstNativeRemovalTimer = deferred[#deferred]
do
    local otherPost = CreateFrame("Button", nil, LFGParentFrame)
    otherPost.HasScript = actualPost.HasScript
    LFGListingFrame.PostButton = otherPost
    LFGListingFrame.BackButton = CreateFrame("Button", nil, LFGParentFrame)
    loader.scripts.OnEvent(loader, "ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
    assert(otherPost.enabled == false and LFGListingFrame.BackButton.enabled == false,
        "replacement controls stay locked during a native removal")
    firstNativeRemovalTimer()
    assert(otherPost.enabled and LFGListingFrame.BackButton.enabled,
        "current controls recover native permissions when the request times out")
    LFGListingFrame.PostButton, LFGListingFrame.BackButton = actualPost, actualBack
    loader.scripts.OnEvent(loader, "ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
end
assert(actualBack.enabled and actualPost.enabled, "recycled controls recover native permissions after the removal wait")
assert(submit.enabled and actualPost.enabled, "an unanswered native removal can be retried after its bounded wait")
clickNativePost()
local secondNativeRemovalTimer = deferred[#deferred]
firstNativeRemovalTimer()
assert(select(3, addon.ListingState()), "an old native removal timeout cannot release the new request")
active = false
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
secondNativeRemovalTimer()
assert(not select(3, addon.ListingState()) and submit.enabled,
    "native removal confirmation settles the wait without leaving the addon controls disabled")
active = true
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
LFGListingFrame:UpdatePostButtonEnableState()
nativePostEffect = function()
    active = false
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
end
clickNativePost()
nativePostEffect = nil
assert(not select(3, addon.ListingState()) and submit.enabled,
    "a stock removal that finishes inside its click does not start a creation wait")
active = true
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
LFGListingFrame:SetActivity(5, true)
LFGListingFrame:SetDirty(false)
LFGListingFrame:UpdateBackButtonEnableState()
local removalsBeforeBack = removals
clickNativeBack()
local _, _, backRemovalPending = addon.ListingState()
assert(backRemovalPending and backRemovalPending.kind == "remove" and not actualBack.enabled and not actualPost.enabled,
    "the native Unlist button also reserves a shared removal wait")
LFGListingFrame.PostButton = nil
LFGListingFrame:UpdateBackButtonEnableState()
assert(actualBack.enabled == false, "Unlist must stay locked even while the Post control is absent")
LFGListingFrame.BackButton = CreateFrame("Button", nil, LFGParentFrame)
loader.scripts.OnEvent(loader, "ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
assert(LFGListingFrame.BackButton.enabled == false, "a replacement Unlist button inherits the pending removal lock")
LFGListingFrame.BackButton = actualBack
LFGListingFrame.PostButton = actualPost
LFGListingFrame:UpdateBackButtonEnableState()
clickNativeBack()
assert(not addon.RemoveListing() and removals == removalsBeforeBack + 1,
    "native Unlist refreshes and repeated clicks cannot overlap its pending removal")
local backRemovalTimer = deferred[#deferred]
LFGListingFrame.activitiesView = false
backRemovalTimer()
assert(not actualBack.enabled and submit.enabled, "native Unlist restores its own view-state rule after an unanswered removal")
LFGListingFrame.activitiesView = true
LFGListingFrame:UpdateBackButtonEnableState()
clickNativeBack()
combat = true
local setBackEnabled = actualBack.SetEnabled
actualBack.SetEnabled = function() error("native Back state must be restored after combat") end
active = false
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
assert(not actualBack.enabled and not select(3, addon.ListingState()), "native Unlist restoration defers during combat")
actualBack.SetEnabled = setBackEnabled
combat = false
loader.scripts.OnEvent(loader, "PLAYER_REGEN_ENABLED")
assert(actualBack.enabled and not select(3, addon.ListingState()), "confirmed Unlist restores normal Back navigation")
active = true
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
local removalsBeforeQueue, timersBeforeQueue = removals, #deferred
C_LFGList.RemoveListing() -- Stock queue status menu calls the API directly.
local _, stillActive, queueRemoval = addon.ListingState()
assert(stillActive and queueRemoval and queueRemoval.kind == "remove" and not submit.enabled,
    "queue menu removal reserves the listing while awaiting a native outcome")
assert(not addon.RemoveListing() and removals == removalsBeforeQueue + 1 and #deferred == timersBeforeQueue + 1,
    "the addon cannot dispatch a second removal while the queue menu removal is pending")
active = false
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
assert(not select(3, addon.ListingState()) and submit.enabled)
assert(nativeComment == "Already submitted from the Blizzard form")
cleared = false
do
    LFGListingFrame:SetAllActivities(false)
    LFGListingFrame:SetDirty(false)
    nativeComment = "A programmatically loaded new draft"
    commentChanged(edit, false)
    assert(not addon.CreateListing() and not cleared and #publications == directPublications,
        "an updated comment is not stale posted text even after Blizzard resets the form flags")
    active = true
    LFGListingFrame:LoadActiveEntry()
    active = false
    LFGListingFrame:SetActivity(5, true)
end
for _, change in ipairs({"retyped", "reloaded", "replaced"}) do
    local setRoles = C_LFGListRoles.SetRoles
    C_LFGListRoles.SetRoles = function(roles, limit)
        local accepted = setRoles(roles, limit)
        if change == "replaced" then
            nativeView.Comment = {EditBox=edit}
        elseif change == "reloaded" then
            nativeComment = ""
            commentChanged(edit, false)
            nativeComment = "Already submitted from the Blizzard form"
            commentChanged(edit, false)
        else
            commentChanged(edit, true)
        end
        return accepted
    end
    assert(not addon.CreateListing() and not cleared and #publications == directPublications
        and nativeComment == "Already submitted from the Blizzard form",
        "protect the same text in a new draft when the field is " .. change)
    C_LFGListRoles.SetRoles = setRoles
    assert(not addon.CreateListing() and not cleared and #publications == directPublications,
        "retrying after " .. change .. " must not reuse the previous posted marker")
    nativeView.Comment = actualComment
    active = true
    LFGListingFrame:LoadActiveEntry()
    active = false
end
do
    local clear = C_LFGList.ClearCreationTextFields
    C_LFGList.ClearCreationTextFields = function()
        clear()
        commentChanged(edit, false)
    end
    assert(addon.CreateListing() and cleared and nativeComment == "" and #publications == directPublications + 1,
        "quick relisting clears text from a confirmed old listing while native activities remain selected")
    C_LFGList.ClearCreationTextFields = clear
end
directPublications = #publications
active = true
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
active = false
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
LFGListingFrame:SetAllActivities(false)

LFGListingFrame:SetCategorySelection(9)
nativeComment = "Unrelated Blizzard draft"
commentChanged(edit, true)
-- A result can arrive before the stock frame has replaced its text.
active = true
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
active = false
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
-- The stock listing's OnShow recomputes dirty from its empty selection.
LFGListingFrame:SetDirty(false)
cleared = false
assert(not addon.CreateListing() and not cleared and nativeComment == "Unrelated Blizzard draft",
    "reopening the stock form preserves newly typed comments even when its dirty flag resets")
do
    local writes = roleWrites
    nativeView.Comment = {}
    local accepted, reason = addon.CreateListing()
    nativeView.Comment = actualComment
    assert(accepted == false and reason and not cleared and roleWrites == writes and #publications == directPublications
        and nativeComment == "Unrelated Blizzard draft",
        "a temporarily missing native editor must not turn a typed comment into a blank quick listing")
end
assert(not addon.db.listingComment, "typing in the stock form does not replace the addon draft")
LFGListingFrame:SetActivity(5, true)
local writesBeforeSettings = roleWrites
settings.scripts.OnClick()
assert(nativeCategory == 9 and nativeActivities[1] == 5 and nativeComment == "Unrelated Blizzard draft")
assert(roleWrites == writesBeforeSettings and find("Button", "Open Blizzard form"),
    "visiting Settings preserves an unrelated Blizzard draft")
do
    local selectTab, visible = LFGParentFrameTab1_OnClick, LFGListingFrame.IsVisible
    LFGListingFrame.IsVisible = function() return false end
    for _, fail in ipairs({ true, false }) do
        LFGParentFrameTab1_OnClick = function() if fail then error("tab unavailable") end end
        listingError = nil
        find("Button", "Open Blizzard form").scripts.OnClick()
        assert(settings:IsVisible() and listingError and nativeCategory == 9 and nativeActivities[1] == 5
            and nativeComment == "Unrelated Blizzard draft", "do not lose a foreign draft on a failed tab switch")
    end
    listingError = nil
    LFGParentFrameTab1_OnClick, LFGListingFrame.IsVisible = selectTab, visible
end
combat = true
loader.scripts.OnEvent(loader, "PLAYER_REGEN_DISABLED")
find("Button", "Open Blizzard form").scripts.OnClick()
assert(settings:IsVisible(), "combat must not hand off an unrelated draft to the native form")
combat = false
loader.scripts.OnEvent(loader, "PLAYER_REGEN_ENABLED")
assert(find("Button", "Players")).scripts.OnClick()
LFGListingFrame:SetAllActivities(false)
LFGListingFrame:ClearCategorySelection()
LFGListingFrame:SetDirty(false)
nativeComment = ""
C_LFGListRoles.SetRoles({ tank = false, healer = true, dps = false }, false)

partialDungeons = true
settings.scripts.OnClick()
assertRestored()
assert(find("FontString", "Wait for the dungeon list to load before listing.")
    and not find("Button", "Open comment field") and nativeCategory == nil,
    "settings waits for all selected dungeons before borrowing the native form")
partialDungeons = false
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
assert(find("Button", "Open comment field"), "the comment form becomes available when the catalog recovers")
find("Button", "Players").scripts.OnClick()

do
    local before = removals
    for _, state in ipairs({ true, false }) do
        assert(submit.enabled and submit.label == (state and "List Me" or "Unlist"))
        if submit.scripts.OnMouseDown then submit.scripts.OnMouseDown(submit, "LeftButton") end
        active = state
        finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
        submit.scripts.OnClick(submit, "LeftButton")
        assert(removals == before and #publications == directPublications and not select(3, addon.ListingState()),
            "a held listing button cannot switch between publishing and unlisting on release")
    end
end

do
    local setRoles, clearFields = C_LFGListRoles.SetRoles, C_LFGList.ClearCreationTextFields
    for _, stage in ipairs({ "roles", "clear" }) do
        for _, change in ipairs({ "draft", "permissions", "active", "roles", "blocked", "preferences" }) do
            local voice = addon.db.listingVoice
            local function interrupt()
                if change == "draft" then
                    nativeComment = "New Blizzard draft"
                    commentChanged(edit, true)
                    LFGListingFrame:SetDirty(true)
                elseif change == "permissions" then
                    grouped, leader = true, false
                    finderEvents.scripts.OnEvent(finderEvents, "GROUP_ROSTER_UPDATE")
                elseif change == "roles" then
                    setRoles({ tank = false, healer = false, dps = true }, false)
                elseif change == "blocked" then
                    finderEvents.scripts.OnEvent(finderEvents, "ADDON_ACTION_BLOCKED", "PartyFinderForever", "UNKNOWN()")
                elseif change == "preferences" then
                    addon.db.listingVoice = voice == "Custom" and "None" or "Custom"
                else
                    active = true
                    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
                end
            end
            cleared = false
            C_LFGListRoles.SetRoles = function(selection, limit)
                local ok = setRoles(selection, limit)
                if stage == "roles" and selection.tank then interrupt() end
                return ok
            end
            C_LFGList.ClearCreationTextFields = function()
                clearFields()
                if stage == "clear" then interrupt() end
            end
            local accepted, reason = addon.CreateListing()
            assert(accepted == false and reason and #publications == directPublications and not select(3, addon.ListingState()),
                "quick listing must recheck " .. change .. " after " .. stage)
            assert(cleared == (stage == "clear"), "a superseded role change must not clear the stock fields")
            if change == "draft" then assert(nativeComment == "New Blizzard draft") end
            if change == "roles" then assert(nativeRoles.dps, "a more recent role choice survives") end
            addon.db.listingVoice = voice
            C_LFGListRoles.SetRoles, C_LFGList.ClearCreationTextFields = setRoles, clearFields
            active, grouped, leader, nativeComment = false, false, true, ""
            LFGListingFrame:SetDirty(false)
            setRoles({ tank = false, healer = true, dps = false }, false)
        end
    end
end

do
    local clear, publish = C_LFGList.ClearCreationTextFields, C_LFGList.CreateListing
    local first = C_LFGList.GetActivityInfoTable(1)
    local oldOrder, sent = first.orderIndex
    C_LFGList.ClearCreationTextFields = function()
        clear()
        first.orderIndex = 1
        finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
        assert(addon.SelectedActivities()[1].id == 3)
    end
    C_LFGList.CreateListing = function(data) sent = data.activityIDs; return false end
    addon.CreateListing()
    assert(sent and #sent == 2 and sent[1] == 1 and sent[2] == 3,
        "resorting the same dungeons must not cancel a valid submit or change the outgoing order")
    first.orderIndex = oldOrder
    C_LFGList.ClearCreationTextFields, C_LFGList.CreateListing = clear, publish
end
for _, missing in ipairs({ "view", "comment", "edit", "incomplete edit", "edit hook", "post hook", "post" }) do
    local writes = roleWrites
    if missing == "view" then LFGListingFrame.ActivityView = nil
    elseif missing == "comment" then nativeView.Comment = nil
    elseif missing == "edit" then nativeView.Comment = {}
    elseif missing == "incomplete edit" then nativeView.Comment = { EditBox = { GetText = edit.GetText } }
    elseif missing == "edit hook" then nativeView.Comment = { EditBox = { GetText = edit.GetText, IsEnabled = edit.IsEnabled } }
    elseif missing == "post hook" then LFGListingFrame.PostButton = {}
    else LFGListingFrame.PostButton = nil end
    settings.scripts.OnClick()
    addon.Refresh()
    assert(find("FontString", "WoW's comment field is unavailable.") and nativeCategory == nil and roleWrites == writes,
        "missing native " .. missing .. " leaves roles and activity selection alone")
    LFGListingFrame.ActivityView = nativeView
    nativeView.Comment = actualComment
    LFGListingFrame.PostButton = actualPost
    addon.Refresh()
    assert(find("Button", "Open comment field") and nativeCategory == nil and roleWrites == writes,
        "late native " .. missing .. " offers a retry without mutating selections")
    find("Button", "Players").scripts.OnClick()
end

settings.scripts.OnClick()
assertInline()
assert(not focused and not addon.db.listingComment and #publications == directPublications,
    "the real field is present on first opening Settings without a saved draft")
LFGListingFrame.PostButton = nil
addon.Refresh()
assertRestored()
assert(not find("Button", "Open comment field"), "wait for the native post button before retrying")
LFGListingFrame.PostButton = actualPost
addon.Refresh()
find("Button", "Open comment field").scripts.OnClick()
assertInline()
edit:ClearFocus()
assert(nativeActivities[1] == 1 and nativeActivities[2] == 3)
assert(sentRoles.tank and not sentRoles.healer and not sentRoles.dps)
assert(style == Enum.LFGEntryGeneralPlaystyle.Learning and LFGListingFrame.voiceMode == Enum.LFGEntryVoiceMode.Discord)
do
    local function typeWithoutReadableText()
        nativeComment = nil
        commentChanged(edit, true)
    end
    local function reopenAfterForeignForm()
        LFGListingFrame:SetAllActivities(false)
        LFGListingFrame:ClearCategorySelection()
        LFGListingFrame:SetDirty(false)
        LFGListingActivityView_OnPlayStyleSelectedInternal(nativeView, nil)
        LFGListingFrame.voiceMode = Enum.LFGEntryVoiceMode.Legacy
        LFGListingFrame.NewPlayerFriendlyButton.CheckButton:SetChecked(false)
        nativeComment = ""
        C_LFGListRoles.SetRoles({ tank = false, healer = true, dps = false }, false)
        settings.scripts.OnClick()
        assertInline()
    end
    local recycledView = setmetatable({ IsVisible = function() return true end }, { __index = nativeView })
    LFGListingFrame.ActivityView = recycledView
    viewVisible = false
    nativeComment = "Shared text"
    commentChanged(edit, true)
    assert(addon.db.listingComment == nativeComment, "a recycled editor reads visibility from the current view")
    LFGListingFrame.ActivityView = nativeView
    viewVisible = true
    actualComment.EditBox = { GetText = edit.GetText }
    addon.Refresh()
    assertRestored()
    find("Button", "Players").scripts.OnClick()
    assert(nativeComment == "Shared text" and #nativeActivities == 2,
        "a replacement edit box owns its draft even when its text matches the borrowed field")
    actualComment.EditBox = edit
    addon.db.listingComment = nil
    reopenAfterForeignForm()

    typeWithoutReadableText()
    assert(not addon.db.listingComment)
    nativeComment = "The native draft became readable."
    addon.Refresh()
    assert(addon.db.listingComment == nativeComment, "an owned native user edit is saved when its read recovers")
    typeWithoutReadableText()
    nativeComment = ""
    addon.Refresh()
    assert(not addon.db.listingComment, "an empty recovered user edit clears the saved draft")

    typeWithoutReadableText()
    nativeComment = "The stock form replaced the text."
    commentChanged(edit, false)
    addon.Refresh()
    assert(not addon.db.listingComment, "a later programmatic replacement is never saved as the user's edit")

    typeWithoutReadableText()
    nativeComment = "Read just before closing."
    local clearNativeFocus = edit.ClearFocus
    edit.ClearFocus = function() error("scripted native focus is forbidden") end
    find("Button", "Players").scripts.OnClick()
    edit.ClearFocus = clearNativeFocus
    assertRestored()
    assert(addon.db.listingComment == "Read just before closing." and nativeComment == "",
        "closing recovers the owned readable draft before releasing its native form")
    addon.db.listingComment = nil
    settings.scripts.OnClick()
    assertInline()

    typeWithoutReadableText()
    find("Button", "Players").scripts.OnClick()
    assertRestored()
    nativeComment = "Read after closing."
    addon.Refresh()
    assert(addon.db.listingComment == "Read after closing." and nativeComment == "" and nativeCategory == nil,
        "an unreadable edit remains recoverable through deferred restoration")
    addon.db.listingComment = nil
    settings.scripts.OnClick()
    assertInline()

    for _, hidden in ipairs({
        { C_LFGList, "HasActiveEntryInfo" },
        { C_LFGListRoles, "GetRoles" },
        { LFGListingFrame, "GetCategorySelection", "unreadable category" },
    }) do
        typeWithoutReadableText()
        find("Button", "Players").scripts.OnClick()
        nativeComment = "Read before the form state recovered."
        local container, key, placeholder = hidden[1], hidden[2], hidden[3]
        local originalRead = container[key]
        container[key] = function() return placeholder end
        addon.Refresh()
        assert(not addon.db.listingComment and nativeComment == "Read before the form state recovered.")
        container[key] = originalRead
        addon.Refresh()
        assert(addon.db.listingComment == "Read before the form state recovered." and nativeComment == "" and nativeCategory == nil,
            "restoration waits for the remaining form reads before saving the now-readable edit")
        addon.db.listingComment = nil
        settings.scripts.OnClick()
        assertInline()
    end

    for _, control in ipairs({ "comment", "post", "missing post" }) do
        for _, transition in ipairs({ "inline", "deferred", "unreadable" }) do
            local shared = "Shared text in a recycled edit box"
            if transition == "unreadable" then
                typeWithoutReadableText()
            else
                nativeComment = shared
                commentChanged(edit, true)
                assert(addon.db.listingComment == shared)
            end
            if transition == "deferred" then active = nil end
            if transition ~= "inline" then find("Button", "Players").scripts.OnClick() end
            local writes = roleWrites
            if control == "comment" then
                nativeView.Comment = { EditBox = edit }
            elseif control == "post" then
                LFGListingFrame.PostButton = CreateFrame("Button", nil, LFGParentFrame)
                LFGListingFrame.PostButton.HasScript = actualPost.HasScript
            else
                LFGListingFrame.PostButton = nil
            end
            active, nativeComment = false, shared
            addon.Refresh()
            assertRestored()
            if transition == "inline" then find("Button", "Players").scripts.OnClick() end
            assert(nativeComment == shared and #nativeActivities == 2 and roleWrites == writes,
                transition .. " cleanup must preserve the new form with " .. control .. " and identical text")
            if transition == "unreadable" then
                assert(not addon.db.listingComment, "a recycled field must not supply a previously unreadable edit")
            end
            nativeView.Comment, LFGListingFrame.PostButton = actualComment, actualPost
            addon.db.listingComment = nil
            reopenAfterForeignForm()
        end
    end

    for _, fromUser in ipairs({ false, true }) do
        typeWithoutReadableText()
        find("Button", "Players").scripts.OnClick()
        nativeComment = "Stock replaced the closed editor's text."
        commentChanged(edit, fromUser)
        addon.Refresh()
        assert(not addon.db.listingComment and nativeComment == "Stock replaced the closed editor's text.",
            "deferred recovery cannot save or clear later edits outside the embedded editor")
        reopenAfterForeignForm()
    end

    typeWithoutReadableText()
    nativeCategory, nativeComment = 9, "Text from another native form."
    addon.Refresh()
    assertRestored()
    assert(not addon.db.listingComment and nativeComment == "Text from another native form.",
        "ownership loss discards the unreadable edit without saving or clearing foreign text")
    find("Button", "Players").scripts.OnClick()
    reopenAfterForeignForm()
end
nativeComment = "First run, please wait for mana."
commentChanged(edit, true)
local savedDraft = nativeComment
assert(addon.db.listingComment == savedDraft)
do
    local first = C_LFGList.GetActivityInfoTable(1)
    first.orderIndex = 1
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
    assert(addon.SelectedActivities()[1].id == 3)
    assert(nativeComment == savedDraft and addon.db.listingComment == savedDraft,
        "reordering the same dungeons must not discard a native comment")
    assertInline()
    first.orderIndex = 0
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
    assertInline()
end
do
    local enabled = edit.IsEnabled
    partialDungeons = true
    edit.IsEnabled = function() return false end
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
    assertInline()
    viewVisible = false
    nativeHidden()
    local finishHide = table.remove(deferred)
    viewVisible = true
    nativeShown()
    finishHide()
    assertInline()
    assert(not actualPost.enabled and nativeComment == savedDraft)
    partialDungeons = false
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
    assertInline()
    assert(not actualPost.enabled and nativeComment == savedDraft, "the field can recover after the catalog")
    edit.IsEnabled = enabled
    LFGListingFrame:UpdatePostButtonEnableState()
    assertInline()
    assert(actualPost.enabled and nativeComment == savedDraft, "keep the draft through a delayed editor refresh")
end
partialDungeons = true
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
assertInline()
assert(not actualPost.enabled and nativeComment == savedDraft and #nativeActivities == 2)
LFGListingFrame:UpdatePostButtonEnableState()
assert(not actualPost.enabled, "a native enable-state update cannot bypass the catalog lock")
local clicksBeforePartialRead = nativePostClicks
clickNativePost()
assert(nativePostClicks == clicksBeforePartialRead, "a mounted draft cannot post while the catalog is incomplete")
partialDungeons = false
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
assertInline()
assert(actualPost.enabled and nativeComment == savedDraft,
    "recovery unlocks the same form without losing the typed draft")
do
    local writes = roleWrites
    SlashCmdList.PARTYFINDERFOREVER("settings")
    assertInline()
    assert(nativeComment == savedDraft and #nativeActivities == 2 and roleWrites == writes,
        "reopening the same Settings panel keeps the typed draft and the current choices")
end
actualComment:ClearAllPoints()
actualComment:SetPoint("BOTTOM", 0, 42)
nativeShown()
assertInline()

assert(find("Button", "Players")).scripts.OnClick()
assertRestored()
assert(submit:IsVisible() and not focused)
assert(nativeCategory == nil and #nativeActivities == 0 and not LFGListingFrame.dirty and nativeComment == "")
assert(LFGListingFrame.selectedActivities == 0, "restoring the blank category must also release its activity count")
assert(nativeRoles.healer and not nativeRoles.tank and style == nil
    and LFGListingFrame.voiceMode == Enum.LFGEntryVoiceMode.Legacy, "abandoning the editor restores the borrowed native state")

do
    local listing = LFGListingFrame
    for _, what in ipairs({ "counter", "selected" }) do
        settings.scripts.OnClick()
        assertInline()
        local count, fn = listing.selectedActivities, listing.IsAnyActivitySelected
        listing:ClearCategorySelection()
        if what == "counter" then
            listing.selectedActivities = nil
        else
            listing.IsAnyActivitySelected = function() return nil end
        end
        local writes = roleWrites
        find("Button", "Players").scripts.OnClick()
        assertRestored()
        assert(roleWrites == writes, "unreadable selection cannot be considered safely cleared")
        listing.selectedActivities, listing.IsAnyActivitySelected = count, fn
        addon.Refresh()
        assert(listing.selectedActivities == 0 and nativeRoles.healer and not nativeRoles.tank
            and listing.voiceMode == Enum.LFGEntryVoiceMode.Legacy, "recover selection after Blizzard provides " .. what)
    end
end

grouped, leader, enforceStockActivityReads = true, true, true
local getAvailable = C_LFGList.GetAvailableActivities
for _, replace in ipairs({ true, false }) do
    local original = LFGListingFrame.SetActivity
    LFGListingFrame.SetActivity = function(self, ...)
        LFGListingFrame.SetActivity = original
        original(self, ...)
        active = nil
    end
    settings.scripts.OnClick()
    assertRestored()
    if replace then
        LFGListingFrame:SetAllActivities(false)
        LFGListingFrame:SetActivity(2, true)
    end
    active = false
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
    find("Button", "Players").scripts.OnClick()
    if replace then
        assert(nativeCategory == addon.dungeonCategory and #nativeActivities == 1 and nativeActivities[1] == 2
            and LFGListingFrame.dirty, "a deferred partial rollback must recognize a different selection of the same size")
        LFGListingFrame:SetAllActivities(false)
        LFGListingFrame:ClearCategorySelection()
        LFGListingFrame:SetDirty(false)
    else
        assert(nativeCategory == nil and LFGListingFrame.selectedActivities == 0,
            "a deferred partial rollback still releases an unchanged selection")
    end
end
for _, step in ipairs({
    { LFGListingFrame, "SetActivity" },
    { _G, "LFGListingActivityView_OnPlayStyleSelectedInternal" },
    { LFGListingFrame.NewPlayerFriendlyButton.CheckButton, "SetChecked" },
}) do
    local owner, method = unpack(step)
    local original = owner[method]
    local oldVoice, oldFriendly, oldStyle = LFGListingFrame.voiceMode, nativeView.friendly, style
    owner[method] = function(...)
        owner[method] = original
        original(...)
        active = nil
    end
    settings.scripts.OnClick()
    assertRestored()
    assert(active == nil and nativeCategory == addon.dungeonCategory)
    if method == "SetActivity" then
        LFGListingActivityView_OnPlayStyleSelectedInternal(nativeView, Enum.LFGEntryGeneralPlaystyle.Expert)
    end
    -- Matching the planned option does not imply the addon got to write it.
    LFGListingFrame.voiceMode = Enum.LFGEntryVoiceMode.Discord
    nativeView.friendly = true
    active = false
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
    find("Button", "Players").scripts.OnClick()
    assert(not nativeCategory and #nativeActivities == 0)
    local expectedVoice = method == "SetChecked" and oldVoice or Enum.LFGEntryVoiceMode.Discord
    local expectedStyle = method == "SetActivity" and Enum.LFGEntryGeneralPlaystyle.Expert or oldStyle
    assert(style == expectedStyle and LFGListingFrame.voiceMode == expectedVoice and nativeView.friendly,
        "partial cleanup restores only options actually written and still owned after " .. method)
    LFGListingActivityView_OnPlayStyleSelectedInternal(nativeView, oldStyle)
    LFGListingFrame.voiceMode, nativeView.friendly = oldVoice, oldFriendly
end
do
    local original = LFGListingFrame.SetActivity
    LFGListingFrame.SetActivity = function(self, id, ...)
        if id == 3 then partialDungeons = true end
        return original(self, id, ...)
    end
    settings.scripts.OnClick()
    assertRestored()
    partialDungeons = false
    LFGListingFrame.SetActivity = original
    find("Button", "Players").scripts.OnClick()
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
    assert(nativeCategory == nil and LFGListingFrame.selectedActivities == 0 and not LFGListingFrame.dirty,
        "a setter can update its selection before failing to read the new dungeon")
    settings.scripts.OnClick()
    assertInline()
    find("Button", "Players").scripts.OnClick()
    assertRestored()
end
for _, withdrawn in ipairs({ false, true }) do
    settings.scripts.OnClick()
    assertInline()
    nativeComment = "Keep this until the native catalogue recovers."
    commentChanged(edit, true)
    partialDungeons = true
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
    assertInline()
    assert(not actualPost.enabled)
    if withdrawn then
        C_LFGList.GetAvailableActivities = function(...)
            local available = {}
            for _, id in ipairs(getAvailable(...)) do
                if id ~= 3 then available[#available + 1] = id end
            end
            return available
        end
        finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
    end
    find("Button", "Players").scripts.OnClick()
    assertRestored()
    assert(nativeComment == "" and nativeCategory == nil and #nativeActivities == 0,
        "grouped cleanup releases the borrowed draft even with an unreadable or withdrawn dungeon")
    C_LFGList.GetAvailableActivities, partialDungeons = getAvailable, false
end
grouped, enforceStockActivityReads = false, false
addon.db.listingComment = savedDraft

local getInfo, getCategory = C_LFGList.GetActivityInfoTable, C_LFGList.GetLfgCategoryInfo
local getGroups, getGroupInfo = C_LFGList.GetAvailableActivityGroups, C_LFGList.GetActivityGroupInfo
local getFilteredActivities = LFGUtil_GetFilteredActivities
local otherCategoryReady = true
local otherGroupReady = true
local otherGroupActivitiesReady = true
local otherGroupOrderReady = true
local showOtherGroup = true
C_LFGList.GetLfgCategoryInfo = function() return {} end
C_LFGList.GetAvailableActivityGroups = function(category) return category == 9 and { 10, 11 } or {} end
C_LFGList.GetActivityGroupInfo = function(group)
    if group == 10 or otherGroupReady then return "Category group " .. group, group end
end
C_LFGList.GetAvailableActivities = function(category, group, ...)
    if category == 9 then
        if group == 11 and not otherGroupActivitiesReady then return end
        if group == 0 then return {} end
        if group == 10 then return { 90 } end
        if group == 11 then return { 91, 92 } end
        return { 90, 91, 92 }
    end
    return getAvailable(category, group, ...)
end
C_LFGList.GetActivityInfoTable = function(id)
    if id < 90 or id > 92 then return getInfo(id) end
    if otherCategoryReady then
        return { minLevelSuggestion = 0, maxLevelSuggestion = 0, maxNumPlayers = 0, fullName = "Activity " .. id,
            orderIndex = (id ~= 92 or otherGroupOrderReady) and id or nil }
    end
end
LFGUtil_GetFilteredActivities = function(category, group)
    if group == 11 and not showOtherGroup then return {} end
    local activities = C_LFGList.GetAvailableActivities(category, group)
    for _, id in ipairs(activities) do
        assert(C_LFGList.GetActivityInfoTable(id).minLevelSuggestion, "stock level filtering can read all activity rows")
    end
    return activities
end
enforceStockActivityReads = true
-- Restoration needs a positive readback even if the native setter returned normally.
do
    local listing = LFGListingFrame
    local friendly = listing.NewPlayerFriendlyButton.CheckButton
    local previousStyle, previousVoice, previousFlag = nativeView.generalPlaystyle, listing.voiceMode, nativeView.friendly
    for _, step in ipairs({
        {listing, "SetDirty"}, {listing, "SetAllActivities"}, {listing, "SetCategorySelection"},
        {_G, "LFGListingActivityView_OnPlayStyleSelectedInternal"}, {friendly, "SetChecked"},
    }) do
        for _, fault in ipairs({"error", "unchanged", "after"}) do
            local owner, key = unpack(step)
            local original, attempts = owner[key], 0
            listing:SetCategorySelection(9)
            LFGListingActivityView_OnPlayStyleSelectedInternal(nativeView, Enum.LFGEntryGeneralPlaystyle.Expert)
            listing.voiceMode, nativeView.friendly = Enum.LFGEntryVoiceMode.Custom, true
            settings.scripts.OnClick()
            assertInline()
            owner[key] = function(...)
                attempts = attempts + 1
                if fault == "after" then
                    original(...)
                elseif attempts == 3 then
                    return original(...)
                elseif fault == "unchanged" then
                    return
                end
                error("injected failure in " .. key)
            end
            find("Button", "Players").scripts.OnClick()
            for _ = 1, 8 do addon.Refresh() end
            owner[key] = original
            assert(attempts == (fault == "after" and 1 or 3) and not listing.dirty
                and nativeCategory == 9 and #nativeActivities == 0 and nativeView.friendly
                and listing.voiceMode == Enum.LFGEntryVoiceMode.Custom and style == Enum.LFGEntryGeneralPlaystyle.Expert,
                key .. " did not settle after " .. fault .. " (" .. attempts .. " attempts)")
        end
    end
    local getCategorySelection, setCategorySelection = listing.GetCategorySelection, listing.SetCategorySelection
    local accessible, hidden = canaccessvalue, {}
    canaccessvalue = function(value) return value ~= hidden and accessible(value) end
    for _, delayed in ipairs({ true, false }) do
        listing:SetCategorySelection(9)
        listing.voiceMode, nativeView.friendly = Enum.LFGEntryVoiceMode.Custom, true
        settings.scripts.OnClick()
        assertInline()
        local pendingRead, attempts = false, 0
        listing.GetCategorySelection = function(self)
            if pendingRead then pendingRead = false; return hidden end
            return getCategorySelection(self)
        end
        listing.SetCategorySelection = function(self, category)
            attempts = attempts + 1
            pendingRead = true
            if delayed then setCategorySelection(self, category) end
        end
        local badDropdown = { GenerateMenu = function() error("refresh interrupted") end }
        nativeView.PlayStyleDropdown, nativeView.VoiceChatDropdown = badDropdown, badDropdown
        find("Button", "Players").scripts.OnClick()
        for _ = 1, 24 do addon.Refresh() end
        nativeView.PlayStyleDropdown, nativeView.VoiceChatDropdown = nil, nil
        listing.GetCategorySelection, listing.SetCategorySelection = getCategorySelection, setCategorySelection
        assert(attempts == (delayed and 1 or 5) and nativeCategory == (delayed and 9 or addon.dungeonCategory)
            and listing.voiceMode == Enum.LFGEntryVoiceMode.Custom and nativeView.friendly,
            "a delayed category readback cannot repeat success or remove the retry limit")
    end
    -- Unreadable state is not evidence that the draft is still ours.
    listing:SetCategorySelection(9)
    settings.scripts.OnClick()
    assertInline()
    local originalDirty = listing.dirty
    listing.dirty = hidden
    find("Button", "Players").scripts.OnClick()
    assert(listing.dirty == hidden and #nativeActivities == 2, "cleanup must wait for a readable dirty flag")
    listing.dirty = originalDirty
    addon.Refresh()
    assert(nativeCategory == 9 and #nativeActivities == 0)
    canaccessvalue = accessible
    LFGListingActivityView_OnPlayStyleSelectedInternal(nativeView, previousStyle)
    listing.voiceMode, nativeView.friendly = previousVoice, previousFlag
end
do
    local oldHome, oldInstance = LE_PARTY_CATEGORY_HOME, LE_PARTY_CATEGORY_INSTANCE
    LE_PARTY_CATEGORY_HOME, LE_PARTY_CATEGORY_INSTANCE = 1, 2
    local oldSaved = addon.db.listingComment
    for _, event in ipairs({ "GROUP_JOINED", "GROUP_LEFT" }) do
        settings.scripts.OnClick()
        assertInline()
        nativeComment = "While in queue"
        commentChanged(edit, true)
        finderEvents.scripts.OnEvent(finderEvents, event, LE_PARTY_CATEGORY_INSTANCE)
        assertInline()
        find("Button", "Players").scripts.OnClick()
        assert(nativeComment == "" and #nativeActivities == 0 and addon.db.listingComment == "While in queue",
            "an instance party event must not orphan the unchanged home draft")
    end
    local before = addon.partyRevision
    finderEvents.scripts.OnEvent(finderEvents, "GROUP_LEFT", LE_PARTY_CATEGORY_HOME)
    finderEvents.scripts.OnEvent(finderEvents, "GROUP_JOINED")
    assert(addon.partyRevision == before + 2, "home or unknown transitions still invalidate previous actions")
    LE_PARTY_CATEGORY_HOME, LE_PARTY_CATEGORY_INSTANCE = oldHome, oldInstance
    addon.db.listingComment = oldSaved
end
-- If the user changes a setting after we cleaned the dirty flag, a
-- subsequent retry no longer owns the draft, even if the last value matches.
do
    local listing = LFGListingFrame
    local oldVoice, oldStyle, oldFlag = listing.voiceMode, style, nativeView.friendly
    for _, step in ipairs({ "SetAllActivities", "SetCategorySelection", "reopen" }) do
        listing:SetCategorySelection(9)
        settings.scripts.OnClick()
        assertInline()
        local key = step == "reopen" and "SetCategorySelection" or step
        local original = listing[key]
        listing[key] = function() end
        find("Button", "Players").scripts.OnClick()
        listing[key] = original
        assert(not listing.dirty)
        local before = #nativeActivities
        if step == "reopen" then
            listing:ClearCategorySelection()
            listing:SetCategorySelection(addon.dungeonCategory)
        else
            for _ = 1, 2 do
                nativeView.friendly = not nativeView.friendly
                listing:SetDirty(true)
            end
        end
        addon.Refresh()
        assert(listing.dirty == (step ~= "reopen") and #nativeActivities == before and nativeCategory == addon.dungeonCategory,
            "a newer edit must disown a retry after " .. step)
        listing:SetDirty(false)
        listing:SetAllActivities(false)
        listing.voiceMode, nativeView.friendly = oldVoice, oldFlag
        LFGListingActivityView_OnPlayStyleSelectedInternal(nativeView, oldStyle)
    end
    for _, change in ipairs({ "first", "last", "new table", "empty table", "later table", "new activity", "new edit" }) do
        listing:SetCategorySelection(9)
        settings.scripts.OnClick()
        assertInline()
        local original = listing.SetAllActivities
        listing.SetAllActivities = function(self)
            if change == "empty table" then
                self:SetCategorySelection(addon.dungeonCategory)
                self.selectedActivities = 0
                return
            end
            if #nativeActivities < 2 then return end
            local removed = table.remove(nativeActivities, change == "last" and 2 or 1)
            self.activities[removed] = false
            self.selectedActivities = self.selectedActivities - 1
            if change == "new table" then self.activities = { [nativeActivities[1]] = true } end
            if change == "new activity" then
                self.activities[nativeActivities[1]] = false
                nativeActivities[1], self.activities[5] = 5, true
            end
            error("Post refresh interrupted the stock loop")
        end
        find("Button", "Players").scripts.OnClick()
        listing.SetAllActivities = original
        if change == "later table" then listing.activities = { [nativeActivities[1]] = true } end
        if change == "new edit" then listing:SetDirty(true) end
        for _ = 1, 6 do addon.Refresh() end
        if change == "first" or change == "last" then
            assert(nativeCategory == 9 and #nativeActivities == 0 and listing.selectedActivities == 0,
                "retry the owned remainder after stock cleared the " .. change .. " entry")
        else
            local count = change == "empty table" and 0 or 1
            assert(nativeCategory == addon.dungeonCategory and #nativeActivities == count and listing.selectedActivities == count,
                "do not retry a partial clear after a " .. change)
        end
        listing:SetDirty(false)
        listing:SetAllActivities(false)
        listing.voiceMode, nativeView.friendly = oldVoice, oldFlag
        LFGListingActivityView_OnPlayStyleSelectedInternal(nativeView, oldStyle)
    end
end
LFGListingFrame:SetCategorySelection(9)
settings.scripts.OnClick()
assertInline()
otherCategoryReady = false
find("Button", "Players").scripts.OnClick()
assertRestored()
assert(nativeCategory == addon.dungeonCategory and #nativeActivities == 2,
    "a different original category waits for its own missing data before native re-selection")
settings.scripts.OnClick()
assertRestored()
assert(find("FontString", "Waiting for WoW to restore its previous listing form.")
    and not find("Button", "Open comment field") and #nativeActivities == 2,
    "a previous draft must settle before the native editor can be borrowed again")
local getRolesBeforeRecovery = C_LFGListRoles.GetRoles
C_LFGListRoles.GetRoles = function() end
otherCategoryReady = true
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
assert(nativeCategory == addon.dungeonCategory and #nativeActivities == 2 and not find("Button", "Open comment field"),
    "catalog recovery alone cannot discard the deferred draft while native roles are unreadable")
C_LFGListRoles.GetRoles = getRolesBeforeRecovery
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
assert(nativeCategory == 9 and #nativeActivities == 0)
assert(find("Button", "Open comment field")).scripts.OnClick()
assertInline()
find("Button", "Players").scripts.OnClick()
assertRestored()
assert(nativeCategory == 9 and #nativeActivities == 0, "the recovered editor restores its own copy on leaving")

settings.scripts.OnClick()
assertInline()
otherGroupReady = false
find("Button", "Players").scripts.OnClick()
assertRestored()
assert(nativeCategory == addon.dungeonCategory and #nativeActivities == 2,
    "native category re-selection waits when only grouped data is missing")
otherGroupReady = true
otherGroupActivitiesReady = false
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
assert(nativeCategory == addon.dungeonCategory and #nativeActivities == 2,
    "native category re-selection also waits for each group's activity query")
otherGroupActivitiesReady = true
otherGroupOrderReady = false
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
assert(nativeCategory == addon.dungeonCategory and #nativeActivities == 2,
    "native category re-selection waits for each displayed activity's order")
otherGroupOrderReady = true
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
assert(nativeCategory == 9 and #nativeActivities == 0, "group metadata recovery restores the borrowed category")

settings.scripts.OnClick()
assertInline()
otherGroupReady, showOtherGroup = false, false
find("Button", "Players").scripts.OnClick()
assertRestored()
assert(nativeCategory == 9 and #nativeActivities == 0,
    "stock level filters can hide the entire group and make its missing metadata irrelevant")
otherGroupReady, showOtherGroup = true, true

settings.scripts.OnClick()
assertInline()
otherGroupReady = false
LFGListingFrame:ClearCategorySelection()
find("Button", "Players").scripts.OnClick()
assertRestored()
assert(nativeCategory == nil and LFGListingFrame.selectedActivities == 0 and nativeRoles.healer,
    "an already-cleared native category does not rebuild or wait on its previous catalog")
otherGroupReady = true
LFGListingFrame:SetCategorySelection(9)

settings.scripts.OnClick()
assertInline()
otherGroupReady = false
find("Button", "Players").scripts.OnClick()
assertRestored()
LFGListingFrame:SetAllActivities(false)
LFGListingFrame:SetActivity(1, true)
LFGListingFrame:SetActivity(2, true)
settings.scripts.OnClick()
assertRestored()
assert(find("Button", "Open Blizzard form") and #nativeActivities == 2 and nativeActivities[2] == 2,
    "the native selected-ID table proves a replacement is foreign even when its count has not changed")
nativeComment = "A newer native draft"
otherGroupReady = true
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
assert(nativeActivities[2] == 2 and nativeComment == "A newer native draft")
find("Button", "Players").scripts.OnClick()
LFGListingFrame:SetAllActivities(false)
LFGListingFrame:ClearCategorySelection()
LFGListingFrame:SetDirty(false)
nativeComment = ""
C_LFGList.GetActivityInfoTable, C_LFGList.GetLfgCategoryInfo = getInfo, getCategory
C_LFGList.GetAvailableActivityGroups, C_LFGList.GetActivityGroupInfo = getGroups, getGroupInfo
LFGUtil_GetFilteredActivities = getFilteredActivities
C_LFGList.GetAvailableActivities = getAvailable
enforceStockActivityReads = false
C_LFGListRoles.SetRoles({ tank = false, healer = true, dps = false }, false)

local setActivity = LFGListingFrame.SetActivity
LFGListingFrame.SetActivity = function() error("activity changed during setup") end
settings.scripts.OnClick()
assertRestored()
assert(nativeCategory == nil and nativeRoles.healer and not nativeRoles.tank)
assert(find("Button", "Open Blizzard form"):IsVisible())
LFGListingFrame.SetActivity = setActivity
find("Button", "Players").scripts.OnClick()

for _, missed in ipairs({ 1, 2 }) do
    local count = 0
    LFGListingFrame.SetActivity = function(...)
        count = count + 1
        if count ~= missed then return setActivity(...) end
    end
    settings.scripts.OnClick()
    LFGListingFrame.SetActivity = setActivity
    assertRestored()
    assert(count == missed and nativeCategory == nil and LFGListingFrame.selectedActivities == 0 and nativeRoles.healer
        and not LFGListingFrame.dirty, "roll back the prefix if a native activity was skipped")
    assert(find("Button", "Open Blizzard form"))
    find("Button", "Players").scripts.OnClick()
end

-- If the stock tab or its activity view is late, Settings remains usable.
for _, failure in ipairs({ "tab", "listing", "view" }) do
    local selectTab, visible, shown = LFGParentFrameTab1_OnClick, LFGListingFrame.IsVisible, nativeView.IsShown
    local writes = roleWrites
    if failure == "tab" then LFGParentFrameTab1_OnClick = function() error("activities not loaded") end
    elseif failure == "listing" then LFGListingFrame.IsVisible = function() return false end
    else nativeView.IsShown = function() return false end end
    settings.scripts.OnClick()
    LFGParentFrameTab1_OnClick, LFGListingFrame.IsVisible, nativeView.IsShown = selectTab, visible, shown
    assertRestored()
    assert(nativeCategory == nil and LFGListingFrame.selectedActivities == 0 and nativeRoles.healer)
    assert(failure == "view" or writes == roleWrites, "wait for the stock tab before changing roles")
    assert(find("Button", "Open comment field"), "missing immediate retry for " .. failure).scripts.OnClick()
    assertInline()
    find("Button", "Players").scripts.OnClick()
    assertRestored()
end

-- Missing native anchors or interrupted layout must always leave a working way back.
for _, frame in ipairs({ actualPost, actualComment }) do
    local get = frame.GetPoint
    frame.GetPoint = function() return "BOTTOM", nil, "TOP", 0, 0 end
    settings.scripts.OnClick()
    frame.GetPoint = get
    assertRestored()
    assert(find("Button", "Open Blizzard form"))
    assert(nativeCategory == nil and nativeRoles.healer)
    find("Button", "Players").scripts.OnClick()
    settings.scripts.OnClick()
    assertInline()
    frame:ClearAllPoints()
    local set = frame.SetPoint
    frame.SetPoint = function()
        frame.SetPoint = set
        error("native view was refreshed during layout")
    end
    nativeShown()
    assertRestored()
    assert(nativeCategory == nil and nativeRoles.healer)
    assert(find("Button", "Open comment field")).scripts.OnClick()
    assertInline()
    find("Button", "Players").scripts.OnClick()
end

local updateNativeActivities = LFGListingActivityView_UpdateActivities
-- The stock tab may redirect the player while its controls are being prepared.
for _, stage in ipairs({ "tab", "menu", "rows", "layout" }) do
    local selectTab, setPoint = LFGParentFrameTab1_OnClick, actualPost.SetPoint
    local writes = roleWrites
    local function leave() find("Button", "Players").scripts.OnClick() end
    if stage == "tab" then
        LFGParentFrameTab1_OnClick = leave
    elseif stage == "menu" then
        nativeView.PlayStyleDropdown = { GenerateMenu = leave }
    elseif stage == "rows" then
        LFGListingActivityView_UpdateActivities = leave
    else
        actualPost.SetPoint = function(...)
            actualPost.SetPoint = setPoint
            setPoint(...)
            leave()
        end
    end
    settings.scripts.OnClick()
    LFGParentFrameTab1_OnClick = selectTab
    LFGListingActivityView_UpdateActivities, nativeView.PlayStyleDropdown = updateNativeActivities, nil
    assertRestored()
    assert(submit:IsVisible() and not focused and not nativeCategory and nativeRoles.healer
        and #nativeActivities == 0, "return the draft after leaving Settings during " .. stage)
    if stage == "tab" then assert(roleWrites == writes) end
end

do
    local setEnabled, nested = actualPost.SetEnabled, false
    LFGListingActivityView_UpdateActivities = function() partialDungeons = true end
    actualPost.SetEnabled = function(self, enabled)
        setEnabled(self, enabled)
        if not enabled and not nested then
            nested, grouped, leader = true, true, false
            addon.Refresh()
        end
    end
    settings.scripts.OnClick()
    assert(nested)
    assertRestored()
    actualPost.SetEnabled = setEnabled
    LFGListingActivityView_UpdateActivities = updateNativeActivities
    partialDungeons, grouped = false, false
    find("Button", "Players").scripts.OnClick()
    LFGListingFrame:SetAllActivities(false)
    LFGListingFrame:ClearCategorySelection()
    LFGListingFrame:SetDirty(false)
    C_LFGListRoles.SetRoles({ tank = false, healer = true, dps = false }, false)
end
do
    local enabled = edit.IsEnabled
    edit.IsEnabled = function() return false end
    settings.scripts.OnClick()
    assertRestored()
    addon.Refresh()
    assert(not find("Button", "Open comment field"), "wait until the comment field is enabled")
    edit.IsEnabled = enabled
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
    assert(find("Button", "Open comment field"), "offer a retry once the initial field recovers").scripts.OnClick()
    assertInline()
    find("Button", "Players").scripts.OnClick()

    LFGListingActivityView_UpdateActivities = function() viewVisible = false end
    settings.scripts.OnClick()
    assertRestored()
    viewVisible = true
    find("Button", "Players").scripts.OnClick()

    LFGListingActivityView_UpdateActivities = function() partialDungeons = true end
    settings.scripts.OnClick()
    assertInline()
    local clicks = nativePostClicks
    clickNativePost()
    assert(not actualPost.enabled and nativePostClicks == clicks, "the catalog can disappear during the initial refresh")
    partialDungeons = false
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
    assertInline()
    assert(actualPost.enabled)
    find("Button", "Players").scripts.OnClick()
    LFGListingActivityView_UpdateActivities = updateNativeActivities
end
do
    local openNative = LFGParentFrameTab1_OnClick
    LFGParentFrameTab1_OnClick = function()
        nativeComment = "Recovered by Blizzard on opening"
        LFGListingFrame:SetCategorySelection(9)
        LFGListingFrame:SetActivity(5, true)
    end
    settings.scripts.OnClick()
    assert(nativeCategory == 9 and nativeActivities[1] == 5 and nativeComment == "Recovered by Blizzard on opening",
        "opening the native form must not overwrite a draft loaded by its OnShow")
    assertRestored()
    find("Button", "Players").scripts.OnClick()
    LFGParentFrameTab1_OnClick = openNative
    LFGListingFrame:SetAllActivities(false)
    LFGListingFrame:ClearCategorySelection()
    LFGListingFrame:SetDirty(false)
    nativeComment = ""
end
local function resetDraftAfterRefresh()
    LFGListingFrame:SetAllActivities(false)
    LFGListingFrame:ClearCategorySelection()
    LFGListingFrame:SetDirty(false)
    C_LFGListRoles.SetRoles({ tank = false, healer = true, dps = false }, false)
end
do
    local selectTab, visible, enabled = LFGParentFrameTab1_OnClick, LFGListingFrame.IsVisible, edit.IsEnabled
    local saved = addon.db.listingComment
    for _, opened in ipairs({ false, true }) do
        settings.scripts.OnClick()
        assertInline()
        nativeComment = "Manual"
        commentChanged(edit, true)
        LFGListingFrame.IsVisible = function() return false end
        LFGParentFrameTab1_OnClick = function()
            if not opened then return end
            LFGListingFrame.IsVisible = visible
            edit.IsEnabled = function() return false end
            LFGListingFrame:UpdatePostButtonEnableState()
            edit.IsEnabled = enabled
        end
        find("Button", "Open Blizzard form").scripts.OnClick()
        LFGParentFrameTab1_OnClick, LFGListingFrame.IsVisible = selectTab, visible
        assert(nativeComment == "Manual" and nativeCategory == addon.dungeonCategory and #nativeActivities == 2,
            "refreshing Post while opening Blizzard must not erase the draft")
        if opened then
            assertRestored()
            assert(not settings:IsVisible())
            nativeComment = ""
            resetDraftAfterRefresh()
            SlashCmdList.PARTYFINDERFOREVER("")
        else
            assertInline()
            find("Button", "Players").scripts.OnClick()
            assertRestored()
            assert(nativeCategory == nil and nativeComment == "" and #nativeActivities == 0,
                "abandoning an editor after a failed handoff still returns the borrowed form")
        end
        find("Button", "Players").scripts.OnClick()
    end
    addon.db.listingComment, listingError = saved, nil
end
for _, change in ipairs({ "disabled", "leader", "active" }) do
    settings.scripts.OnClick()
    assertInline()
    viewVisible = false
    nativeHidden()
    local finishHide, enabled = table.remove(deferred), edit.IsEnabled
    if change == "disabled" then edit.IsEnabled = function() return false end
    elseif change == "leader" then grouped, leader = true, false
    else active = true end
    viewVisible = true
    nativeShown()
    finishHide()
    assertRestored()
    active, grouped, edit.IsEnabled = false, false, enabled
    find("Button", "Players").scripts.OnClick()
    resetDraftAfterRefresh()
end
LFGListingActivityView_UpdateActivities = function() grouped, leader = true, false end
settings.scripts.OnClick()
assertRestored()
assert(not find("Button", "Open comment field"), "loss of leadership while opening must block posting")
grouped = false
find("Button", "Players").scripts.OnClick()
resetDraftAfterRefresh()
for _, change in ipairs({ "activity", "roles", "category" }) do
    LFGListingActivityView_UpdateActivities = function()
        if change == "activity" then
            LFGListingFrame:SetAllActivities(false)
            LFGListingFrame:SetActivity(5, true)
        elseif change == "roles" then
            nativeRoles = { tank = false, healer = true, dps = false }
        else
            nativeCategory = 9
        end
    end
    settings.scripts.OnClick()
    assertRestored()
    assert(find("Button", "Open Blizzard form"), "review a different draft after refresh: " .. change)
    find("Button", "Players").scripts.OnClick()
    if change == "activity" then assert(nativeActivities[1] == 5)
    elseif change == "roles" then assert(nativeRoles.healer and not nativeRoles.tank)
    else assert(nativeCategory == 9) end
    resetDraftAfterRefresh()
end
LFGListingActivityView_UpdateActivities = function() LFGListingFrame.PostButton = nil end
settings.scripts.OnClick()
assertRestored()
assert(nativeCategory == nil and nativeRoles.healer and not nativeRoles.tank,
    "a post button removed during row refresh must not be embedded")
assert(not find("Button", "Open comment field"), "wait until a replacement post button exists")
LFGListingFrame.PostButton = actualPost
addon.Refresh()
assert(find("Button", "Open comment field"))
find("Button", "Players").scripts.OnClick()
LFGListingActivityView_UpdateActivities = function() error("native activity data temporarily missing") end
settings.scripts.OnClick()
assertRestored()
assert(nativeCategory == nil and nativeRoles.healer and not nativeRoles.tank,
    "a failed native row refresh must roll back borrowed activities and roles")
local retryNativeActivityView = assert(find("Button", "Open comment field"))
LFGListingActivityView_UpdateActivities = updateNativeActivities
local focusNativeActivityView = edit.SetFocus
edit.SetFocus = function() error("scripted native focus is forbidden") end
retryNativeActivityView.scripts.OnClick()
edit.SetFocus = focusNativeActivityView
assertInline()
find("Button", "Players").scripts.OnClick()
assertRestored()
assert(nativeCategory == nil and nativeRoles.healer and not nativeRoles.tank)

settings.scripts.OnClick()
assertInline()
nativeComment = "A newer Blizzard draft"
LFGListingFrame:SetAllActivities(false)
LFGListingFrame:SetActivity(4, true)
assertRestored()
assert(find("Button", "Open comment field"):IsVisible(), "a native activity change removes the embedded Post")
find("Button", "Players").scripts.OnClick()
assertRestored()
assert(nativeCategory == addon.dungeonCategory and nativeActivities[1] == 4
    and nativeComment == "A newer Blizzard draft")
LFGListingFrame:SetAllActivities(false)
LFGListingFrame:ClearCategorySelection()
LFGListingFrame:SetDirty(false)
nativeComment = ""

settings.scripts.OnClick()
assertInline()
C_LFGListRoles.SetRoles({ tank = false, healer = true, dps = false }, false)
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ROLE_UPDATE")
assertRestored()
assert(nativeRoles.healer and not nativeRoles.tank, "role changes remove Post and preserve the new native role")
find("Button", "Players").scripts.OnClick()
LFGListingFrame:SetAllActivities(false)
LFGListingFrame:ClearCategorySelection()
LFGListingFrame:SetDirty(false)
LFGListingFrame.voiceMode = Enum.LFGEntryVoiceMode.Legacy

settings.scripts.OnClick()
assertInline()
addon.SetAutomaticDungeonSelection(true)
addon.Refresh()
assertRestored()
local retryComment = assert(find("Button", "Open comment field"))
assert(retryComment:IsVisible())
retryComment.scripts.OnClick()
assertInline()
assert(#nativeActivities == 1 and nativeActivities[1] == addon.SelectedActivities()[1].id)
assert(style == Enum.LFGEntryGeneralPlaystyle.Learning and LFGListingFrame.voiceMode == Enum.LFGEntryVoiceMode.Discord)
nativeComment = "Draft retained after an activity refresh"
commentChanged(edit, true)
viewVisible = false
LFGListingFrame:ClearCategorySelection()
LFGListingActivityView_OnPlayStyleSelectedInternal(nativeView, Enum.LFGEntryGeneralPlaystyle.Expert)
local readRolesAtReset = C_LFGListRoles.GetRoles
assert(nativeRoles.tank)
C_LFGListRoles.GetRoles = function() end
nativeHidden()
deferred[#deferred]()
assertRestored()
assert(not retryComment:IsVisible() and nativeComment ~= "",
    "after a category reset, an unreadable owned role keeps native state pending")
C_LFGListRoles.GetRoles = readRolesAtReset
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
assert(nativeRoles.healer and not nativeRoles.tank, "the still-owned role restores when the native read recovers")
assert(retryComment:IsVisible(), "the editor can reopen after Blizzard resets its activity view")
assert(LFGListingFrame.selectedActivities == 0 and nativeComment == ""
    and not LFGListingFrame.dirty and addon.db.listingComment == "Draft retained after an activity refresh")
assert(style == Enum.LFGEntryGeneralPlaystyle.Expert and LFGListingFrame.voiceMode == Enum.LFGEntryVoiceMode.Legacy,
    "reset restores owned options and preserves externally updated options")
viewVisible = true
retryComment.scripts.OnClick()
assertInline()
local setPostStrata = actualPost.SetFrameStrata
function actualPost:SetFrameStrata(strata)
    if combat then error("native frame layer temporarily locked") end
    return setPostStrata(self, strata)
end
combat = true
loader.scripts.OnEvent(loader, "PLAYER_REGEN_DISABLED")
assert(actualComment:GetFrameStrata() == "MEDIUM" and actualPost:GetFrameStrata() == "DIALOG")
assert(not retryComment:IsVisible() and nativeCategory == addon.dungeonCategory)
combat = false
loader.scripts.OnEvent(loader, "PLAYER_REGEN_ENABLED")
assertRestored()
actualPost.SetFrameStrata = setPostStrata
assert(retryComment:IsVisible() and nativeCategory == nil)
retryComment.scripts.OnClick()
assertInline()

local clearPostPoints, setPostPoint = actualPost.ClearAllPoints, actualPost.SetPoint
local postAnchorsBlocked = true
function actualPost:ClearAllPoints()
    if not postAnchorsBlocked then clearPostPoints(self) end
end
function actualPost:SetPoint(...)
    if not postAnchorsBlocked then setPostPoint(self, ...) end
end
combat = true
loader.scripts.OnEvent(loader, "PLAYER_REGEN_DISABLED")
assert(actualPost:GetPoint(1) == "TOPRIGHT" and actualPost:GetFrameStrata() == "MEDIUM",
    "the combat model silently denies only the anchor restore")
combat = false
loader.scripts.OnEvent(loader, "PLAYER_REGEN_ENABLED")
assert(not retryComment:IsVisible() and nativeCategory == addon.dungeonCategory,
    "failed post-combat layout restoration keeps both the editor and native form pending")
assert(not actualPost.enabled, "the stock Post button cannot act from the detached layout")
postAnchorsBlocked = false
local getPostLevel = actualPost.GetFrameLevel
function actualPost:GetFrameLevel() error("native layout readback temporarily unavailable") end
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
assert(not retryComment:IsVisible() and not actualPost.enabled,
    "an unavailable layout readback keeps restoration pending")
actualPost.GetFrameLevel = getPostLevel
local setPostLevel = actualPost.SetFrameLevel
local restoredLevels = 0
function actualPost:SetFrameLevel(level)
    restoredLevels = restoredLevels + 1
    if restoredLevels == 1 then addon.Refresh() end
    setPostLevel(self, level)
end
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
actualPost.SetFrameLevel = setPostLevel
assert(restoredLevels == 1, "a reentrant refresh cannot start restoring the same layout again")
assertRestored()
assert(retryComment:IsVisible() and nativeCategory == nil)
retryComment.scripts.OnClick()
assertInline()
postAnchorsBlocked = true
find("Button", "Players").scripts.OnClick()
assert(actualPost:GetPoint(1) == "TOPRIGHT" and actualPost:GetFrameStrata() == "MEDIUM",
    "closing the editor outside combat can also leave the native anchors temporarily unavailable")
postAnchorsBlocked = false
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
assertRestored()
actualPost.ClearAllPoints, actualPost.SetPoint = clearPostPoints, setPostPoint
do
    for _, fault in ipairs({"error", "unchanged", "after", "temporary", "anchor"}) do
        settings.scripts.OnClick()
        assertInline()
        local attempts, key = 0, fault == "anchor" and "SetPoint" or "SetFrameStrata"
        local original = actualPost[key]
        actualPost[key] = function(...)
            attempts = attempts + 1
            if fault == "temporary" and attempts == 3 then return original(...) end
            if fault == "after" then original(...) end
            if fault ~= "unchanged" then error("injected layout failure") end
        end
        find("Button", "Players").scripts.OnClick()
        for _ = 1, 10 do addon.Refresh() end
        local expected = fault == "after" and 1 or fault == "temporary" and 3 or 5
        assert(attempts == expected, fault .. " unexpected restore attempts: " .. attempts)
        actualPost[key] = original
        if fault == "anchor" then
            local other = CreateFrame("Button", nil, LFGParentFrame)
            other:SetEnabled(true)
            LFGListingFrame.PostButton = other
            addon.Refresh()
            assert(other.enabled, "a replacement post must not inherit a detached anchor lock")
            LFGListingFrame.PostButton = actualPost
            addon.Refresh()
            assert(not actualPost.enabled and nativeCategory == addon.dungeonCategory,
                "Post stays locked until Blizzard restores the detached anchor")
            actualPost:ClearAllPoints()
            actualPost:SetPoint("BOTTOMRIGHT", -24, 19)
            addon.Refresh()
        else
            actualPost:SetFrameStrata("MEDIUM")
        end
        assertRestored()
        assert(not nativeCategory and #nativeActivities == 0, "return the draft after settling " .. fault)
    end
end
do
    local setNativeRoles = C_LFGListRoles.SetRoles
    for _, clearCategory in ipairs({ false, true }) do
        settings.scripts.OnClick()
        assertInline()
        local selectedActivities = LFGListingFrame.selectedActivities
        assert(selectedActivities > 0)
        C_LFGListRoles.SetRoles = function()
            if clearCategory then error("native role setter temporarily unavailable") end
            return false
        end
        if clearCategory then LFGListingFrame:ClearCategorySelection() end
        find("Button", "Players").scripts.OnClick()
        assertRestored()
        assert(LFGListingFrame.selectedActivities == selectedActivities and nativeRoles.tank and not nativeRoles.healer,
            "a failed role restore retains the owned native draft until its role setter recovers")
        settings.scripts.OnClick()
        assert(find("FontString", "Waiting for WoW to restore its previous listing form.") and not retryComment:IsVisible())
        C_LFGListRoles.SetRoles = setNativeRoles
        finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
        assert(nativeRoles.healer and not nativeRoles.tank and nativeCategory == nil and LFGListingFrame.selectedActivities == 0,
            "role recovery also finishes restoring the native activity selection")
        assert(retryComment:IsVisible())
        find("Button", "Players").scripts.OnClick()
    end
    settings.scripts.OnClick()
    assertInline()
    local allowRollback = false
    C_LFGListRoles.SetRoles = function(selection, limit)
        -- Applying an identical role need not emit a new role update.
        if selection.tank and nativeRoles.tank then return true end
        if not allowRollback then return false end
        return setNativeRoles(selection, limit)
    end
    find("Button", "Players").scripts.OnClick()
    assertRestored()
    allowRollback = true
    local oldCreate = C_LFGList.CreateListing
    C_LFGList.CreateListing = function() return true end
    assert(addon.CreateListing() and select(3, addon.ListingState()))
    assert(nativeRoles.tank and not nativeRoles.healer and nativeCategory == addon.dungeonCategory,
        "an older comment editor cannot restore roles or clear activities after a newer post starts")
    C_LFGList.CreateListing = oldCreate
    C_LFGListRoles.SetRoles = setNativeRoles
    active = true
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
    active = false
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
    LFGListingFrame:SetAllActivities(false)
    LFGListingFrame:ClearCategorySelection()
    LFGListingFrame:SetDirty(false)
    setNativeRoles({ tank = false, healer = true, dps = false }, false)
    for _, editorMounts in ipairs({ true, false }) do
        local chosen = addon.SelectedActivities()
        local listing = addon.ListingData(chosen)
        LFGListingFrame:SetCategorySelection(addon.dungeonCategory)
        for _, activity in ipairs(chosen) do LFGListingFrame:SetActivity(activity.id, true) end
        LFGListingActivityView_OnPlayStyleSelectedInternal(nativeView, listing.generalPlaystyle)
        LFGListingFrame.voiceMode = listing.voiceMode
        LFGListingFrame.NewPlayerFriendlyButton.CheckButton:SetChecked(listing.newPlayerFriendly)
        local restoreAttempts = 0
        C_LFGListRoles.SetRoles = function(selection, limit)
            if selection.healer then
                restoreAttempts = restoreAttempts + 1
                if restoreAttempts == 1 then return false end
            end
            return setNativeRoles(selection, limit)
        end
        C_LFGList.CreateListing = function() return false end
        local timersBefore = #deferred
        assert(not addon.CreateListing() and #deferred == timersBefore + 1 and nativeRoles.tank)
        local roleRetry = table.remove(deferred)
        local setNativePostLevel = actualPost.SetFrameLevel
        if not editorMounts then
            actualPost.SetFrameLevel = function(self, level)
                if level <= 4 then setNativePostLevel(self, level) end
            end
        end
        settings.scripts.OnClick()
        if editorMounts then assertInline() else assertRestored() end
        actualPost.SetFrameLevel = setNativePostLevel
        roleRetry()
        assert(restoreAttempts == (editorMounts and 1 or 2) and nativeRoles.tank == editorMounts,
            "only a mounted matching native editor takes ownership from an older quick role restore")
        C_LFGList.CreateListing = oldCreate
        C_LFGListRoles.SetRoles = setNativeRoles
        find("Button", "Players").scripts.OnClick()
        LFGListingFrame:SetAllActivities(false)
        LFGListingFrame:ClearCategorySelection()
        LFGListingFrame:SetDirty(false)
        setNativeRoles({ tank = false, healer = true, dps = false }, false)
    end
end
settings.scripts.OnClick()
assertInline()
local clearNativeDraftText = C_LFGList.ClearCreationTextFields
nativeComment = "Draft awaiting native text cleanup"
commentChanged(edit, true)
C_LFGList.ClearCreationTextFields = function() return false end
find("Button", "Players").scripts.OnClick()
assertRestored()
assert(nativeCategory == addon.dungeonCategory and nativeComment == "Draft awaiting native text cleanup" and nativeRoles.tank,
    "refusing the comment clear must leave the owned native activity and role pending together")
settings.scripts.OnClick()
assert(find("FontString", "Waiting for WoW to restore its previous listing form.") and not retryComment:IsVisible())
C_LFGList.ClearCreationTextFields = function() nativeComment = ""; return false end
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
assert(nativeCategory == addon.dungeonCategory and not retryComment:IsVisible(),
    "a refused clear with an observable side effect still waits for a new read")
C_LFGList.ClearCreationTextFields = clearNativeDraftText
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
assert(nativeCategory == nil and nativeRoles.healer and not nativeRoles.tank and retryComment:IsVisible(),
    "after an attempted clear, an empty native comment still permits the owned draft cleanup")
find("Button", "Players").scripts.OnClick()
do
    settings.scripts.OnClick()
    assertInline()
    nativeComment = "Draft before role read restriction"
    commentChanged(edit, true)
    local getRoles = C_LFGListRoles.GetRoles
    local rolesReadable = true
    C_LFGListRoles.GetRoles = function() if rolesReadable then return getRoles() end end
    C_LFGList.ClearCreationTextFields = function()
        clearNativeDraftText()
        commentChanged(edit, false)
        rolesReadable = false
    end
    find("Button", "Players").scripts.OnClick()
    assert(nativeCategory == addon.dungeonCategory and nativeRoles.tank,
        "if roles become unreadable during text cleanup, the borrowed form remains pending")
    C_LFGList.ClearCreationTextFields = clearNativeDraftText
    C_LFGListRoles.GetRoles = getRoles
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
    assert(nativeCategory == nil and nativeRoles.healer and not nativeRoles.tank,
        "a later event retries role restoration before releasing the borrowed category")
end
-- Native callbacks can load a different selection at any point in setup,
-- even when the borrowed field is still empty and the category is unchanged.
do
    local original = C_LFGListRoles.SetRoles
    C_LFGListRoles.SetRoles = function() return false end
    settings.scripts.OnClick()
    assertRestored()
    C_LFGListRoles.SetRoles = original
    find("Button", "Players").scripts.OnClick()
    assert(nativeCategory == nil and nativeRoles.healer and not nativeRoles.tank,
        "a denied role change must release the borrowed category without expecting the declined roles")
end
for _, step in ipairs({
    { LFGListingFrame, "SetCategorySelection" }, { C_LFGListRoles, "SetRoles" },
    { LFGListingFrame, "LoadSoloRoles" }, { LFGListingFrame, "SetAllActivities" },
    { LFGListingFrame, "SetActivity" }, { _G, "LFGListingActivityView_OnPlayStyleSelectedInternal" },
    { LFGListingFrame.NewPlayerFriendlyButton.CheckButton, "SetChecked" },
}) do
    local owner, method = unpack(step)
    local original = owner[method]
    local oldVoice, oldFriendly = LFGListingFrame.voiceMode, nativeView.friendly
    owner[method] = function(...)
        owner[method] = original
        local result = original(...)
        LFGListingFrame:SetAllActivities(false)
        LFGListingFrame:SetActivity(5, true)
        LFGListingFrame.voiceMode = Enum.LFGEntryVoiceMode.Custom
        nativeView.friendly = true
        return result
    end
    settings.scripts.OnClick()
    assertRestored()
    find("Button", "Players").scripts.OnClick()
    assert(nativeCategory == addon.dungeonCategory and #nativeActivities == 1 and nativeActivities[1] == 5
        and LFGListingFrame.dirty and nativeView.friendly and LFGListingFrame.voiceMode == Enum.LFGEntryVoiceMode.Custom,
        "preparation must leave the new stock draft intact after " .. method)
    LFGListingFrame.voiceMode, nativeView.friendly = oldVoice, oldFriendly
    resetDraftAfterRefresh()
end
for _, step in ipairs({
    { C_LFGList, "ClearCreationTextFields" }, { C_LFGListRoles, "SetRoles" },
    { LFGListingFrame, "SetDirty" }, { LFGListingFrame, "SetAllActivities" },
    { LFGListingFrame, "ClearCategorySelection" }, { _G, "LFGListingActivityView_OnPlayStyleSelectedInternal" },
}) do
    local oldVoice, oldFriendly = LFGListingFrame.voiceMode, nativeView.friendly
    settings.scripts.OnClick()
    assertInline()
    nativeComment = "Draft before a stock refresh"
    commentChanged(edit, true)
    local owner, method = unpack(step)
    local original = owner[method]
    local newCategory = (method == "ClearCategorySelection" or owner == _G) and 9 or addon.dungeonCategory
    owner[method] = function(...)
        owner[method] = original
        local result = original(...)
        LFGListingFrame:SetAllActivities(false)
        if newCategory ~= addon.dungeonCategory then
            LFGListingFrame:SetCategorySelection(newCategory)
            LFGListingFrame.voiceMode = Enum.LFGEntryVoiceMode.Custom
            nativeView.friendly = true
        end
        LFGListingFrame:SetActivity(5, true)
        if method ~= "ClearCreationTextFields" then
            nativeComment = "New stock draft"
            commentChanged(edit, true)
        end
        return result
    end
    find("Button", "Players").scripts.OnClick()
    assertRestored()
    addon.Refresh()
    assert(nativeCategory == newCategory and #nativeActivities == 1 and nativeActivities[1] == 5
        and LFGListingFrame.dirty and addon.db.listingComment == "Draft before a stock refresh",
        "restoration must leave a replacement stock selection intact after " .. method)
    if method == "ClearCreationTextFields" then
        assert(nativeRoles.tank, "a replacement draft owns the native roles before rollback")
    else
        assert(nativeComment == "New stock draft")
    end
    if newCategory == 9 then
        assert(LFGListingFrame.voiceMode == Enum.LFGEntryVoiceMode.Custom and nativeView.friendly,
            "restoration must not overwrite options on a different listing after " .. method)
    end
    nativeComment, LFGListingFrame.voiceMode, nativeView.friendly = "", oldVoice, oldFriendly
    resetDraftAfterRefresh()
end
for _, method in ipairs({ "SetAllActivities", "ClearCategorySelection" }) do
    local oldVoice, oldFriendly, oldStyle = LFGListingFrame.voiceMode, nativeView.friendly, style
    settings.scripts.OnClick()
    assertInline()
    local original = LFGListingFrame[method]
    LFGListingFrame[method] = function(...)
        LFGListingFrame[method] = original
        original(...)
        LFGListingActivityView_OnPlayStyleSelectedInternal(nativeView, Enum.LFGEntryGeneralPlaystyle.Expert)
        LFGListingFrame.voiceMode = Enum.LFGEntryVoiceMode.Custom
        nativeView.friendly = true
    end
    find("Button", "Players").scripts.OnClick()
    assertRestored()
    assert(not nativeCategory and #nativeActivities == 0 and nativeRoles.healer)
    assert(style == Enum.LFGEntryGeneralPlaystyle.Expert and LFGListingFrame.voiceMode == Enum.LFGEntryVoiceMode.Custom
        and nativeView.friendly, "cleanup must preserve newer options even when the selection stays empty after " .. method)
    LFGListingActivityView_OnPlayStyleSelectedInternal(nativeView, oldStyle)
    LFGListingFrame.voiceMode, nativeView.friendly = oldVoice, oldFriendly
end
for _, method in ipairs({ "SetAllActivities", "ClearCategorySelection" }) do
    local oldVoice, oldFriendly = LFGListingFrame.voiceMode, nativeView.friendly
    LFGListingFrame.voiceMode, nativeView.friendly = Enum.LFGEntryVoiceMode.Custom, true
    settings.scripts.OnClick()
    assertInline()
    nativeComment = "Draft before a delayed listing status"
    commentChanged(edit, true)
    local original, hasEntry = LFGListingFrame[method], C_LFGList.HasActiveEntryInfo
    LFGListingFrame[method] = function(...)
        LFGListingFrame[method] = original
        original(...)
        C_LFGList.HasActiveEntryInfo = function() end
    end
    find("Button", "Players").scripts.OnClick()
    assertRestored()
    assert(not nativeView.friendly, "restoring options waits for the active listing status")
    C_LFGList.HasActiveEntryInfo = hasEntry
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
    addon.Refresh()
    assert(not nativeCategory and LFGListingFrame.voiceMode == Enum.LFGEntryVoiceMode.Custom and nativeView.friendly,
        "a late status read must finish the same restoration after " .. method)
    LFGListingFrame.voiceMode, nativeView.friendly = oldVoice, oldFriendly
end
for _, replacement in ipairs({ "roles", "group", "post", "delayed roles" }) do
    settings.scripts.OnClick()
    assertInline()
    nativeComment = "My inline comment"
    commentChanged(edit, true)
    local oldRoles, oldLeader = nativeRoles, leader
    if replacement == "roles" then
        nativeRoles = { tank = false, healer = true, dps = false }
    elseif replacement == "group" then
        grouped, leader = true, false
    elseif replacement == "post" then
        LFGListingFrame.PostButton = nil
    else
        nativeRoles = nil
    end
    -- The field can be reused before the roster or listing event reaches the addon.
    nativeComment = "New native comment"
    commentChanged(edit, true)
    assert(addon.db.listingComment == "My inline comment" and nativeComment == "New native comment",
        "an inline edit after a change of " .. replacement .. " must not replace the saved comment")
    assertRestored()
    if replacement == "delayed roles" then
        nativeRoles = oldRoles
        finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
        assert(addon.db.listingComment == "New native comment" and nativeComment == "",
            "an edit can be recovered when the same roles become readable again")
    end
    grouped, leader, LFGListingFrame.PostButton, nativeComment = false, oldLeader, actualPost, ""
    resetDraftAfterRefresh()
    find("Button", "Players").scripts.OnClick()
end
for _, replacement in ipairs({ "category", "activity", "inline category" }) do
    local inline = replacement == "inline category"
    settings.scripts.OnClick()
    assertInline()
    if not inline then find("Button", "Open Blizzard form").scripts.OnClick() end
    nativeComment = "My dungeon listing"
    commentChanged(edit, true)
    assert(addon.db.listingComment == nativeComment)
    if not inline then
        local getRoles = C_LFGListRoles.GetRoles
        if replacement == "category" then combat = true else C_LFGListRoles.GetRoles = function() end end
        nativeComment = "Temporarily ambiguous edit"
        commentChanged(edit, true)
        assert(addon.db.listingComment == "My dungeon listing")
        combat, C_LFGListRoles.GetRoles = false, getRoles
        loader.scripts.OnEvent(loader, "PLAYER_REGEN_ENABLED")
        nativeComment = "My revised dungeon listing"
        commentChanged(edit, true)
        assert(addon.db.listingComment == nativeComment, "temporary read restrictions do not end native observation")
    end
    local saved = nativeComment
    LFGListingFrame:SetAllActivities(false)
    if replacement ~= "activity" then LFGListingFrame:SetCategorySelection(9) end
    if not inline then LFGListingFrame:SetActivity(5, true) end
    nativeComment = "Unrelated Blizzard draft"
    commentChanged(edit, true)
    assert(addon.db.listingComment == saved and nativeComment == "Unrelated Blizzard draft",
        "a new native " .. replacement .. " cannot overwrite the saved comment")
    assertRestored()
    nativeComment = ""
    resetDraftAfterRefresh()
    if not inline then SlashCmdList.PARTYFINDERFOREVER("") end
    find("Button", "Players").scripts.OnClick()
end
do
    settings.scripts.OnClick()
    assertInline()
    nativeComment = "Draft saved when reloading"
    commentChanged(edit, true)
    assert(loader.events.PLAYER_LOGOUT, "logout must restore an open native comment form without relying on OnHide")
    combat = true
    loader.scripts.OnEvent(loader, "PLAYER_LOGOUT")
    assertInline()
    assert(nativeRoles.tank and nativeComment == addon.db.listingComment, "combat logout does not write borrowed native fields")
    combat = false
    loader.scripts.OnEvent(loader, "PLAYER_LOGOUT")
    assertRestored()
    assert(nativeRoles.healer and not nativeRoles.tank and nativeCategory == nil and nativeComment == "",
        "logout returns the owned native roles and form before the session ends")
    assert(addon.db.listingComment == "Draft saved when reloading", "the saved comment survives logout cleanup")
    find("Button", "Players").scripts.OnClick()
end
do
    local oldProvider, oldFont = AntraktFonts, addon.db.interfaceFont
    local dir = "Interface\\AddOns\\AntraktFonts\\fonts\\"
    local symbols = { id = "symbols", name = "Symbols", latin = true, file = "Symbols.ttf", path = dir .. "Symbols.ttf" }
    local baseline = { id = "antrakt-ui-sans", name = "Antrakt UI Sans", file = "AntraktUISans.ttf",
        path = dir .. "AntraktUISans.ttf" }
    local saved = "Привет ⚔"
    AntraktFonts = {
        GetCatalog = function() return { formatMajor = 1, fonts = { symbols }, baseline = baseline } end,
        SupportsText = function(id, value) return value ~= saved or id == symbols.id end,
    }
    addon.db.interfaceFont, addon.db.listingComment = symbols.id, saved
    loader.scripts.OnEvent(loader, "ADDON_LOADED", "AntraktFonts")
    settings.scripts.OnClick()
    assertInline()
    local reference = assert(find("FontString", saved))
    assert(reference:GetFont() == symbols.path)
    addon.db.listingComment = "Current input"
    loader.scripts.OnEvent(loader, "ADDON_LOADED", "AntraktFonts")
    assert(reference:GetFont() == symbols.path and reference:GetText() == saved,
        "a repaint must preserve the font for the displayed reference, independently of the current draft")
    find("Button", "Players").scripts.OnClick()
    AntraktFonts, addon.db.interfaceFont = oldProvider, oldFont
    loader.scripts.OnEvent(loader, "ADDON_LOADED", "AntraktFonts")
end
local longComment = "Dungeon notes.\n" .. string.rep("Detailed notes. ", 12) .. "|rRead this too."
addon.db.listingComment = longComment
settings.scripts.OnClick()
assertInline()
local referenceText = assert(find("FontString", (longComment:gsub("|", "||"))))
assert(referenceText.maxLines == 1 and not referenceText.wordWrap, "a multiline draft stays above the editor")
local reference = referenceText.parent
local tooltipOwner, tooltipLine, tooltipWrap
GameTooltip = {
    GetOwner = function() return tooltipOwner end,
    SetOwner = function(_, owner) tooltipOwner = owner end,
    SetText = function() end,
    Show = function() end,
    AddLine = function(_, value, ...) tooltipLine, tooltipWrap = value, select(4, ...) end,
}
function GameTooltip_Hide() tooltipOwner = nil end
addon.db.listingComment = "Newly typed comment"
reference.scripts.OnEnter(reference)
assert(tooltipOwner == reference and tooltipLine == longComment:gsub("|", "||") and tooltipWrap,
    "the Settings tooltip wraps the entire escaped reference shown when the editor opened")
reference.scripts.OnLeave(reference)
assert(not tooltipOwner, "moving off the draft must dismiss its tooltip")
tooltipOwner = actualPost
reference.scripts.OnLeave(reference)
assert(tooltipOwner == actualPost, "a late leave must not hide another control's tooltip")
reference.scripts.OnEnter(reference)
addon.EndNativeDraft()
assert(not tooltipOwner and not reference:IsVisible(), "unmounting the editor dismisses its tooltip")
addon.db.listingComment = savedDraft
addon.SetAutomaticDungeonSelection(false)
find("Button", "Players").scripts.OnClick()

nativeComment = "A stale native value"
cleared = false
submit.scripts.OnClick(submit)
assert(cleared and nativeComment == "" and #publications == directPublications + 1 and submit:IsVisible(),
    "List Me publishes without comments even with a saved draft and text in the native field")
assert(addon.db.listingComment == savedDraft)
active = true
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
active = false
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")

do
    local auth, roles, writes = C_LFGList.IsPlayerAuthenticatedForLFG, addon.db.listingRoles, roleWrites
    C_LFGList.IsPlayerAuthenticatedForLFG = function(category)
        assert(category == addon.dungeonCategory)
        return false
    end
    settings.scripts.OnClick()
    assertRestored()
    assert(find("FontString", "WoW requires account authentication for listing comments."))
    find("Button", "Players").scripts.OnClick()
    C_LFGList.IsPlayerAuthenticatedForLFG, addon.db.listingRoles = auth, {}
    settings.scripts.OnClick()
    assertRestored()
    assert(find("FontString", "Choose at least one listing role."))
    find("Button", "Players").scripts.OnClick()
    assert(writes == roleWrites and addon.db.listingComment == savedDraft)
    addon.db.listingRoles = roles
end

-- Borrowed options must be safe to restore before the first write.
do
    local listing = LFGListingFrame
    local friendly = listing.NewPlayerFriendlyButton.CheckButton
    local marker, prior, writes = 912987, issecretvalue, roleWrites
    issecretvalue = function(value) return value == marker end
    for _, field in ipairs({
        { listing, "GetCategorySelection" }, { listing, "voiceMode" }, { nativeView, "generalPlaystyle" },
        { listing, "selectedActivities" }, { friendly, "GetChecked" }, { listing, "dirty" },
        { listing, "IsAnyActivitySelected" },
    }) do
        local owner, key = unpack(field)
        local original = owner[key]
        owner[key] = type(original) == "function" and function() return marker end or marker
        settings.scripts.OnClick()
        owner[key] = original
        assert(writes == roleWrites and nativeCategory == nil and #nativeActivities == 0,
            "cannot borrow an unreadable native option: " .. key)
        assertRestored()
        find("Button", "Players").scripts.OnClick()
    end
    issecretvalue = prior
end

-- A permanently denied restore must not retry writes on every roster/UI refresh.
for _, step in ipairs({
    { C_LFGList, "ClearCreationTextFields", "C_LFGList.ClearCreationTextFields" },
    { C_LFGListRoles, "SetRoles", "C_LFGListRoles.SetRoles" },
}) do
    for _, refusal in ipairs({ "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN", "false", "error", "unchanged", "recover" }) do
        resetDraftAfterRefresh()
        nativeComment = ""
        openComment()
        assertInline()
        nativeComment = "Remember this draft"
        commentChanged(edit, true)
        local api, name, target = unpack(step)
        local original, attempts = api[name], 0
        api[name] = function(...)
            attempts = attempts + 1
            if refusal == "recover" then
                if attempts < 5 then return false end
                return original(...)
            end
            if refusal == "false" then return false end
            if refusal == "error" then error("restore refused") end
            if refusal == "unchanged" then return end
            finderEvents.scripts.OnEvent(finderEvents, refusal, "PartyFinderForever",
                refusal == "ADDON_ACTION_BLOCKED" and target or "UNKNOWN()")
        end
        find("Button", "Players").scripts.OnClick()
        for _ = 1, 10 do
            addon.Refresh()
            finderEvents.scripts.OnEvent(finderEvents, "GROUP_ROSTER_UPDATE")
        end
        api[name] = original
        assert(attempts > 0 and attempts <= (refusal:find("ADDON") and 1 or 5),
            name .. " " .. refusal .. " made " .. attempts .. " restore attempts")
        assert(addon.db.listingComment == "Remember this draft" and not active)
        if refusal == "recover" then
            assert(nativeRoles.healer and nativeCategory == nil and nativeComment == "")
        else
            assert(nativeRoles.tank and nativeComment == (name == "SetRoles" and "" or addon.db.listingComment))
        end
        settings.scripts.OnClick()
        assertInline()
        find("Button", "Players").scripts.OnClick()
    end
end
resetDraftAfterRefresh()
nativeComment, addon.db.listingComment = "", savedDraft

local function startInlinePost()
    assert(not active)
    openComment()
    assertInline()
    local typed = "A comment for the refused listing."
    nativeComment = typed
    commentChanged(edit, true)
    clickNativePost()
    assert(select(3, addon.ListingState()), "the stock Post awaits a server response")
    assertInline()
    assert(not actualPost.enabled and not addon.CreateListing(),
        "the current draft stays visible without allowing a second Post")
    return typed
end

local function rejectedInlinePost(abandonFirst, replaceDraft)
    local typed = startInlinePost()
    if abandonFirst then
        find("Button", "Players").scripts.OnClick()
        assertRestored()
        assert(nativeComment == typed, "leaving Settings preserves the draft while its outcome is unknown")
    end
    if replaceDraft then nativeComment = "New stock draft" end
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ENTRY_CREATION_FAILED")
    assert(not select(3, addon.ListingState()) and addon.db.listingComment == typed)
    if not abandonFirst then
        assertInline()
        assert(nativeComment == typed, "a refused open draft remains available for retry")
        find("Button", "Players").scripts.OnClick()
    end
    assertRestored()
    if replaceDraft then
        assert(nativeComment == "New stock draft" and #nativeActivities == 2,
            "a refused old attempt must not discard newer native edits")
        LFGListingFrame:SetAllActivities(false)
        LFGListingFrame:ClearCategorySelection()
        LFGListingFrame:SetDirty(false)
        nativeComment = ""
    else
        assert(nativeComment == "" and nativeCategory == nil and #nativeActivities == 0,
            "an abandoned draft releases borrowed native state after its refusal")
    end
end
rejectedInlinePost(false)
rejectedInlinePost(true)
rejectedInlinePost(true, true)
do
    local oldLeader = leader
    for _, transition in ipairs({"loss", "unreadable", "replacement", "solo"}) do
        grouped, leader = transition ~= "solo", true
        local typed = startInlinePost()
        find("Button", "Players").scripts.OnClick()
        if transition == "replacement" then
            finderEvents.scripts.OnEvent(finderEvents, "GROUP_LEFT", LE_PARTY_CATEGORY_HOME)
            finderEvents.scripts.OnEvent(finderEvents, "GROUP_JOINED", LE_PARTY_CATEGORY_HOME)
        elseif transition == "solo" then
            grouped = true
            finderEvents.scripts.OnEvent(finderEvents, "GROUP_JOINED", LE_PARTY_CATEGORY_HOME)
            grouped = false
            finderEvents.scripts.OnEvent(finderEvents, "GROUP_LEFT", LE_PARTY_CATEGORY_HOME)
        elseif transition == "unreadable" then
            leader = nil
        else
            leader = false
        end
        finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ENTRY_CREATION_FAILED")
        assert(nativeComment == typed and #nativeActivities == 2,
            "a rejected post cannot clear another leader's draft: " .. transition)
        if transition == "unreadable" then
            leader = true
            addon.Refresh()
            assert(nativeComment == "" and #nativeActivities == 0,
                "ownership can be confirmed after a temporary read failure")
        end
        grouped, leader, nativeComment = false, oldLeader, ""
        resetDraftAfterRefresh()
    end
end

for _, refreshBeforeClose in ipairs({ true, false }) do
    local typed = startInlinePost()
    nativeComment = nil
    commentChanged(edit, true)
    assert(addon.db.listingComment == typed)
    nativeComment = "Edited while waiting for the server"
    if refreshBeforeClose then
        addon.Refresh()
        assert(addon.db.listingComment == nativeComment and not actualPost.enabled,
            "readable user text recovers while the original Post remains locked")
    end
    find("Button", "Players").scripts.OnClick()
    assertRestored()
    assert(addon.db.listingComment == nativeComment and nativeComment ~= "" and select(3, addon.ListingState()),
        "closing the same pending editor saves its recovered edit without clearing the form")
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ENTRY_CREATION_FAILED")
    assert(nativeComment == "" and not nativeCategory and #nativeActivities == 0,
        "a refused post releases its own recovered draft after the editor closes")
end

do
    local typed = startInlinePost()
    nativeComment = ""
    commentChanged(edit, false)
    nativeComment = typed
    commentChanged(edit, false)
    find("Button", "Players").scripts.OnClick()
    finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ENTRY_CREATION_FAILED")
    assert(nativeComment == typed and #nativeActivities == 2,
        "replacement before leaving Settings also transfers ownership of identical text")
    nativeComment = ""
    resetDraftAfterRefresh()
end
-- Stock callbacks can load another draft with the same text during cleanup.
for _, step in ipairs({ "clear", "focus" }) do
    for _, post in ipairs({ false, true }) do
        resetDraftAfterRefresh()
        local typed = "Same text in a different draft"
        if post then
            typed = startInlinePost()
        else
            openComment()
            nativeComment = typed
            commentChanged(edit, true)
        end
        local clear, focus = C_LFGList.ClearCreationTextFields, edit.ClearFocus
        local function replaceText()
            nativeComment = ""
            commentChanged(edit, false)
            nativeComment = typed
            commentChanged(edit, false)
        end
        if step == "clear" then C_LFGList.ClearCreationTextFields = replaceText else edit.ClearFocus = replaceText end
        find("Button", "Players").scripts.OnClick()
        if post then finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ENTRY_CREATION_FAILED") end
        C_LFGList.ClearCreationTextFields, edit.ClearFocus = clear, focus
        addon.Refresh()
        assert(nativeComment == typed and #nativeActivities == 2 and nativeRoles.tank,
            "never retry cleanup on a replacement draft loaded during " .. step)
        nativeComment = ""
    end
end

-- A pending Post can outlive Settings. A refusal may only release the same
-- uninterrupted edit, whether the text was readable or not.
for _, delay in ipairs({ "none", "combat", "status" }) do
    for _, source in ipairs({ "inline", "native", "programmatic", "replacement", "retyped" }) do
        resetDraftAfterRefresh()
        local typed = startInlinePost()
        if source ~= "retyped" then
            nativeComment = nil
            commentChanged(edit, true)
        end
        find("Button", "Players").scripts.OnClick()
        assertRestored()
        local recovered = "Text after closing Settings"
        nativeComment = recovered
        if source == "replacement" then
            nativeView.Comment = { EditBox = edit }
        elseif source == "retyped" then
            commentChanged(edit, true)
            recovered, nativeComment = typed, typed
            commentChanged(edit, true)
        elseif source ~= "inline" then
            commentChanged(edit, source == "native")
        end
        if delay == "combat" then
            combat = true
            loader.scripts.OnEvent(loader, "PLAYER_REGEN_DISABLED")
        elseif delay == "status" then
            active = nil
        end
        finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ENTRY_CREATION_FAILED")
        if delay ~= "none" then
            assert(nativeComment == recovered and addon.db.listingComment == typed)
            combat, active = false, false
            if delay == "combat" then loader.scripts.OnEvent(loader, "PLAYER_REGEN_ENABLED")
            else finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE") end
        end
        if source == "inline" then
            assert(addon.db.listingComment == recovered and nativeComment == "" and #nativeActivities == 0 and nativeRoles.healer,
                "a refused post must recover its own edit after closing Settings: " .. delay)
        else
            assert(addon.db.listingComment == typed and nativeComment == recovered and #nativeActivities == 2 and nativeRoles.tank,
                "a refused post must leave a newer " .. source .. " draft untouched: " .. delay)
            nativeView.Comment, nativeComment = actualComment, ""
        end
    end
end
resetDraftAfterRefresh()

local combatDraftText = startInlinePost()
combat = true
loader.scripts.OnEvent(loader, "PLAYER_REGEN_DISABLED")
assertRestored()
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ENTRY_CREATION_FAILED")
assert(nativeComment == combatDraftText, "a refusal during combat defers native state restoration")
combat = false
loader.scripts.OnEvent(loader, "PLAYER_REGEN_ENABLED")
assertRestored()
assert(nativeComment == "" and nativeCategory == nil and #nativeActivities == 0)
find("Button", "Players").scripts.OnClick()

startInlinePost()
addon.SetAutomaticDungeonSelection(true)
assertRestored()
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ENTRY_CREATION_FAILED")
assert(nativeComment == "" and nativeCategory == nil and #nativeActivities == 0,
    "a selection change does not leave the refused draft attached")
addon.SetAutomaticDungeonSelection(false)
find("Button", "Players").scripts.OnClick()

local soloDraft = startInlinePost()
grouped, leader = true, false
finderEvents.scripts.OnEvent(finderEvents, "GROUP_ROSTER_UPDATE")
assertRestored()
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ENTRY_CREATION_FAILED")
assert(nativeComment == soloDraft and #nativeActivities == 2,
    "losing the ability to list detaches the editor and protects native state in the new group")
grouped = false
LFGListingFrame:SetAllActivities(false)
LFGListingFrame:ClearCategorySelection()
LFGListingFrame:SetDirty(false)
nativeComment = ""
find("Button", "Players").scripts.OnClick()
addon.db.listingComment = savedDraft

openComment()
assertInline()
assert(focused and find("FontString", savedDraft))
nativeComment = "New comment typed into the genuine field."
commentChanged(edit, true)
assert(addon.db.listingComment == nativeComment)
do
    local clean, prior = nativeComment, issecretvalue
    nativeComment = "unavailable comment"
    issecretvalue = function(value) return value == "unavailable comment" end
    assert(addon.NativeListingComment() == nil)
    commentChanged(edit, true)
    assert(addon.db.listingComment == clean)
    issecretvalue, nativeComment = prior, clean
    commentChanged(edit, true)
    -- If the stock script aborts after PreClick, the next frame releases the temporary guard.
    actualPost.scripts.PreClick(actualPost)
    local finishInterrupted = table.remove(deferred)
    finishInterrupted()
    assertInline()
    assert(actualPost.enabled and not select(3, addon.ListingState()) and nativeComment == clean)
end
listingError = nil
for _, event in ipairs({ "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do
    for _, api in ipairs({ "C_LFGList.CreateListing()", "C_LFGList.CreateListing", "UNKNOWN()" }) do
        nativePostEffect = function() finderEvents.scripts.OnEvent(finderEvents, event, "PartyFinderForever", api) end
        clickNativePost()
        assert(not select(3, addon.ListingState()) and actualPost.enabled and listingError,
            "a protected call refusal inside the native click must not start a timeout")
        assert(nativeComment == "New comment typed into the genuine field." and addon.db.listingComment == nativeComment)
        listingError = nil
    end
end
nativePostEffect = nil
refuseNativePost = true
local clicksBeforeInlinePost = nativePostClicks
clickNativePost()
local _, _, refusedNativePost = addon.ListingState()
assert(not refusedNativePost and listingError and nativeComment == addon.db.listingComment,
    "a refusal inside the stock click does not start a wait even after an earlier timeout")
assertInline()
refuseNativePost = false
nativePostEffect = function()
    local enabled = edit.IsEnabled
    edit.IsEnabled = function() return false end
    LFGListingFrame:UpdatePostButtonEnableState()
    edit.IsEnabled = enabled
    finderEvents.scripts.OnEvent(finderEvents, "ADDON_ACTION_BLOCKED", "OtherAddon", "C_LFGList.CreateListing()")
    finderEvents.scripts.OnEvent(finderEvents, "ADDON_ACTION_BLOCKED", "PartyFinderForever", "C_LFGList.Search()")
end
clickNativePost()
nativePostEffect = nil
local _, _, nativePostPending = addon.ListingState()
assert(nativePostPending and nativePostPending.kind == "create", "the native Post reserves the listing until its outcome")
assert(nativeComment == addon.db.listingComment and LFGListingFrame:IsAnyActivitySelected(),
    "temporarily disabling the editor during stock submission must not release its draft")
assertInline()
nativeComment = "One more edit before confirmation"
commentChanged(edit, true)
assert(addon.db.listingComment == nativeComment and not actualPost.enabled,
    "editing the same form while its own post is pending saves the text without unlocking Post")
local nativePostTimer = deferred[#deferred]
find("Button", "Players").scripts.OnClick()
assert(find("Button", "Listing…") == submit and not submit.enabled)
local publishedBeforeFollowup, textBeforeFollowup = #publications, nativeComment
assert(not addon.CreateListing() and #publications == publishedBeforeFollowup and nativeComment == textBeforeFollowup,
    "direct posting cannot overlap a pending native Post or clear its comment")
find("Button", "Settings").scripts.OnClick()
active = true
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
nativePostTimer()
local _, publishedByNative, waitingForNative = addon.ListingState()
assert(publishedByNative and not waitingForNative, "native activation settles the pending Post before its timer")
assert(nativePostClicks == clicksBeforeInlinePost + 2 and not focused)
assertRestored()
assert(nativeCategory == addon.dungeonCategory and #nativeActivities == 2
    and nativeComment == addon.db.listingComment, "a posted listing keeps its native state")
active = false
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
assert(retryComment:IsVisible(), "Settings can reopen the comment field after the listing ends")
find("Button", "Players").scripts.OnClick()

settings.scripts.OnClick()
assertInline()
nativeComment = nil
commentChanged(edit, true)
nativeComment = "Recovered at handoff."
do
    local nativeFocus = edit.SetFocus
    edit.SetFocus = function() error("scripted native focus is forbidden") end
    find("Button", "Open Blizzard form").scripts.OnClick()
    edit.SetFocus = nativeFocus
end
assertRestored()
assert(not submit:IsVisible())
assert(addon.db.listingComment == "Recovered at handoff." and nativeComment == addon.db.listingComment,
    "handing off an owned draft saves its recovered comment and keeps the text in the stock form despite a focus refusal")
SlashCmdList.PARTYFINDERFOREVER("settings")
assertInline()
do
    local put = actualPost.SetPoint
    actualPost.SetPoint = function() end
    find("Button", "Open Blizzard form").scripts.OnClick()
    local before = nativePostClicks
    clickNativePost()
    assert(not actualPost.enabled and nativePostClicks == before and not select(3, addon.ListingState()),
        "native Post cannot act during a failed handoff")
    actualPost.SetPoint = put
    addon.Refresh()
    assertRestored()
    assert(actualPost.enabled)
    SlashCmdList.PARTYFINDERFOREVER("settings")
    assertInline()
end
find("Button", "Open Blizzard form").scripts.OnClick()
assertRestored()
assert(focused and not submit:IsVisible(), "normal native focus still works")
clickNativePost()
local _, _, fallbackPostPending = addon.ListingState()
assert(fallbackPostPending and not addon.CreateListing(), "a Post after explicit handoff also reserves the managed draft")
deferred[#deferred]()
local _, _, fallbackStillPending = addon.ListingState()
assert(not fallbackStillPending, "a missing native outcome allows a retry after the bounded wait")
SlashCmdList.PARTYFINDERFOREVER("settings")
assertInline()

find("Button", "Players").scripts.OnClick()
local setPostLevel = actualPost.SetFrameLevel
actualPost.SetFrameLevel = function(self, level)
    if level > 4 then return end
    setPostLevel(self, level)
end
settings.scripts.OnClick()
assertRestored()
assert(find("Button", "Open Blizzard form") and not submit:IsVisible(),
    "when native controls cannot mount, Settings keeps the explicit fallback")
actualPost.SetFrameLevel = setPostLevel
find("Button", "Players").scripts.OnClick()

function UnitFactionGroup() return "Horde" end
local searchResults = {
    { leaderName = "Commenter", numMembers = 1, activityIDs = { 1 }, comment = "Learning | first run" },
    { leaderName = "Quiet", numMembers = 1, activityIDs = { 1 }, comment = "" },
    { leaderName = "Restricted", numMembers = 1, activityIDs = { 1 }, comment = "restricted" },
    { leaderName = "Team", numMembers = 3, activityIDs = { 1 }, comment = "Bring water" },
    { leaderName = "Hunter placeholder", numMembers = 1, activityIDs = { 1 } },
    { leaderName = "Real hunter spec", numMembers = 1, activityIDs = { 1 } },
}
function canaccessvalue(value) return value ~= "restricted" end
C_LFGList.Search = function() end
C_LFGList.GetFilteredSearchResults = function() return 6, { 1, 2, 3, 4, 5, 6 } end
C_LFGList.GetSearchResultInfo = function(id) return searchResults[id] end
C_LFGList.GetSearchResultPlayerInfo = function(id)
    local specNames = { "Elemental", "Shaman", "restricted", nil, " hunter ", "Beast Mastery" }
    return { classFilename = id >= 5 and "HUNTER" or "SHAMAN", level = 31,
        className = id < 5 and "Shaman" or nil, specName = specNames[id], lfgRoles = { dps = true } }
end
C_LFGList.GetSearchResultLeaderInfo = function()
    return { classFilename = "HUNTER", specName = "Survival", lfgRoles = { dps = true } }
end
addon.db.fitsMe = false -- The comment test includes a group with unreported vacancies.
search()
local timersBeforeSearchResult = #deferred
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
assert(#deferred == timersBeforeSearchResult + 1)
table.remove(deferred, #deferred)()
local card = assert(find("FontString", "Commenter")).parent
assert(card.commentMark:IsVisible() and not find("FontString", "Quiet").parent.commentMark:IsVisible())
assert(not find("FontString", "Restricted").parent.commentMark:IsVisible())
local tooltip = {}
GameTooltip = { GetOwner = function() end, SetOwner = function() tooltip = {} end, SetText = function() end, Show = function() end,
    AddLine = function(_, line) tooltip[#tooltip + 1] = line end }
card.scripts.OnEnter(card)
assert(tooltip[1] == "Level 31 · Elemental" and card.icons.dps:IsVisible())
assert(tooltip[#tooltip] == "Comment: Learning || first run")
for _, name in ipairs({ "Quiet", "Restricted", "Hunter placeholder" }) do
    local playerCard = find("FontString", name).parent
    playerCard.scripts.OnEnter(playerCard)
    assert(tooltip[1] == "Level 31" and playerCard.icons.dps:IsVisible())
end
local hunter = assert(find("FontString", "Real hunter spec")).parent
hunter.scripts.OnEnter(hunter)
assert(tooltip[1] == "Level 31 · Beast Mastery")
find("Button", "Groups (1)").scripts.OnClick()
local team = assert(find("FontString", "Team")).parent
team.scripts.OnEnter(team)
assert(tooltip[1] == "3 players · Leader: Survival")
assert(team.commentMark:IsVisible() and tooltip[#tooltip] == "Comment: Bring water")

LFGListingFrame:SetAllActivities(false)
LFGListingFrame:ClearCategorySelection()
LFGListingFrame:SetDirty(false)
nativeComment = ""
local unconfirmedText = startInlinePost()
loader.scripts.OnEvent(loader, "PLAYER_LOGOUT")
assertRestored()
assert(select(3, addon.ListingState()) and nativeComment == unconfirmedText,
    "logout does not roll back a listing whose server response is still pending")
deferred[#deferred]()
assertRestored()
assert(not select(3, addon.ListingState()) and nativeComment == unconfirmedText,
    "a timed-out draft leaves the native state alone while the outcome remains uncertain")
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_ENTRY_CREATION_FAILED")
assert(nativeComment == unconfirmedText, "an unattributed late failure cannot erase the timed-out draft")

print("Passed direct listing, saved preferences, native composer, and comment save, reuse and removal")
