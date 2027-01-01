-- Run with Lua 5.1 and pass the addon directory as the first argument.
local fixturePath = (arg[0]:match("^(.*[/\\])") or "") .. "window_fixture.lua"
local addon, frames, deferred, events, search = assert(loadfile(fixturePath))(arg[1] or ".")

local now, partyCount = 1, 0
local canInvite, lockdown, confirmInvite, inviteThrows, combat = true, false, false, false, false
local requestThrows = false
local grouped, leader, assistant, partyFull = false, false, false, false
local calls = {}
function GetTime() return now end
function InCombatLockdown() return combat end
function UnitFactionGroup() return "Horde" end
function GetNumGroupMembers() return partyCount end
function IsInGroup() return grouped end
function UnitIsGroupLeader() return leader end
function UnitIsGroupAssistant() return assistant end
function IsInRaid() return false end
function UnitClass() return "Mage", "MAGE" end
function UnitGroupRolesAssigned() return "NONE" end
ChatFrameUtil = { SendTell = function(target) calls[#calls + 1] = { "open", target } end }
C_PartyInfo = {
    CanInvite = function() return canInvite end,
    IsPartyFull = function() return partyFull end,
    InviteUnit = function(target)
        if inviteThrows then error("protected invite failed") end
        calls[#calls + 1] = { "invite", target }
        if confirmInvite then events.scripts.OnEvent(events, "INVITE_TO_PARTY_CONFIRMATION", target .. "-Realm") end
    end,
    RequestInviteFromUnit = function(target, tank, healer, dps)
        if requestThrows then error("protected request failed") end
        calls[#calls + 1] = { "request", target, tank = tank, healer = healer, dps = dps }
    end,
}
C_ChatInfo = {
    InChatMessagingLockdown = function() return lockdown end,
    SendChatMessage = function(text, chatType, _, target)
        assert(chatType == "WHISPER")
        calls[#calls + 1] = { "send", target, text }
    end,
}
local originalActivity = C_LFGList.GetActivityInfoTable
C_LFGList.GetActivityInfoTable = function(id)
    local activity = originalActivity(id)
    if activity then activity.maxNumPlayers = 5 end
    return activity
end
local results = {
    { activityIDs = { 1 }, hasSelf = false, isDelisted = false, leaderName = "Solo", numMembers = 1, partyGUID = "old-solo" },
    { activityIDs = { 1 }, hasSelf = false, isDelisted = false, leaderName = "Group leader", numMembers = 4 },
}
C_LFGList.GetSearchResultInfo = function(id) return results[id] end
C_LFGList.Search = function() return true end
C_LFGList.GetFilteredSearchResults = function() return 2, { 1, 2 } end
C_LFGList.GetSearchResultPlayerInfo = function() return {} end
C_LFGList.GetSearchResultLeaderInfo = function() return {} end
addon.db.manualDungeonSelection = true
addon.db.activities = { [1] = true, [2] = true }
local function completeSearch()
    search()
    local timerCount = #deferred
    events.scripts.OnEvent(events, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
    assert(#deferred == timerCount + 1)
    table.remove(deferred)()
end
results[1].leaderName, results[2].leaderName = "  ", "\226\128\139"
completeSearch()
for _, row in ipairs({ assert(addon.players[1]), assert(addon.groups[1]) }) do
    assert(row.nameMissing and not row.target, "invisible names are not usable identities")
    assert(not addon.Act(row) and not addon.OpenWhisper(row) and #calls == 0)
end
results[1].leaderName, results[2].leaderName = "Solo", "Group leader"
completeSearch()
local solo, group = assert(addon.players[1]), assert(addon.groups[1])
local function assertAction(kind, target, pattern)
    local call = assert(table.remove(calls, 1))
    assert(call[1] == kind and call[2] == target)
    if pattern then assert(call[3]:find(pattern, 1, true)) end
end

do
    local getAvailable = C_LFGList.GetAvailableActivities
    local function removeSelectedDungeon() return {2} end
    for _, action in ipairs({addon.Refresh, addon.Act, addon.OpenWhisper}) do
        C_LFGList.GetAvailableActivities = removeSelectedDungeon
        action(solo)
        assert(#calls == 0 and #addon.players == 0 and #addon.groups == 0,
            "a catalog change without an event must invalidate cards before displaying or contacting them")
        C_LFGList.GetAvailableActivities = getAvailable
        completeSearch()
        solo, group = assert(addon.players[1]), assert(addon.groups[1])
    end
    C_LFGList.GetAvailableActivities = function() return {2,1} end
    addon.Refresh()
    assert(solo.target and #addon.players == 1, "reordering the same dungeons keeps the search usable")
    C_LFGList.GetAvailableActivities = function() end
    assert(not addon.OpenWhisper(group) and #calls == 0 and not solo.target,
        "a temporarily unreadable catalog must also stop old contacts")
    C_LFGList.GetAvailableActivities = getAvailable
    completeSearch()
    solo, group = assert(addon.players[1]), assert(addon.groups[1])
end
do
    local function expectNoInvite()
        local ok, reason = addon.Act(solo)
        assert(ok == false and reason and #calls == 0 and not addon.ContactHistory(solo),
            "incomplete party information cannot authorize an invite, suggestion or whisper")
    end
    grouped, leader, partyCount = true, true, 0
    expectNoInvite()
    grouped, partyCount = false, 3
    expectNoInvite()
    grouped = nil
    expectNoInvite()
    grouped, leader = true, nil
    expectNoInvite()
    leader, assistant = false, nil
    expectNoInvite()
    leader, assistant = true, false
    local activityInfo = C_LFGList.GetActivityInfoTable
    local limit = 3
    C_LFGList.GetActivityInfoTable = function(id)
        local info = activityInfo(id)
        if info then info.maxNumPlayers = limit end
        return info
    end
    assert(solo.activity.capacity == 5)
    expectNoInvite()
    limit = nil
    expectNoInvite()
    completeSearch()
    solo = assert(addon.players[1])
    expectNoInvite()
    leader = false
    expectNoInvite()
    C_LFGList.GetActivityInfoTable = activityInfo
    completeSearch()
    solo, group = assert(addon.players[1]), assert(addon.groups[1])
end
grouped, leader, partyCount = true, true, 5
local blocked, reason = addon.Act(solo)
assert(blocked == false and reason and #calls == 0, "a full dungeon party neither invites nor whispers")
grouped, leader, partyCount, canInvite = false, false, 0, false
assert(addon.Act(solo) == false and #calls == 0, "native invite permission cannot be skipped")
canInvite, combat = true, true
for _, entry in ipairs({ solo, group }) do
    local allowed, combatError = addon.Act(entry)
    assert(allowed == false and combatError and combatError:find("combat", 1, true) and #calls == 0,
        "combat blocks the card action and explains why without using the action cooldown")
end
combat, confirmInvite = false, true
addon.Act(solo)
assertAction("invite", "Solo")
assert(#calls == 0, "a pending native confirmation has not sent an invite whisper")
assert(not addon.ContactHistory(solo), "a pending confirmation is not a sent invite")

confirmInvite, now = false, 3
inviteThrows = true
assert(addon.Act(solo) == false and #calls == 0, "a native invite error suppresses its whisper")
assert(not addon.ContactHistory(solo))
inviteThrows, now = false, 5
addon.Act(solo)
assertAction("invite", "Solo")
assertAction("send", "Solo", "Need a tank, a healer, 2 DPS.")
assert(addon.ContactHistory(solo).action == "invite")
local _, pause = addon.Act(group)
assert(pause and not addon.ContactHistory(group))
assert(#calls == 0, "the click cooldown also covers a second card")

now, lockdown = 7, true
assert(addon.Act(group) == false and #calls == 0, "a locked chat does not call SendChatMessage")
now, lockdown = 9, false
addon.Act(group)
assertAction("send", "Group leader", "level 32 Mage")
assert(addon.ContactHistory(group).action == "joinMessage")
completeSearch()
assert(addon.ContactHistory(addon.players[1]).time == 5)
assert(not addon.ContactHistory({target="Another", count=1, id=solo.id}))
addon.OpenWhisper(group)
assertAction("open", "Group leader")
now = 11
for _, mark in ipairs({ "\205\143", "\225\160\142", "\225\133\159", "\225\133\160", "\227\133\164", "\239\190\160",
    "\194\173", "\239\184\128", "\239\184\143", "\226\129\161", "\226\129\162",
    "\226\129\163", "\226\129\164", "\243\160\132\128", "\243\160\135\175",
    "\226\160\128", -- Braille pattern blank
    "\239\191\185", "\239\191\186", "\239\191\187", -- interlinear annotation controls
    "\240\157\133\179", "\240\157\133\186", -- musical formatting controls
    "\1", "\31", "\127", "\194\128", "\194\159" }) do
    addon.db.askText = mark
    assert(addon.ResolveCardAction(group) == "request", "formatting alone must not trigger whispers")
    addon.SaveListingComment(mark)
    assert(addon.db.listingComment == nil)
    assert(addon.RenderTemplate("字" .. mark, {}) == "字" .. mark)
end
assert(addon.RenderTemplate("\226\160\129", {}) == "\226\160\129", "a raised Braille dot is visible")
for _, blank in ipairs({ " ", "\194\160", "\227\128\128", "\226\128\137 \227\128\128", "\239\187\191\226\128\139" }) do
    addon.db.askText = blank
    assert(addon.ResolveCardAction(group) == "request", "visually blank templates must request entry")
end
assert(addon.RenderTemplate("Mage\227\128\128你好", {}) == "Mage\227\128\128你好",
    "nonblank templates keep their Unicode spacing")
addon.SaveListingComment("\227\128\128")
assert(addon.db.listingComment == nil, "visual-blank comments do not persist")
local directionOnly = "\226\128\142\226\128\143\226\128\170\226\128\172\226\129\166\226\129\169\216\156"
addon.db.askText = directionOnly
assert(addon.ResolveCardAction(group) == "request", "direction markers alone cannot form a join whisper")
addon.SaveListingComment(directionOnly)
assert(addon.db.listingComment == nil, "direction markers alone cannot form a listing comment")
assert(addon.RenderTemplate(directionOnly .. "Привет", {}) == directionOnly .. "Привет")
local joined = "A\226\128\141B"
assert(addon.RenderTemplate(joined, {}) == joined, "preserve joiners in real messages")
addon.db.listingComment = "\239\187\191"
addon.InitializeSettings()
assert(addon.db.listingComment == nil, "old empty comment drafts should not leave a blank tooltip")
addon.db.askText = " "
addon.db.listingRoles = { tank = false, healer = true, dps = true }
addon.Act(group)
assert(calls[1].tank == false and calls[1].healer == true and calls[1].dps == true,
    "a blank ask template conveys the selected multi-role preferences to the native request")
assertAction("request", "Group leader")
addon.Act(group)
assert(#calls == 0, "an empty join template requests entry without a whisper and uses the action cooldown")
local isInGroup = IsInGroup
function IsInGroup() return false end
C_LFGList.HasActiveEntryInfo = function() return true end
C_LFGListRoles = { GetRoles = function() return { tank = true, healer = false, dps = false } end }
now = 13
addon.Act(group)
assert(calls[1].tank == true and calls[1].healer == false and calls[1].dps == false,
    "an active solo listing uses its actual roles just like the visible role controls")
assertAction("request", "Group leader")
C_LFGListRoles.GetRoles = function() return nil end
now = 15
addon.Act(group)
assert(calls[1].tank == nil and calls[1].healer == nil and calls[1].dps == nil,
    "unreadable active roles stay unspecified instead of using a conflicting saved preference")
assertAction("request", "Group leader")
function IsInGroup() return true end
now = 17
addon.Act(group)
assert(calls[1].tank == false and calls[1].healer == true and calls[1].dps == true,
    "party requests use the editable role preferences")
assertAction("request", "Group leader")
IsInGroup = isInGroup
C_LFGList.HasActiveEntryInfo = function() return false end
addon.db.listingRoles = { tank = false, healer = false, dps = false }
now = 19
addon.Act(group)
assert(calls[1].tank == nil and calls[1].healer == nil and calls[1].dps == nil,
    "all roles unchecked retains a role-agnostic native request")
assertAction("request", "Group leader")
now, requestThrows = 21, true
local ok, requestError = addon.Act(group)
assert(ok == false and requestError and #calls == 0, "a native request error is reported without sending a whisper")
now, requestThrows = 23, false
do
    local originalAccess, hidden = canaccessvalue, {}
    canaccessvalue = function(value) return value ~= hidden and originalAccess(value) end
    results[2].partyGUID = hidden
    assert(addon.OpenWhisper(group) == false and addon.Act(group) == false and #calls == 0,
        "a hidden party identity cannot match a previously absent GUID")
    completeSearch()
    assert(not addon.groups[1].target, "a group with a restricted GUID cannot offer an action")
    results[2].partyGUID = nil
    assert(addon.OpenWhisper(addon.groups[1]) == false and #calls == 0,
        "an earlier restricted identity cannot become actionable when the GUID is absent")
    canaccessvalue = originalAccess
end
results[2].partyGUID = "replacement-group"
local staleAction, staleActionError = addon.Act(group)
local staleWhisper, staleWhisperError = addon.OpenWhisper(group)
assert(staleAction == false and staleWhisper == false and staleActionError == addon.staleListingMessage
    and staleWhisperError == staleActionError and #calls == 0,
    "an older card cannot contact a newly identified group and explains how to recover")
completeSearch()
addon.OpenWhisper(addon.groups[1])
assertAction("open", "Group leader")
results[1].activityIDs = { 2 }
addon.Act(solo)
addon.OpenWhisper(solo)
assert(#calls == 0, "a stale card cannot act for an activity that left the listing")
results[1].activityIDs, results[1].partyGUID = { 1 }, "new-solo"
addon.Act(solo)
assert(#calls == 0, "a stale card cannot act on a replacement listing from the same leader")

results[1].partyGUID = "old-solo"
grouped, partyCount, canInvite = true, 3, false
addon.Act(solo)
assertAction("invite", "Solo")
assert(#calls == 0, "a suggestion uses the native invite API without whispering to the candidate")
addon.Act(solo)
assert(#calls == 0, "a suggestion shares the action cooldown")
now, partyCount = 25, 5
assert(addon.Act(solo) == false and #calls == 0, "a full dungeon party cannot suggest an invite")
partyCount, partyFull = 3, true
assert(addon.Act(solo) == false and #calls == 0, "native party capacity also applies to suggestions")
partyFull, inviteThrows = false, true
local suggested, suggestionError = addon.Act(solo)
assert(suggested == false and suggestionError:find("suggest", 1, true) and #calls == 0)
now, inviteThrows, leader, canInvite = 27, false, true, true
addon.Act(solo)
assertAction("invite", "Solo")
assertAction("send", "Solo", "Invited you")
now, leader, assistant = 29, false, true
addon.Act(solo)
assertAction("invite", "Solo")
assertAction("send", "Solo", "Invited you")

grouped, leader, assistant, partyCount, now = false, false, false, 0, 31
C_LFGList.HasActiveEntryInfo = function() return true end
C_LFGListRoles.GetRoles = function() error("roles are temporarily unreadable") end
local assignedRole = UnitGroupRolesAssigned
function UnitGroupRolesAssigned() return "TANK" end
addon.Act(solo)
assertAction("invite", "Solo")
assertAction("send", "Solo", "4 spots left.")
UnitGroupRolesAssigned = assignedRole

now, lockdown = 33, true
local requested, whisperError = addon.Act(solo, "invite")
assert(requested == false and whisperError == "Invite requested. WoW could not send the follow-up whisper.")
assertAction("invite", "Solo")
assert(#calls == 0, "whisper failure does not issue another invite or report that the invite failed")

group = assert(addon.groups[1])
now, lockdown = 35, false
addon.db.askText = "%talents%"
assert(addon.ResolveCardAction(group) == "request", "a message that renders empty uses the native request label")
local changed, actionError = addon.Act(group, "joinMessage")
assert(changed == false and actionError:find("action changed", 1, true) and #calls == 0)
addon.Act(group, "request")
assertAction("request", "Group leader")

now = 37
addon.db.askText = "Ready to join"
assert(addon.ResolveCardAction(group) == "joinMessage")
assert(addon.Act(group, "request") == false and #calls == 0, "a stale request cannot become a join whisper")
addon.Act(group, "joinMessage")
assertAction("send", "Group leader", "Ready to join")

now, grouped, leader, canInvite, partyCount = 39, true, false, false, 3
assert(addon.Act(solo, "invite") == false and #calls == 0, "a stale invite cannot turn into a suggestion")
addon.Act(solo, "suggest")
assertAction("invite", "Solo")
assert(#calls == 0, "a rejected stale click leaves the real action immediately available")
now = 40
results[2].isDelisted = true
local coolingDown, cooldownError = addon.Act(group, "joinMessage")
assert(coolingDown == false and cooldownError == addon.staleListingMessage and #calls == 0,
    "an earlier valid action does not suppress stale listing feedback")
results[2].isDelisted = false
assert(addon.Act(group, "joinMessage") == nil and #calls == 0, "a current action still observes the cooldown")

local nativeSendTell = ChatFrameUtil.SendTell
ChatFrameUtil.SendTell = function(target)
    assert(target == "Group leader")
    error("native chat field is unavailable")
end
local opened, whisperError = addon.OpenWhisper(group)
assert(opened == false and whisperError and whisperError:find("open", 1, true) and #calls == 0,
    "a refused manual whisper is reported without escaping the card callback or sending a message")
ChatFrameUtil.SendTell = nativeSendTell
addon.OpenWhisper(group)
assertAction("open", "Group leader")

local nativeInvite, nativeSend = C_PartyInfo.InviteUnit, C_ChatInfo.SendChatMessage
local nativeRequest = C_PartyInfo.RequestInviteFromUnit
local function blockedCall()
    events.scripts.OnEvent(events, "ADDON_ACTION_BLOCKED", "PartyFinderForever", "UNKNOWN()")
end
now, grouped, canInvite, partyCount = 43, false, true, 0
C_PartyInfo.InviteUnit = blockedCall
assert(addon.Act(solo, "invite") == false and #calls == 0, "a blocked invite must not whisper success")
now, addon.db.askText = 45, ""
C_PartyInfo.RequestInviteFromUnit = blockedCall
assert(addon.Act(group, "request") == false, "a blocked request must report failure")
now, addon.db.askText = 47, "Join"
C_ChatInfo.SendChatMessage = function()
    events.scripts.OnEvent(events, "ADDON_ACTION_FORBIDDEN", "PartyFinderForever", "UNKNOWN()")
end
assert(addon.Act(group, "joinMessage") == false, "a forbidden whisper must report failure")
ChatFrameUtil.SendTell = blockedCall
assert(addon.OpenWhisper(group) == false, "a blocked chat field must report failure")
now, C_ChatInfo.SendChatMessage = 49, nativeSend
C_PartyInfo.InviteUnit = function(target)
    events.scripts.OnEvent(events, "ADDON_ACTION_BLOCKED", "OtherAddon", "UNKNOWN()")
    nativeInvite(target)
end
addon.Act(solo, "invite")
assertAction("invite", "Solo")
assertAction("send", "Solo", "Invited you")

C_PartyInfo.RequestInviteFromUnit = nativeRequest
addon.db.askText, addon.db.listingRoles = "", {healer=true, dps=true}
C_LFGListRoles.GetRoles = function() return { tank=true, healer=false, dps=false } end
for _, unknown in ipairs({ "listing", "party" }) do
    now = now + 2
    function IsInGroup() if unknown ~= "party" then return false end end
    C_LFGList.HasActiveEntryInfo = function() if unknown ~= "listing" then return true end end
    addon.Act(group)
    assert(calls[1].tank == nil and calls[1].healer == nil and calls[1].dps == nil,
        "do not send potentially stale roles during an uncertain " .. unknown .. " update")
    assertAction("request", "Group leader")
end

do
    IsInGroup = isInGroup
    C_LFGList.HasActiveEntryInfo = function() return false end
    local inferred = "tank"
    addon.PreferredRole = function() return inferred end
    local errorText
    UIErrorsFrame = { AddMessage=function(_, message) errorText = message end }
    local function visible(kind, name)
        for _, frame in ipairs(frames) do
            if frame.kind == kind and frame.label == name and frame:IsVisible() then return frame end
        end
        error(name)
    end
    local function press(name)
        errorText = nil
        local plus = visible("FontString", name).parent.action
        plus.scripts.OnMouseDown(plus, "LeftButton")
        return function() plus.scripts.OnClick(plus, "LeftButton") end
    end
    addon.db.listingRoles, addon.db.fitsMe = nil, false
    grouped, partyCount, leader, now = false, 0, false, now + 2
    completeSearch()
    local release = press("Solo")
    grouped, partyCount, leader = true, 2, true
    release()
    assert(#calls == 0 and errorText, "a solo invite cannot invite someone into a different party")
    leader = false
    release = press("Solo")
    events.scripts.OnEvent(events, "PARTY_LEADER_CHANGED")
    release()
    assert(#calls == 0 and errorText, "do not suggest someone to a new leader on release")
    local options = {}
    MenuUtil = {CreateContextMenu=function(owner, populate)
        populate(owner, {
            CreateTitle=function() end,
            CreateButton=function(_, name, callback) options[name] = callback end,
        })
    end}
    local function openMenu(name)
        errorText = nil
        local card = visible("FontString", name).parent
        card.scripts.OnMouseDown(card, "RightButton")
        card.scripts.OnMouseUp(card, "RightButton", true)
    end
    openMenu("Solo")
    events.scripts.OnEvent(events, "PARTY_LEADER_CHANGED")
    options["Suggest Invite"]()
    assert(#calls == 0 and errorText, "the menu cannot suggest a player to a different leader either")
    leader = true
    release = press("Solo")
    assert(events.events.GROUP_LEFT and events.events.GROUP_JOINED)
    events.scripts.OnEvent(events, "GROUP_LEFT", LE_PARTY_CATEGORY_HOME)
    events.scripts.OnEvent(events, "GROUP_JOINED", LE_PARTY_CATEGORY_HOME)
    release()
    assert(#calls == 0 and errorText, "two leader roles in succession need not belong to the same party")
    grouped, partyCount, leader = false, 0, false
    visible("Button", "Groups (1)").scripts.OnClick()
    release = press("Group leader")
    inferred = "dps"
    release()
    assert(#calls == 0 and errorText, "a transient talent change must not send a different role")
    press("Group leader")()
    assert(calls[1] and calls[1].dps and not calls[1].tank,
        "the first retry must use the visible new role without waiting for a talent event")
    assertAction("request", "Group leader")
    now = now + 2
    inferred = "tank"
    addon.db.askText = "Ready"
    openMenu("Group leader")
    addon.db.askText = "Other message"
    options["Send join message"]()
    assert(#calls == 0 and errorText, "do not substitute new text for a previously opened menu item")
    addon.db.askText = ""
    press("Group leader")()
    assert(calls[1].tank and not calls[1].dps, "a rejected click must not consume the cooldown")
    assertAction("request", "Group leader")
end

do
    local request = C_PartyInfo.RequestInviteFromUnit
    C_PartyInfo.RequestInviteFromUnit = function(target, ...)
        request(target, ...)
        if events.events.REQUEST_INVITE_CONFIRMATION then
            events.scripts.OnEvent(events, "REQUEST_INVITE_CONFIRMATION", target, 0, true, ...)
        end
    end
    local previous = assert(addon.ContactHistory(group)).time
    now = now + 2
    addon.Act(group)
    assertAction("request", "Group leader")
    assert(addon.ContactHistory(group).time == previous and #calls == 0,
        "a request awaiting the native confirmation is not a sent request")
    C_PartyInfo.RequestInviteFromUnit, addon.db.askText = request, nil
end

local prefix = string.rep("a", 254)
assert(addon.RenderTemplate(prefix .. "€", {}) == prefix, "cuts at the 255-byte limit without breaking UTF-8")
assert(addon.RenderTemplate("x %unknown%  %class%", { class = "Mage" }) == "x %unknown% Mage")
assert(addon.RenderTemplate(string.rep(string.char(128), 256), {}) == "", "malformed input cannot run past byte zero")
print("Passed action identity, invite capacity, native confirmation, whisper restrictions and UTF-8 limits")
