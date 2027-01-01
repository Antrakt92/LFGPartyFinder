local _, addon = ...
local read, isReadable, L = addon.Read, addon.IsReadable, addon.Translate
local labels = {}
local title = "LFG Party Finder"
local currentView, roleFilters, viewRevision = "players", {}, 0
local groupRoleFilters = {}
local window, nativeLauncher
local ownTooltip
local listingForm
local openingNativeFromAddon
local classPage, classPageCount = 1, 1
local parts = {}
local playerGap = 2
local cardHeight, actionWidth = 64, 25
local playerRowGap = 2
local groupCardHeight, groupGap, visibleMemberSlots = 78, 4, 5
local memberIconSize, memberStep = 23, 27
local columnsPerPage, groupColumns = 4, 2
local fallbackResultsWidth = 392
local playersTop, groupsTop, resultsBottom = 187, 160, 18
local playersInset, groupsInset, scrollbarInset = 22, 12, 24
local toolbarButtonWidth, toolbarButtonHeight = 82, 27
local roleInset, friendlyInset, roleGap = 14, 12, 4
local white = "Interface\\Buttons\\WHITE8X8"
local neutralName = { r = 0.95, g = 0.95, b = 0.95 }
local detailColor = { 0.68, 0.76, 0.79 }
local dungeonColor = { 0.90, 0.79, 0.52 }
local playstyleColor = { 0.66, 0.79, 0.62 }
local commentColor = { 0.36, 0.96, 0.84 }
local friendlyFlagAtlas = "UI-LFG-RoleIcon-Leader"
local friendlyFlagSize = 14

local function Tooltip()
    if not GameTooltip.GetName then return GameTooltip end
    if not ownTooltip then
        ownTooltip = CreateFrame("GameTooltip", "LFGPartyFinderTooltip", UIParent, "GameTooltipTemplate")
    end
    return ownTooltip
end

local function HideTooltip()
    if ownTooltip then ownTooltip:Hide()
    elseif not GameTooltip.GetName then GameTooltip_Hide() end
end

local function HideOwnedTooltip(control)
    if Tooltip():GetOwner() == control then HideTooltip() end
end

local function ShowTooltip()
    local tooltip = Tooltip()
    if tooltip == ownTooltip then
        for line = 1, tooltip:NumLines() do
            local label = _G["LFGPartyFinderTooltipTextLeft" .. line]
            if label then
                addon.TrackFont(label, true)
                addon.PaintContentFont(label, label:GetText())
            end
        end
    end
    tooltip:Show()
end

local function surface(frame, r, g, b)
    frame:SetBackdrop({ bgFile = white, edgeFile = white, edgeSize = 1 })
    frame:SetBackdropColor(r, g, b, 1)
    frame:SetBackdropBorderColor(0.25, 0.21, 0.16, 1)
end

local function paintButton(control, active)
    local r, g, b = 0.082, 0.074, 0.062
    if active then r, g, b = 0.23, 0.16, 0.068 end
    control:SetBackdropColor(r, g, b, 1)
    control:SetBackdropBorderColor(r + 0.13, g + 0.13, b + 0.13, 1)
end

local function button(parent, label, width, action, height, fontObject)
    local control = CreateFrame("Button", nil, parent, "BackdropTemplate")
    control:SetSize(width, height or 27)
    surface(control, 0.082, 0.074, 0.062)
    paintButton(control, false)
    control:SetNormalFontObject(fontObject or GameFontHighlightSmall)
    control:SetHighlightTexture(white)
    control:GetHighlightTexture():SetVertexColor(0.89, 0.75, 0.39, 0.16)
    control:SetText(L(label))
    if label ~= "" then labels[control] = label end
    addon.TrackFont(control:GetFontString())
    control:SetScript("OnClick", action)
    return control
end

local function SideTab(parent, action)
    local tab = CreateFrame("Frame", nil, parent, "LargeSideTabButtonTemplate")
    tab:EnableMouse(true)
    tab.Icon:SetTexture("Interface\\Icons\\inv_misc_map02")
    tab:SetFillToInterior(true, 30)
    tab.tooltipText = title
    tab:SetChecked(false)
    tab:SetCustomOnMouseUpHandler(function(_, mouseButton, upInside)
        if mouseButton == "LeftButton" and upInside then action() end
    end)
    return tab
end

local function GroupFinderRule(parent, y)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetAtlas("groupfinder-ScrollLine", true)
    line:SetPoint("LEFT", parent, "TOPLEFT", 8, -y)
    line:SetPoint("RIGHT", parent, "TOPRIGHT", -8, -y)
end

local function text(parent, label, style)
    local control = parent:CreateFontString(nil, "ARTWORK", style or "GameFontNormal")
    addon.TrackFont(control)
    control:SetJustifyH("LEFT")
    control:SetText(L(label))
    if label ~= "" then labels[control] = label end
    return control
end

local searchMenuInset = { left = 7, right = 7, top = 5, bottom = 5 }
local searchMenuPadding = { width = 0, height = 0 }
local searchMenuStyle = {}

function searchMenuStyle:Generate()
    local border = self:AttachTexture()
    border:SetAllPoints()
    border:SetDrawLayer("BACKGROUND", 0)
    border:SetColorTexture(0.41, 0.33, 0.22, 1)
    local fill = self:AttachTexture()
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    fill:SetDrawLayer("BACKGROUND", 1)
    fill:SetColorTexture(0.10, 0.085, 0.067, 1)
end

function searchMenuStyle:GetInset() return searchMenuInset end
function searchMenuStyle:GetChildExtentPadding() return searchMenuPadding end

-- A newer menu supersedes a pending dungeon reopen even if closed before the next frame.
local function CancelDungeonReopen()
    viewRevision = viewRevision + 1
end

local dropdowns = {}
local function SearchDropdown(parent, label, width, alignRight, titleKey)
    local dropdown = CreateFrame("DropdownButton", nil, parent, "BackdropTemplate,WowStyle1DropdownTemplate")
    dropdown:SetSize(width, toolbarButtonHeight)
    dropdown:SetDefaultText(L(label))
    dropdown.menuMixin = searchMenuStyle
    dropdown:SetMenuAnchor(AnchorUtil.CreateAnchor(alignRight and "TOPRIGHT" or "TOPLEFT", dropdown,
        alignRight and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, -2))
    surface(dropdown, 0.14, 0.11, 0.078)

    if dropdown.Background then dropdown.Background:Hide() end
    if dropdown.Arrow then dropdown.Arrow:Hide() end
    local caption
    if titleKey then
        caption = text(parent, titleKey)
        caption:SetPoint("BOTTOMLEFT", dropdown, "TOPLEFT", 0, 4)
        caption:SetPoint("BOTTOMRIGHT", dropdown, "TOPRIGHT", 0, 4)
        caption:SetWordWrap(false)
        caption:SetMaxLines(1)
    end
    if dropdown.Text then
        addon.TrackFont(dropdown.Text)
        dropdown.Text:ClearAllPoints()
        dropdown.Text:SetPoint("LEFT", alignRight and 26 or 8, 0)
        dropdown.Text:SetPoint("RIGHT", -22, 0)
        dropdown.Text:SetMaxLines(1)
        dropdown.Text:SetWordWrap(false)
        dropdown:HookScript("OnEnter", function(self)
            if self:IsMenuOpen() then return end
            if not read(self.Text:IsTruncated(), "boolean")
                and not (caption and read(caption:IsTruncated(), "boolean")) then return end
            local value = read(self.Text:GetText(), "string")
            if not value then return end
            Tooltip():SetOwner(self, "ANCHOR_TOP")
            Tooltip():SetText(titleKey and L(titleKey) or value)
            if titleKey then Tooltip():AddLine(value, 1, 1, 1, true) end
            ShowTooltip()
        end)
        dropdown:HookScript("OnLeave", HideOwnedTooltip)
        dropdown:HookScript("OnHide", HideOwnedTooltip)
    end

    if alignRight then
        local chat = dropdown:CreateTexture(nil, "ARTWORK")
        dropdown.chatIcon = chat
        chat:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-Chat-Up")
        chat:SetPoint("LEFT", 7, 0)
        chat:SetSize(15, 15)
        chat:SetVertexColor(0.83, 0.71, 0.50)
    end
    local left = dropdown:CreateTexture(nil, "ARTWORK")
    local right = dropdown:CreateTexture(nil, "ARTWORK")
    for _, stroke in ipairs({ left, right }) do
        stroke:SetSize(5, 1.3)
        stroke:SetColorTexture(0.83, 0.71, 0.50, 1)
    end
    left:SetPoint("RIGHT", -13, 0)
    right:SetPoint("RIGHT", -10, 0)
    local function update(open)
        dropdown:SetBackdropColor(open and 0.20 or 0.14, open and 0.15 or 0.11, open and 0.095 or 0.078, 1)
        dropdown:SetBackdropBorderColor(open and 0.71 or 0.42, open and 0.54 or 0.33, open and 0.30 or 0.21, 1)
        left:SetRotation(open and 0.6 or -0.6)
        right:SetRotation(open and -0.6 or 0.6)
    end
    update(false)
    dropdown:RegisterCallback("OnMenuOpen", function()
        CancelDungeonReopen()
        HideOwnedTooltip(dropdown)
        update(true)
    end)
    dropdown:RegisterCallback("OnMenuClose", function() update(false) end)
    dropdowns[#dropdowns + 1] = dropdown
    return dropdown, caption
end

local menuFont, menuFace, menuRetryAt
local function SharedMenuFont()
    local baseline = addon.BaselineFont()
    if not baseline or not CreateFont or not GameFontHighlight then return end
    if menuFace ~= baseline then
        menuFace, menuRetryAt = baseline, 0
    elseif not menuRetryAt then
        return menuFont
    end
    if GetTime() < menuRetryAt then return end
    menuFont = menuFont or CreateFont("LFGPartyFinderMenuFont")
    if not menuFont or not addon.ApplyMenuFont(menuFont, GameFontHighlight, baseline.path) then
        menuRetryAt = GetTime() + 1
        return
    end
    menuRetryAt = nil
    return menuFont
end

local function StyleMenuFont(option, useBaseline)
    if not useBaseline or not SharedMenuFont() then return end
    local originals = {}
    option:AddInitializer(function(frame)
        local label = frame.fontString
        if not label then return end
        originals[label] = originals[label] or {
            face = label:GetFontObject(), width = read(label:GetWidth(true), "number"),
        }
        label:SetFontObject(menuFont)
        -- Blizzard measured this row using its original font. The replacement
        -- can have wider glyphs even when there is plenty of space in the menu.
        local value = read(label:GetText(), "string")
        if value then label:SetTextToFit(value) end
    end)
    option:AddResetter(function(frame)
        local label = frame.fontString
        local original = originals[label]
        if not original then return end
        if original.face then label:SetFontObject(original.face) end
        if original.width then label:SetWidth(original.width) end
        originals[label] = nil
    end)
    return originals
end

local function StyleSearchOption(option, selected, name, range, useBaseline, rightInset)
    local originals = StyleMenuFont(option, useBaseline or addon.DefaultFont() or addon.NeedsContentFont(name))
    option:AddInitializer(function(frame, description)
        local font = frame.fontString
        if selected(description:GetData()) then
            local highlight = frame:AttachTexture()
            highlight:SetPoint("TOPLEFT", -3, 0)
            highlight:SetPoint("BOTTOMRIGHT", 0, 0)
            highlight:SetDrawLayer("BACKGROUND", -1)
            highlight:SetColorTexture(0.22, 0.16, 0.096, 1)
        end
        local extra = rightInset or 0
        if range then
            font:SetTextToFit(name)
            local levels = frame:AttachFontString()
            levels:SetFontObject(GameFontHighlightSmall)
            levels:SetTextColor(0.76, 0.70, 0.61)
            levels:SetHeight(20)
            levels:SetTextToFit(range)
            levels:SetPoint("RIGHT", -4 - extra, 0)
            extra = extra + (read(levels:GetUnboundedStringWidth(), "number") or 44) + 16
        end
        local width = read(font:GetUnboundedStringWidth(), "number")
        local original = originals and originals[font]
        if original and original.width and width and width > 0 then
            -- SetTextToFit can round down and wrap the last glyph outside a single-line row.
            width = math.ceil(width) + 2
            font:SetWidth(width)
        end
        return 31 + (width or 155) + extra, 22
    end)
end

local function SearchLanguageLabel(selected)
    local codes = {}
    for _, locale in ipairs(addon.searchLocales) do
        local code = locale[1]
        if selected[code] then
            local language = code:sub(1, 2):upper()
            if code == "esMX" or code == "zhTW" then language = language .. "-" .. code:sub(3) end
            codes[#codes + 1] = language
        end
    end
    if #codes == 0 or #codes == #addon.searchLocales then return L("Search languages") end
    if #codes == 1 or (#codes == 2 and #codes[1] + #codes[2] == 4) then
        return table.concat(codes, " · ")
    end
    return L("%d selected", #codes)
end

local function LocalMenuText(option, content)
    if option then StyleMenuFont(option, addon.DefaultFont() or addon.NeedsContentFont(content)) end
    return option
end

local function hover(control, label, detail)
    control:SetScript("OnEnter", function(self)
        Tooltip():SetOwner(self, "ANCHOR_TOP")
        Tooltip():SetText(type(label) == "function" and label() or L(label))
        if detail then Tooltip():AddLine(type(detail) == "function" and detail() or L(detail), 1, 1, 1, true) end
        ShowTooltip()
    end)
    control:SetScript("OnLeave", HideOwnedTooltip)
    control:HookScript("OnHide", HideOwnedTooltip)
end

local function CardCanAct(entry)
    return entry ~= nil and not entry.own and entry.target ~= nil
end

local function PaintDungeonTotal(label, id)
    local totals = parts.dungeonTotals
    local total = totals and totals[id]
    if id == 0 then
        label:SetText(totals and (L("Players") .. " / " .. L("Groups")) or "")
    else
        label:SetText(total and (total.players .. " / " .. total.groups) or "")
    end
end

local function UpdateDungeonTotals()
    if not parts.dungeonRows then return end
    parts.dungeonTotals = parts.selectedActivities and addon.SearchReceivedAt()
        and addon.DungeonCounts(parts.selectedActivities, addon.players, parts.visibleGroups, roleFilters,
            addon.db.excludedClasses, addon.db.nearbyOnly, parts.missing)
    for label, id in pairs(parts.dungeonRows) do PaintDungeonTotal(label, id) end
end

local function CountLabel(frame, id)
    local label = frame:AttachFontString()
    label:SetFontObject(id == 0 and addon.DefaultFont() and SharedMenuFont() or GameFontHighlightSmall)
    label:SetPoint("RIGHT", -25, 0)
    label:SetJustifyH("RIGHT")
    label:SetWidth(id == 0 and 136 or 57)
    label:SetWordWrap(false)
    label:SetTextColor(unpack(detailColor))
    parts.dungeonRows[label] = id
    return label
end

-- Menu rows are pooled. Reuse one button per frame and release its dungeon
-- before Blizzard lends that row to another dropdown.
local pinButtons = setmetatable({}, { __mode = "k" })
local function AttachPin(frame, id)
    local pin = pinButtons[frame]
    if not pin then
        pin = CreateFrame("Button", nil, frame)
        pin:SetSize(21, 21)
        pin:SetPoint("RIGHT", -1, 0)
        pin.star = pin:CreateTexture(nil, "ARTWORK")
        pin.star:SetAtlas("PetJournal-FavoritesIcon", false)
        pin.star:SetSize(20, 20)
        pin.star:SetPoint("CENTER")
        pin:SetHighlightTexture(white)
        pin:GetHighlightTexture():SetVertexColor(1, 0.8, 0.3, 0.16)
        function pin:Paint()
            local pinned = addon.db.favorites[self.dungeonID] == true
            self.star:SetDesaturated(not pinned)
            self.star:SetAlpha(pinned and 1 or 0.6)
        end
        hover(pin, "Pin or unpin", "Pinned dungeons appear first the next time you open this list.")
        pin:SetScript("OnClick", function(self)
            local key = self.dungeonID
            if not key or not parts.activity:IsMenuOpen() then return end
            addon.db.favorites[key] = not addon.db.favorites[key] or nil
            self:Paint()
        end)
        pinButtons[frame] = pin
    end
    pin.dungeonID = id
    pin:Paint()
    pin:Show()
end

local function StyleDungeonRow(option, id)
    local labelsByFrame = {}
    option:AddInitializer(function(frame)
        if id ~= 0 then AttachPin(frame, id) end
        labelsByFrame[frame] = CountLabel(frame, id)
        PaintDungeonTotal(labelsByFrame[frame], id)
    end)
    option:AddResetter(function(frame)
        local pin = pinButtons[frame]
        if pin then pin.dungeonID = nil; pin:Hide() end
        local label = labelsByFrame[frame]
        if label then parts.dungeonRows[label], labelsByFrame[frame] = nil, nil end
    end)
end

local function SameCardEntry(previous, current)
    return previous and current and previous.id == current.id and previous.target == current.target
        and previous.count == current.count and previous.own == current.own and previous.partyGUID == current.partyGUID
        and (previous.activity and previous.activity.id) == (current.activity and current.activity.id)
end

local function ReportActionFailure(ok, reason)
    if not ok and reason then UIErrorsFrame:AddMessage(L(reason), 1, 0.32, 0.24) end
end

local cardActionLabels = {
    unavailable = "You cannot invite players right now.",
    invite = "Invite to Party",
    suggest = "Suggest Invite",
    request = "Request Invite",
    joinMessage = "Send join message",
}

-- Bind both the shortcut and the menu item to the action the user saw.
local function PrepareCardAction(entry)
    local action, message, grouped = addon.ResolveCardAction(entry)
    local context = { message = message, grouped = grouped, revision = addon.partyRevision, roles = parts.listingRoles }
    return function(current)
        ReportActionFailure(addon.Act(current, action, context))
    end, action
end

local function OpenCardMenu(card, entry)
    if not CardCanAct(entry) then return end
    local function currentEntry()
        local current = card.entry
        if card:IsVisible() and CardCanAct(current) and SameCardEntry(entry, current) then return current end
        ReportActionFailure(false, addon.staleListingMessage)
    end
    HideTooltip()
    local perform, action = PrepareCardAction(entry)
    CancelDungeonReopen()
    MenuUtil.CreateContextMenu(card, function(_, menu)
        LocalMenuText(menu:CreateTitle(entry.name), entry.name)
        LocalMenuText(menu:CreateButton(L("Send Message"), function()
            local current = currentEntry()
            if current then ReportActionFailure(addon.OpenWhisper(current)) end
        end))
        LocalMenuText(menu:CreateButton(L(cardActionLabels[action]), function()
            local current = currentEntry()
            if current then perform(current) end
        end))
        LocalMenuText(menu:CreateButton(L("Hide until reload"), function()
            local current = currentEntry()
            if current then
                addon.HideListing(current)
                addon.Refresh()
            end
        end))
    end)
end

local function CaptureCardPress(control, card, isActionButton)
    control:SetScript("OnMouseDown", function(self, mouseButton)
        self.pressedCardEntry = card.entry
        self.pressedCardButton = mouseButton
        self.pressedCardAction = nil
        if isActionButton and mouseButton == "LeftButton" and CardCanAct(card.entry) then
            self.pressedCardAction = PrepareCardAction(card.entry)
        end
    end)
end

local function FinishCardPress(control, card, mouseButton)
    local entry, buttonPressed = control.pressedCardEntry, control.pressedCardButton
    local expectedAction = control.pressedCardAction
    control.pressedCardEntry, control.pressedCardButton, control.pressedCardAction = nil, nil, nil
    if buttonPressed ~= mouseButton or not control:IsVisible() then return end
    if not CardCanAct(card.entry) or not SameCardEntry(entry, card.entry) then
        if expectedAction then ReportActionFailure(false, addon.staleListingMessage) end
        return
    end
    return card.entry, expectedAction
end

local function iconCheck(parent, role, label, click, detail)
    local check = CreateFrame("CheckButton", nil, parent)
    check:SetSize(28, 27)
    check:RegisterForClicks("LeftButtonUp")
    local icon = check:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetPoint("CENTER")
    icon:SetAtlas(role.icon, false)
    check.icon = icon
    local tickPath = "Interface\\Buttons\\UI-CheckBox-Check"
    check:SetCheckedTexture(tickPath)
    check:SetDisabledCheckedTexture(tickPath)
    for _, tick in ipairs({ check:GetCheckedTexture(), check:GetDisabledCheckedTexture() }) do
        tick:ClearAllPoints()
        tick:SetSize(13, 13)
        tick:SetPoint("BOTTOMLEFT", 0, 0)
        tick:SetDrawLayer("OVERLAY")
    end
    check:SetMotionScriptsWhileDisabled(true)
    check:SetScript("OnClick", click)
    hover(check, label, detail)
    return check
end

local function NameColor(entry)
    return RAID_CLASS_COLORS and RAID_CLASS_COLORS[entry.class] or neutralName
end

local function DisplayName(entry)
    if entry.nameMissing then return L(entry.name) end
    return entry.name
end

local playstyles = { {"Learning", "Learning"}, {"FunRelaxed", "Relaxed"},
    {"FunSerious", "Competitive"}, {"Expert", "Expert"} }
local filterStyle

local function DisplayPlaystyle(entry)
    local styles = Enum and Enum.LFGEntryGeneralPlaystyle
    if styles and entry.playstyleID then
        for _, style in ipairs(playstyles) do
            if entry.playstyleID == styles[style[1]] then return L(style[2]) end
        end
    end
    return entry.playstyle
end

local function AddTooltipLine(value, color)
    Tooltip():AddLine(value, color[1], color[2], color[3], true)
end

local function ResultAgeText(receivedAt)
    local seconds = math.max(0, math.floor(GetTime() - receivedAt))
    return seconds < 60 and L("%ds", seconds)
        or seconds < 3600 and L("%dm", math.floor(seconds / 60))
        or L("%dh", math.floor(seconds / 3600))
end

local function StopContactTimer(control)
    if control.contactAge then
        control:SetScript("OnUpdate", nil)
        control.contactAge = nil
    end
end

local function LeaveCard(control)
    StopContactTimer(control)
    HideOwnedTooltip(control)
end

local function TickContactTooltip(control, elapsed)
    control.contactElapsed = control.contactElapsed + elapsed
    if control.contactElapsed < 1 then return end
    control.contactElapsed = control.contactElapsed % 1
    if Tooltip():GetOwner() ~= control then
        StopContactTimer(control)
    elseif control.contactAge ~= ResultAgeText(control.contactTime) then
        control:ShowTooltip()
    end
end

local function SetCardTooltip(control, card, action)
    local function show(self)
        local entry = card.entry
        if not entry or (action and not CardCanAct(entry)) then return end
        Tooltip():SetOwner(self, "ANCHOR_TOP")
        local color = NameColor(entry)
        Tooltip():SetText(DisplayName(entry), color.r, color.g, color.b)
        local details = {}
        if entry.count > 1 then
            details[#details + 1] = L("%d players", entry.count)
        elseif entry.level then
            details[#details + 1] = L("Level %d", entry.level)
        end
        if entry.specName then
            details[#details + 1] = entry.count > 1 and L("Leader: %s", entry.specName) or entry.specName
        end
        if #details > 0 then AddTooltipLine(table.concat(details, " · "), detailColor) end
        if addon.IsNewListing(entry) then AddTooltipLine(L("New listing"), playstyleColor) end
        if parts.uncertainGroups[entry] then AddTooltipLine(L("Open roles unknown"), dungeonColor) end

        local dungeons = entry.listedDungeons or {}
        local dungeon = entry.activity and entry.activity.name or L("Unknown")
        AddTooltipLine(L(#dungeons > 1 and "Dungeons: %s" or "Dungeon: %s", dungeon), dungeonColor)
        for index = 2, #dungeons do
            AddTooltipLine(dungeons[index].name, dungeonColor)
        end

        local zone = entry.area or L("Unknown")
        if entry.rank then zone = L("%s (nearby)", zone) end
        AddTooltipLine(L(entry.count > 1 and "Leader zone: %s" or "Zone: %s", zone), detailColor)
        local playstyle = DisplayPlaystyle(entry)
        if playstyle then AddTooltipLine(playstyle, playstyleColor) end
        if entry.newPlayerFriendly then
            AddTooltipLine(L("New Player Friendly"), playstyleColor)
        end
        for _, member in ipairs(entry.members or {}) do
            local role = addon.roles[member.role]
            local class = member.className or (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[member.class])
            local label = L(role and role.label or "Role unknown")
            if member.name then label = label .. " · " .. member.name:gsub("|", "||") end
            if class then label = label .. " · " .. class end
            if member.specName then label = label .. " · " .. member.specName end
            if member.leader then label = L("%s (leader)", label) end
            local memberColor = NameColor(member)
            Tooltip():AddLine(label, memberColor.r, memberColor.g, memberColor.b, true)
        end
        if entry.members and entry.count > #entry.members then
            AddTooltipLine(L("+%d more", entry.count - #entry.members), detailColor)
        end
        local contact = addon.ContactHistory(entry)
        if contact then
            self.contactTime, self.contactAge = contact.time, ResultAgeText(contact.time)
            self.contactElapsed = 0
            self:SetScript("OnUpdate", TickContactTooltip)
            AddTooltipLine(L("Last action: %s (%s ago)", L(cardActionLabels[contact.action]), self.contactAge), playstyleColor)
        else
            StopContactTimer(self)
        end
        if entry.comment then
            local comment = entry.comment
            -- Let WoW render a complete listing K-string. Escape all other markup.
            if not comment:match("^|K[rt][0-9]+|k$") then comment = comment:gsub("|", "||") end
            AddTooltipLine(L("Comment: %s", comment), commentColor)
        end
        if action then AddTooltipLine(L(cardActionLabels[addon.ResolveCardAction(entry)]), detailColor) end
        ShowTooltip()
    end
    control:SetScript("OnEnter", show)
    control:SetScript("OnLeave", LeaveCard)
    control:HookScript("OnHide", function(self)
        self.pressedCardEntry, self.pressedCardButton, self.pressedCardAction = nil, nil, nil
        LeaveCard(self)
    end)
    return show
end

local function BuildCard(parent, width, group)
    local card = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    local height = group and groupCardHeight or cardHeight
    card:SetSize(width, height)
    card:SetBackdrop({ bgFile = white, edgeFile = white, edgeSize = 1 })
    card.fresh = card:CreateTexture(nil, "OVERLAY")
    card.fresh:SetPoint("TOPLEFT", 2, -1)
    card.fresh:SetPoint("TOPRIGHT", -actionWidth - 2, -1)
    card.fresh:SetHeight(2)
    card.fresh:SetColorTexture(0.35, 1, 0.6, 0.95)
    card:EnableMouse(true)
    CaptureCardPress(card, card)
    card:SetScript("OnMouseUp", function(self, mouseButton, upInside)
        local entry = FinishCardPress(self, self, mouseButton)
        if mouseButton == "RightButton" and upInside then OpenCardMenu(self, entry) end
    end)
    card.name = text(card, "", "GameFontHighlightSmall")
    card.name:SetWordWrap(false)
    card.commentMark = card:CreateTexture(nil, "ARTWORK")
    card.commentMark:SetSize(15, 15)
    card.commentMark:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-Chat-Up")
    card.commentMark:SetPoint("TOPRIGHT", -actionWidth - 4, -7)
    card.commentMark:SetVertexColor(unpack(commentColor))
    card.nearby = card:CreateTexture(nil, "ARTWORK")
    card.nearby:SetSize(5, 5)
    card.nearby:SetPoint("LEFT", card.name, "LEFT", -9, 0)
    card.nearby:SetColorTexture(1, 0.72, 0.25, 1)
    card.dungeon = text(card, "", "GameFontHighlightSmall")
    card.dungeon:SetWordWrap(false)
    card.dungeon:SetTextColor(unpack(dungeonColor))
    card.extraDungeons = text(card, "", "GameFontHighlightSmall")
    card.extraDungeons:SetTextColor(unpack(dungeonColor))
    card.zone = text(card, "", "GameFontHighlightSmall")
    card.zone:SetWordWrap(false)
    card.zone:SetTextColor(unpack(detailColor))
    if group then
        card.playstyle = text(card, "", "GameFontHighlightSmall")
        card.playstyle:SetJustifyH("RIGHT")
        card.playstyle:SetWordWrap(false)
        card.playstyle:SetTextColor(unpack(playstyleColor))
        card.friendlyFlag = card:CreateTexture(nil, "ARTWORK")
        card.friendlyFlag:SetSize(friendlyFlagSize, friendlyFlagSize)
        card.friendlyFlag:SetAtlas(friendlyFlagAtlas, false)
        card.members = {}
        for index = 1, visibleMemberSlots do
            local slot = CreateFrame("Frame", nil, card)
            slot:SetSize(memberIconSize, memberIconSize + 5)
            slot.roleIcon = slot:CreateTexture(nil, "ARTWORK")
            slot.roleIcon:SetSize(memberIconSize, memberIconSize)
            slot.roleIcon:SetPoint("TOP")
            slot.classBar = slot:CreateTexture(nil, "ARTWORK")
            slot.classBar:SetSize(16, 3)
            slot.classBar:SetPoint("BOTTOM")
            slot.unknownRole = text(slot, "?", "GameFontDisableSmall")
            slot.unknownRole:SetPoint("TOP")
            card.members[index] = slot
        end
        card.memberOverflow = text(card, "", "GameFontHighlightSmall")
        card.uncertain = text(card, "?", "GameFontNormal")
        card.uncertain:SetPoint("TOPLEFT", 6, -51)
        card.memberOverflow:SetPoint("RIGHT", card.members[1], "LEFT", -4, 0)
        card.memberOverflow:SetTextColor(unpack(detailColor))
    else
        card.detail = text(card, "", "GameFontHighlightSmall")
        card.detail:SetWordWrap(false)
        card.detail:SetTextColor(unpack(detailColor))
        card.icons = {}
        for _, role in ipairs(addon.roles) do
            local icon = card:CreateTexture(nil, "ARTWORK")
            icon:SetSize(13, 13)
            icon:SetAtlas(role.icon, false)
            card.icons[role.key] = icon
        end
    end
    card.action = button(card, "+", actionWidth, function(self, mouseButton)
        local entry, perform = FinishCardPress(self, card, mouseButton)
        if not entry then return end
        if mouseButton == "RightButton" then
            OpenCardMenu(card, entry)
        elseif perform then
            perform(entry)
        end
    end, height - 2, GameFontHighlightLarge)
    CaptureCardPress(card.action, card, true)
    card.action:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    card.action:SetPoint("RIGHT", -1, 0)
    card.contacted = card.action:CreateTexture(nil, "OVERLAY")
    card.contacted:SetSize(16, 16)
    card.contacted:SetPoint("BOTTOM", 0, 3)
    card.contacted:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    card.contacted:SetVertexColor(0.5, 1, 0.5)
    card.ShowTooltip = SetCardTooltip(card, card, false)
    card.action.ShowTooltip = SetCardTooltip(card.action, card, true)
    return card
end

local function MeasuredTextWidth(label, fallback)
    local width = read(label:GetUnboundedStringWidth(), "number")
    return width and width > 0 and width or fallback
end

local function SetContentText(control, value, freeText)
    addon.PaintContentFont(control, value, freeText)
    control:SetText(value)
end

local function SetCardText(control, value, space, fit)
    local width = math.max(1, space)
    control:SetWidth(width)
    if not fit then return SetContentText(control, value) end
    control:SetText(value)
    addon.FitCaption(control, width, value)
end

local function PaintCard(card, entry, index, fontPadding, fit)
    card.entry = entry
    card.fresh:SetShown(not not addon.IsNewListing(entry))
    if card.fresh:IsShown() then parts.freshCards[#parts.freshCards + 1] = card end
    local color = NameColor(entry)
    card.name:SetTextColor(color.r, color.g, color.b)
    local width = card:GetWidth()
    local textWidth = math.max(1, width - actionWidth - 11)
    local extra = entry.listedDungeons and #entry.listedDungeons - 1 or 0
    local dungeonY = card.detail and (-36 - 2 * fontPadding) or (-22 - fontPadding)
    card.dungeon:SetPoint("TOPLEFT", 6, dungeonY)
    card.extraDungeons:SetPoint("TOPRIGHT", -actionWidth - 5, dungeonY)
    card.zone:SetPoint("TOPLEFT", 6, dungeonY - 13 - fontPadding)
    card.extraDungeons:SetText(extra > 0 and ("+" .. extra) or "")
    local badgeSpace = extra > 0 and (MeasuredTextWidth(card.extraDungeons, 16) + 4) or 0
    SetCardText(card.dungeon, entry.activity and entry.activity.name or L("Unknown dungeon"), textWidth - badgeSpace, fit)
    local zone = entry.area or L(card.members and "Unknown" or "Unknown zone")
    SetCardText(card.zone, card.members and L("Leader zone: %s", zone) or zone, textWidth, fit)
    local tint = index % 2 == 0 and 0.012 or 0
    card:SetBackdropColor(0.101 + tint, 0.090 + tint, 0.074 + tint, 1)
    local isNearby = card.detail ~= nil and entry.rank ~= nil
    card.nearby:SetShown(isNearby)
    local nameLeft = isNearby and 15 or 6
    card.name:SetPoint("TOPLEFT", nameLeft, -7)
    card.commentMark:SetShown(entry.comment ~= nil)
    local commentSpace = entry.comment and (card.commentMark:GetWidth() + 3) or 0
    local titleRight = actionWidth + 4 + commentSpace
    local nameWidth = width - titleRight - nameLeft
    if card.playstyle then
        local styleSpace = 0
        local playstyle = DisplayPlaystyle(entry)
        card.playstyle:SetText(playstyle or "")
        card.playstyle:SetShown(playstyle ~= nil)
        if playstyle then
            local widthLimit = textWidth * 0.43
            if fit then addon.FitCaption(card.playstyle, widthLimit) end
            local styleWidth = math.min(MeasuredTextWidth(card.playstyle, 64), widthLimit)
            card.playstyle:SetWidth(styleWidth)
            card.playstyle:SetPoint("TOPRIGHT", -titleRight, -7)
            styleSpace = styleWidth + 6
            nameWidth = nameWidth - styleSpace
        end
        card.friendlyFlag:SetShown(entry.newPlayerFriendly == true)
        if entry.newPlayerFriendly then
            card.friendlyFlag:SetPoint("TOPRIGHT", -titleRight - styleSpace, -6)
            nameWidth = nameWidth - friendlyFlagSize - 4
        end
    end
    SetCardText(card.name, DisplayName(entry), nameWidth, fit)
    card:SetBackdropBorderColor(0.66, 0.56, 0.29, isNearby and 1 or 0)
    if card.detail then
        card.detail:SetPoint("TOPLEFT", 6, -22 - fontPadding)
        card.detail:SetText(entry.level and tostring(entry.level) or "")
        card.detail:SetWidth(math.max(1, width - actionWidth - 52))
        local shown = 0
        for _, role in ipairs(addon.roles) do
            local icon = card.icons[role.key]
            local visible = entry.roles ~= nil and entry.roles[role.key] == true
            icon:SetShown(visible)
            if visible then
                icon:ClearAllPoints()
                icon:SetPoint("TOPLEFT", width - actionWidth - 44 + 14 * shown, -20 - fontPadding)
                shown = shown + 1
            end
        end
    else
        local members = entry.rosterSlots or entry.members or {}
        local memberCount = math.min(#members, visibleMemberSlots)
        local overflow = entry.count - visibleMemberSlots
        local overflowWidth = overflow > 0 and 23 or 0
        local step = math.min(memberStep, math.max(1, (textWidth - overflowWidth) / math.max(1, memberCount)))
        local size = math.min(memberIconSize, math.max(1, step - 4))
        local left = 6 + (textWidth + overflowWidth - memberCount * step) / 2
        for slotIndex, slot in ipairs(card.members) do
            local member = members[slotIndex]
            local role = member and addon.roles[member.role]
            local class = member and member.class
            local vacant = member ~= nil and member.vacant == true
            local classColor = not vacant and addon.knownClasses[class] and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
            if member then
                slot:SetSize(size, size + 5)
                slot:SetPoint("TOPLEFT", left + (slotIndex - 1) * step + (step - size) / 2, -47 - 3 * fontPadding)
            end
            if role then
                slot.roleIcon:SetSize(size, size)
                slot.roleIcon:SetAtlas(role.icon, false)
                slot.roleIcon:SetDesaturated(vacant)
                slot.roleIcon:SetAlpha(vacant and 0.66 or 1)
            end
            if classColor then
                slot.classBar:SetWidth(math.min(16, size))
                slot.classBar:SetColorTexture(classColor.r, classColor.g, classColor.b, 1)
            end
            slot.roleIcon:SetShown(role ~= nil)
            slot.unknownRole:SetShown(member ~= nil and role == nil)
            slot.classBar:SetShown(not not classColor)
            slot:SetShown(member ~= nil)
        end
        card.memberOverflow:SetText(overflow > 0 and ("+" .. overflow) or "")
        card.uncertain:SetShown(parts.uncertainGroups[entry] == true)
    end
    local actionable = CardCanAct(entry)
    card.action:SetShown(actionable)
    card.contacted:SetShown(addon.ContactHistory(entry) ~= nil)
    local tooltipOwner = Tooltip():GetOwner()
    if tooltipOwner == card or (actionable and tooltipOwner == card.action) then
        tooltipOwner:ShowTooltip()
    end
end

local function LayoutResults(left, right, top)
    local width = read(window:GetWidth(), "number")
    local availableWidth = width and width > left + right and width - left - right or fallbackResultsWidth
    parts.results:SetPoint("TOPLEFT", left, -top)
    parts.results:SetPoint("BOTTOMRIGHT", -right, resultsBottom)
    parts.content:SetWidth(availableWidth)
    return availableWidth
end

local function UpdatedText(receivedAt)
    return L("Updated %s ago", ResultAgeText(receivedAt))
end

local function UpdateResultStatusText(hover)
    local status = hover.baseStatus
    if hover.receivedAt and hover.inlineAge then status = status .. "  ·  " .. UpdatedText(hover.receivedAt) end
    if status ~= hover.displayedStatus then
        hover.displayedStatus = status
        parts.status:SetText(status)
    end
    -- Paging and filter buttons can change the space for the same message.
    local width = read(parts.status:GetWidth(), "number")
    addon.FitCaption(parts.status, width and width > 2 and width - 2 or math.huge, status)
    local owner = Tooltip():GetOwner()
    if hover.mouseInside and (not owner or owner == hover) then hover:ShowTooltip() end
end

local function TickResultStatus(hover, elapsed)
    hover.elapsed = hover.elapsed + elapsed
    if hover.elapsed < 1 then return end
    hover.elapsed = hover.elapsed % 1
    if #parts.freshCards > 0 and GetTime() - hover.receivedAt >= 15 then
        for _, card in ipairs(parts.freshCards) do
            card.fresh:Hide()
            local owner = Tooltip():GetOwner()
            if owner == card or owner == card.action then owner:ShowTooltip() end
        end
        parts.freshCards = {}
    end
    UpdateResultStatusText(hover)
end

local function HideUnusedCards(cards, used)
    -- Used cards form a contiguous prefix. Keep the frames, release their old listings.
    for index = used + 1, #cards do
        local card = cards[index]
        if not card.entry then break end
        card.entry = nil
        card.action:Hide()
        card:Hide()
    end
end

local function RenderResults()
    parts.freshCards = {}
    local count, height = 0, 0
    local columnsShown = 0
    local fontHeight = GameFontHighlightSmall and select(2, GameFontHighlightSmall:GetFont())
    local fontPadding = math.max(0, (read(fontHeight, "number") or 10) - 10)
    local fit = addon.EffectiveFont() ~= addon.DefaultFont()
    if currentView == "groups" then
        local groups = parts.visibleGroups or {}
        local rowHeight = groupCardHeight + 3 * fontPadding
        count = #groups
        if count > 0 then height = math.ceil(count / groupColumns) * (rowHeight + groupGap) - groupGap end
        local windowHeight = read(window:GetHeight(), "number")
        local needsScrollbar = not windowHeight or height > windowHeight - groupsTop - resultsBottom
        local availableWidth = LayoutResults(groupsInset, needsScrollbar and scrollbarInset or groupsInset, groupsTop)
        local width = (availableWidth - groupGap * (groupColumns - 1)) / groupColumns
        for index, entry in ipairs(groups) do
            local card = parts.groupCards[index]
            if not card then
                card = BuildCard(parts.content, width, true)
                parts.groupCards[index] = card
            end
            card:SetSize(width, rowHeight)
            card.action:SetHeight(rowHeight - 2)
            card:SetPoint("TOPLEFT", (index - 1) % groupColumns * (width + groupGap),
                -math.floor((index - 1) / groupColumns) * (rowHeight + groupGap))
            PaintCard(card, entry, index, fontPadding, fit)
            card:Show()
        end
        HideUnusedCards(parts.groupCards, count)
    end

    if currentView == "players" then
        local playerHeight = cardHeight + 4 * fontPadding
        local playerRowHeight = playerHeight + playerRowGap
        local availableWidth = LayoutResults(playersInset, playersInset, playersTop)
        local columnWidth = (availableWidth - playerGap * (columnsPerPage - 1)) / columnsPerPage
        local columnStep = columnWidth + playerGap
        parts.classHeaders:SetWidth(availableWidth)
        local nearby, others = parts.nearbyPlayers or {}, parts.otherPlayers or {}
        local occupied = 0
        for _, class in ipairs(addon.classOrder) do
            if nearby[class] or others[class] then occupied = occupied + 1 end
        end
        classPageCount = math.max(1, math.ceil(occupied / columnsPerPage))
        classPage = math.min(classPage, classPageCount)
        parts.pages:SetShown(classPageCount > 1)
        parts.pageLabel:SetShown(classPageCount > 1)
        parts.pageLabel:SetText(classPage .. " / " .. classPageCount)
        parts.previousPage:SetEnabled(classPage > 1)
        parts.nextPage:SetEnabled(classPage < classPageCount)
        parts.previousPage:SetAlpha(classPage > 1 and 1 or 0.35)
        parts.nextPage:SetAlpha(classPage < classPageCount and 1 or 0.35)
        local firstColumn = (classPage - 1) * columnsPerPage
        for _, class in ipairs(addon.classOrder) do
            local column = parts.columns[class]
            local near, far = nearby[class] or {}, others[class] or {}
            local size = #near + #far
            local visible = size > 0 and columnsShown >= firstColumn and columnsShown < firstColumn + columnsPerPage
            column:SetShown(visible)
            column.heading:SetShown(visible)
            if visible then
                local x = (columnsShown - firstColumn) * columnStep
                column:SetWidth(columnWidth)
                column.heading:SetWidth(columnWidth)
                column:ClearAllPoints()
                column:SetPoint("TOPLEFT", x, 0)
                column:SetPoint("BOTTOMLEFT", parts.playerColumns, "BOTTOMLEFT", x, 0)
                column.heading:ClearAllPoints()
                column.heading:SetPoint("TOPLEFT", x, 0)
                column.count:SetText(size)
                height = math.max(height, (size - 1) * playerRowHeight + playerHeight)
            end
            if size > 0 then columnsShown = columnsShown + 1 end
            local used = visible and size or 0
            for index = 1, used do
                local entry = near[index] or far[index - #near]
                local card = column.cards[index]
                if not card then card = BuildCard(column, columnWidth); column.cards[index] = card end
                card:SetSize(columnWidth, playerHeight)
                card.action:SetHeight(playerHeight - 2)
                card:ClearAllPoints()
                card:SetPoint("TOPLEFT", 0, -(index - 1) * playerRowHeight)
                PaintCard(card, entry, index, fontPadding, fit)
                card:Show()
            end
            HideUnusedCards(column.cards, used)
            count = count + size
        end
    else
        parts.pages:Hide()
        parts.pageLabel:Hide()
    end
    parts.content:SetHeight(math.max(1, height))
    -- The template may deliver its range event after the first wheel input.
    local range = read(parts.results:GetVerticalScrollRange(), "number")
    if range and range ~= parts.lastRange then
        parts.lastRange = range
        ScrollFrame_OnScrollRangeChanged(parts.results, 0, range)
    end
    local status = L(addon.status)
    if parts.selectedActivities and #parts.selectedActivities == 0
        and (addon.status == "Selection changed. Search again." or addon.status == "Click Search to refresh.") then
        status = L("Choose a dungeon to search.")
    end
    local source = addon.groups
    if currentView == "players" then source = addon.players end
    local canResetFilters = false
    if count == 0 then
        for _, entry in ipairs(source or {}) do
            if not addon.IsHidden(entry) then canResetFilters = true; break end
        end
    end
    local partial = addon.searchResultState == "unavailable"
    if not status and count == 0 and partial then
        status = L("Some listings are temporarily unavailable. Click Search to refresh.")
    end
    if not status then
        if currentView == "players" then
            if not addon.players then
                status = L("Choose a dungeon and click Search.")
            elseif count > 0 then
                status = L(count == 1 and "%d player found" or "%d players found", count)
            elseif canResetFilters then
                status = addon.db.nearbyOnly and L("No nearby players match your filters.") or L("No players match your filters.")
            else
                status = L("No players found. Search again or try another dungeon.")
            end
        else
            if count > 0 then
                status = L(count == 1 and "%d group" or "%d groups", count)
            elseif canResetFilters then
                status = L("No groups match your filters.")
            else
                status = addon.groups and L("No groups found for the selected dungeons.") or L("Choose a dungeon and click Search.")
            end
        end
        if partial then status = L("Partial results") .. "  ·  " .. status end
    end
    local hidden = addon.HiddenCount()
    parts.restore:SetShown(hidden > 0)
    parts.restore:SetText(tostring(hidden))
    if count == 0 and not canResetFilters and not addon.status and source and #source > 0 then
        status = L("Show hidden listings")
    end
    local right = currentView == "groups" and parts.styleFilter:GetWidth() + 19 or (classPageCount > 1 and 65 or 12)
    parts.restore:SetPoint("RIGHT", parts.header, "TOPRIGHT", -right, -147)
    parts.resetFilters:SetPoint("RIGHT", parts.header, "TOPRIGHT", -right - (hidden > 0 and 42 or 0), -147)
    if canResetFilters then
        parts.status:SetPoint("TOPRIGHT", parts.resetFilters, "TOPLEFT", -8, -4)
    elseif hidden > 0 then
        parts.status:SetPoint("TOPRIGHT", parts.restore, "TOPLEFT", -8, -4)
    else
        parts.status:SetPoint("TOPRIGHT", -right, -141)
    end
    local statusHover = parts.statusHover
    local receivedAt = addon.SearchReceivedAt()
    if statusHover.receivedAt ~= receivedAt then
        statusHover.receivedAt, statusHover.elapsed = receivedAt, 0
        statusHover:SetScript("OnUpdate", receivedAt and TickResultStatus or nil)
    end
    statusHover.baseStatus, statusHover.inlineAge = status, count > 0
    UpdateResultStatusText(statusHover)
    parts.resetFilters:SetShown(canResetFilters)
end

local function SameActivityMenuEntries(previous, current)
    if #previous ~= #current then return false end
    for index, entry in ipairs(previous) do
        local updated = current[index]
        if entry.id ~= updated.id or entry.name ~= updated.name or entry.min ~= updated.min or entry.max ~= updated.max
            or entry.recommended ~= updated.recommended then return false end
    end
    return true
end

local function PaintPartyNeeds(party)
    local control = parts.partyNeeds
    control:SetShown(currentView == "players" and party ~= nil)
    if not party then return end
    local ready = party.slots ~= nil
    control:SetEnabled(ready)
    paintButton(control, ready and addon.db.missingRoles)
    control.tick:SetShown(ready and addon.db.missingRoles)
    control.summary:SetText(ready and "" or party.size .. " / 5  ·  ?")
    for i, icon in ipairs(control.slots) do
        icon:SetShown(ready)
        if ready then
            local slot = party.slots[i]
            icon:SetAtlas(addon.roles[slot.role].icon, false)
            icon:SetDesaturated(slot.vacant)
            icon:SetAlpha(slot.vacant and 0.62 or 1)
        end
    end
end

function addon.Refresh()
    if not InCombatLockdown() then listingForm.RestorePendingForm() end
    listingForm.RefreshNativeButtons()
    if not window or not window:IsVisible() then return end
    parts.results:SetShown(currentView == "players" or currentView == "groups")
    parts.status:SetShown(parts.results:IsShown())
    parts.statusHover:SetShown(parts.results:IsShown())
    if not parts.results:IsShown() then parts.resetFilters:Hide(); parts.restore:Hide() end
    parts.roleFilter:SetShown(currentView == "players")
    parts.groupFilter:SetShown(currentView == "groups")
    parts.classHeaders:SetShown(currentView == "players")
    parts.playerColumns:SetShown(currentView == "players")
    parts.settings:SetShown(currentView == "settings")
    parts.toolbar:SetShown(currentView ~= "settings")
    for key, tab in pairs(parts.tabs) do paintButton(tab, key == currentView) end

    local playerSuffix, groupSuffix = "", ""
    local grouped, active, waiting = addon.ListingState()
    local available, complete = addon.Activities()
    local activities, automatic = addon.SelectedActivities(available, complete)
    addon.ValidateResultSelection(activities, complete)
    local party, partyUncertain = addon.PartyNeeds(grouped, activities)
    PaintPartyNeeds(party)
    local missing = addon.db.missingRoles and party and party.missing
    parts.selectedActivities, parts.missing = activities, missing
    local listedSolo = grouped == false and active == true
    local roles, unconfirmed = addon.EffectiveListingRoles(grouped, active)
    local canEditRoles = roles ~= nil and not listedSolo and not waiting and grouped ~= nil
    parts.listingRoles, parts.editableRoles = roles, canEditRoles and roles or nil
    -- Show results while a role filter is paused, but don't announce an unverified match.
    parts.matchFilterPaused = (currentView == "players" and addon.db.missingRoles and partyUncertain)
        or (currentView == "groups" and addon.db.fitsMe and (not roles or unconfirmed))
    local excludedClasses = addon.db.excludedClasses
    for class, check in pairs(parts.classChecks) do
        local included = not excludedClasses[class]
        check:SetChecked(included)
        check.icon:SetDesaturated(not included)
        check.icon:SetAlpha(included and 1 or 0.42)
    end
    local searchLanguageLabel = SearchLanguageLabel(addon.db.searchLanguages)
    parts.languageFilter:OverrideText(searchLanguageLabel)
    local hasRoomRoles = addon.HasAnyRole(roles)
    local fitsMe = hasRoomRoles and addon.db.fitsMe == true
    parts.roomFilter:SetEnabled(hasRoomRoles)
    parts.roomFilter.detail = hasRoomRoles and "Shows groups with an opening for any of your selected roles."
        or (canEditRoles and "Choose at least one role under My roles." or "Filter paused until WoW confirms your roles.")
    parts.roomFilter.tick:SetShown(fitsMe)
    paintButton(parts.roomFilter, fitsMe)
    local styles = Enum and Enum.LFGEntryGeneralPlaystyle
    local styleID = filterStyle and styles and styles[filterStyle[1]]
    parts.styleFilter:SetShown(currentView == "groups")
    parts.styleFilter:OverrideText(L(styleID and filterStyle[2] or "All styles"))
    parts.visibleGroups, parts.uncertainGroups = addon.FilterGroups(addon.groups or {}, groupRoleFilters,
        fitsMe and roles or nil, excludedClasses, styleID)
    if parts.activity:IsMenuOpen() then UpdateDungeonTotals() end
    local completeResults = addon.searchResultState == "complete"
    local playerCount, nearbyCount
    if currentView == "players" then
        parts.nearbyPlayers, parts.otherPlayers, playerCount, nearbyCount =
            addon.GroupPlayers(addon.players or {}, roleFilters, excludedClasses, addon.db.nearbyOnly, missing)
    else
        parts.nearbyPlayers, parts.otherPlayers = nil, nil
    end
    if addon.players and (completeResults or #addon.players > 0) then
        if currentView ~= "players" then
            playerCount, nearbyCount = addon.CountPlayers(addon.players, roleFilters, excludedClasses, missing)
        end
        if addon.db.nearbyOnly then playerCount = nearbyCount end
        if completeResults or playerCount > 0 then playerSuffix = " (" .. playerCount .. ")" end
    else
        nearbyCount = nil
    end
    parts.nearbyFilter:SetText(nearbyCount and L("%d nearby", nearbyCount) or L("Nearby only"))
    parts.nearbyFilter.tick:SetShown(addon.db.nearbyOnly)
    paintButton(parts.nearbyFilter, addon.db.nearbyOnly)
    if addon.groups and (completeResults or #parts.visibleGroups > 0) then
        groupSuffix = " (" .. #parts.visibleGroups .. ")"
    end
    parts.tabs.players.countSuffix = playerSuffix
    parts.tabs.groups.countSuffix = groupSuffix
    parts.tabs.players:SetText(L("Players") .. playerSuffix)
    parts.tabs.groups:SetText(L("Groups") .. groupSuffix)

    local menuEntries = parts.activityMenuEntries
    if menuEntries and parts.activity:IsMenuOpen()
        and (parts.activityMenuComplete ~= complete or not SameActivityMenuEntries(menuEntries, available)) then
        parts.activity:CloseMenu()
    end
    parts.automaticDungeon:SetChecked(automatic)
    local label = activities[1] and activities[1].name or L("Choose dungeons")
    if #activities > 1 then label = label .. " +" .. (#activities - 1) end
    parts.activity:OverrideText(label)
    if currentView == "settings" then listingForm.RefreshEditor(activities, complete) end
    local showListing = currentView ~= "settings" and (#activities > 0 or active == true or waiting ~= nil)
    parts.listingControls:SetShown(showListing)
    parts.myRoles:SetShown(currentView == "groups" or (showListing and grouped == false))
    parts.myRolesLabel:SetText(L(listedSolo and "Listed" or "My roles"))
    for _, role in ipairs(addon.roles) do
        local check = parts.roleChoices[role.key]
        check:SetChecked(roles ~= nil and roles[role.key] == true)
        check:SetEnabled(canEditRoles)
    end
    if showListing then
        local buttonLabel = grouped and "List Party" or "List Me"
        local canManage = addon.CanManageListing(grouped)
        parts.createListing.grouped, parts.createListing.active = grouped, active
        parts.updateListingTooltip(grouped, canManage)
        local friendly = addon.db.listingNewPlayerFriendly
        if active == true then
            local entry = read(C_LFGList.GetActiveEntryInfo(), "table")
            friendly = entry and read(entry.newPlayerFriendly, "boolean") == true
        end
        parts.newPlayerFriendly:SetChecked(friendly == true)
        parts.newPlayerFriendly:SetEnabled(canManage and active == false and not waiting)
        if waiting then
            buttonLabel = waiting.kind == "remove" and "Unlisting…" or "Listing…"
        elseif active == true then
            buttonLabel = canManage and "Unlist" or "Listed"
        end
        local label = L(buttonLabel)
        parts.createListing:SetText(label)
        parts.createListing.waitingText = waiting and label
        parts.createListing:SetEnabled(canManage and active ~= nil and not waiting)
        parts.updateListingStatus(active)
    end
    parts.layoutToolbar(searchLanguageLabel, label)
    for key, check in pairs(parts.roleChecks) do check:SetChecked(roleFilters[key] == true) end
    for key, check in pairs(parts.groupRoleChecks) do check:SetChecked(groupRoleFilters[key] == true) end
    parts.header:EnableMouseWheel(currentView == "players")
    if currentView ~= "players" then parts.pageLabel:Hide() end
    if parts.results:IsShown() then RenderResults() end
end

local function IsResultsViewVisible()
    return window and window:IsVisible() and (currentView == "players" or currentView == "groups")
end

function addon.NotifyNewMatch()
    if not IsResultsViewVisible() or parts.matchFilterPaused or not PlaySound or not SOUNDKIT then return end
    local sound = SOUNDKIT.MAP_PING or SOUNDKIT.TELL_MESSAGE or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON
    if not sound then return end
    local function hasNew(entries)
        for _, entry in ipairs(entries) do
            if addon.IsNewListing(entry) and not parts.uncertainGroups[entry] and not addon.ContactHistory(entry) then
                if entry.count == 1 then
                    if addon.PlayerMatchesFilters(entry, roleFilters, addon.db.excludedClasses, parts.missing, true) then return true end
                elseif not entry.unknownRoles or addon.HasAnyRole(entry.openRoles) then
                    -- Partial group totals can still confirm a specific open role.
                    return true
                end
            end
        end
    end
    if currentView == "groups" then
        if hasNew(parts.visibleGroups) then pcall(PlaySound, sound) end
    else
        for _, buckets in ipairs({parts.nearbyPlayers, parts.otherPlayers}) do
            for _, entries in pairs(buckets) do
                if hasNew(entries) then pcall(PlaySound, sound); return end
            end
        end
    end
end

local function ContinueOpeningSearch()
    if IsResultsViewVisible() then return true end
    addon.openedBefore = nil
    return false
end

local function SearchOnFirstOpen()
    if addon.openedBefore or not IsResultsViewVisible() then return end
    if addon.Search(ContinueOpeningSearch, function() addon.openedBefore = nil end) then
        addon.openedBefore = true
    end
end

local function ChangeView(view)
    if not view or currentView == view then return false end
    if listingForm.IsOpen() then addon.EndNativeDraft() end
    if currentView == "players" then
        for _, column in pairs(parts.columns) do HideUnusedCards(column.cards, 0) end
    elseif currentView == "groups" then
        HideUnusedCards(parts.groupCards, 0)
    end
    currentView = view
    CancelDungeonReopen()
    parts.results:SetVerticalScroll(0)
    return true
end

local function SelectView(view, focusComment)
    if not ChangeView(view) then return end
    addon.Refresh()
    if view == "settings" then listingForm.Open(focusComment) end
    SearchOnFirstOpen()
end

local function OpenGroupFinder()
    if InCombatLockdown() then
        print(title .. ": " .. L("Open Group Finder after combat."))
        return
    end
    addon.EndNativeDraft()
    openingNativeFromAddon = true
    local ok = pcall(function()
        if not LFGParentFrame then GroupFinderVanillaStyle_LoadUI() end
        if LFGParentFrame and not LFGParentFrame:IsShown() then LFGVanilla_ToggleFrame(1) end
    end)
    openingNativeFromAddon = nil
    if ok and LFGParentFrame and LFGParentFrame:IsVisible() then return true end
    listingForm.ShowError("WoW could not refresh the listing form.")
end

local function BuildSettings(parent)
    local pane = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    pane:SetPoint("TOPLEFT", 12, -48)
    pane:SetPoint("BOTTOMRIGHT", -12, 14)
    surface(pane, 0.10, 0.085, 0.068)
    local heading = text(pane, "Settings", "GameFontNormalLarge")
    heading:SetPoint("TOPLEFT", 16, -15)
    GroupFinderRule(pane, 44)
    local language, languageTitle = SearchDropdown(pane, "Game language", 195, false, "Interface language")
    language:SetPoint("TOPLEFT", 14, -69)
    language:SetPoint("TOPRIGHT", pane, "TOP", -6, -69)
    local font, fontTitle = SearchDropdown(pane, "Automatic", 195, false, "Font")
    font:SetPoint("TOPLEFT", pane, "TOP", 6, -69)
    font:SetPoint("TOPRIGHT", -14, -69)
    local sample = text(pane, "", "GameFontHighlightSmall")
    local hintKey = "When off, only your manually picked dungeons stay selected."
    local selectionHint = text(pane, hintKey, "GameFontDisableSmall")
    selectionHint:SetPoint("TOPLEFT", 44, -144)
    selectionHint:SetPoint("RIGHT", pane, "RIGHT", -14, 0)
    selectionHint:SetWordWrap(false)
    selectionHint:SetMaxLines(1)
    local templates, columnCaptions = {}, {}
    local hovered, queued, commitPending
    local function layoutSettingsLabels()
        addon.FitCaption(languageTitle, language:GetWidth() - 2)
        addon.FitCaption(fontTitle, font:GetWidth() - 2)
        listingForm.PaintLabels()
        local paneWidth = read(pane:GetWidth(), "number")
        if paneWidth and paneWidth > 60 then addon.FitCaption(selectionHint, paneWidth - 60) end
        for _, caption in ipairs(columnCaptions) do
            addon.FitCaption(caption, caption:GetWidth() - 2)
        end
        local width = 72
        for _, edit in pairs(templates) do
            local label = edit.resetButton:GetFontString()
            if label then
                addon.FitCaption(label, 104)
                width = math.max(width, math.ceil(MeasuredTextWidth(label, 0)) + 16)
            end
        end
        width = math.min(width, 120)
        for _, edit in pairs(templates) do
            edit.resetButton:SetWidth(width)
            edit:SetWidth(368 - width)
        end
    end
    local function paintTemplateFont(edit, key)
        -- Language hovers translate labels, but the outgoing message stays in its saved language.
        local value = addon.db[key]
        if value == nil and hovered and hovered.language then value = addon.ListingMessage(key) end
        addon.PaintContentFont(edit, value, true)
    end
    local function setTemplateText(edit, key)
        paintTemplateFont(edit, key)
        edit:SetText(addon.ListingMessage(key))
    end
    sample:SetPoint("TOPLEFT", language, "BOTTOMLEFT", 0, -4)
    sample:SetPoint("TOPRIGHT", font, "BOTTOMRIGHT", 0, -4)
    sample:SetWordWrap(false)

    local function paintSample()
        sample:SetText(L("Font preview") .. " - 123")
    end
    local function paintLabels()
        for control, key in pairs(labels) do
            if control ~= parts.createListing and control ~= parts.nearbyFilter and control ~= parts.myRolesLabel then
                control:SetText(L(key) .. (control.countSuffix or ""))
            end
        end
        layoutSettingsLabels()
    end
    local languageLabel, fontLabel
    local function paintChoiceFonts()
        -- Both dropdowns keep their committed text throughout a language preview.
        local previewing = hovered and hovered.language
        addon.FitCaption(language.Text, language:GetWidth() - 32, previewing and languageLabel)
        addon.FitCaption(font.Text, font:GetWidth() - 32, previewing and fontLabel)
    end
    parts.fitSettings = function()
        layoutSettingsLabels()
        paintChoiceFonts()
    end
    local function paintAppearanceChoices()
        local selectedLanguage
        local chosen = addon.db.interfaceLanguage
        for _, locale in ipairs(addon.searchLocales) do
            if locale[1] == chosen then selectedLanguage = addon.LanguageLabel(locale, language.Text); break end
        end
        languageLabel = selectedLanguage or addon.LanguageLabel(nil, language.Text)
        language:OverrideText(languageLabel)
        local selectedFont = addon.SelectedFont()
        fontLabel = selectedFont and selectedFont.name or L("Automatic")
        font:OverrideText(fontLabel)
        paintChoiceFonts()
    end
    local function refreshAppearance()
        hovered = nil
        -- Options and gallery callbacks belong to one language and catalog.
        if font:IsMenuOpen() then font:CloseMenu() end
        if language:IsMenuOpen() then language:CloseMenu() end
        if parts.languageFilter:IsMenuOpen() then parts.languageFilter:CloseMenu() end
        addon.RefreshAppearance()
        paintLabels()
        for key, edit in pairs(templates) do
            if addon.db[key] == nil then setTemplateText(edit, key) else paintTemplateFont(edit, key) end
        end
        paintAppearanceChoices()
        paintSample()
        addon.Refresh()
    end
    parts.refreshAppearance = refreshAppearance

    -- Let the native menu finish hover/selection processing before changing live widgets.
    local function queueAppearance()
        if queued then return end
        queued = true
        C_Timer.After(0, function()
            queued = nil
            if commitPending then
                commitPending = nil
                refreshAppearance()
                return
            end
            if hovered and (not pane:IsVisible() or not hovered.owner:IsMenuOpen()) then hovered = nil end
            addon.SetAppearancePreview(hovered and hovered.language, hovered and hovered.font)
            if hovered then paintChoiceFonts() else paintAppearanceChoices() end
            for key, edit in pairs(templates) do paintTemplateFont(edit, key) end
            paintLabels()
            paintSample()
            -- A tab switch may have rendered dynamic labels in the preview language.
            if IsResultsViewVisible() then addon.Refresh() end
        end)
    end
    local function clearPreview(owner, option)
        if not hovered or owner and hovered.owner ~= owner or option and hovered.option ~= option then return end
        hovered = nil
        addon.EndAppearancePreview()
        queueAppearance()
    end
    local function previewOption(owner, option, locale, face)
        option:SetOnEnter(function()
            if not owner:IsMenuOpen() then return end
            hovered = { owner = owner, option = option, language = locale, font = face }
            queueAppearance()
        end)
        option:SetOnLeave(function() clearPreview(owner, option) end)
    end
    language:SetupMenu(function(_, menu)
        local function selected(code) return (addon.db.interfaceLanguage or "auto") == code end
        local function selectLanguage(code)
            addon.db.interfaceLanguage = code ~= "auto" and code or nil
            commitPending = true
            queueAppearance()
        end
        local plain = not SharedMenuFont()
        local automatic = menu:CreateRadio(addon.LanguageLabel(nil, language.Text, plain), selected, selectLanguage, "auto")
        StyleSearchOption(automatic, selected, nil, nil, true)
        previewOption(language, automatic, "auto")
        menu:CreateDivider()
        for _, locale in ipairs(addon.searchLocales) do
            local option = menu:CreateRadio(addon.LanguageLabel(locale, language.Text, plain), selected, selectLanguage, locale[1])
            StyleSearchOption(option, selected, nil, nil, true)
            previewOption(language, option, locale[1])
        end
    end)
    font:SetupMenu(function(_, menu)
        local choices = addon.FontChoices()
        local function selected(choice)
            local current = addon.SelectedFont()
            return (current and current.id) == (choice and choice.id)
        end
        local function selectFont(choice)
            addon.db.interfaceFont = choice and choice.id
            commitPending = true
            queueAppearance()
        end
        local function addOption(label, choice)
            local option = menu:CreateRadio(label, selected, selectFont, choice)
            StyleSearchOption(option, selected)
            previewOption(font, option, nil, choice or false)
        end
        addOption(L("Automatic"))
        local baseline = addon.BaselineFont()
        local provider = read(rawget(_G, "AntraktFonts"), "table")
        local open = provider and read(rawget(provider, "OpenPicker"), "function")
        if open and (#choices > 0 or baseline) then
            LocalMenuText(menu:CreateButton("Antrakt Fonts...", function()
                if commitPending or not pane:IsVisible() or InCombatLockdown() then return end
                local locale, db = addon.InterfaceLanguage(), addon.db
                local allowed, items = {}, {}
                for _, face in ipairs(choices) do
                    items[#items + 1], allowed[face.id] = face.id, face
                end
                if baseline then items[#items + 1], allowed[baseline.id] = baseline.id, baseline end
                local active
                local ok, opened = pcall(open, {
                    owner = pane, locale = locale, selected = db.interfaceFont, choices = items,
                    onSelect = function(path, id)
                        if not active or not pane:IsVisible() or InCombatLockdown() or db ~= addon.db
                            or locale ~= addon.InterfaceLanguage() or choices ~= addon.FontChoices()
                            or rawget(_G, "AntraktFonts") ~= provider or rawget(provider, "OpenPicker") ~= open then
                            return false
                        end
                        local choice = allowed[read(id, "string")]
                        if not choice or read(path, "string") ~= choice.path then return false end
                        active = false
                        selectFont(choice)
                        return true
                    end,
                })
                active = ok and isReadable(opened) and opened == true
            end))
        end
        if baseline then addOption(baseline.name, baseline) end
        if #choices == 0 and not baseline then
            LocalMenuText(menu:CreateTitle(L("Install or enable Antrakt Fonts for more choices.")))
        else
            menu:SetScrollMode(200)
            for _, choice in ipairs(choices) do addOption(choice.name, choice) end
        end
    end)
    language:RegisterCallback("OnMenuClose", function() clearPreview(language) end)
    font:RegisterCallback("OnMenuClose", function() clearPreview(font) end)
    pane:HookScript("OnShow", function()
        addon.RetryPendingFonts()
        layoutSettingsLabels()
        paintAppearanceChoices()
    end)
    pane:HookScript("OnHide", function() clearPreview() end)
    paintAppearanceChoices()
    paintSample()

    local function checkbox(y, label, detail, click, column)
        local check = CreateFrame("CheckButton", nil, pane, "UICheckButtonTemplate")
        check:SetSize(25, 25)
        check:SetPoint("TOPLEFT", column == 2 and 219 or 14, -y)
        local caption = text(check, label, "GameFontHighlight")
        caption:SetPoint("LEFT", check, "RIGHT", 4, 0)
        if column then
            caption:SetWidth(169)
            columnCaptions[column] = caption
        else caption:SetPoint("RIGHT", pane, "RIGHT", -14, 0) end
        caption:SetMaxLines(2)
        local target = CreateFrame("Button", nil, check)
        target:SetHeight(25)
        target:SetPoint("LEFT", check, "RIGHT")
        target:SetPoint("RIGHT", caption, "RIGHT")
        local function toggle(self)
            if self == target then check:SetChecked(not check:GetChecked()) end
            click(check:GetChecked() == true)
        end
        check:SetScript("OnClick", toggle)
        target:SetScript("OnClick", toggle)
        hover(check, label, detail)
        hover(target, label, detail)
        return check
    end
    parts.automaticDungeon = checkbox(115, "Automatically select the first recommended dungeon", function()
        return L("Uses the first dungeon recommended for your level.") .. "\n" .. L(hintKey)
    end, addon.SetAutomaticDungeonSelection)
    local whisper = checkbox(161, "Whisper on invite", "Whisper on direct invites. Suggestions to the leader stay silent.",
        function(enabled) addon.db.inviteWhisper = enabled end, 1)
    whisper:SetChecked(addon.db.inviteWhisper)
    local sound = checkbox(161, "New match sound", "Play once for new matches on this tab after a refresh.",
        function(enabled) addon.db.matchSound = enabled end, 2)
    sound:SetChecked(addon.db.matchSound)
    local function template(y, key, label, tokens)
        local caption = text(pane, label)
        caption:SetPoint("TOPLEFT", 12, -y)
        local edit = CreateFrame("EditBox", nil, pane, "InputBoxTemplate")
        edit:SetSize(296, 28)
        edit:SetPoint("TOPLEFT", caption, "BOTTOMLEFT", 5, -7)
        edit:SetAutoFocus(false)
        edit:SetMaxLetters(255)
        templates[key] = edit
        addon.TrackFont(edit)
        setTemplateText(edit, key)
        edit:SetScript("OnTextChanged", function(self, fromUser)
            if read(fromUser, "boolean") then
                local value = self:GetText()
                if not isReadable(value) or type(value) ~= "string" then return end
                addon.db[key] = value
                addon.PaintContentFont(self, value, true)
            end
        end)
        edit:SetScript("OnEnterPressed", edit.ClearFocus)
        edit:SetScript("OnEscapePressed", edit.ClearFocus)
        local reset = button(pane, "Reset", 72, function()
            addon.db[key] = nil
            setTemplateText(edit, key)
        end)
        edit.resetButton = reset
        reset:SetPoint("LEFT", edit, "RIGHT", 9, 0)
        local hint = text(pane, tokens, "GameFontDisableSmall")
        hint:SetPoint("TOPLEFT", edit, "BOTTOMLEFT", 0, -6)
    end
    template(195, "inviteText", "Invite message", "%dungeon%   %party%   %needed%")
    template(270, "askText", "Ask to join message", "%level%   %talents%   %class%")
    listingForm.BuildControls(pane)
    layoutSettingsLabels()
    return pane
end

local function BuildListingControls(parent)
    local controls = CreateFrame("Frame", nil, parent)
    controls:SetAllPoints()
    local options = CreateFrame("DropdownButton", nil, controls, "LFGOptionsButton")
    options:RegisterCallback("OnMenuOpen", CancelDungeonReopen)
    options:SetPoint("TOPRIGHT", -12, -48)
    options:SetSize(28, toolbarButtonHeight)
    options.Icon:SetSize(16, 16)
    options.Icon:SetPoint("CENTER")
    local pressed
    local submit = button(controls, "List Me", toolbarButtonWidth, function()
        local intent = pressed
        pressed = nil
        local grouped, active, waiting = addon.ListingState()
        if waiting then return end
        local ok, reason
        if intent and (intent.waiting or intent.active ~= active or intent.grouped ~= grouped
            or intent.party ~= addon.partyRevision or intent.listing ~= addon.listingRevision) then
            reason = "Listing selections changed."
        elseif active == true then
            ok, reason = addon.RemoveListing()
        else
            ok, reason = addon.CreateListing(intent)
        end
        if not ok then
            addon.Refresh()
            listingForm.ShowError(reason)
        end
    end, toolbarButtonHeight)
    submit:SetScript("OnMouseDown", function(self, key)
        if key ~= "LeftButton" then return end
        -- Use the action currently painted even if the native event has not arrived yet.
        pressed = { grouped = self.grouped, active = self.active, waiting = not self:IsEnabled(),
            party = addon.partyRevision, listing = addon.listingRevision }
        if self.active == false then
            pressed.selection = addon.ActivitySetKey(parts.selectedActivities, self.grouped)
            pressed.options = addon.ListingData(parts.selectedActivities)
            pressed.roles = parts.listingRoles
        end
    end)
    submit:SetPoint("RIGHT", options, "LEFT", -6, 0)
    local caption = submit:GetFontString()
    if caption then
        caption:ClearAllPoints()
        caption:SetPoint("LEFT", 15, 0)
        caption:SetPoint("RIGHT", -4, 0)
        caption:SetWordWrap(false)
    end
    paintButton(submit, true)
    parts.createListing = submit
    submit:SetMotionScriptsWhileDisabled(true)
    local hovering
    parts.updateListingTooltip = function(grouped, canManage, entering)
        if not hovering then return end
        if grouped ~= true or canManage then HideOwnedTooltip(submit); return end
        if not entering and Tooltip():GetOwner() then return end
        Tooltip():SetOwner(submit, "ANCHOR_TOP")
        Tooltip():SetText(L("Only the party leader can list or unlist the party."))
        ShowTooltip()
    end
    submit:SetScript("OnEnter", function()
        hovering = true
        local grouped = addon.ListingState()
        parts.updateListingTooltip(grouped, addon.CanManageListing(grouped), true)
    end)
    local function leaveListing(self)
        hovering = nil
        HideOwnedTooltip(self)
    end
    submit:SetScript("OnLeave", leaveListing)
    local light = submit:CreateTexture(nil, "OVERLAY")
    light:SetSize(6, 6)
    light:SetPoint("LEFT", 6, 0)
    light:SetTexture(white)
    local mask = submit:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(light)
    light:AddMaskTexture(mask)
    local pulse = light:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(0.55)
    fade:SetToAlpha(1)
    fade:SetDuration(1.2)
    fade:SetSmoothing("IN_OUT")
    submit:HookScript("OnHide", function(self)
        pulse:Stop()
        leaveListing(self)
    end)
    parts.updateListingStatus = function(active)
        light:SetShown(active ~= nil)
        if active == true then
            light:SetVertexColor(0.32, 0.93, 0.41)
            if not pulse:IsPlaying() then pulse:Play() end
        else
            pulse:Stop()
            light:SetVertexColor(1, 0.32, 0.30)
        end
    end

    options:HookScript("OnEnter", function(self)
        local saved = read(addon.db.listingComment, "string")
        Tooltip():SetOwner(self, "ANCHOR_TOP")
        Tooltip():SetText(L("Listing options"))
        if saved then Tooltip():AddLine(saved:gsub("|", "||"), 1, 1, 1, true) end
        ShowTooltip()
    end)
    options:HookScript("OnLeave", HideOwnedTooltip)
    options:HookScript("OnHide", HideOwnedTooltip)
    options:SetupMenu(function(_, menu)
        local styles = LocalMenuText(menu:CreateButton(L("Playstyle")))
        for _, value in ipairs(playstyles) do
            local key, fallback = value[1], value[2]
            local label = L(fallback)
            LocalMenuText(styles:CreateRadio(label, function(choice) return addon.db.listingPlaystyle == choice end,
                function(choice) addon.db.listingPlaystyle = choice end, key))
        end
        local voice = LocalMenuText(menu:CreateButton(L("Voice chat")))
        local current, discord = addon.ListingVoice()
        for _, value in ipairs({ {"None", "None"}, {"Discord", "Discord"},
            {"Legacy", "In-game"}, {"Custom", "Custom"} }) do
            if value[1] ~= "Discord" or discord then
                LocalMenuText(voice:CreateRadio(L(value[2]), function(choice) return current == choice end,
                    function(choice) current, addon.db.listingVoice = choice, choice end, value[1]))
            end
        end
        menu:CreateDivider()
        LocalMenuText(menu:CreateButton(L("Comment…"), function()
            SelectView("settings", true)
        end))
    end)

    local myRoles = CreateFrame("Frame", nil, parent)
    myRoles:SetSize(148, 27)
    local friendly = iconCheck(controls, { icon = friendlyFlagAtlas }, "New Player Friendly", function(self)
        addon.db.listingNewPlayerFriendly = self:GetChecked() == true
    end, "Welcome players who are new to the dungeon.")
    friendly:SetPoint("TOPRIGHT", -friendlyInset, -77)
    parts.newPlayerFriendly = friendly
    myRoles:SetPoint("RIGHT", friendly, "LEFT", -roleGap, 0)
    parts.myRolesLabel = text(myRoles, "My roles", "GameFontHighlightSmall")
    parts.myRolesLabel:SetPoint("LEFT")
    parts.myRolesLabel:SetWidth(62)
    parts.myRolesLabel:SetWordWrap(false)
    for index, role in ipairs(addon.roles) do
        local check = iconCheck(myRoles, role, role.label, function(self)
            if parts.editableRoles then addon.SetListingRole(role.key, self:GetChecked() == true, parts.editableRoles) end
        end, "Used by Fits me and when listing solo. While listed solo, the checked icons show your current listing roles.")
        check:SetPoint("LEFT", 64 + (index - 1) * 28, 0)
        parts.roleChoices[role.key] = check
    end
    parts.myRoles = myRoles
    return controls
end

local function ResetResultsPosition()
    classPage = 1
    parts.results:SetVerticalScroll(0)
end

local function BuildContents()
    parts.tabs, parts.roleChecks, parts.roleChoices, parts.groupCards, parts.columns = {}, {}, {}, {}, {}
    local header = CreateFrame("Frame", nil, window)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(playersTop)
    parts.header = header
    local views = {{"players", "Players"}, {"groups", "Groups"}, {"settings", "Settings"}}
    for _, view in ipairs(views) do
        parts.tabs[view[1]] = button(header, view[2], 1, function() SelectView(view[1]) end)
    end
    local function LayoutTabs()
        local inset, gap = 12, 8
        local width = read(window:GetWidth(), "number")
        if not width or width <= 0 then width = 454 end
        local tabWidth = math.max(1, (width - 2 * inset - gap * (#views - 1)) / #views)
        for index, view in ipairs(views) do
            local tab = parts.tabs[view[1]]
            tab:SetWidth(tabWidth)
            tab:SetPoint("TOPLEFT", inset + (index - 1) * (tabWidth + gap), -12)
        end
    end
    LayoutTabs()
    local toolbar = CreateFrame("Frame", nil, header)
    toolbar:SetAllPoints()
    parts.toolbar = toolbar
    local dungeonWidth = 216
    local activity = SearchDropdown(toolbar, "Choose dungeons", dungeonWidth)
    activity:SetPoint("LEFT", toolbar, "TOPLEFT", 12, -48 - toolbarButtonHeight / 2)
    activity:SetupMenu(function(dropdown, menu)
        parts.dungeonRows = {}
        UpdateDungeonTotals()
        menu:SetMinimumWidth(316)
        local function showAllLevels() return addon.db.showAllLevels end
        local allLevels = menu:CreateCheckbox(L("Show all levels"), showAllLevels, function()
            local before = addon.SelectedActivities()
            -- The response closes this menu before it is rebuilt with the new scope.
            parts.activityMenuEntries = nil
            addon.db.showAllLevels = not addon.db.showAllLevels
            local after = addon.SelectedActivities()
            if addon.ActivitySetKey(before) ~= addon.ActivitySetKey(after) then
                ResetResultsPosition()
                addon.SelectionChanged()
            else
                addon.Refresh()
            end
            -- Replacing an open scrollable menu can leave its old row positions in use.
            -- Let the menu finish closing before the dropdown builds the new list.
            local revision = viewRevision
            C_Timer.After(0, function()
                if revision == viewRevision and dropdown:IsVisible() and not Menu.GetManager():GetOpenMenu() then
                    dropdown:OpenMenu()
                end
            end)
        end)
        StyleSearchOption(allLevels, showAllLevels, nil, nil, nil, 156)
        StyleDungeonRow(allLevels, 0)
        allLevels:SetSelectionIgnored()
        allLevels:SetResponse(MenuResponse.Close)
        menu:CreateDivider()
        local entries, complete = addon.Activities()
        parts.activityMenuEntries, parts.activityMenuComplete = entries, complete
        if #entries == 0 then
            LocalMenuText(menu:CreateTitle(L(complete and "No dungeons for this level" or "Wait for the dungeon list to load.")))
            return
        end
        menu:SetScrollMode(190)
        local selectedActivities, automatic = addon.SelectedActivities(entries, complete)
        local function selected(id)
            if addon.db.manualDungeonSelection or not automatic then return addon.db.activities[id] == true end
            return selectedActivities[1] ~= nil and id == selectedActivities[1].id
        end
        local ordered, others = {}, {}
        for _, entry in ipairs(entries) do
            local bucket = addon.db.favorites[entry.id] and ordered or others
            bucket[#bucket + 1] = entry
        end
        for _, entry in ipairs(others) do ordered[#ordered + 1] = entry end
        for _, entry in ipairs(ordered) do
            local range
            if entry.min > 0 and entry.max then
                if entry.max == 0 then range = entry.min .. "+"
                elseif entry.max == entry.min then range = tostring(entry.min)
                elseif entry.max > entry.min then range = entry.min .. "–" .. entry.max end
            end
            local label = range and (entry.name .. "  (" .. range .. ")") or entry.name
            local option = menu:CreateCheckbox(label, selected,
                function(id)
                    ResetResultsPosition()
                    addon.ToggleActivity(id)
                end, entry.id)
            StyleSearchOption(option, selected, entry.name, range, nil, 87)
            StyleDungeonRow(option, entry.id)
        end
    end)
    parts.activity = activity
    local search = button(toolbar, "Search", toolbarButtonWidth, function()
        ResetResultsPosition()
        local accepted, requiresAnotherClick = addon.SearchFromClick()
        if accepted or requiresAnotherClick then addon.openedBefore = true end
    end, toolbarButtonHeight)
    paintButton(search, true)
    -- Reserve the longer label even when solo or already listed. Switching
    -- party state should not move Search out from under the pointer.
    local partyCaption = text(toolbar, "List Party", "GameFontHighlightSmall")
    partyCaption:Hide()

    local roleFilter = CreateFrame("Frame", nil, header)
    roleFilter:SetSize(150, 27)
    roleFilter:SetPoint("LEFT", header, "TOPLEFT", roleInset, -90)
    local filterLabel = text(roleFilter, "Find roles", "GameFontHighlightSmall")
    filterLabel:SetPoint("LEFT")
    for _, role in ipairs(addon.roles) do
        local check = iconCheck(roleFilter, role, function() return L("Show %s", L(role.label)) end, function(self)
            roleFilters[role.key] = self:GetChecked() == true or nil
            ResetResultsPosition()
            addon.Refresh()
        end)
        parts.roleChecks[role.key] = check
    end
    local nearby = button(roleFilter, "Nearby only", 96, function()
        addon.db.nearbyOnly = not addon.db.nearbyOnly
        ResetResultsPosition()
        addon.Refresh()
    end, 22)
    local caption = nearby:GetFontString()
    if caption then
        caption:ClearAllPoints()
        caption:SetPoint("LEFT", 20, 0)
        caption:SetPoint("RIGHT", -5, 0)
        caption:SetWordWrap(false)
    end
    nearby.tick = nearby:CreateTexture(nil, "ARTWORK")
    nearby.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    nearby.tick:SetSize(14, 14)
    nearby.tick:SetPoint("LEFT", 4, 0)
    hover(nearby, "Nearby only", "Only show players in or near a selected dungeon.")
    parts.nearbyFilter = nearby
    parts.roleFilter = roleFilter

    -- In a party the solo listing role picker is unused on Players.
    local needs = button(roleFilter, "Missing", 66, function()
        addon.db.missingRoles = not addon.db.missingRoles
        ResetResultsPosition()
        addon.Refresh()
    end, 22)
    needs:SetPoint("RIGHT", header, "TOPRIGHT", -friendlyInset - 29 - 80, -90)
    needs:SetMotionScriptsWhileDisabled(true)
    needs:SetHitRectInsets(0, -80, 0, 0)
    needs.tick = needs:CreateTexture(nil, "ARTWORK")
    needs.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    needs.tick:SetSize(13, 13)
    needs.tick:SetPoint("LEFT", 1, 0)
    local needsCaption = needs:GetFontString()
    if needsCaption then
        needsCaption:ClearAllPoints()
        needsCaption:SetPoint("LEFT", 14, 0)
        needsCaption:SetPoint("RIGHT", -2, 0)
        needsCaption:SetWordWrap(false)
    end
    needs.summary = text(needs, "", "GameFontHighlightSmall")
    needs.summary:SetPoint("LEFT", needs, "RIGHT", 12, 0)
    needs.slots = {}
    for i = 1, 5 do
        local icon = needs:CreateTexture(nil, "ARTWORK")
        icon:SetSize(16, 16)
        icon:SetPoint("LEFT", needs, "RIGHT", 2 + (i - 1) * 16, 0)
        needs.slots[i] = icon
    end
    hover(needs, "Missing roles", "Only show players for gray slots. Paused when party roles are unknown.")
    parts.partyNeeds = needs

    local groupFilter = CreateFrame("Frame", nil, header)
    groupFilter:SetSize(253, 27)
    groupFilter:SetPoint("LEFT", header, "TOPLEFT", roleInset, -90)
    local groupLabel = text(groupFilter, "Has roles", "GameFontHighlightSmall")
    groupLabel:SetPoint("LEFT")
    local function refreshGroupFilters()
        parts.results:SetVerticalScroll(0)
        addon.Refresh()
    end
    parts.groupRoleChecks = {}
    for _, role in ipairs(addon.roles) do
        local check = iconCheck(groupFilter, role, function() return L("Has %s", L(role.label)) end, function(self)
            groupRoleFilters[role.key] = self:GetChecked() == true or nil
            refreshGroupFilters()
        end, "Shows groups with at least one of the checked roles already filled.")
        parts.groupRoleChecks[role.key] = check
    end
    local room = button(groupFilter, "Fits me", 91, function()
        addon.db.fitsMe = not addon.db.fitsMe
        refreshGroupFilters()
    end, 22)
    room:SetMotionScriptsWhileDisabled(true)
    local roomCaption = room:GetFontString()
    if roomCaption then
        roomCaption:ClearAllPoints()
        roomCaption:SetPoint("LEFT", 19, 0)
        roomCaption:SetPoint("RIGHT", -4, 0)
        roomCaption:SetWordWrap(false)
    end
    room.tick = room:CreateTexture(nil, "ARTWORK")
    room.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    room.tick:SetSize(14, 14)
    room.tick:SetPoint("LEFT", 4, 0)
    hover(room, "Fits me", function() return L(room.detail) end)
    parts.roomFilter = room
    local styleWidth = 120
    local styleFilter = SearchDropdown(header, "All styles", styleWidth)
    styleFilter:SetHeight(20)
    styleFilter:SetPoint("RIGHT", header, "TOPRIGHT", -12, -147)
    styleFilter:SetupMenu(function(_, menu)
        local function selected(choice) return filterStyle == choice end
        local function choose(choice)
            filterStyle = choice
            refreshGroupFilters()
        end
        StyleSearchOption(menu:CreateRadio(L("All styles"), selected, choose), selected)
        for _, style in ipairs(playstyles) do
            StyleSearchOption(menu:CreateRadio(L(style[2]), selected, choose, style), selected)
        end
    end)
    parts.styleFilter = styleFilter
    parts.groupFilter = groupFilter
    parts.layoutToolbar = function(languageText, dungeonText)
        local languages = parts.languageFilter
        if languages and languages.Text then
            -- Keep the class buttons in place. Give the icon's inset to long labels.
            addon.FitCaption(languages.Text, languages:GetWidth() - 32, languageText or languages.Text:GetText())
            local showIcon = MeasuredTextWidth(languages.Text, 0) + 50 <= languages:GetWidth()
            languages.chatIcon:SetShown(showIcon)
            languages.Text:SetPoint("LEFT", showIcon and 26 or 8, 0)
        end
        if styleFilter:IsShown() and styleFilter.Text then
            -- Leave room for the label insets and arrow, even in longer translations.
            addon.FitCaption(styleFilter.Text, 122)
            local width = math.ceil(MeasuredTextWidth(styleFilter.Text, 0)) + 30
            styleFilter:SetWidth(math.max(styleWidth, math.min(154, width)))
        end
        local buttonWidth = math.min(112, math.max(toolbarButtonWidth,
            math.ceil(MeasuredTextWidth(partyCaption, 0)) + 20))
        if search:GetWidth() ~= buttonWidth then
            search:SetWidth(buttonWidth)
            parts.createListing:SetWidth(buttonWidth)
            activity:SetWidth(dungeonWidth - 2 * (buttonWidth - toolbarButtonWidth))
        end
        if activity.Text then
            addon.FitCaption(activity.Text, activity:GetWidth() - 32, dungeonText or activity.Text:GetText())
        end
        addon.FitCaption(search:GetFontString(), buttonWidth - 8)
        if parts.listingControls:IsShown() then
            addon.FitCaption(parts.createListing:GetFontString(), buttonWidth - 20, parts.createListing.waitingText)
        end
        addon.FitCaption(caption, nearby:GetWidth() - 25)
        addon.FitCaption(needsCaption, needs:GetWidth() - 16)
        addon.FitCaption(roomCaption, room:GetWidth() - 23)
        addon.FitCaption(parts.myRolesLabel, parts.myRolesLabel:GetWidth())
        addon.FitCaption(parts.resetFilters:GetFontString(), parts.resetFilters:GetWidth() - 8)
        for _, tab in pairs(parts.tabs) do addon.FitCaption(tab:GetFontString(), tab:GetWidth() - 8) end
        local width = read(window:GetWidth(), "number")
        local available = (width and width > 0 and width or 454) - roleInset - friendlyInset
            - parts.myRoles:GetWidth() - parts.newPlayerFriendly:GetWidth() - 2 * roleGap
        local iconRowWidth = 90
        local function layout(label, checks, action, minimum, maximum)
            local limit = math.max(1, available - iconRowWidth - action:GetWidth())
            addon.FitCaption(label, math.min(limit, maximum) - 2)
            local labelWidth = math.min(limit, maximum, math.max(minimum, math.ceil(MeasuredTextWidth(label, 0)) + 2))
            label:SetWidth(labelWidth)
            label:SetWordWrap(false)
            for index, role in ipairs(addon.roles) do
                checks[role.key]:SetPoint("LEFT", labelWidth + 4 + (index - 1) * 28, 0)
            end
            action:SetPoint("LEFT", labelWidth + iconRowWidth, 0)
        end
        layout(filterLabel, parts.roleChecks, nearby, 54, 72)
        layout(groupLabel, parts.groupRoleChecks, room, 49, 62)
    end

    parts.classHeaders = CreateFrame("Frame", nil, header)
    parts.classHeaders:SetPoint("TOPLEFT", playersInset, -164)
    parts.classHeaders:SetSize(fallbackResultsWidth, 20)
    local pages = CreateFrame("Frame", nil, parts.classHeaders)
    pages:SetAllPoints()
    local function turnPage(direction)
        local nextPage = math.max(1, math.min(classPage + direction, classPageCount))
        if nextPage == classPage then return end
        classPage = nextPage
        parts.results:SetVerticalScroll(0)
        RenderResults()
    end
    header:SetScript("OnMouseWheel", function(_, delta)
        if currentView == "players" and delta ~= 0 then turnPage(delta > 0 and -1 or 1) end
    end)
    nearby:EnableMouseWheel(true)
    nearby:SetScript("OnMouseWheel", header:GetScript("OnMouseWheel"))
    parts.previousPage = button(pages, "‹", 18, function() turnPage(-1) end, 20)
    addon.PaintContentFont(parts.previousPage:GetFontString(), "‹")
    parts.previousPage:SetPoint("RIGHT", pages, "LEFT", -2, 0)
    parts.nextPage = button(pages, "›", 18, function() turnPage(1) end, 20)
    addon.PaintContentFont(parts.nextPage:GetFontString(), "›")
    parts.nextPage:SetPoint("LEFT", pages, "RIGHT", 2, 0)
    hover(parts.previousPage, "Previous classes")
    hover(parts.nextPage, "Next classes")
    parts.pageLabel = text(header, "", "GameFontHighlightSmall")
    parts.pageLabel:SetPoint("TOPRIGHT", -22, -141)
    parts.pages = pages

    parts.classChecks = {}
    for index, class in ipairs(addon.classOrder) do
        if addon.knownClasses[class] then
            local className = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]
            local icon = { icon = "groupfinder-icon-class-" .. class:lower() }
            local check = iconCheck(toolbar, icon, className or class, function(self)
                addon.db.excludedClasses[class] = not self:GetChecked() or nil
                ResetResultsPosition()
                addon.Refresh()
            end, "Click to show or hide this class in Players and Groups.")
            check:SetPoint("LEFT", toolbar, "TOPLEFT", 12 + (index - 1) * 29, -119)
            parts.classChecks[class] = check
        end
    end
    local languageFilter = SearchDropdown(toolbar, "Search languages", 162, true)
    languageFilter:SetPoint("RIGHT", toolbar, "TOPRIGHT", -12, -119)
    local function languageChanged()
        ResetResultsPosition()
        addon.SelectionChanged()
    end
    languageFilter:SetupMenu(function(_, menu)
        local function allLanguages()
            local selected = addon.db.searchLanguages
            if not next(selected) then return true end
            for _, locale in ipairs(addon.searchLocales) do
                if not selected[locale[1]] then return false end
            end
            return true
        end
        menu:SetMinimumWidth(194)
        menu:SetScrollMode(190)
        local all = menu:CreateCheckbox(L("All languages"), allLanguages, function()
            if not next(addon.db.searchLanguages) then return end
            local unchanged = allLanguages()
            addon.db.searchLanguages = {}
            if unchanged then addon.Refresh() else languageChanged() end
        end)
        StyleSearchOption(all, allLanguages)
        all:SetSelectionIgnored()
        menu:CreateDivider()
        local plain = not SharedMenuFont()
        local function selected(code) return addon.db.searchLanguages[code] == true end
        for _, locale in ipairs(addon.searchLocales) do
            local option = menu:CreateCheckbox(addon.LanguageLabel(locale, languageFilter.Text, plain), selected,
                function(code)
                    local selected = addon.db.searchLanguages
                    selected[code] = not selected[code] or nil
                    languageChanged()
                end, locale[1])
            StyleSearchOption(option, selected, nil, nil, true)
            option:SetSelectionIgnored()
        end
    end)
    parts.languageFilter = languageFilter
    parts.status = text(header, "", "GameFontHighlightSmall")
    parts.status:SetPoint("TOPLEFT", 12, -141)
    parts.status:SetPoint("TOPRIGHT", -65, -141)
    parts.status:SetTextColor(0.80, 0.74, 0.64)
    parts.status:SetMaxLines(1)
    parts.status:SetWordWrap(false)
    local statusHover = CreateFrame("Frame", nil, header)
    statusHover:SetAllPoints(parts.status)
    statusHover:EnableMouse(true)
    statusHover:EnableMouseWheel(true)
    statusHover:SetScript("OnMouseWheel", header:GetScript("OnMouseWheel"))
    statusHover.ShowTooltip = function(self)
        local message = read(parts.status:GetText(), "string")
        local tooltipAge = self.receivedAt and not self.inlineAge and UpdatedText(self.receivedAt)
        if not message or (not tooltipAge and not parts.status:IsTruncated()) then HideOwnedTooltip(self); return end
        if tooltipAge then message = message .. "\n" .. tooltipAge end
        Tooltip():SetOwner(self, "ANCHOR_TOP")
        Tooltip():SetText(message, nil, nil, nil, nil, true)
        ShowTooltip()
    end
    statusHover:SetScript("OnEnter", function(self)
        self.mouseInside = true
        self:ShowTooltip()
    end)
    local function leaveStatusTooltip(self)
        self.mouseInside = nil
        HideOwnedTooltip(self)
    end
    statusHover:SetScript("OnLeave", leaveStatusTooltip)
    statusHover:SetScript("OnHide", leaveStatusTooltip)
    parts.statusHover = statusHover
    parts.restore = button(header, "", 38, function()
        addon.RestoreHidden()
        ResetResultsPosition()
        addon.Refresh()
    end, 20)
    parts.restore:SetPoint("RIGHT", header, "TOPRIGHT", -65, -147)
    local undo = parts.restore:CreateTexture(nil, "ARTWORK")
    undo:SetTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up")
    undo:SetSize(18, 18)
    undo:SetPoint("LEFT", 0, 0)
    local restoreLabel = parts.restore:GetFontString()
    if restoreLabel then
        restoreLabel:ClearAllPoints()
        restoreLabel:SetPoint("LEFT", 15, 0)
        restoreLabel:SetPoint("RIGHT", -2, 0)
    end
    hover(parts.restore, "Show hidden listings")
    parts.restore:Hide()
    parts.resetFilters = button(header, "Reset filters", 88, function()
        if not parts.resetFilters:IsVisible() then return end
        if currentView == "players" then
            roleFilters = {}
            addon.db.nearbyOnly = false
            if parts.missing then addon.db.missingRoles = false end
        elseif currentView == "groups" then
            groupRoleFilters = {}
            filterStyle = nil
            if parts.roomFilter.tick:IsShown() then addon.db.fitsMe = false end
        end
        addon.db.excludedClasses = {}
        ResetResultsPosition()
        addon.Refresh()
    end, 20)
    parts.resetFilters:SetPoint("RIGHT", header, "TOPRIGHT", -65, -147)
    parts.resetFilters:Hide()
    local scroll = CreateFrame("ScrollFrame", nil, window, "UIPanelScrollFrameTemplate")
    scroll.scrollBarHideable = true
    ScrollFrame_OnScrollRangeChanged(scroll, 0, 0)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        if delta == 0 then return end
        local range = read(self:GetVerticalScrollRange(), "number")
        if currentView == "players" and range and range < 1 then
            turnPage(delta > 0 and -1 or 1)
        else
            ScrollFrameTemplate_OnMouseWheel(self, delta)
        end
    end)
    scroll:SetPoint("TOPLEFT", playersInset, -playersTop)
    scroll:SetPoint("BOTTOMRIGHT", -playersInset, resultsBottom)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(fallbackResultsWidth, 1)
    scroll:SetScrollChild(content)
    parts.results, parts.content = scroll, content
    parts.playerColumns = CreateFrame("Frame", nil, content)
    parts.playerColumns:SetAllPoints()
    for _, class in ipairs(addon.classOrder) do
        local column = CreateFrame("Frame", nil, parts.playerColumns)
        parts.columns[class] = column
        column.cards = {}
        local heading = CreateFrame("Frame", nil, parts.classHeaders, "BackdropTemplate")
        heading:SetHeight(20)
        surface(heading, 0.15, 0.12, 0.085)
        column.heading = heading
        if class ~= "UNKNOWN" then
            local icon = heading:CreateTexture(nil, "ARTWORK")
            icon:SetSize(15, 15)
            icon:SetPoint("CENTER", -8, 0)
            icon:SetAtlas("groupfinder-icon-class-" .. class:lower(), false)
        else
            local unknown = text(heading, "?", "GameFontHighlightSmall")
            unknown:SetPoint("CENTER", -8, 0)
        end
        column.count = text(heading, "", "GameFontDisableSmall")
        column.count:SetPoint("LEFT", heading, "CENTER", 4, 0)
    end
    parts.settings = BuildSettings(window)
    parts.listingControls = BuildListingControls(toolbar)
    search:SetPoint("RIGHT", parts.createListing, "LEFT", -8, 0)
    local function layoutWindow()
        LayoutTabs()
        parts.layoutToolbar()
        if parts.settings:IsVisible() then parts.fitSettings() end
        if scroll:IsVisible() then RenderResults() end
    end
    window:HookScript("OnSizeChanged", layoutWindow)
    window:RegisterEvent("UI_SCALE_CHANGED")
    window:RegisterEvent("DISPLAY_SIZE_CHANGED")
    local layoutPending
    window:SetScript("OnEvent", function()
        if layoutPending then return end
        layoutPending = true
        -- Wait for the new font metrics without resetting the active menu or editor.
        C_Timer.After(0, function()
            layoutPending = nil
            addon.InvalidateCaptionMetrics()
            if not window:IsVisible() then return end
            layoutWindow()
            for _, dropdown in ipairs(dropdowns) do
                local menu = dropdown:IsMenuOpen() and dropdown.menu
                if menu and menu.ReinitializeAll then menu:ReinitializeAll() end
            end
        end)
    end)
end

local showEmbedded

local function AddNativeLauncher()
    local parent = LFGParentFrame
    listingForm.Track(LFGListingFrame)
    if nativeLauncher or not parent or not parent.ListingTab or not parent.BrowsingTab or not parent.WhoListingTab then return end

    window = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    window:Hide()
    window:SetPoint("TOPLEFT", 2, -26)
    window:SetPoint("BOTTOMRIGHT", -2, 2)
    window:SetFrameStrata("DIALOG")
    window:EnableMouse(true)
    window:EnableMouseWheel(true)
    surface(window, 0.066, 0.052, 0.039)
    local art = window:CreateTexture(nil, "BACKGROUND", nil, 1)
    art:SetAtlas("groupfinder-background")
    art:SetPoint("TOPLEFT", 1, -1)
    art:SetPoint("BOTTOMRIGHT", -1, 1)
    art:SetAlpha(0.45)

    local nativeTabs = { parent.ListingTab, parent.BrowsingTab, parent.WhoListingTab }
    local selectionAlpha = {}
    window:SetScript("OnShow", function()
        if currentView ~= "settings" then addon.RetryPendingFonts() end
        for _, tab in ipairs(nativeTabs) do
            local texture = tab.SelectedTexture
            local alpha = texture and read(texture:GetAlpha(), "number")
            if alpha then
                selectionAlpha[texture] = alpha
                texture:SetAlpha(0)
            end
        end
        nativeLauncher:SetChecked(true)
    end)
    window:SetScript("OnHide", function()
        CancelDungeonReopen()
        HideTooltip()
        if listingForm.IsOpen() then addon.EndNativeDraft() end
        for texture, alpha in pairs(selectionAlpha) do texture:SetAlpha(alpha) end
        selectionAlpha = {}
        nativeLauncher:SetChecked(false)
    end)

    showEmbedded = function(view)
        if not addon.db then return end
        if not parts.toolbar then BuildContents() end
        ChangeView(view)
        window:Show()
        addon.Refresh()
        if currentView == "settings" then listingForm.Open() end
        SearchOnFirstOpen()
    end
    nativeLauncher = SideTab(parent, function()
        if window:IsShown() then window:Hide() else showEmbedded() end
    end)
    nativeLauncher:SetPoint("BOTTOMLEFT", parent.ListingTab, "TOPLEFT", 0, 2)

    local function ReturnToNative(_, mouseButton, upInside)
        if mouseButton == "LeftButton" and upInside and window:IsShown() then
            window:Hide()
        end
    end
    for _, tab in ipairs(nativeTabs) do tab:HookScript("OnMouseUp", ReturnToNative) end
    parent:HookScript("OnHide", function()
        if window:IsShown() then window:Hide() end
    end)
    hooksecurefunc("LFGVanilla_ShowFrame", function(tab)
        -- The queue icon opens the existing native view without a tab, and
        -- the Friends panel can pass the parent frame. Numeric tab 1 is the
        -- path used inside the Group Finder key's toggle below.
        if (tab == nil or tab == parent or tab == 2 or tab == 3) and window:IsShown() then window:Hide() end
    end)
    -- TOGGLEGROUPFINDER passes tab 1. Run after Blizzard’s toggle so the
    -- native window still opens and closes through its own panel manager.
    hooksecurefunc("LFGVanilla_ToggleFrame", function(tab)
        if openingNativeFromAddon or not parent:IsShown() or InCombatLockdown() then return end
        if tab == 1 then
            if window:IsShown() then
                -- Native listing updates can select its browser under the overlay.
                -- The outer toggle has returned to tab 1, so finish the user's close.
                openingNativeFromAddon = true
                local ok, reason = pcall(LFGVanilla_ToggleFrame, 1)
                openingNativeFromAddon = nil
                if not ok then error(reason, 0) end
            else
                showEmbedded("players")
            end
        end
    end)
end

listingForm = addon.CreateListingForm({
    getWindow = function() return window end,
    isSettingsVisible = function() return window:IsVisible() and currentView == "settings" end,
    hideWindow = function() window:Hide() end,
    tooltip = Tooltip,
    showTooltip = ShowTooltip,
    hideTooltip = HideTooltip,
    button = button,
    text = text,
    setContentText = SetContentText,
})

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_REGEN_DISABLED")
loader:RegisterEvent("PLAYER_REGEN_ENABLED")
loader:RegisterEvent("PLAYER_LOGOUT")
loader:SetScript("OnEvent", function(_, event, addonName)
    if event == "PLAYER_LOGIN" then
        addon.InitializeSettings()
        AddNativeLauncher()
    elseif event == "ADDON_LOADED" then
        if addonName == "Blizzard_GroupFinder_VanillaStyle" then AddNativeLauncher() end
        if addonName == "AntraktFonts" then
            if parts.refreshAppearance then parts.refreshAppearance() else addon.RefreshAppearance() end
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        addon.Refresh()
    elseif event == "PLAYER_LOGOUT" then
        listingForm.Logout()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if not addon.db then return end
        addon.Refresh()
    end
end)

SLASH_PARTYFINDERFOREVER1 = "/pff"
SlashCmdList.PARTYFINDERFOREVER = function(message)
    local view = type(message) == "string" and message:match("^%s*settings%s*$") and "settings" or nil
    if not LFGParentFrame or not LFGParentFrame:IsShown() then
        if not OpenGroupFinder() then return end
    end
    if showEmbedded then showEmbedded(view) end
end
