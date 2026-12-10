local _, addon = ...
local read, L = addon.Read, addon.Translate
local labels = {}
local title = "LFG Party Finder"
local currentView, roleFilters, viewRevision = "players", {}, 0
local groupRoleFilters = {}
local window, nativeLauncher
local ownTooltip
local commentEdit, commentPost, commentListing, nativeDraft, inlineComposer
local pendingPostButton, pendingBackButton
local deferredNativeDraft, deferredComposer, restoringComposer
local OpenListingDetails, RefreshCommentEditor, RestoreDeferredNativeDraft, RestoreDeferredComposer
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
local white = "Interface\\Buttons\\WHITE8X8"
local neutralName = { r = 0.95, g = 0.95, b = 0.95 }
local detailColor = { 0.68, 0.76, 0.79 }
local dungeonColor = { 0.90, 0.79, 0.52 }
local playstyleColor = { 0.66, 0.79, 0.62 }
local commentColor = { 0.36, 0.96, 0.84 }
local friendlyFlagAtlas = "UI-LFG-RoleIcon-Leader"
local friendlyFlagSize = 14

local function PaintCommentHint()
    local hint = parts.commentHint
    if not hint then return end
    local value = hint.detail and L(hint.key, hint.detail) or L(hint.key) or ""
    addon.PaintContentFont(hint, hint.detail)
    hint:SetText(value)
end

local function SetCommentHint(key, detail)
    parts.commentHint.key, parts.commentHint.detail = key, detail
    PaintCommentHint()
end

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

local function text(parent, label, style, previewOnly)
    local control = parent:CreateFontString(nil, "ARTWORK", style or "GameFontNormal")
    addon.TrackFont(control, previewOnly)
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

local function SearchDropdown(parent, label, width, alignRight)
    local dropdown = CreateFrame("DropdownButton", nil, parent, "BackdropTemplate,WowStyle1DropdownTemplate")
    dropdown:SetSize(width, toolbarButtonHeight)
    dropdown:SetDefaultText(L(label))
    dropdown.menuMixin = searchMenuStyle
    dropdown:SetMenuAnchor(AnchorUtil.CreateAnchor(alignRight and "TOPRIGHT" or "TOPLEFT", dropdown,
        alignRight and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, -2))
    surface(dropdown, 0.14, 0.11, 0.078)

    if dropdown.Background then dropdown.Background:Hide() end
    if dropdown.Arrow then dropdown.Arrow:Hide() end
    if dropdown.Text then
        addon.TrackFont(dropdown.Text)
        dropdown.Text:ClearAllPoints()
        dropdown.Text:SetPoint("LEFT", alignRight and 26 or 8, 0)
        dropdown.Text:SetPoint("RIGHT", -22, 0)
        dropdown.Text:SetMaxLines(1)
        dropdown.Text:SetWordWrap(false)
    end

    if alignRight then
        local chat = dropdown:CreateTexture(nil, "ARTWORK")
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
    dropdown:RegisterCallback("OnMenuOpen", function() update(true) end)
    dropdown:RegisterCallback("OnMenuClose", function() update(false) end)
    return dropdown
end

local menuFont, menuFontPath
local function StyleMenuFont(option, useBaseline)
    if not useBaseline or not CreateFont then return end
    local baseline = addon.BaselineFont()
    if not baseline then return end
    local path = baseline.path
    if menuFontPath ~= path then
        local _, size, flags = GameFontHighlight:GetFont()
        menuFont = menuFont or CreateFont("LFGPartyFinderMenuFont")
        local ok = pcall(menuFont.SetFont, menuFont, path, size, flags or "")
        local actual = ok and read(menuFont:GetFont(), "string")
        -- SimpleFont:SetFont has no return value on Forever.
        if not actual or actual:gsub("/", "\\"):lower() ~= path:lower() then return end
        menuFontPath = path
    end
    local originals = {}
    option:AddInitializer(function(frame)
        local label = frame.fontString
        if not label then return end
        originals[frame] = label:GetFontObject()
        label:SetFontObject(menuFont)
    end)
    option:AddResetter(function(frame)
        local original = originals[frame]
        if original then frame.fontString:SetFontObject(original) end
        originals[frame] = nil
    end)
end

local function StyleSearchOption(option, selected, name, range, useBaseline)
    StyleMenuFont(option, useBaseline or addon.DefaultFont() or addon.NeedsContentFont(name))
    option:AddInitializer(function(frame, description)
        local font = frame.fontString
        if selected(description:GetData()) then
            local highlight = frame:AttachTexture()
            highlight:SetPoint("TOPLEFT", -3, 0)
            highlight:SetPoint("BOTTOMRIGHT", 0, 0)
            highlight:SetDrawLayer("BACKGROUND", -1)
            highlight:SetColorTexture(0.22, 0.16, 0.096, 1)
        end
        local extra = 0
        if range then
            font:SetTextToFit(name)
            local levels = frame:AttachFontString()
            levels:SetFontObject(GameFontHighlightSmall)
            levels:SetTextColor(0.76, 0.70, 0.61)
            levels:SetHeight(20)
            levels:SetTextToFit(range)
            levels:SetPoint("RIGHT", -4, 0)
            extra = (read(levels:GetUnboundedStringWidth(), "number") or 44) + 16
        end
        return 31 + (read(font:GetUnboundedStringWidth(), "number") or 155) + extra, 22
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
    if #codes == 0 then return L("Search languages") end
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
        if detail then Tooltip():AddLine(L(detail), 1, 1, 1, true) end
        ShowTooltip()
    end)
    control:SetScript("OnLeave", HideTooltip)
end

local function CardCanAct(entry)
    return entry ~= nil and not entry.own and entry.target ~= nil
end

local function SameCardEntry(previous, current)
    return previous and current and previous.id == current.id and previous.target == current.target
        and previous.count == current.count and previous.own == current.own and previous.partyGUID == current.partyGUID
        and (previous.activity and previous.activity.id) == (current.activity and current.activity.id)
end

local function ReportActionFailure(ok, reason)
    if ok == false and reason then UIErrorsFrame:AddMessage(L(reason), 1, 0.32, 0.24) end
end

local cardActionLabels = {
    invite = "Invite to Party",
    suggest = "Suggest Invite",
    request = "Request Invite",
    joinMessage = "Send join message",
}

local function OpenCardMenu(card, entry)
    if not CardCanAct(entry) then return end
    local function currentEntry()
        local current = card.entry
        if card:IsVisible() and CardCanAct(current) and SameCardEntry(entry, current) then return current end
        ReportActionFailure(false, addon.staleListingMessage)
    end
    HideTooltip()
    local action = addon.ResolveCardAction(entry)
    MenuUtil.CreateContextMenu(card, function(_, menu)
        LocalMenuText(menu:CreateTitle(entry.name), entry.name)
        LocalMenuText(menu:CreateButton(L("Send Message"), function()
            local current = currentEntry()
            if current then ReportActionFailure(addon.OpenWhisper(current)) end
        end))
        LocalMenuText(menu:CreateButton(L(cardActionLabels[action]), function()
            local current = currentEntry()
            if current then ReportActionFailure(addon.Act(current, action)) end
        end))
    end)
end

local function CaptureCardPress(control, card, isActionButton)
    control:SetScript("OnMouseDown", function(self, mouseButton)
        self.pressedCardEntry = card.entry
        self.pressedCardButton = mouseButton
        self.pressedCardAction = nil
        if isActionButton and mouseButton == "LeftButton" and CardCanAct(card.entry) then
            self.pressedCardAction = addon.ResolveCardAction(card.entry)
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

local function DisplayPlaystyle(entry)
    local styles = Enum and Enum.LFGEntryGeneralPlaystyle
    if styles and entry.playstyleID then
        if entry.playstyleID == styles.Learning then return L("Learning") end
        if entry.playstyleID == styles.FunRelaxed then return L("Relaxed") end
        if entry.playstyleID == styles.FunSerious then return L("Competitive") end
        if entry.playstyleID == styles.Expert then return L("Expert") end
    end
    return entry.playstyle
end

local function AddTooltipLine(value, color)
    Tooltip():AddLine(value, color[1], color[2], color[3], true)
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
        if entry.comment then
            local comment = entry.comment
            -- Let WoW render a complete listing K-string. Escape all other markup.
            if not comment:match("^|K[rt][0-9]+|k$") then comment = comment:gsub("|", "||") end
            AddTooltipLine(L("Comment: %s", comment), commentColor)
        end
        if action then AddTooltipLine(L(cardActionLabels[addon.ResolveCardAction(entry)]), detailColor) end
        ShowTooltip()
    end
    local function hide(self)
        if Tooltip():GetOwner() == self then HideTooltip() end
    end
    control:SetScript("OnEnter", show)
    control:SetScript("OnLeave", hide)
    control:HookScript("OnHide", function(self)
        self.pressedCardEntry, self.pressedCardButton, self.pressedCardAction = nil, nil, nil
        hide(self)
    end)
    return show
end

local function BuildCard(parent, width, group)
    local card = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    local height = group and groupCardHeight or cardHeight
    card:SetSize(width, height)
    card:SetBackdrop({ bgFile = white, edgeFile = white, edgeSize = 1 })
    card:EnableMouse(true)
    CaptureCardPress(card, card)
    card:SetScript("OnMouseUp", function(self, mouseButton, upInside)
        local entry = FinishCardPress(self, self, mouseButton)
        if mouseButton == "RightButton" and upInside then OpenCardMenu(self, entry) end
    end)
    card.name = text(card, "", "GameFontHighlightSmall")
    card.name:SetPoint("TOPLEFT", 6, -7)
    card.name:SetWordWrap(false)
    card.commentMark = text(card, "…", "GameFontHighlightSmall")
    addon.PaintContentFont(card.commentMark, "…")
    card.commentMark:SetPoint("TOPRIGHT", -actionWidth - 4, -7)
    card.commentMark:SetTextColor(unpack(commentColor))
    card.nearby = card:CreateTexture(nil, "ARTWORK")
    card.nearby:SetSize(5, 5)
    card.nearby:SetPoint("LEFT", card.name, "LEFT", -9, 0)
    card.nearby:SetColorTexture(1, 0.72, 0.25, 1)
    card.dungeon = text(card, "", "GameFontHighlightSmall")
    local dungeonY = group and -22 or -36
    card.dungeon:SetPoint("TOPLEFT", 6, dungeonY)
    card.dungeon:SetWordWrap(false)
    card.dungeon:SetTextColor(unpack(dungeonColor))
    card.extraDungeons = text(card, "", "GameFontHighlightSmall")
    card.extraDungeons:SetPoint("TOPRIGHT", -actionWidth - 5, dungeonY)
    card.extraDungeons:SetTextColor(unpack(dungeonColor))
    card.zone = text(card, "", "GameFontHighlightSmall")
    card.zone:SetPoint("TOPLEFT", 6, dungeonY - 13)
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
        card.memberOverflow:SetPoint("RIGHT", card.members[1], "LEFT", -4, 0)
        card.memberOverflow:SetTextColor(unpack(detailColor))
    else
        card.detail = text(card, "", "GameFontHighlightSmall")
        card.detail:SetPoint("TOPLEFT", 6, -22)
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
        local entry, expectedAction = FinishCardPress(self, card, mouseButton)
        if not entry then return end
        if mouseButton == "RightButton" then
            OpenCardMenu(card, entry)
        else
            ReportActionFailure(addon.Act(entry, expectedAction))
        end
    end, height - 2, GameFontHighlightLarge)
    CaptureCardPress(card.action, card, true)
    card.action:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    card.action:SetPoint("RIGHT", -1, 0)
    card.ShowTooltip = SetCardTooltip(card, card, false)
    card.action.ShowTooltip = SetCardTooltip(card.action, card, true)
    return card
end

local function MeasuredTextWidth(label, fallback)
    local width = read(label:GetUnboundedStringWidth(), "number")
    return width and width > 0 and width or fallback
end

local function SetContentText(control, value)
    addon.PaintContentFont(control, value)
    control:SetText(value)
end

local function PaintCard(card, entry, index, fontPadding)
    card.entry = entry
    local color = NameColor(entry)
    card.name:SetTextColor(color.r, color.g, color.b)
    SetContentText(card.name, DisplayName(entry))
    local width = card:GetWidth()
    local textWidth = math.max(1, width - actionWidth - 11)
    local extra = entry.listedDungeons and #entry.listedDungeons - 1 or 0
    SetContentText(card.dungeon, entry.activity and entry.activity.name or L("Unknown dungeon"))
    card.extraDungeons:SetText(extra > 0 and ("+" .. extra) or "")
    local badgeSpace = extra > 0 and (MeasuredTextWidth(card.extraDungeons, 16) + 4) or 0
    card.dungeon:SetWidth(math.max(1, textWidth - badgeSpace))
    local zone = entry.area or L(card.members and "Unknown" or "Unknown zone")
    SetContentText(card.zone, card.members and L("Leader zone: %s", zone) or zone)
    card.zone:SetWidth(textWidth)
    local tint = index % 2 == 0 and 0.012 or 0
    card:SetBackdropColor(0.101 + tint, 0.090 + tint, 0.074 + tint, 1)
    local isNearby = card.detail ~= nil and entry.rank ~= nil
    card.nearby:SetShown(isNearby)
    local nameLeft = isNearby and 15 or 6
    card.name:SetPoint("TOPLEFT", nameLeft, -7)
    card.commentMark:SetShown(entry.comment ~= nil)
    local commentSpace = entry.comment and (MeasuredTextWidth(card.commentMark, 7) + 4) or 0
    local titleRight = actionWidth + 4 + commentSpace
    local nameWidth = width - titleRight - nameLeft
    if card.playstyle then
        local styleSpace = 0
        local playstyle = DisplayPlaystyle(entry)
        card.playstyle:SetText(playstyle or "")
        card.playstyle:SetShown(playstyle ~= nil)
        if playstyle then
            local widthLimit = textWidth * 0.43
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
    card.name:SetWidth(math.max(1, nameWidth))
    card:SetBackdropBorderColor(0.66, 0.56, 0.29, isNearby and 1 or 0)
    if card.detail then
        card.detail:SetPoint("TOPLEFT", 6, -22 - fontPadding)
        local dungeonY = -36 - 2 * fontPadding
        card.dungeon:SetPoint("TOPLEFT", 6, dungeonY)
        card.extraDungeons:SetPoint("TOPRIGHT", -actionWidth - 5, dungeonY)
        card.zone:SetPoint("TOPLEFT", 6, -49 - 3 * fontPadding)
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
        local dungeonY = -22 - fontPadding
        card.dungeon:SetPoint("TOPLEFT", 6, dungeonY)
        card.extraDungeons:SetPoint("TOPRIGHT", -actionWidth - 5, dungeonY)
        card.zone:SetPoint("TOPLEFT", 6, -35 - 2 * fontPadding)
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
    end
    local actionable = CardCanAct(entry)
    card.action:SetShown(actionable)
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

local function ResultAgeText(receivedAt)
    local seconds = math.max(0, math.floor(GetTime() - receivedAt))
    local age = seconds < 60 and L("%ds", seconds)
        or seconds < 3600 and L("%dm", math.floor(seconds / 60))
        or L("%dh", math.floor(seconds / 3600))
    return L("Updated %s ago", age)
end

local function UpdateResultStatusText(hover)
    local status = hover.baseStatus
    if hover.receivedAt and hover.inlineAge then status = status .. "  ·  " .. ResultAgeText(hover.receivedAt) end
    if status ~= hover.displayedStatus then
        hover.displayedStatus = status
        SetContentText(parts.status, status)
    end
    local owner = Tooltip():GetOwner()
    if hover.mouseInside and (not owner or owner == hover) then hover:ShowTooltip() end
end

local function TickResultStatus(hover, elapsed)
    hover.elapsed = hover.elapsed + elapsed
    if hover.elapsed < 1 then return end
    hover.elapsed = hover.elapsed % 1
    UpdateResultStatusText(hover)
end

local function RenderResults()
    local count, height = 0, 0
    local columnsShown = 0
    local fontHeight = GameFontHighlightSmall and select(2, GameFontHighlightSmall:GetFont())
    local fontPadding = math.max(0, (read(fontHeight, "number") or 10) - 10)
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
            PaintCard(card, entry, index, fontPadding)
            card:Show()
        end
    end
    for index = count + 1, #parts.groupCards do parts.groupCards[index]:Hide() end

    if currentView == "players" then
        local playerHeight = cardHeight + 4 * fontPadding
        local playerRowHeight = playerHeight + playerRowGap
        local availableWidth = LayoutResults(playersInset, playersInset, playersTop)
        local columnWidth = (availableWidth - playerGap * (columnsPerPage - 1)) / columnsPerPage
        local columnStep = columnWidth + playerGap
        parts.classHeaders:SetWidth(availableWidth)
        local nearby, others = addon.GroupPlayers(addon.players or {}, roleFilters, addon.db.excludedClasses, addon.db.nearbyOnly)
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
            for index = 1, visible and size or 0 do
                local entry = near[index] or far[index - #near]
                local card = column.cards[index]
                if not card then card = BuildCard(column, columnWidth); column.cards[index] = card end
                card:SetSize(columnWidth, playerHeight)
                card.action:SetHeight(playerHeight - 2)
                card:ClearAllPoints()
                card:SetPoint("TOPLEFT", 0, -(index - 1) * playerRowHeight)
                PaintCard(card, entry, index, fontPadding)
                card:Show()
            end
            for index = size + 1, #column.cards do column.cards[index]:Hide() end
            count = count + size
        end
    else
        parts.pages:Hide()
        parts.pageLabel:Hide()
    end
    parts.content:SetHeight(math.max(1, height))
    local status = L(addon.status)
    local source = addon.groups
    if currentView == "players" then source = addon.players end
    local canResetFilters = count == 0 and source ~= nil and #source > 0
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
                status = L("No players found for the selected dungeons. Try Search again or choose another dungeon.")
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
    if canResetFilters then
        parts.status:SetPoint("TOPRIGHT", parts.resetFilters, "TOPLEFT", -8, -4)
    else
        parts.status:SetPoint("TOPRIGHT", -65, -141)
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

local function NativePartyActivitiesReadable(listing)
    local activities = read(listing.activities, "table")
    if not activities then return false end
    for id, selected in pairs(activities) do
        local checked = read(selected, "boolean")
        if checked == nil then return false end
        if checked then
            local activityID = read(id, "number")
            local info = activityID and read(C_LFGList.GetActivityInfoTable(activityID), "table")
            if not info or read(info.maxNumPlayers, "number") == nil then return false end
        end
    end
    return true
end

local function RefreshNativePostPending()
    local listing = LFGListingFrame
    local post = listing and listing.PostButton
    if not post or post ~= commentPost then return end
    if InCombatLockdown() then return end
    local grouped, active, waiting = addon.ListingState()
    local loading = inlineComposer and inlineComposer.dungeonsLoading and nativeDraft and nativeDraft.listing == listing
    local blocked = waiting or loading or deferredComposer
    if not blocked and pendingPostButton == post then
        blocked = grouped ~= false and listing.dirty and not NativePartyActivitiesReadable(listing)
        if not blocked then
            pendingPostButton = nil
            -- Recompute native permissions, comment validity and dirty state.
            listing:UpdatePostButtonEnableState()
        end
    end
    if blocked then
        pendingPostButton = post
        post:SetEnabled(false)
    end
    local back = listing.BackButton
    if waiting and active == true and back then
        pendingBackButton = back
        back:SetEnabled(false)
    elseif back and pendingBackButton == back then
        pendingBackButton = nil
        listing:UpdateBackButtonEnableState()
    end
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

local function RestorePendingNativeForm()
    RestoreDeferredComposer()
    if deferredNativeDraft and not deferredComposer then RestoreDeferredNativeDraft() end
end

function addon.Refresh()
    if not InCombatLockdown() then RestorePendingNativeForm() end
    RefreshNativePostPending()
    if not window or not window:IsVisible() then return end
    parts.results:SetShown(currentView == "players" or currentView == "groups")
    parts.status:SetShown(parts.results:IsShown())
    parts.statusHover:SetShown(parts.results:IsShown())
    if not parts.results:IsShown() then parts.resetFilters:Hide() end
    parts.roleFilter:SetShown(currentView == "players")
    parts.groupFilter:SetShown(currentView == "groups")
    parts.classHeaders:SetShown(currentView == "players")
    parts.playerColumns:SetShown(currentView == "players")
    parts.settings:SetShown(currentView == "settings")
    parts.toolbar:SetShown(currentView ~= "settings")
    for key, tab in pairs(parts.tabs) do paintButton(tab, key == currentView) end

    local playerSuffix, groupSuffix = "", ""
    local grouped, active, waiting = addon.ListingState()
    local listedSolo = grouped == false and active == true
    local roles
    if listedSolo then
        roles = addon.NativeListingRoles()
    else
        roles = addon.ListingRoles()
    end
    local excludedClasses = addon.db.excludedClasses
    for class, check in pairs(parts.classChecks) do
        local included = not excludedClasses[class]
        check:SetChecked(included)
        check.icon:SetDesaturated(not included)
        check.icon:SetAlpha(included and 1 or 0.42)
    end
    local searchLanguageLabel = SearchLanguageLabel(addon.db.searchLanguages)
    parts.languageFilter:OverrideText(searchLanguageLabel)
    addon.PaintContentFont(parts.languageFilter.Text, searchLanguageLabel)
    local hasRoomRoles = roles ~= nil and (roles.tank == true or roles.healer == true or roles.dps == true)
    local fitsMe = hasRoomRoles and addon.db.fitsMe == true
    parts.roomFilter:SetEnabled(hasRoomRoles)
    parts.roomFilter.tick:SetShown(fitsMe)
    paintButton(parts.roomFilter, fitsMe)
    parts.visibleGroups = addon.FilterGroups(addon.groups or {}, groupRoleFilters,
        fitsMe and roles or nil, excludedClasses)
    local completeResults = addon.searchResultState == "complete"
    local nearbyCount
    if addon.players and (completeResults or #addon.players > 0) then
        local playerCount = 0
        nearbyCount = 0
        for _, player in ipairs(addon.players) do
            if addon.PlayerMatchesFilters(player, roleFilters, excludedClasses) then
                playerCount = playerCount + 1
                if player.rank then nearbyCount = nearbyCount + 1 end
            end
        end
        if addon.db.nearbyOnly then playerCount = nearbyCount end
        if completeResults or playerCount > 0 then playerSuffix = " (" .. playerCount .. ")" end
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

    local available, complete = addon.Activities()
    local activities, automatic = addon.SelectedActivities(available, complete)
    local menuEntries = parts.activityMenuEntries
    if menuEntries and parts.activity:IsMenuOpen()
        and (parts.activityMenuComplete ~= complete or not SameActivityMenuEntries(menuEntries, available)) then
        parts.activity:CloseMenu()
    end
    parts.automaticDungeon:SetChecked(automatic)
    local label = activities[1] and activities[1].name or L("Choose dungeons")
    if #activities > 1 then label = label .. " +" .. (#activities - 1) end
    parts.activity:OverrideText(label)
    addon.PaintContentFont(parts.activity.Text, label)
    if currentView == "settings" then RefreshCommentEditor(activities, complete) end
    local showListing = currentView ~= "settings" and (#activities > 0 or active == true or waiting ~= nil)
    parts.listingControls:SetShown(showListing)
    parts.myRoles:SetShown(currentView == "groups" or (showListing and grouped == false))
    parts.myRolesLabel:SetText(L(listedSolo and "Listed" or "My roles"))
    parts.layoutRoleFilters()
    for _, role in ipairs(addon.roles) do
        local check = parts.roleChoices[role.key]
        check:SetChecked(roles ~= nil and roles[role.key] == true)
        check:SetEnabled(not listedSolo and not waiting and grouped ~= nil)
    end
    if showListing then
        local buttonLabel = grouped and "List Party" or "List Me"
        local canManage = addon.CanManageListing(grouped)
        if canManage and Tooltip():GetOwner() == parts.createListing then HideTooltip() end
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
        addon.PaintContentFont(parts.createListing:GetFontString(), waiting and label)
        parts.createListing:SetEnabled(canManage and active ~= nil and not waiting)
        parts.updateListingStatus(active)
    end
    for key, check in pairs(parts.roleChecks) do check:SetChecked(roleFilters[key] == true) end
    for key, check in pairs(parts.groupRoleChecks) do check:SetChecked(groupRoleFilters[key] == true) end
    parts.header:EnableMouseWheel(currentView == "players")
    if currentView ~= "players" then parts.pageLabel:Hide() end
    if parts.results:IsShown() then RenderResults() end
end

local function IsResultsViewVisible()
    return window and window:IsVisible() and (currentView == "players" or currentView == "groups")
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
    if inlineComposer then addon.EndNativeDraft() end
    currentView = view
    viewRevision = viewRevision + 1
    parts.results:SetVerticalScroll(0)
    return true
end

local function SelectView(view, focusComment)
    if not ChangeView(view) then return end
    addon.Refresh()
    if view == "settings" then OpenListingDetails(focusComment) end
    SearchOnFirstOpen()
end

local function OpenNativeListing(keepOverlay)
    if InCombatLockdown() then
        print(title .. ": " .. L("Open Group Finder after combat."))
        return
    end
    addon.EndNativeDraft()
    if not LFGParentFrame then GroupFinderVanillaStyle_LoadUI() end
    if not LFGVanilla_ToggleFrame then return end
    if LFGParentFrame and LFGParentFrame:IsShown() then
        LFGParentFrameTab1_OnClick()
    else
        openingNativeFromAddon = true
        local ok, reason = pcall(LFGVanilla_ToggleFrame, 1)
        openingNativeFromAddon = nil
        if not ok then error(reason, 0) end
    end
    if LFGParentFrame and LFGParentFrame:IsVisible() then
        if window and not keepOverlay then window:Hide() end
        return true
    end
end

local function CommentAnchorsMatch(frame, points)
    if frame:GetNumPoints() ~= #points then return false end
    for _, expected in ipairs(points) do
        local point, relative, relativePoint, x, y = frame:GetPointByName(expected[1])
        if read(point, "string") ~= expected[1] or not canaccessvalue(relative) or relative ~= expected[2]
            or read(relativePoint, "string") ~= expected[3]
            or read(x, "number") ~= expected[4] or read(y, "number") ~= expected[5] then return false end
    end
    return true
end

local function SetCommentAnchors(frame, points)
    if CommentAnchorsMatch(frame, points) then return end
    frame:ClearAllPoints()
    for _, point in ipairs(points) do frame:SetPoint(unpack(point, 1, 5)) end
    if not CommentAnchorsMatch(frame, points) then error("Native frame could not be anchored") end
end

RestoreDeferredComposer = function()
    if not deferredComposer or restoringComposer then return end
    restoringComposer = true
    local restored = true
    for _, original in ipairs(deferredComposer.frames) do
        local frame = original.frame
        local anchors = pcall(SetCommentAnchors, frame, original.points)
        local strata = pcall(frame.SetFrameStrata, frame, original.strata)
        local level = pcall(frame.SetFrameLevel, frame, original.level)
        local readStrata, actualStrata = pcall(frame.GetFrameStrata, frame)
        local readLevel, actualLevel = pcall(frame.GetFrameLevel, frame)
        restored = restored and anchors and strata and level and readStrata and readLevel
            and read(actualStrata, "string") == original.strata and read(actualLevel, "number") == original.level
    end
    restoringComposer = nil
    if restored then deferredComposer = nil end
end

local function CloseInlineComposer()
    local composer = inlineComposer
    if not composer then return end
    inlineComposer = nil
    if Tooltip():GetOwner() == parts.commentReferenceOwner then HideTooltip() end
    parts.commentComposer:Hide()
    parts.commentFallback:Hide()
    parts.commentHint:Show()
    deferredComposer = composer
    RestoreDeferredComposer()
end

local function NativeDraftMatches(listing, data, allowUnreadable)
    local complete = true
    local function differs(actual, expected)
        if actual == nil then complete = false end
        return actual ~= expected and (not allowUnreadable or actual ~= nil)
    end
    local view = listing.ActivityView
    local friendly = listing.NewPlayerFriendlyButton and listing.NewPlayerFriendlyButton.CheckButton
    local friendlyEnabled
    if friendly then friendlyEnabled = read(friendly:GetChecked(), "boolean") end
    if differs(read(listing:GetCategorySelection(), "number"), addon.dungeonCategory)
        or differs(read(view.generalPlaystyle, "number"), data.generalPlaystyle)
        or differs(read(listing.voiceMode, "number"), data.voiceMode)
        or differs(read(listing.selectedActivities, "number"), #data.activityIDs)
        or differs(friendlyEnabled, data.newPlayerFriendly) then return false end
    for _, id in ipairs(data.activityIDs) do
        if differs(read(listing:IsActivitySelected(id), "boolean"), true) then return false end
    end
    if allowUnreadable then
        for key, selected in pairs(read(listing.activities, "table") or {}) do
            local id = read(key, "number")
            if id and read(selected, "boolean") == true then
                local expected = false
                for _, draftID in ipairs(data.activityIDs) do
                    if id == draftID then expected = true; break end
                end
                if not expected then return false end
            end
        end
    end
    return true, complete
end

local function NativeDraftRolesMatch(roles, allowUnreadable)
    if not roles then return true, true end
    local native = addon.NativeListingRoles()
    if not native then return allowUnreadable, false end
    return addon.ListingRolesMatch(roles, native), true
end

local function RecoverNativeDraftComment(draft)
    if not draft or not draft.unreadableUserEdit or draft.postAttempted or draft.listing ~= LFGListingFrame then return end
    local view = draft.listing.ActivityView
    if not view or not view.Comment or view.Comment.EditBox ~= draft.edit then return end
    local grouped = addon.ListingState()
    if grouped ~= draft.grouped or not addon.CanCreateListing(draft.activities, true)
        or not NativeDraftMatches(draft.listing, draft.data) or not NativeDraftRolesMatch(draft.roles) then return end
    local value = addon.NativeListingComment()
    if value == nil then return end
    draft.unreadableUserEdit = nil
    draft.text = value
    addon.ObserveNativeListingComment(draft.edit, true, value)
    return value
end

local function RestoreNativeDraftOptions(listing, before, applied)
    local view = listing.ActivityView
    if not applied or read(view.generalPlaystyle, "number") == applied.generalPlaystyle then
        LFGListingActivityView_OnPlayStyleSelectedInternal(view, before.playstyle)
        if view.PlayStyleDropdown then view.PlayStyleDropdown:GenerateMenu() end
    end
    if not applied or read(listing.voiceMode, "number") == applied.voiceMode then
        listing.voiceMode = before.voice
        if view.VoiceChatDropdown then view.VoiceChatDropdown:GenerateMenu() end
    end
    local friendly = listing.NewPlayerFriendlyButton and listing.NewPlayerFriendlyButton.CheckButton
    if friendly and before.friendly ~= nil
        and (not applied or read(friendly:GetChecked(), "boolean") == applied.newPlayerFriendly) then
        friendly:SetChecked(before.friendly)
    end
end

local function ReadNativeDraftRestoreState(draft)
    local listing = draft.listing
    if listing ~= LFGListingFrame then return end
    local grouped, active, waiting = addon.ListingState()
    -- A newer accepted post owns the native form even before its active entry arrives.
    if waiting or active == true or (grouped ~= nil and grouped ~= draft.grouped) then return end
    local complete = active ~= nil and grouped ~= nil and not addon.HasUnreadableListingRoleDraft(draft.roleChange)
    local rawCategory = listing:GetCategorySelection()
    local category = read(rawCategory, "number")
    if category and category ~= addon.dungeonCategory then return end
    local clearedCategory = canaccessvalue(rawCategory) and rawCategory == nil
    if clearedCategory then
        local selected = read(listing:IsAnyActivitySelected(), "boolean")
        if selected == true then return end
        if selected == nil or (draft.prepared and read(listing.selectedActivities, "number") == nil) then
            complete = false
        end
    elseif not category then
        complete = false
    end
    if draft.prepared and category then
        local matches, optionsReadable = NativeDraftMatches(listing, draft.data, true)
        local rolesMatch, rolesReadable = NativeDraftRolesMatch(draft.roles, true)
        if not matches or not rolesMatch then return end
        complete = complete and optionsReadable and rolesReadable
    end
    local comment = addon.NativeListingComment()
    if comment ~= nil and comment ~= draft.text
        and (comment ~= "" or not (clearedCategory or draft.clearAttempted)) then
        if draft.unreadableUserEdit and not complete then return false end
        return
    end
    return complete and comment ~= nil, category, comment
end

local function RestoreNativeDraft(draft, category, comment)
    local listing, before = draft.listing, draft.original
    if comment ~= "" then
        -- A clear can affect the edit box even if the operation refuses or the readback is delayed.
        draft.clearAttempted = true
        local cleared, result = pcall(C_LFGList.ClearCreationTextFields)
        if not cleared or read(result, "boolean") == false or addon.NativeListingComment() ~= "" then return false end
    end
    local restored, unreadable = addon.RestoreListingRoleDraft(draft.roleChange)
    if restored == false or unreadable then return false end
    if not category then
        -- Blizzard can discard the selection table without releasing its count.
        if draft.prepared and read(listing.selectedActivities, "number") == #draft.data.activityIDs then
            listing.selectedActivities = before.count
            listing:SetDirty(false)
            RestoreNativeDraftOptions(listing, before, draft.data)
        end
        return true
    end
    -- Stock checks each selected activity while dirty, even when we are
    -- removing an activity that has just disappeared from the catalog.
    listing:SetDirty(false)
    listing:SetAllActivities(false)
    if before.category and before.category ~= category then
        listing:SetCategorySelection(before.category)
    elseif not before.category then
        listing:ClearCategorySelection()
    end
    RestoreNativeDraftOptions(listing, before)
    return true
end

local function AvailableNativeCategoryActivities(category, group)
    local ok, rawAvailable = pcall(LFGUtil_GetFilteredActivities, category, group)
    local available = ok and read(rawAvailable, "table")
    if not available then return end
    for _, value in ipairs(available) do
        local id = read(value, "number")
        if not id then return end
        if group ~= nil then
            local info = read(C_LFGList.GetActivityInfoTable(id), "table")
            if not info or not read(info.minLevelSuggestion, "number") or not read(info.maxLevelSuggestion, "number")
                or not read(info.orderIndex, "number") then return end
            local shortName = info.shortName
            if not canaccessvalue(shortName) then return end
            local name = shortName and shortName ~= "" and shortName or info.fullName
            if not canaccessvalue(name) or type(name) ~= "string" then return end
        end
    end
    return available
end

local function CanRestoreNativeCategory(category)
    if not category or category == addon.dungeonCategory then return true end
    if not read(C_LFGList.GetLfgCategoryInfo(category), "table") or not AvailableNativeCategoryActivities(category)
        or not AvailableNativeCategoryActivities(category, 0) then return false end
    -- Showing a newly restored category also builds and sorts the stock grouped activity view.
    local groups = read(C_LFGList.GetAvailableActivityGroups(category), "table")
    if not groups then return false end
    for _, value in ipairs(groups) do
        local group = read(value, "number")
        local available = group and AvailableNativeCategoryActivities(category, group)
        if not available then return false end
        if #available > 0 then
            local name, order = C_LFGList.GetActivityGroupInfo(group)
            if not canaccessvalue(name) or type(name) ~= "string" or not read(order, "number") then return false end
        end
    end
    return true
end

local function ReleaseNativeDraft(draft)
    if not draft.original or draft.postAttempted then return end
    -- Retire the borrowed anchors before restoring the form that owns them.
    if not deferredComposer and not InCombatLockdown() then
        local complete, category, comment = ReadNativeDraftRestoreState(draft)
        if complete == nil then return end
        if complete and (not category or CanRestoreNativeCategory(draft.original.category))
            and RestoreNativeDraft(draft, category, comment) then return end
    end
    deferredNativeDraft = draft
end

RestoreDeferredNativeDraft = function()
    local draft = deferredNativeDraft
    local comment = RecoverNativeDraftComment(draft)
    deferredNativeDraft = nil
    ReleaseNativeDraft(draft)
    if comment ~= nil then addon.SaveListingComment(comment) end
end

function addon.EndNativeDraft()
    local draft = nativeDraft
    nativeDraft = nil
    local comment = draft and RecoverNativeDraftComment(draft)
    if inlineComposer then
        CloseInlineComposer()
        local _, active = addon.ListingState()
        if active == true then
            parts.commentBlocked = true
            SetCommentHint("Unlist before writing a new comment.")
        end
    end
    if draft then
        -- WoW may refuse scripted focus changes while the draft still needs cleanup.
        pcall(draft.edit.ClearFocus, draft.edit)
        ReleaseNativeDraft(draft)
        if comment ~= nil then addon.SaveListingComment(comment) end
    end
end

local function PositionCommentControls(composer)
    local pane = parts.commentComposer
    local comment, post = composer.frames[1].frame, composer.frames[2].frame
    SetCommentAnchors(comment, {
        { "TOPLEFT", pane, "TOPLEFT", 0, 0 },
        { "TOPRIGHT", pane, "TOPRIGHT", 0, 0 },
    })
    SetCommentAnchors(post, { { "TOPRIGHT", pane, "TOPRIGHT", 0, -55 } })
end

local function ShowInlineComposer(comment, post)
    local pane = parts.commentComposer
    if not pane or not window:IsVisible() or not post or not post:IsVisible() then return false end
    local composer = { frames = {} }
    local ok = pcall(function()
        for _, frame in ipairs({ comment, post }) do
            local strata = read(frame:GetFrameStrata(), "string")
            local level = read(frame:GetFrameLevel(), "number")
            if not strata or not level then error("Native frame layer unavailable") end
            local points = {}
            for index = 1, frame:GetNumPoints() do
                local point, relative, relativePoint, x, y = frame:GetPoint(index)
                if not read(point, "string") or not canaccessvalue(relative) or not relative
                    or not read(relativePoint, "string") or not read(x, "number") or not read(y, "number") then
                    error("Native frame anchor unavailable")
                end
                points[index] = { point, relative, relativePoint, x, y }
            end
            composer.frames[#composer.frames + 1] = { frame = frame, strata = strata, level = level, points = points }
        end
        local strata, level = window:GetFrameStrata(), pane:GetFrameLevel() + 2
        for _, entry in ipairs(composer.frames) do
            local frame = entry.frame
            frame:SetFrameStrata(strata)
            frame:SetFrameLevel(level)
            local actualLevel = read(frame:GetFrameLevel(), "number")
            if read(frame:GetFrameStrata(), "string") ~= strata or not actualLevel or actualLevel < level then
                error("Native frame could not be raised")
            end
        end
        PositionCommentControls(composer)
    end)
    if #composer.frames > 0 then inlineComposer = composer end
    if not ok then
        CloseInlineComposer()
        return false
    end

    local saved = read(addon.db.listingComment, "string")
    SetContentText(parts.commentReference, saved and saved:gsub("|", "||") or "")
    parts.commentHint:Hide()
    pane:Show()
    parts.commentFallback:Show()
    return true
end

local function ListingError(reason)
    UIErrorsFrame:AddMessage(L(reason), 1, 0.32, 0.24)
end

local function TrackNativeListingPost(listing)
    local post = listing and listing.PostButton
    if not post or commentPost == post then return end
    commentPost = post
    local view = listing.ActivityView
    local edit = view and view.Comment and view.Comment.EditBox
    if edit then
        local function ObservePostedComment()
            addon.ObserveNativeListingComment(edit, false)
        end
        if type(listing.LoadActiveEntry) == "function" then
            hooksecurefunc(listing, "LoadActiveEntry", ObservePostedComment)
        end
        ObservePostedComment()
        edit:HookScript("OnTextChanged", function(self, fromUser)
            if deferredNativeDraft and deferredNativeDraft.edit == self then deferredNativeDraft.unreadableUserEdit = nil end
            local draft = nativeDraft and nativeDraft.edit == self and nativeDraft
            if read(fromUser, "boolean") ~= true then
                if draft then draft.unreadableUserEdit = nil end
                return
            end
            local value = addon.NativeListingComment()
            addon.ObserveNativeListingComment(self, true, value)
            if not draft or not view:IsVisible() then return end
            local _, active = addon.ListingState()
            if active ~= false then addon.EndNativeDraft(); return end
            draft.unreadableUserEdit = value == nil or nil
            if value ~= nil then
                draft.text = value
                addon.SaveListingComment(value)
            end
        end)
    end
    hooksecurefunc(listing, "UpdatePostButtonEnableState", RefreshNativePostPending)
    if listing.BackButton and listing.RemoveListing then
        hooksecurefunc(listing, "UpdateBackButtonEnableState", RefreshNativePostPending)
        hooksecurefunc(listing, "RemoveListing", function()
            addon.ObserveNativeListingPost(nil, "remove")
        end)
    end
    RefreshNativePostPending()
    local hasPreClick = read(post:HasScript("PreClick"), "boolean") == true
    local failureRevision, submissionKind
    if hasPreClick then
        post:HookScript("PreClick", function()
            local _, active = addon.ListingState()
            failureRevision, submissionKind = nil, nil
            if listing.dirty then
                local selected = listing:IsAnyActivitySelected()
                if active == false and selected then
                    failureRevision, submissionKind = addon.ListingFailureRevision(), "create"
                elseif active == true and not selected then
                    submissionKind = "remove"
                end
            end
        end)
    end
    post:HookScript("OnClick", function()
        local revision, kind = failureRevision, submissionKind
        failureRevision, submissionKind = nil, nil
        local current = nativeDraft
        if current and current.listing ~= listing then current = nil end
        if kind == nil and (hasPreClick or not current) then return end
        local onRefused
        if current then
            local attempted = current.postAttempted
            current.postAttempted = true
            onRefused = function()
                current.postAttempted, current.onRefused = attempted, nil
                -- An already detached editor has no later close to undo its draft.
                if not nativeDraft and (not deferredNativeDraft or deferredNativeDraft == current) then
                    ReleaseNativeDraft(current)
                end
            end
            current.onRefused = onRefused
        end
        local ok, reason = addon.ObserveNativeListingPost(revision, kind, onRefused)
        if not ok and onRefused then
            onRefused()
            ListingError(reason)
        end
    end)
end

OpenListingDetails = function(focus)
    if inlineComposer then
        if focus and nativeDraft then pcall(nativeDraft.edit.SetFocus, nativeDraft.edit) end
        return
    end
    parts.commentFallback:Hide()
    parts.commentRetry:Hide()
    parts.commentBlocked = nil
    if deferredComposer or deferredNativeDraft then
        SetCommentHint("Waiting for WoW to restore its previous listing form.")
        parts.commentBlocked = true
        return
    end
    local activities, _, catalogComplete = addon.SelectedActivities()
    local allowed, reason, detail = addon.CanCreateListing(activities, catalogComplete)
    if not allowed then
        SetCommentHint(reason, detail)
        parts.commentBlocked = true
        return
    end
    local listing = LFGListingFrame
    if not listing then
        SetCommentHint("WoW's comment field is unavailable.")
        return
    end
    if C_LFGList.IsPlayerAuthenticatedForLFG
        and read(C_LFGList.IsPlayerAuthenticatedForLFG(addon.dungeonCategory), "boolean") == false then
        SetCommentHint("WoW requires account authentication for listing comments.")
        return
    end
    local view = listing.ActivityView
    local edit, post = view.Comment.EditBox, listing.PostButton
    local grouped = addon.ListingState()
    local roles = addon.ListingRoles()
    if grouped == false and not (roles.tank or roles.healer or roles.dps) then
        SetCommentHint("Choose at least one listing role.")
        return
    end
    local category = listing:GetCategorySelection()
    local data = addon.ListingData(activities)
    local friendlyButton = listing.NewPlayerFriendlyButton and listing.NewPlayerFriendlyButton.CheckButton
    local draft = { edit = edit, listing = listing, data = data, grouped = grouped, activities = activities,
        roles = grouped == false and roles or nil, text = "" }
    local nativeComment = addon.NativeListingComment()
    local occupied = listing.dirty or listing:IsAnyActivitySelected() or nativeComment ~= ""
    if occupied then
        if not NativeDraftMatches(listing, data) or not NativeDraftRolesMatch(draft.roles) then
            SetCommentHint("A different Blizzard listing draft is already open.")
            parts.commentFallback:Show()
            return
        end
    else
        draft.original = {
            category = category, playstyle = view.generalPlaystyle, voice = listing.voiceMode,
            friendly = friendlyButton and read(friendlyButton:GetChecked(), "boolean"),
            count = read(listing.selectedActivities, "number") or 0,
        }
    end
    if not OpenNativeListing(true) or not listing:IsVisible() then
        SetCommentHint("WoW's comment field is unavailable.")
        return
    end

    if draft.original then
        local ok, prepared = pcall(function()
            listing:SetCategorySelection(addon.dungeonCategory)
            if grouped == false then
                local rolesApplied
                rolesApplied, draft.roleChange = addon.ApplyListingRoleDraft(roles, true)
                if not rolesApplied then return false end
                listing:LoadSoloRoles()
            end
            listing:SetAllActivities(false)
            for _, id in ipairs(data.activityIDs) do listing:SetActivity(id, true, true, true) end
            LFGListingActivityView_OnPlayStyleSelectedInternal(view, data.generalPlaystyle)
            if view.PlayStyleDropdown then view.PlayStyleDropdown:GenerateMenu() end
            listing.voiceMode = data.voiceMode
            if friendlyButton then friendlyButton:SetChecked(data.newPlayerFriendly) end
            if view.VoiceChatDropdown then view.VoiceChatDropdown:GenerateMenu() end
            return NativeDraftMatches(listing, data) and NativeDraftRolesMatch(draft.roles)
        end)
        if not ok or not prepared then
            pcall(ReleaseNativeDraft, draft)
            SetCommentHint("WoW could not prepare the listing form.")
            parts.commentFallback:Show()
            return
        end
        draft.prepared = true
    end
    if view:IsShown() then
        if not pcall(LFGListingActivityView_UpdateActivities, view) then
            ReleaseNativeDraft(draft)
            SetCommentHint("WoW could not refresh the listing form.")
            parts.commentBlocked = true
            parts.commentRetry:SetShown(not deferredNativeDraft)
            return
        end
        if commentListing ~= listing then
            commentListing = listing
            hooksecurefunc(listing, "UpdatePostButtonEnableState", function(self)
                if nativeDraft and nativeDraft.listing == self and inlineComposer then
                    RefreshCommentEditor()
                end
            end)
        end
        TrackNativeListingPost(listing)
        if commentEdit ~= edit then
            commentEdit = edit
            view:HookScript("OnShow", function()
                local composer = inlineComposer
                if composer and nativeDraft and nativeDraft.edit == edit then
                    if NativeDraftMatches(nativeDraft.listing, nativeDraft.data) and NativeDraftRolesMatch(nativeDraft.roles)
                        and pcall(PositionCommentControls, composer) then return end
                    addon.EndNativeDraft()
                    SetCommentHint("WoW refreshed the listing form.")
                    parts.commentBlocked = true
                    RefreshCommentEditor()
                end
            end)
            view:HookScript("OnHide", function()
                local draft = nativeDraft
                if not draft or draft.edit ~= edit then return end
                -- Blizzard briefly hides and shows this view during roster updates.
                C_Timer.After(0, function()
                    if nativeDraft ~= draft or view:IsVisible() then return end
                    local wasInline = inlineComposer ~= nil
                    addon.EndNativeDraft()
                    if wasInline and window:IsVisible() and currentView == "settings" then
                        SetCommentHint("WoW refreshed the listing form.")
                        parts.commentBlocked = true
                        RefreshCommentEditor()
                    end
                end)
            end)
        end
        if edit:IsEnabled() then
            local embedded = ShowInlineComposer(view.Comment, post)
            if embedded then
                nativeDraft = draft
                addon.CancelQuickRoleRestore()
                if focus then pcall(edit.SetFocus, edit) end
            else
                ReleaseNativeDraft(draft)
                SetCommentHint("Open the Blizzard form to add a comment.")
                parts.commentFallback:Show()
            end
        else
            ReleaseNativeDraft(draft)
            SetCommentHint("WoW has disabled the comment field for this listing.")
        end
    else
        ReleaseNativeDraft(draft)
        SetCommentHint("WoW's comment field is unavailable.")
    end
end

RefreshCommentEditor = function(activities, catalogComplete)
    if not inlineComposer and not parts.commentBlocked then return end
    if not activities then
        local _
        activities, _, catalogComplete = addon.SelectedActivities()
    end
    if inlineComposer and nativeDraft then
        local grouped, _, waiting = addon.ListingState()
        local ownPending = waiting and waiting.onRefused and waiting.onRefused == nativeDraft.onRefused and waiting
        -- Keep an otherwise valid draft visible during partial reads, with Post disabled.
        local selected = catalogComplete and activities or nativeDraft.activities
        local allowed, reason, detail = addon.CanCreateListing(selected, true, ownPending)
        local loading = not catalogComplete
        if loading and not inlineComposer.dungeonsLoading then
            inlineComposer.dungeonsLoading = true
            RefreshNativePostPending()
        end
        local ids = nativeDraft.data.activityIDs
        local changed = #selected ~= #ids
        for index, activity in ipairs(selected) do
            if activity.id ~= ids[index] then changed = true; break end
        end
        if allowed and (not nativeDraft.onRefused or ownPending) and not changed and grouped == nativeDraft.grouped
            and NativeDraftMatches(nativeDraft.listing, nativeDraft.data)
            and NativeDraftRolesMatch(nativeDraft.roles) then
            if not loading and inlineComposer.dungeonsLoading then
                inlineComposer.dungeonsLoading = nil
                RefreshNativePostPending()
            end
            local comment = RecoverNativeDraftComment(nativeDraft)
            if comment ~= nil then addon.SaveListingComment(comment) end
            return
        end
        addon.EndNativeDraft()
        SetCommentHint(reason or "Listing selections changed.", detail)
        parts.commentBlocked = true
    end
    if parts.commentBlocked then
        if deferredComposer or deferredNativeDraft then
            SetCommentHint("Waiting for WoW to restore its previous listing form.")
            parts.commentRetry:Hide()
            return
        end
        local allowed, reason, detail = addon.CanCreateListing(activities, catalogComplete)
        SetCommentHint(allowed and "Open the comment field to continue." or reason, detail)
        parts.commentRetry:SetShown(allowed == true)
    end
end

local function BuildSettings(parent)
    local pane = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    pane:SetPoint("TOPLEFT", 12, -48)
    pane:SetPoint("BOTTOMRIGHT", -12, 14)
    surface(pane, 0.10, 0.085, 0.068)
    local heading = text(pane, "Settings", "GameFontNormalLarge")
    heading:SetPoint("TOPLEFT", 16, -15)
    GroupFinderRule(pane, 44)
    local language = SearchDropdown(pane, "Game language", 167)
    language:SetPoint("TOPLEFT", 14, -69)
    text(pane, "Interface language"):SetPoint("BOTTOMLEFT", language, "TOPLEFT", 0, 4)
    local font = SearchDropdown(pane, "Automatic", 167)
    font:SetPoint("LEFT", language, "RIGHT", 12, 0)
    text(pane, "Font"):SetPoint("BOTTOMLEFT", font, "TOPLEFT", 0, 4)
    local sample = text(pane, "", "GameFontHighlightSmall", true)
    local templates = {}
    local function setTemplateText(edit, key)
        addon.PaintContentFont(edit, addon.db[key])
        edit:SetText(addon.ListingMessage(key))
    end
    sample:SetPoint("TOPLEFT", language, "BOTTOMLEFT", 0, -6)
    sample:SetPoint("RIGHT", font, "LEFT", -8, 0)
    sample:SetWordWrap(false)

    local hovered, queued, commitPending
    local function paintSample()
        sample:SetText(L("Font preview") .. " - 123")
        addon.PaintFont(sample, addon.EffectiveFont())
    end
    local function paintLabels()
        PaintCommentHint()
        for control, key in pairs(labels) do
            if control ~= parts.createListing and control ~= parts.nearbyFilter and control ~= parts.myRolesLabel then
                control:SetText(L(key) .. (control.countSuffix or ""))
            end
        end
    end
    local function refreshAppearance()
        hovered = nil
        addon.RefreshAppearance()
        paintLabels()
        for key, edit in pairs(templates) do
            if addon.db[key] == nil then setTemplateText(edit, key) end
        end
        local selectedLanguage
        local chosen = addon.db.interfaceLanguage
        for _, locale in ipairs(addon.searchLocales) do
            if locale[1] == chosen then selectedLanguage = locale[2]; break end
        end
        language:OverrideText(selectedLanguage or L("Game language"))
        local selectedFont = addon.SelectedFont()
        font:OverrideText(selectedFont and selectedFont.name or L("Automatic"))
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
            paintLabels()
            paintSample()
        end)
    end
    local function clearPreview(owner, option)
        if not hovered or owner and hovered.owner ~= owner or option and hovered.option ~= option then return end
        hovered = nil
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
        local automatic = menu:CreateRadio(L("Game language"), selected, selectLanguage, "auto")
        StyleSearchOption(automatic, selected, nil, nil, true)
        previewOption(language, automatic, "auto")
        menu:CreateDivider()
        for _, locale in ipairs(addon.searchLocales) do
            local option = menu:CreateRadio(locale[2], selected, selectLanguage, locale[1])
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
        if baseline then addOption(baseline.name, baseline) end
        if #choices == 0 then
            LocalMenuText(menu:CreateTitle(L("Install or enable Antrakt Fonts for more choices.")))
        else
            menu:SetScrollMode(200)
            for _, choice in ipairs(choices) do addOption(choice.name, choice) end
        end
    end)
    language:RegisterCallback("OnMenuClose", function() clearPreview(language) end)
    font:RegisterCallback("OnMenuClose", function() clearPreview(font) end)
    pane:HookScript("OnHide", function() clearPreview() end)
    local chosen = addon.db.interfaceLanguage
    for _, locale in ipairs(addon.searchLocales) do
        if locale[1] == chosen then language:OverrideText(locale[2]); break end
    end
    local selectedFont = addon.SelectedFont()
    if selectedFont then font:OverrideText(selectedFont.name) end
    paintSample()

    local function checkbox(y, label, detail, click)
        local check = CreateFrame("CheckButton", nil, pane, "UICheckButtonTemplate")
        check:SetSize(25, 25)
        check:SetPoint("TOPLEFT", 14, -y)
        local caption = text(check, label, "GameFontHighlight")
        caption:SetPoint("LEFT", check, "RIGHT", 4, 0)
        caption:SetPoint("RIGHT", pane, "RIGHT", -14, 0)
        caption:SetMaxLines(2)
        check:SetHitRectInsets(0, -305, 0, 0)
        check:SetScript("OnClick", function(self) click(self:GetChecked() == true) end)
        hover(check, label, detail)
        return check
    end
    parts.automaticDungeon = checkbox(115, "Automatically select the first recommended dungeon",
        "Uses the first dungeon recommended for your level.", addon.SetAutomaticDungeonSelection)
    local selectionHint = text(pane, "When off, only your manually picked dungeons stay selected.", "GameFontDisableSmall")
    selectionHint:SetPoint("TOPLEFT", 44, -144)
    selectionHint:SetPoint("RIGHT", pane, "RIGHT", -14, 0)
    local whisper = checkbox(161, "Whisper on invite", "Send the message when you click + on a player.",
        function(enabled) addon.db.inviteWhisper = enabled end)
    whisper:SetChecked(addon.db.inviteWhisper)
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
            if fromUser then
                local value = self:GetText()
                addon.db[key] = value
                addon.PaintContentFont(self, value)
            end
        end)
        edit:SetScript("OnEnterPressed", edit.ClearFocus)
        edit:SetScript("OnEscapePressed", edit.ClearFocus)
        local reset = button(pane, "Reset", 72, function()
            addon.db[key] = nil
            setTemplateText(edit, key)
        end)
        reset:SetPoint("LEFT", edit, "RIGHT", 9, 0)
        local hint = text(pane, tokens, "GameFontDisableSmall")
        hint:SetPoint("TOPLEFT", edit, "BOTTOMLEFT", 0, -6)
    end
    template(195, "inviteText", "Invite message", "%dungeon%   %party%   %needed%")
    template(270, "askText", "Ask to join message", "%level%   %talents%   %class%")
    local caption = text(pane, "Listing comment")
    caption:SetPoint("TOPLEFT", 12, -345)
    local hint = text(pane, "", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", caption, "BOTTOMLEFT", 5, -9)
    hint:SetPoint("RIGHT", pane, "RIGHT", -14, 0)
    parts.commentHint = hint

    local composer = CreateFrame("Frame", nil, pane)
    composer:SetPoint("TOPLEFT", caption, "BOTTOMLEFT", 5, -7)
    composer:SetSize(377, 86)
    local referenceOwner = CreateFrame("Frame", nil, composer)
    referenceOwner:SetPoint("TOPLEFT", caption, "TOPRIGHT", 12, 0)
    referenceOwner:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -17, -345)
    referenceOwner:SetHeight(15)
    referenceOwner:EnableMouse(true)
    local reference = text(referenceOwner, "", "GameFontDisableSmall")
    reference:SetPoint("TOPLEFT")
    reference:SetPoint("TOPRIGHT")
    reference:SetWordWrap(false)
    referenceOwner:SetScript("OnEnter", function(self)
        local saved = read(reference:GetText(), "string")
        if not saved then return end
        Tooltip():SetOwner(self, "ANCHOR_TOP")
        Tooltip():SetText(L("Saved listing comment"))
        Tooltip():AddLine(saved, 1, 1, 1, true)
        ShowTooltip()
    end)
    referenceOwner:SetScript("OnLeave", function(self)
        if Tooltip():GetOwner() == self then HideTooltip() end
    end)
    parts.commentReference = reference
    parts.commentReferenceOwner = referenceOwner

    local useNative = button(pane, "Open Blizzard form", 118, function()
        local draft = nativeDraft
        local comment = RecoverNativeDraftComment(draft)
        CloseInlineComposer()
        if draft then draft.original = nil end
        if not LFGListingFrame or not LFGListingFrame:IsVisible() then
            LFGParentFrameTab1_OnClick()
        end
        window:Hide()
        if draft then pcall(draft.edit.SetFocus, draft.edit) end
        if comment ~= nil then addon.SaveListingComment(comment) end
    end)
    useNative:SetPoint("TOPLEFT", composer, "TOPLEFT", 0, -55)
    useNative:Hide()
    parts.commentFallback = useNative
    local retry = button(pane, "Open comment field", 118, function() OpenListingDetails(true) end)
    retry:SetPoint("TOPLEFT", composer, "TOPLEFT", 0, -55)
    retry:Hide()
    parts.commentRetry = retry
    composer:Hide()
    parts.commentComposer = composer
    return pane
end

local function BuildListingControls(parent)
    local controls = CreateFrame("Frame", nil, parent)
    controls:SetAllPoints()
    local options = CreateFrame("DropdownButton", nil, controls, "LFGOptionsButton")
    options:SetPoint("TOPRIGHT", -12, -48)
    options:SetSize(28, toolbarButtonHeight)
    options.Icon:SetSize(16, 16)
    options.Icon:SetPoint("CENTER")
    local submit = button(controls, "List Me", toolbarButtonWidth, function()
        local _, active, waiting = addon.ListingState()
        if waiting then return end
        if active == true then
            local ok, reason = addon.RemoveListing()
            if not ok then ListingError(reason) end
            return
        end
        local ok, reason = addon.CreateListing()
        if not ok then ListingError(reason) end
    end, toolbarButtonHeight)
    submit:SetPoint("RIGHT", options, "LEFT", -6, 0)
    paintButton(submit, true)
    parts.createListing = submit
    submit:SetMotionScriptsWhileDisabled(true)
    submit:SetScript("OnEnter", function(self)
        local grouped = addon.ListingState()
        if grouped ~= true or addon.CanManageListing(grouped) then return end
        Tooltip():SetOwner(self, "ANCHOR_TOP")
        Tooltip():SetText(L("Only the party leader can list or unlist the party."))
        ShowTooltip()
    end)
    submit:SetScript("OnLeave", function(self)
        if Tooltip():GetOwner() == self then HideTooltip() end
    end)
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
        if Tooltip():GetOwner() == self then HideTooltip() end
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
    options:HookScript("OnLeave", function() HideTooltip() end)
    options:SetupMenu(function(_, menu)
        local styles = LocalMenuText(menu:CreateButton(L("Playstyle")))
        for _, value in ipairs({ {"Learning", "Learning"}, {"FunRelaxed", "Relaxed"},
            {"FunSerious", "Competitive"}, {"Expert", "Expert"} }) do
            local key, fallback = value[1], value[2]
            local label = L(fallback)
            LocalMenuText(styles:CreateRadio(label, function(choice) return addon.db.listingPlaystyle == choice end,
                function(choice) addon.db.listingPlaystyle = choice end, key))
        end
        local voice = LocalMenuText(menu:CreateButton(L("Voice chat")))
        for _, value in ipairs({ {"None", "None"}, {"Discord", "Discord"},
            {"Legacy", "In-game"}, {"Custom", "Custom"} }) do
            LocalMenuText(voice:CreateRadio(L(value[2]), function(choice) return addon.db.listingVoice == choice end,
                function(choice) addon.db.listingVoice = choice end, value[1]))
        end
        menu:CreateDivider()
        LocalMenuText(menu:CreateButton(L("Comment…"), function()
            SelectView("settings", true)
        end))
    end)

    local myRoles = CreateFrame("Frame", nil, parent)
    myRoles:SetSize(144, 27)
    local friendly = iconCheck(controls, { icon = friendlyFlagAtlas }, "New Player Friendly", function(self)
        addon.db.listingNewPlayerFriendly = self:GetChecked() == true
    end, "Welcome players who are new to the dungeon.")
    friendly:SetPoint("TOPRIGHT", -12, -77)
    parts.newPlayerFriendly = friendly
    myRoles:SetPoint("RIGHT", friendly, "LEFT", -4, 0)
    parts.myRolesLabel = text(myRoles, "My roles", "GameFontHighlightSmall")
    parts.myRolesLabel:SetPoint("LEFT")
    parts.myRolesLabel:SetWidth(54)
    parts.myRolesLabel:SetWordWrap(false)
    for index, role in ipairs(addon.roles) do
        local check = iconCheck(myRoles, role, role.label, function(self)
            addon.SetListingRole(role.key, self:GetChecked() == true)
        end, "Used by Fits me and when listing solo. While listed solo, the checked icons show your current listing roles.")
        check:SetPoint("LEFT", 56 + (index - 1) * 30, 0)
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
    local activity = SearchDropdown(toolbar, "Choose dungeons", 216)
    activity:SetPoint("LEFT", toolbar, "TOPLEFT", 12, -48 - toolbarButtonHeight / 2)
    activity:SetupMenu(function(dropdown, menu)
        local function showAllLevels() return addon.db.showAllLevels end
        local allLevels = menu:CreateCheckbox(L("Show all levels"), showAllLevels, function()
            local before = addon.SelectedActivities()
            -- The response closes this menu before it is rebuilt with the new scope.
            parts.activityMenuEntries = nil
            addon.db.showAllLevels = not addon.db.showAllLevels
            local after = addon.SelectedActivities()
            local ids = {}
            for _, entry in ipairs(before) do ids[entry.id] = true end
            local changed = #before ~= #after
            for _, entry in ipairs(after) do if not ids[entry.id] then changed = true end end
            if changed then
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
        StyleSearchOption(allLevels, showAllLevels)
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
        for _, entry in ipairs(entries) do
            local range = entry.min > 0 and (entry.min .. "–" .. entry.max) or nil
            local label = range and (entry.name .. "  (" .. range .. ")") or entry.name
            local option = menu:CreateCheckbox(label, selected,
                function(id)
                    ResetResultsPosition()
                    addon.ToggleActivity(id)
                end, entry.id)
            StyleSearchOption(option, selected, entry.name, range)
        end
    end)
    parts.activity = activity
    local search = button(toolbar, "Search", toolbarButtonWidth, function()
        ResetResultsPosition()
        local accepted, requiresAnotherClick = addon.SearchFromClick()
        if accepted or requiresAnotherClick then addon.openedBefore = true end
    end, toolbarButtonHeight)
    paintButton(search, true)

    local roleFilter = CreateFrame("Frame", nil, header)
    roleFilter:SetSize(150, 27)
    roleFilter:SetPoint("LEFT", header, "TOPLEFT", 14, -90)
    local filterLabel = text(roleFilter, "Find roles", "GameFontHighlightSmall")
    filterLabel:SetPoint("LEFT")
    for index, role in ipairs(addon.roles) do
        local check = iconCheck(roleFilter, role, function() return L("Show %s", L(role.label)) end, function(self)
            roleFilters[role.key] = self:GetChecked() == true or nil
            ResetResultsPosition()
            addon.Refresh()
        end)
        check:SetPoint("LEFT", 62 + (index - 1) * 30, 0)
        parts.roleChecks[role.key] = check
    end
    local nearby = button(roleFilter, "Nearby only", 96, function()
        addon.db.nearbyOnly = not addon.db.nearbyOnly
        ResetResultsPosition()
        addon.Refresh()
    end, 22)
    nearby:SetPoint("LEFT", 158, 0)
    local caption = nearby:GetFontString()
    if caption then
        caption:ClearAllPoints()
        caption:SetPoint("LEFT", 20, 0)
        caption:SetPoint("RIGHT", -5, 0)
    end
    nearby.tick = nearby:CreateTexture(nil, "ARTWORK")
    nearby.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    nearby.tick:SetSize(14, 14)
    nearby.tick:SetPoint("LEFT", 4, 0)
    hover(nearby, "Nearby only", "Only show players in or near a selected dungeon.")
    nearby:HookScript("OnHide", function(self)
        if Tooltip():GetOwner() == self then HideTooltip() end
    end)
    parts.nearbyFilter = nearby
    parts.roleFilter = roleFilter

    local groupFilter = CreateFrame("Frame", nil, header)
    groupFilter:SetSize(253, 27)
    groupFilter:SetPoint("LEFT", header, "TOPLEFT", 14, -90)
    local groupLabel = text(groupFilter, "Has roles", "GameFontHighlightSmall")
    groupLabel:SetPoint("LEFT")
    local function refreshGroupFilters()
        parts.results:SetVerticalScroll(0)
        addon.Refresh()
    end
    parts.groupRoleChecks = {}
    for index, role in ipairs(addon.roles) do
        local check = iconCheck(groupFilter, role, function() return L("Has %s", L(role.label)) end, function(self)
            groupRoleFilters[role.key] = self:GetChecked() == true or nil
            refreshGroupFilters()
        end, "Shows groups with at least one of the checked roles already filled.")
        check:SetPoint("LEFT", 57 + (index - 1) * 30, 0)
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
    end
    room.tick = room:CreateTexture(nil, "ARTWORK")
    room.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    room.tick:SetSize(14, 14)
    room.tick:SetPoint("LEFT", 4, 0)
    hover(room, "Fits me", "Shows groups with an opening for any of your selected roles. Select at least one role to use this filter.")
    parts.roomFilter = room
    parts.groupFilter = groupFilter
    parts.layoutRoleFilters = function()
        local function layout(label, checks, action, minimum, maximum)
            local labelWidth = math.min(maximum, math.max(minimum, MeasuredTextWidth(label, minimum)))
            label:SetWidth(labelWidth)
            label:SetWordWrap(false)
            for index, role in ipairs(addon.roles) do
                checks[role.key]:SetPoint("LEFT", labelWidth + 4 + (index - 1) * 28, 0)
            end
            action:SetPoint("LEFT", labelWidth + 90, 0)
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
        addon.Refresh()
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
        local function allLanguages() return not next(addon.db.searchLanguages) end
        menu:SetMinimumWidth(194)
        menu:SetScrollMode(190)
        local all = menu:CreateCheckbox(L("All languages"), allLanguages, function()
            if not next(addon.db.searchLanguages) then return end
            addon.db.searchLanguages = {}
            languageChanged()
        end)
        StyleSearchOption(all, allLanguages)
        all:SetSelectionIgnored()
        menu:CreateDivider()
        local function selected(code) return addon.db.searchLanguages[code] == true end
        for _, locale in ipairs(addon.searchLocales) do
            local option = menu:CreateCheckbox(locale[2], selected,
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
    local function hideStatusTooltip(self)
        if Tooltip():GetOwner() == self then HideTooltip() end
    end
    statusHover.ShowTooltip = function(self)
        local message = read(parts.status:GetText(), "string")
        local tooltipAge = self.receivedAt and not self.inlineAge and ResultAgeText(self.receivedAt)
        if not message or (not tooltipAge and not parts.status:IsTruncated()) then hideStatusTooltip(self); return end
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
        hideStatusTooltip(self)
    end
    statusHover:SetScript("OnLeave", leaveStatusTooltip)
    statusHover:SetScript("OnHide", leaveStatusTooltip)
    parts.statusHover = statusHover
    parts.resetFilters = button(header, "Reset filters", 88, function()
        if not parts.resetFilters:IsVisible() then return end
        if currentView == "players" then
            roleFilters = {}
            addon.db.nearbyOnly = false
        elseif currentView == "groups" then
            groupRoleFilters = {}
            addon.db.fitsMe = false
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
    window:HookScript("OnSizeChanged", function()
        LayoutTabs()
        if scroll:IsVisible() then RenderResults() end
    end)
end

local showEmbedded

local function AddNativeLauncher()
    local parent = LFGParentFrame
    TrackNativeListingPost(LFGListingFrame)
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
        viewRevision = viewRevision + 1
        HideTooltip()
        if inlineComposer then addon.EndNativeDraft() end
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
        if currentView == "settings" then OpenListingDetails() end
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

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("LFG_LIST_AVAILABILITY_UPDATE")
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
        if not InCombatLockdown() then
            if inlineComposer then addon.EndNativeDraft() else RestorePendingNativeForm() end
        end
        return
    elseif event == "PLAYER_REGEN_ENABLED" or event == "LFG_LIST_AVAILABILITY_UPDATE" then
        if not addon.db then return end
        if event == "PLAYER_REGEN_ENABLED" then addon.Refresh() end
        SearchOnFirstOpen()
    end
end)

SLASH_PARTYFINDERFOREVER1 = "/pff"
SlashCmdList.PARTYFINDERFOREVER = function(message)
    local view = type(message) == "string" and message:match("^%s*settings%s*$") and "settings" or nil
    if not LFGParentFrame or not LFGParentFrame:IsShown() then
        if not OpenNativeListing() then return end
    end
    if showEmbedded then showEmbedded(view) end
end
