-- Run with Lua 5.1 and pass the addon directory as the first argument.
local fixturePath = (arg[0]:match("^(.*[/\\])") or "") .. "window_fixture.lua"
local addon, frames, deferred, finderEvents = assert(loadfile(fixturePath))(arg[1] or ".")

local dropdown, languages, options
for _, frame in ipairs(frames) do
    if frame.template == "LFGOptionsButton" then
        options = frame
    elseif frame.kind == "DropdownButton" and frame:IsVisible() then
        if not dropdown then dropdown = frame elseif frame.label == "Search languages" then languages = frame end
    end
end
assert(dropdown and dropdown:IsVisible())
assert(languages)
assert(dropdown.menuAnchor[1] == "TOPLEFT" and dropdown.menuAnchor[2] == dropdown
    and dropdown.menuAnchor[3] == "BOTTOMLEFT" and dropdown.menuAnchor[5] < 0)
assert(languages.menuAnchor[1] == "TOPRIGHT" and languages.menuAnchor[2] == languages
    and languages.menuAnchor[3] == "BOTTOMRIGHT" and languages.menuAnchor[5] == dropdown.menuAnchor[5])
assert(dropdown.menuMixin == languages.menuMixin and dropdown.height == languages.height)
assert(not dropdown.Background:IsShown() and not languages.Arrow:IsShown())
assert(languages.width - languages.Text.LEFT[1] + languages.Text.RIGHT[1] >= 82,
    "the caption must fit the widest selected count in the supported font families")

local idle = dropdown.backdropColor[1]
dropdown:OpenMenu()
assert(dropdown.backdropColor[1] > idle)
dropdown:CloseMenu()
assert(dropdown.backdropColor[1] == idle)
languages:OpenMenu()
assert(languages.menuWidth > languages.width and languages.scrollHeight)
assert(languages.options[1].label == "All languages" and languages.options[1].selected())
languages:CloseMenu()

do
    local dungeon = C_LFGList.GetActivityInfoTable(1)
    local max = dungeon.maxLevelSuggestion
    local access, restricted = canaccessvalue, {}
    canaccessvalue = function(value) return value ~= restricted and access(value) end
    for _, test in ipairs({ {0, "30+"}, {30, "30"}, {20, false}, {nil, false}, {restricted, false} }) do
        dungeon.maxLevelSuggestion = test[1]
        addon.db.showAllLevels = true
        dropdown:OpenMenu()
        local found
        for _, option in ipairs(dropdown.options) do
            if option.id == 1 then found = option.label end
        end
        local expected = "Scarlet Graveyard" .. (test[2] and "  (" .. test[2] .. ")" or "")
        assert(found == expected, "unexpected level range: " .. tostring(found))
        dropdown:CloseMenu()
    end
    dungeon.maxLevelSuggestion, canaccessvalue = max, access
    addon.db.showAllLevels = false
end

assert(#addon.SelectedActivities() == 1 and not addon.db.manualDungeonSelection)
addon.SetAutomaticDungeonSelection(false)
assert(addon.db.manualDungeonSelection and #addon.SelectedActivities() == 0 and dropdown.label == "Choose dungeons")
addon.InitializeSettings()
assert(#addon.SelectedActivities() == 0 and not next(addon.db.activities), "reload must not restore an automatic selection")
addon.ToggleActivity(2)
addon.SetAutomaticDungeonSelection(true)
assert(addon.SelectedActivities()[1].id == 1)
addon.SetAutomaticDungeonSelection(false)
assert(addon.SelectedActivities()[1].id == 2, "turning auto off restores the manual choice")
addon.db.activities = {}
addon.SetAutomaticDungeonSelection(true)

local function assertOrder(expected)
    assert(dropdown.options[1].label == "Show all levels" and dropdown.options[1].ignored)
    assert(dropdown.dividerAfter == 1 and #dropdown.options == #expected + 1)
    for index, id in ipairs(expected) do assert(dropdown.options[index + 1].id == id) end
end

local function switchLevelMode()
    dropdown:PickOption(1)
    assert(not dropdown:IsMenuOpen() and #deferred == 1)
    table.remove(deferred, 1)()
    assert(dropdown:IsMenuOpen() and dropdown.menuOffset == 0)
end

dropdown:OpenMenu()
assertOrder({ 1, 2, 3 })
switchLevelMode()
assertOrder({ 5, 1, 2, 3, 4 })
assert(dropdown.options[1].selected())
local fullMenu = dropdown.options
dropdown.menuOffset = 2
dropdown:PickOption(4)
dropdown:PickOption(5)
assert(dropdown.options == fullMenu and dropdown.menuOffset == 2 and #deferred == 0)
assertOrder({ 5, 1, 2, 3, 4 })
assert(dropdown.label == "Scarlet Graveyard +2")
assert(dropdown.options[3].selected(1) and dropdown.options[4].selected(2) and dropdown.options[5].selected(3))
switchLevelMode()
assertOrder({ 1, 2, 3 })
assert(not dropdown.options[1].selected() and dropdown.label == "Scarlet Graveyard +2")
switchLevelMode()
assertOrder({ 5, 1, 2, 3, 4 })
dropdown:PickOption(6)
assert(dropdown.options[6].selected(4))
switchLevelMode()
assert(not dropdown.options[1].selected() and addon.db.activities[4] and #addon.SelectedActivities() == 3)
switchLevelMode()
assert(dropdown.options[6].selected(4) and #addon.SelectedActivities() == 4)
dropdown:PickOption(1)
LFGParentFrame:Hide()
table.remove(deferred, 1)()
assert(not dropdown:IsMenuOpen(), "do not reopen after the parent closes")

LFGVanilla_ToggleFrame(1)
dropdown:OpenMenu()
dropdown:PickOption(1)
local groups
for _, frame in ipairs(frames) do
    if frame.kind == "Button" and frame:IsVisible() and frame.label and frame.label:match("^Groups") then
        groups = frame
        break
    end
end
assert(groups).scripts.OnClick()
table.remove(deferred, 1)()
assert(dropdown:IsVisible() and not dropdown:IsMenuOpen(), "a deferred menu cannot cross tabs")

dropdown:OpenMenu()
dropdown:PickOption(1)
LFGParentFrame:Hide()
SlashCmdList.PARTYFINDERFOREVER()
table.remove(deferred, 1)()
assert(dropdown:IsVisible() and not dropdown:IsMenuOpen(), "a deferred menu cannot cross a close and reopen")

dropdown:OpenMenu()
dropdown:PickOption(1)
languages:OpenMenu()
table.remove(deferred, 1)()
assert(languages:IsMenuOpen() and not dropdown:IsMenuOpen(), "a deferred menu must not replace the newly opened menu")
languages:CloseMenu()

-- The fixture only models flat menus. Skip building the cog's nested radio groups.
local optionsGenerator = assert(options.generator)
options.generator = function() end
for _, nextMenu in ipairs({ languages, dropdown, options }) do
    dropdown:OpenMenu()
    dropdown:PickOption(1)
    nextMenu:OpenMenu()
    nextMenu:CloseMenu()
    table.remove(deferred, 1)()
    assert(not dropdown:IsMenuOpen(), "closing a newer menu must cancel the old level-toggle reopen")
end
options.generator = optionsGenerator

addon.db.activities = {}
addon.db.showAllLevels = false
addon.SetAutomaticDungeonSelection(true)
dropdown:OpenMenu()
assertOrder({ 1, 2, 3 })
local oldGnomeregan = dropdown.options[3]
dropdown.menuOffset = 1
addon.Refresh()
assert(dropdown:IsMenuOpen() and dropdown.menuOffset == 1, "a normal refresh preserves the open menu's scroll offset")
UnitLevel = function() return 58 end
finderEvents.scripts.OnEvent(finderEvents, "PLAYER_LEVEL_UP")
assert(dropdown.label == "Scholomance")
assert(not dropdown:IsMenuOpen(), "a level change dismisses the stale dungeon rows")
oldGnomeregan.click(oldGnomeregan.id)
assert(not addon.db.manualDungeonSelection and not next(addon.db.activities),
    "a stale dungeon click cannot save an unavailable activity or turn off automatic selection")
dropdown:OpenMenu()
assertOrder({ 5 })
assert(dropdown.options[2].selected(5), "reopening shows the current recommended dungeon")
dropdown:CloseMenu()

local hasActiveEntry = C_LFGList.HasActiveEntryInfo
C_LFGList.HasActiveEntryInfo = function() return true end
PartyFinderForeverDB = { activities = { [5] = true } }
addon.InitializeSettings()
dropdown:OpenMenu()
assertOrder({ 5 })
assert(not addon.db.manualDungeonSelection and addon.db.activities[5] and dropdown.options[2].selected(5))
C_LFGList.HasActiveEntryInfo = hasActiveEntry
finderEvents.scripts.OnEvent(finderEvents, "LFG_LIST_AVAILABILITY_UPDATE")
assert(not dropdown:IsMenuOpen() and addon.db.manualDungeonSelection == false and not next(addon.db.activities),
    "when catalog recovery migrates the saved default, the open menu drops its legacy selection data")
dropdown:OpenMenu()
assertOrder({ 5 })
assert(dropdown.options[2].selected(5))
dropdown:CloseMenu()
C_LFGList.GetAvailableActivities = function() end
dropdown:OpenMenu()
assert(dropdown.options[2].title and dropdown.options[2].label == "Wait for the dungeon list to load.",
    "an incomplete catalog is shown as loading")
dropdown:CloseMenu()
C_LFGList.GetAvailableActivities = function() return {} end
dropdown:OpenMenu()
assert(dropdown.options[2].title and dropdown.options[2].label == "No dungeons for this level",
    "an empty loaded catalog is distinct from loading")
print("Passed activity menu order, in-place dungeon checks, level changes and cancellation")
UnitLevel = function() return 32 end
C_LFGList.GetAvailableActivities = function() return {1,2,3} end
PartyFinderForeverDB = { favorites = { [2]=true, [0]=true, bad=true, [3]="yes" } }
addon.InitializeSettings()
addon.Refresh()
dropdown:CloseMenu()
dropdown:OpenMenu()
assertOrder({2,1,3})
assert(not addon.db.favorites[0] and not addon.db.favorites.bad and not addon.db.favorites[3])
assert(addon.SelectedActivities()[1].id == 1, "pinning must not change the default dungeon")
local function render(option)
    local row = CreateFrame("Button", nil, dropdown)
    row.fontString = row:CreateFontString()
    row.AttachTexture = row.CreateTexture
    row.AttachFontString = row.CreateFontString
    option.initializer(row, option)
    for _, frame in ipairs(frames) do
        if frame.kind == "Button" and frame.parent == row then return frame, row end
    end
    error("no pin control")
end
local star, row = render(dropdown.options[2])
do
    local _, selected = render(dropdown.options[3])
    local highlights = 0
    for _, child in ipairs(frames) do
        if child.kind == "Texture" and child.textureColor then
            assert(child.parent ~= row, "a pinned dungeon isn't automatically selected")
            if child.parent == selected then highlights = highlights + 1 end
        end
    end
    assert(highlights == 1, "only the selected dungeon gets a row highlight")
    dropdown.options[3].resetter(selected)
end
star.scripts.OnClick(star)
assert(not addon.db.favorites[2] and dropdown:IsMenuOpen())
assertOrder({2,1,3})
dropdown.options[2].resetter(row)
assert(not star:IsShown(), "a recycled menu row cannot keep a star")
dropdown:CloseMenu()
dropdown:OpenMenu()
assertOrder({1,2,3})
star = render(dropdown.options[4])
star.scripts.OnClick(star)
addon.InitializeSettings()
dropdown:CloseMenu()
dropdown:OpenMenu()
assertOrder({3,1,2})
assert(not addon.db.manualDungeonSelection and not next(addon.db.activities))
print("Passed persistent pins, recycled menu rows and stable search order")

dropdown:CloseMenu()
languages:OpenMenu()
local all = languages.options[1]
for i = 2, #languages.options do languages:PickOption(i) end
assert(all.selected() and languages.label == "Search languages",
    "all explicit language choices also request all languages")
languages:PickOption(2)
assert(not all.selected() and not addon.db.searchLanguages.enUS and addon.db.searchLanguages.ruRU,
    "unchecking one of the eleven languages retains the other ten")
languages:PickOption(2)
addon.InitializeSettings()
local results = { { id=1, name="Current", count=1, class="MAGE" } }
addon.players, addon.searchResultState, addon.status = results, "complete", nil
addon.Refresh()
do
    local saved, manual = addon.db.activities, addon.db.manualDungeonSelection
    addon.db.activities = { [1] = true }
    for _, auto in ipairs({ false, true }) do
        addon.SetAutomaticDungeonSelection(auto)
        assert(addon.players == results and not addon.status and addon.db.manualDungeonSelection == (not auto),
            "restoring the same dungeon must not retire the current search")
    end
    addon.db.activities, addon.db.manualDungeonSelection = saved, manual
end
languages:PickOption(1)
assert(not next(addon.db.searchLanguages) and not addon.status and addon.players == results,
    "switching from eleven saved languages to All must not invalidate the same query")
languages:PickOption(2)
assert(addon.db.searchLanguages.enUS and not addon.db.searchLanguages.ruRU and #addon.players == 0,
    "switching to English only still retires the previous results")
print("Passed equivalent all-language filters and individual language changes")
