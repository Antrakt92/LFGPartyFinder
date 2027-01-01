-- Run with Lua 5.1 and pass the addon directory as the first argument.
local fixturePath = (arg[0]:match("^(.*[/\\])") or "") .. "window_fixture.lua"
local addon, frames = assert(loadfile(fixturePath))(arg[1] or ".")

local function visibleButton(label)
    for _, frame in ipairs(frames) do
        if frame.kind == "Button" and frame.label == label and frame:IsVisible() then return frame end
    end
end

LFGParentFrame:Hide()
local tabs = { LFGParentFrame.ListingTab, LFGParentFrame.BrowsingTab, LFGParentFrame.WhoListingTab }
for i, tab in ipairs(tabs) do
    local texture = CreateFrame("Texture", nil, tab)
    function texture:GetAlpha() return self.alpha end
    function texture:SetAlpha(value) self.alpha = value end
    texture:SetAlpha((i - 1) / 2)
    tab.SelectedTexture = texture
end
LFGVanilla_ToggleFrame(1) -- Blizzard TOGGLEGROUPFINDER binding.
assert(LFGParentFrame:IsShown() and visibleButton("Players"), "normal Group Finder toggle opens Party Finder")
for _, tab in ipairs(tabs) do
    assert(tab.SelectedTexture:GetAlpha() == 0, "Party Finder suppresses the other tabs' selection highlights")
end
local players = visibleButton("Players")
local addonPanel = players.parent.parent
assert(players.TOPLEFT[1] == 12, "the tabs span the panel even when a native portrait exists")
assert(LFGParentFramePortrait:GetFrameStrata() == "HIGH" and LFGParentFramePortrait:GetFrameLevel() == 4,
    "the native portrait keeps its own layer")
LFGVanilla_ToggleFrame(1)
assert(not LFGParentFrame:IsShown() and not visibleButton("Players"), "same key closes the native window")
for i, tab in ipairs(tabs) do
    assert(tab.SelectedTexture:GetAlpha() == (i - 1) / 2, "restore each tab's original highlight on close")
end
assert(LFGParentFramePortrait:GetFrameStrata() == "HIGH" and LFGParentFramePortrait:GetFrameLevel() == 4,
    "closing the embedded window preserves the native portrait")

-- Some client layouts keep the native eye hidden, with the full header available.
LFGParentFramePortrait:Hide()
LFGVanilla_ToggleFrame(1)
local groups, settings = visibleButton("Groups"), visibleButton("Settings")
assert(players.TOPLEFT[1] == 12, "a hidden portrait leaves no blank space before the tabs")
assert(players.width == groups.width and groups.width == settings.width)
assert(groups.TOPLEFT[1] - (players.TOPLEFT[1] + players.width) == 8)
assert(math.abs(settings.TOPLEFT[1] + settings.width - (454 - 12)) < 0.01)
addonPanel:SetWidth(484)
addonPanel.scripts.OnSizeChanged(addonPanel)
assert(math.abs(settings.TOPLEFT[1] + settings.width - (484 - 12)) < 0.01, "tabs follow the panel width")
addonPanel:SetWidth(454)
LFGVanilla_ToggleFrame(1)
LFGParentFramePortrait:Show()

LFGVanilla_ToggleFrame(3)
assert(LFGParentFrame:IsShown() and not visibleButton("Players") and LFGParentFrame.selectedTab == 3)
LFGVanilla_ToggleFrame(1)
assert(visibleButton("Players") and LFGParentFrame.selectedTab == 1)
LFGVanilla_ToggleFrame(2)
assert(LFGParentFrame:IsShown() and not visibleButton("Players") and LFGParentFrame.selectedTab == 2)

LFGVanilla_ToggleFrame(1)
assert(visibleButton("Players"))
LFGVanilla_ShowFrame(2) -- LFG_LIST_SHOW_SEARCH goes through this path directly.
assert(LFGParentFrame:IsShown() and not visibleButton("Players") and LFGParentFrame.selectedTab == 2)

LFGVanilla_ToggleFrame(1)
assert(visibleButton("Players"))
LFGVanilla_ShowFrame() -- The minimap queue icon's View Group action.
assert(LFGParentFrame:IsShown() and not visibleButton("Players") and LFGParentFrame.selectedTab == 1,
    "View Group must expose the stock panel if Party Finder is open")
LFGVanilla_ToggleFrame(1)
LFGVanilla_ToggleFrame(1)
assert(visibleButton("Players"))
LFGParentFrame.selectedTab = 3
LFGVanilla_ShowFrame(LFGParentFrame) -- Stock ShowWhoPanel's already-open path.
assert(LFGParentFrame:IsShown() and not visibleButton("Players"),
    "the Friends panel's native navigation must not be covered by Party Finder")
LFGVanilla_ToggleFrame(1)

LFGVanilla_ToggleFrame(1)
assert(visibleButton("Players"))
-- The native listing event changes its own backing tab while Party Finder remains visible.
LFGParentFrame.selectedTab = 2
LFGVanilla_ToggleFrame(1)
assert(not LFGParentFrame:IsShown() and not visibleButton("Players"), "native tab drift still closes with one key press")

LFGVanilla_ToggleFrame()
assert(LFGParentFrame:IsShown() and not visibleButton("Players"), "the minimap toggle retains its native entry point")
LFGVanilla_ToggleFrame()
assert(not LFGParentFrame:IsShown())

LFGParentFrame:Hide()
do
    local parent, loadUI, toggle, errors = LFGParentFrame, GroupFinderVanillaStyle_LoadUI, LFGVanilla_ToggleFrame, UIErrorsFrame
    local message
    UIErrorsFrame = { AddMessage = function(_, text) message = text end }
    LFGParentFrame = nil
    GroupFinderVanillaStyle_LoadUI = function() error("delayed Group Finder load") end
    SlashCmdList.PARTYFINDERFOREVER("settings")
    assert(message and not addonPanel:IsVisible())
    GroupFinderVanillaStyle_LoadUI = function() LFGParentFrame = parent end
    for _, fail in ipairs({ true, false }) do
        message = nil
        LFGVanilla_ToggleFrame = function() if fail then error("tab unavailable") end end
        SlashCmdList.PARTYFINDERFOREVER("settings")
        assert(message and not addonPanel:IsVisible())
    end
    LFGVanilla_ToggleFrame, GroupFinderVanillaStyle_LoadUI, UIErrorsFrame = toggle, loadUI, errors
    LFGVanilla_ToggleFrame(1)
    assert(visibleButton("Players"), "a failed slash command must not disable the next key press")
    LFGVanilla_ToggleFrame(1)
end
addon.openedBefore = nil
addon.Search = function() error("opening Settings must not start the default player search") end
do
    local oldCombat, oldPrint, notice = InCombatLockdown, print
    InCombatLockdown = function() return true end
    print = function(line) notice = line end
    for _, suffix in ipairs({ "", "settings" }) do
        notice = nil
        SlashCmdList.PARTYFINDERFOREVER(suffix)
        assert(notice and notice:find("after combat", 1, true) and not LFGParentFrame:IsShown()
            and not addon.openedBefore, "the slash command must wait for another click outside combat")
    end
    print, InCombatLockdown = oldPrint, oldCombat
end
SlashCmdList.PARTYFINDERFOREVER("settings")
assert(LFGParentFrame:IsShown() and visibleButton("Settings") and not visibleButton("Search"))

local function fire(event)
    for _, frame in ipairs(frames) do
        if frame.events and frame.events[event] then frame.scripts.OnEvent(frame, event) end
    end
end
local eligible, searchAttempts = false, 0
local continueSearch
addon.Search = function(canRetry)
    if canRetry then assert(canRetry()); continueSearch = canRetry end
    searchAttempts = searchAttempts + 1
    return eligible
end
visibleButton("Players").scripts.OnClick()
assert(searchAttempts == 1 and not addon.openedBefore)
eligible = true
fire("PLAYER_REGEN_ENABLED")
assert(searchAttempts == 1 and not addon.openedBefore, "combat exit is not a hardware click")
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(searchAttempts == 1 and not addon.openedBefore, "availability is not a hardware click")
visibleButton("Groups").scripts.OnClick()
assert(searchAttempts == 2 and addon.openedBefore)

LFGParentFrame:Hide()
assert(not continueSearch() and not addon.openedBefore, "a canceled opening search can run on reopening")
LFGVanilla_ToggleFrame(1)
assert(searchAttempts == 3 and addon.openedBefore)
addon.openedBefore = nil
visibleButton("Search").scripts.OnClick()
assert(searchAttempts == 4 and addon.openedBefore, "a manual search also satisfies first-open search")
addon.openedBefore = nil
addon.SearchFromClick = function() return false, true end
visibleButton("Search").scripts.OnClick()
fire("LFG_LIST_AVAILABILITY_UPDATE")
assert(searchAttempts == 4 and addon.openedBefore, "availability cannot turn a required second click into an automatic search")
print("Passed default Group Finder tab, native close, explicit native tabs, and direct Settings opening")
