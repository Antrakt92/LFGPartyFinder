-- Run with Lua 5.1 and pass the addon directory as the first argument.
local fixturePath = (arg[0]:match("^(.*[/\\])") or "") .. "window_fixture.lua"
local addon, frames = assert(loadfile(fixturePath))(arg[1] or ".")

local function listing(id, name)
    return { id = id, count = 1, class = "MAGE", name = name, target = name }
end

local function show(entry)
    addon.players = entry and { entry } or {}
    addon.groups = {}
    addon.Refresh()
end

local actedOn, whisperedTo, tooltipOwner, tooltipTitle, tooltipLastLine
local actionError, requestedAction
UIErrorsFrame = { AddMessage = function(_, message) actionError = message end }
addon.Act = function(entry, expected)
    requestedAction = expected
    if addon.ResolveCardAction(entry) ~= expected then return false, "The listing action changed. Try again." end
    actedOn = entry
end
addon.OpenWhisper = function(entry) whisperedTo = entry end
GameTooltip = {
    GetOwner = function() return tooltipOwner end,
    SetOwner = function(_, owner) tooltipOwner = owner end,
    SetText = function(_, title) tooltipTitle = title end,
    AddLine = function(_, line) tooltipLastLine = line end,
    Show = function() end,
}
function GameTooltip_Hide() tooltipOwner = nil end

local contextTitle, contextActions
MenuUtil = { CreateContextMenu = function(owner, populate)
    contextActions = {}
    populate(owner, {
        CreateTitle = function(_, title) contextTitle = title end,
        CreateButton = function(_, label, action) contextActions[label] = action end,
    })
end }

local alice, bob = listing(1, "Alice"), listing(2, "Bob")
show(alice)
local card
for _, frame in ipairs(frames) do
    if frame.entry == alice then card = frame; break end
end
local action = assert(card).action
for _, example in ipairs({
    { "|Kt874|k", "|Kt874|k" },
    { "|Kr875|k", "|Kr875|k" },
    { "First run", "First run" },
    { "Bring |Ticon:16|t or |Kt874|k", "Bring ||Ticon:16||t or ||Kt874||k" },
}) do
    alice.comment = example[1]
    card.scripts.OnEnter(card)
    assert(tooltipLastLine == "Comment: " .. example[2], "render protected listing text and escape other markup")
end
alice.comment = nil
action.scripts.OnEnter(action)
assert(tooltipTitle == "Alice" and tooltipLastLine == "Invite to Party")
action.scripts.OnMouseDown(action, "LeftButton")
show(bob)
assert(card.entry == bob and tooltipTitle == "Bob", "reused hovered card refreshes its tooltip")
action.scripts.OnClick(action, "LeftButton")
assert(not actedOn, "reused card cannot change the target of a click already in progress")
assert(actionError == addon.staleListingMessage, "the deliberate stale click explains why nothing was sent")

action.scripts.OnMouseDown(action, "LeftButton")
local refreshedBob = listing(2, "Bob")
show(refreshedBob)
action.scripts.OnClick(action, "LeftButton")
assert(actedOn == refreshedBob, "refreshing the same listing preserves the click")

local formerParty, newParty = listing(2, "Bob"), listing(2, "Bob")
formerParty.partyGUID, newParty.partyGUID = "original", "replacement"
formerParty.activity, newParty.activity = { id = 1 }, { id = 1 }
show(formerParty)
action.scripts.OnMouseDown(action, "LeftButton")
show(newParty)
action.scripts.OnClick(action, "LeftButton")
assert(actedOn == refreshedBob, "same result ID cannot target a different party")
action.scripts.OnMouseDown(action, "LeftButton")
local newDungeon = listing(2, "Bob")
newDungeon.partyGUID, newDungeon.activity = "replacement", { id = 2 }
show(newDungeon)
action.scripts.OnClick(action, "LeftButton")
assert(actedOn == refreshedBob, "same party cannot target a different dungeon")

card.scripts.OnMouseDown(card, "RightButton")
show(alice)
card.scripts.OnMouseUp(card, "RightButton", true)
assert(not contextTitle, "right press cannot move to a new target")
card.scripts.OnMouseDown(card, "RightButton")
card.scripts.OnMouseUp(card, "RightButton", true)
assert(contextTitle == "Alice")
contextActions["Send Message"]()
assert(whisperedTo == alice)
show(bob)
actionError = nil
contextActions["Invite to Party"]()
assert(actedOn == refreshedBob, "stale context action is ignored after the row's target changes")
assert(actionError == addon.staleListingMessage)
contextActions["Hide until reload"]()
assert(card.entry == bob and not addon.IsHidden(bob), "stale menus cannot hide a new target")
card.scripts.OnMouseDown(card, "RightButton")
card.scripts.OnMouseUp(card, "RightButton", true)
contextActions["Hide until reload"]()
assert(not card:IsVisible() and addon.IsHidden(bob))
show(refreshedBob)
assert(not card:IsVisible() and not addon.IsHidden({target="Bob",count=3,partyGUID="party"}))
local restore
for _, frame in ipairs(frames) do
    if frame.kind == "Button" and frame.label == "1" and frame:IsVisible() then restore = frame end
end
assert(restore).scripts.OnClick()
assert(card:IsVisible() and not addon.IsHidden(bob))

action.scripts.OnEnter(action)
action.scripts.OnMouseDown(action, "LeftButton")
show(nil)
assert(not action:IsVisible() and not card.entry)
action.scripts.OnClick(action, "LeftButton")
assert(actedOn == refreshedBob, "a hidden row cannot trigger a pending action")

function IsInGroup() return true end
function UnitIsGroupLeader() return false end
function UnitIsGroupAssistant() return false end
show(alice)
action.scripts.OnEnter(action)
assert(tooltipLastLine == "Suggest Invite")
card.scripts.OnMouseDown(card, "RightButton")
card.scripts.OnMouseUp(card, "RightButton", true)
contextActions["Suggest Invite"]()
assert(actedOn == alice, "the suggestion menu uses the same listing action as the plus button")
local promoted = false
function UnitIsGroupLeader() return promoted end
card.scripts.OnMouseDown(card, "RightButton")
card.scripts.OnMouseUp(card, "RightButton", true)
assert(contextActions["Suggest Invite"])
actedOn, whisperedTo = nil, nil
promoted = true
contextActions["Suggest Invite"]()
assert(not actedOn and requestedAction == "suggest" and actionError:find("action changed", 1, true),
    "promotion cannot turn an already displayed suggestion into a direct invite")
contextActions["Send Message"]()
assert(whisperedTo == alice, "promotion leaves the unrelated whisper option available")

action.scripts.OnEnter(action)
assert(tooltipLastLine == "Invite to Party")
action.scripts.OnMouseDown(action, "LeftButton")
promoted = false
action.scripts.OnClick(action, "LeftButton")
assert(not actedOn and requestedAction == "invite", "a direct invite pressed before demotion cannot turn into a suggestion")

card.scripts.OnMouseDown(card, "RightButton")
card.scripts.OnMouseUp(card, "RightButton", true)
local refreshedAlice = listing(1, "Alice")
show(refreshedAlice)
contextActions["Suggest Invite"]()
assert(actedOn == refreshedAlice, "a current context action uses the refreshed entry")
card.scripts.OnMouseDown(card, "RightButton")
card.scripts.OnMouseUp(card, "RightButton", true)
action.scripts.OnEnter(action)
action.scripts.OnMouseDown(action, "LeftButton")
refreshedAlice.target = nil
show(refreshedAlice)
assert(not action:IsVisible() and tooltipOwner == nil, "an invalidated target hides the action and its tooltip")
actedOn, whisperedTo = nil, nil
action.scripts.OnClick(action, "LeftButton")
contextActions["Suggest Invite"]()
contextActions["Send Message"]()
assert(not actedOn and not whisperedTo, "a context entry invalidated in place cannot dispatch any action")
refreshedAlice.target, refreshedAlice.own = "Alice", true
show(refreshedAlice)
contextTitle = nil
card.scripts.OnMouseDown(card, "RightButton")
card.scripts.OnMouseUp(card, "RightButton", true)
assert(not action:IsVisible() and not contextTitle, "own listings do not offer an action")

local group = { id = 3, count = 4, name = "Leader", target = "Leader", openRoles = { dps = true } }
addon.db.fitsMe = false
addon.groups = { group }
addon.db.askText = "Ready to join"
addon.Refresh()
local groupTab
for _, frame in ipairs(frames) do
    if frame.kind == "Button" and frame.label == "Groups (1)" then groupTab = frame; break end
end
assert(groupTab).scripts.OnClick()
assert(not card.entry, "changing tabs retires player cards")
local groupCard
for _, frame in ipairs(frames) do
    if frame.entry == group then groupCard = frame; break end
end
local groupAction = assert(groupCard).action
groupAction.scripts.OnEnter(groupAction)
assert(tooltipLastLine == "Send join message", "a group with a rendered message names its exact action")
groupCard.scripts.OnMouseDown(groupCard, "RightButton")
groupCard.scripts.OnMouseUp(groupCard, "RightButton", true)
assert(contextActions["Send join message"] and not contextActions["Request Invite"])
actedOn = nil
addon.db.askText = "%talents%"
contextActions["Send join message"]()
assert(not actedOn and requestedAction == "joinMessage" and actionError:find("action changed", 1, true))
groupAction.scripts.OnEnter(groupAction)
assert(tooltipLastLine == "Request Invite", "an empty rendered message names the native request")
groupAction.scripts.OnMouseDown(groupAction, "LeftButton")
addon.db.askText = "Ready to join"
groupAction.scripts.OnClick(groupAction, "LeftButton")
assert(not actedOn and requestedAction == "request" and actionError:find("action changed", 1, true))
contextTitle = nil
groupAction.scripts.OnMouseDown(groupAction, "RightButton")
groupAction.scripts.OnClick(groupAction, "RightButton")
assert(contextTitle == group.name and contextActions["Send join message"], "right-clicking + opens the same group menu")
group.members = { { role = 1, leader = true, name = "Leader" } }
group.listedDungeons = { { name = "Library" }, { name = "Graveyard" } }
group.activity = group.listedDungeons[1]
addon.RecordContact(group, "joinMessage", GetTime())
local lines = {}
GameTooltip.AddLine = function(_, line) lines[line] = true end
groupCard.scripts.OnEnter(groupCard)
assert(lines["Dungeons: Library"] and lines.Graveyard and lines["+3 more"]
    and lines["Last action: Send join message (0s ago)"], "the roster tooltip retains all dungeons and contact history")
do
    local now = 0
    GetTime = function() return now end
    local function advance(control, elapsed)
        now = now + elapsed
        lines = {}
        if control.scripts.OnUpdate then control.scripts.OnUpdate(control, elapsed) end
    end
    advance(groupCard, 0.75)
    assert(not next(lines))
    advance(groupCard, 0.25)
    assert(lines["Last action: Send join message (1s ago)"], "the hovered card must not stay at 0s")
    advance(groupCard, 59)
    assert(lines["Last action: Send join message (1m ago)"])
    advance(groupCard, 1)
    assert(not next(lines), "unchanged minutes must not repaint the tooltip")
    groupCard.scripts.OnLeave(groupCard)
    assert(not tooltipOwner and not groupCard.scripts.OnUpdate)
    groupAction.scripts.OnEnter(groupAction)
    advance(groupAction, 3539)
    assert(lines["Last action: Send join message (1h ago)"])
    tooltipOwner = {}
    advance(groupAction, 3600)
    assert(not next(lines) and tooltipOwner ~= groupAction and not groupAction.scripts.OnUpdate,
        "an old action cannot take the tooltip back")
    groupCard.scripts.OnEnter(groupCard)
    addon.groups = { { id = 4, name = "Other", target = "Other", count = 2 } }
    addon.Refresh()
    assert(groupCard.entry == addon.groups[1] and tooltipTitle == "Other" and not groupCard.scripts.OnUpdate)
    groupAction.scripts.OnEnter(groupAction)
    assert(not groupAction.scripts.OnUpdate, "uncontacted players and groups have no tooltip timer")
    addon.RecordContact(groupCard.entry, "request", now)
    addon.Refresh()
    assert(groupAction.scripts.OnUpdate)
    groupCard.entry.target = nil
    addon.Refresh()
    assert(not tooltipOwner and not groupAction.scripts.OnUpdate, "hiding the action stops its timer")
    groupCard.entry.target = "Other"
    groupCard.scripts.OnEnter(groupCard)
    assert(groupCard.scripts.OnUpdate)
    addon.groups = {}
    addon.Refresh()
    assert(not tooltipOwner and not groupCard.scripts.OnUpdate, "hiding the card stops its timer")
end
do
    local groups = {}
    for i = 1, 8 do
        groups[i] = { id = i, count = 3, name = "Leader" .. i, target = "Leader" .. i }
    end
    addon.groups = groups
    addon.Refresh()
    local last, allocated = nil, #frames
    for _, frame in ipairs(frames) do
        if frame.entry == groups[8] then last = frame end
    end
    actedOn = nil
    last.action.scripts.OnMouseDown(last.action, "LeftButton")
    addon.groups = { groups[1], groups[2] }
    addon.Refresh()
    assert(not last.entry and not last.action.pressedCardEntry, "a retired card releases the old group and pending click")
    addon.groups = groups
    addon.Refresh()
    last.action.scripts.OnClick(last.action, "LeftButton")
    assert(last:IsVisible() and last.entry == groups[8] and #frames == allocated and not actedOn,
        "regrowing a list reuses frames without resurrecting a click")
end
print("Passed card hover identity, press/repaint, context actions, and hidden rows")
