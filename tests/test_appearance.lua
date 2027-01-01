local root = arg[1] or "."
local clientLanguage = "zhCN"
GetLocale = function() return clientLanguage end
local menuFontCreations, menuFontFault = 0, nil
GameFontHighlight = { GetFont = function() return "Blizzard.ttf", 11, "" end }
GameFontHighlightSmall = GameFontHighlight
function CreateFont()
    menuFontCreations = menuFontCreations + 1
    local path, size, flags
    return {
        SetFont = function(_, file, height, style)
            path, size, flags = file, height, style
            if menuFontFault == "height" then size = height + 1 end
            if menuFontFault == "effects" then flags = "OUTLINE" end
        end,
        GetFont = function() return path, size, flags end,
    }
end
local englishInvite = "Hey! Invited you for %dungeon%. %party% %needed%"
PartyFinderForeverDB = { inviteText = englishInvite, askText = "", searchLanguages = { ruRU = true }, listingComment = "备注 — сохранён" }
local addon, frames, deferred, _, _, loader = assert(loadfile(root .. "/tests/window_fixture.lua"))(root)

local function tick()
    while #deferred > 0 do table.remove(deferred, 1)() end
end

local function find(kind, value)
    for _, frame in ipairs(frames) do
        if frame.kind == kind and frame.label == value then return frame end
    end
    error("missing " .. kind .. " " .. value)
end

local function choose(dropdown, value)
    for _, option in ipairs(dropdown.options) do
        if option.label == value then option.click(option.id); dropdown:CloseMenu(); tick(); return end
    end
    error("missing option " .. value)
end

assert(addon.InterfaceLanguage() == "zhCN")
assert(addon.Translate("Choose a dungeon first.") == "请先选择地下城。")
assert(addon.ListingMessage("inviteText"):find("你好", 1, true))
assert(addon.db.inviteText == nil, "the old materialized default migrates to the localized default")
addon.db.inviteText = englishInvite
addon.InitializeSettings()
assert(addon.ListingMessage("inviteText") == englishInvite, "saved text is preserved after migration")
addon.db.inviteText = nil
assert(addon.ListingMessage("askText") == "")
find("Button", "玩家")
find("Button", "设置").scripts.OnClick()
local commentHint = find("FontString", "WoW 的备注栏不可用。")
local language = find("DropdownButton", "游戏语言")
local font = find("DropdownButton", "自动")
local sample = find("FontString", "字体预览 - 123")
local inviteEdit = find("EditBox", addon.ListingMessage("inviteText"))
local askEdit = find("EditBox", "")
do
    for _, spec in ipairs({
        { "Automatically select the first recommended dungeon", "manualDungeonSelection", true },
        { "Whisper on invite", "inviteWhisper" },
        { "New match sound", "matchSound" },
    }) do
        local caption = find("FontString", addon.Translate(spec[1]))
        local check, target = caption.parent
        for _, frame in ipairs(frames) do
            if frame.parent == check and frame.kind == "Button" then target = frame end
        end
        assert(target and target.LEFT[1] == check and target.RIGHT[1] == caption and target.height == check.height,
            "each caption is clickable from the checkbox to its translated right edge")
        local original = check:GetChecked() == true
        for _, expected in ipairs({ not original, original }) do
            target.scripts.OnClick(target)
            local stored = addon.db[spec[2]]
            if spec[3] then stored = not stored end
            assert(check:GetChecked() == expected and stored == expected)
        end
    end
end
do
    local oldTooltip, oldHide = GameTooltip, GameTooltip_Hide
    local owner, title, detail
    GameTooltip = {
        GetOwner = function() return owner end,
        SetOwner = function(_, frame) owner = frame end,
        SetText = function(_, value) title, detail = value, nil end,
        AddLine = function(_, value) detail = value end,
        Show = function() end,
    }
    GameTooltip_Hide = function() owner = nil end
    for _, pair in ipairs({ {language, "Interface language"}, {font, "Font"} }) do
        local dropdown, key = unpack(pair)
        local caption = find("FontString", addon.Translate(key))
        assert(caption.maxLines == 1 and caption.BOTTOMRIGHT[1] == dropdown, "menu titles cannot overlap")
        local label = dropdown.Text
        label:SetText(dropdown.label)
        dropdown.scripts.OnEnter(dropdown)
        assert(not owner)
        caption.truncated = true
        dropdown.scripts.OnEnter(dropdown)
        assert(owner == dropdown and title == caption:GetText() and detail == dropdown.label)
        caption.truncated = false
        dropdown.scripts.OnLeave(dropdown)
        assert(not owner)
        label.truncated = true
        dropdown.scripts.OnEnter(dropdown)
        assert(owner == dropdown)
        dropdown:OpenMenu()
        assert(not owner)
        dropdown.scripts.OnEnter(dropdown)
        assert(not owner, "a dropdown tooltip cannot overlap its open menu")
        dropdown:CloseMenu()
        label.truncated = false
    end
    local hint = find("FontString", addon.Translate("When off, only your manually picked dungeons stay selected."))
    assert(hint.maxLines == 1)
    local checkbox = find("FontString", addon.Translate("Automatically select the first recommended dungeon")).parent
    local expectedHint = hint:GetText()
    language:OpenMenu()
    for _, option in ipairs(language.options) do
        if option.id == "koKR" then option.enter(); break end
    end
    tick()
    language:CloseMenu()
    assert(hint:GetText() ~= expectedHint)
    checkbox.scripts.OnEnter(checkbox)
    tick()
    assert(owner == checkbox and detail:find(expectedHint, 1, true),
        "leaving a language preview must not mix two languages in an open hint")
    checkbox.scripts.OnLeave(checkbox)
    GameTooltip, GameTooltip_Hide = oldTooltip, oldHide
end
do
    local reset = find("Button", addon.Translate("Reset"))
    reset:SetNormalFontObject(GameFontHighlight)
    local caption = reset:GetFontString()
    local row = reset.width + inviteEdit.width
    function caption:GetUnboundedStringWidth() return 85 end
    loader.scripts.OnEvent(loader, "ADDON_LOADED", "AntraktFonts")
    assert(reset.width >= 95 and reset.width + inviteEdit.width == row, "a long Reset label must fit the settings row")
    function caption:GetUnboundedStringWidth() return 1000 end
    loader.scripts.OnEvent(loader, "ADDON_LOADED", "AntraktFonts")
    assert(inviteEdit.width >= 240 and reset.width + inviteEdit.width == row)
    caption.GetUnboundedStringWidth = nil
    loader.scripts.OnEvent(loader, "ADDON_LOADED", "AntraktFonts")
    assert(reset.width == 72 and askEdit.width == inviteEdit.width)
end
font:OpenMenu()
assert(#font.options == 2 and font.options[2].title and addon.BaselineFont() == nil)
font:CloseMenu()
language:OpenMenu()
for _, option in ipairs(language.options) do
    if option.id == "ruRU" or option.id == "koKR" or option.id == "zhTW" then
        assert(option.label:find("%a"), "other scripts need a readable choice without the shared font")
    elseif option.id == "zhCN" then
        assert(option.label == "简体中文", "the game language keeps its native name")
    end
end
language:CloseMenu()

do
    local players = find("Button", addon.Translate("Players"))
    local function preview()
        language:OpenMenu()
        for _, option in ipairs(language.options) do
            if option.id == "koKR" then option.enter(); break end
        end
        tick()
        assert(addon.Translate("Settings") ~= addon.TranslateCommitted("Settings"))
        language:CloseMenu()
    end
    preview()
    font:OpenMenu()
    tick()
    assert(font.options[1].label == addon.TranslateCommitted("Automatic")
        and font.options[2].label == addon.TranslateCommitted("Install or enable Antrakt Fonts for more choices."),
        "opening fonts before the deferred repaint must not capture the hover language")
    font:CloseMenu()
    preview()
    language:OpenMenu()
    tick()
    assert(language.options[1].label == addon.TranslateCommitted("Game language"))
    language:CloseMenu()
    preview()
    players.scripts.OnClick()
    local filter = find("DropdownButton", "RU")
    filter:OpenMenu()
    tick()
    assert(filter.options[1].label == addon.TranslateCommitted("All languages"))
    filter:CloseMenu()
    find("Button", "设置").scripts.OnClick()
end

local function fontRecord(id, name, scripts)
    scripts.id, scripts.name, scripts.file = id, name, id .. ".ttf"
    scripts.path = "Interface\\AddOns\\AntraktFonts\\fonts\\" .. scripts.file
    return scripts
end
local baseline = { id = "antrakt-ui-sans", name = "Antrakt UI Sans", file = "AntraktUISans.ttf",
    path = "Interface\\AddOns\\AntraktFonts\\fonts\\AntraktUISans.ttf" }
addon.db.interfaceFont = baseline.id
assert(addon.SelectedFont() == nil and addon.db.interfaceFont == baseline.id, "an absent provider keeps the saved selection")
local cjk = fontRecord("cjk", "CJK sample", { latin = true, hans = true })
local roman = fontRecord("roman", "Roman sample", { latin = true, cyrillic = true })
AntraktFonts = { GetCatalog = function() return { formatMajor = 1, fonts = { cjk, roman }, baseline = baseline } end }
font:OpenMenu()
loader.scripts.OnEvent(loader, "ADDON_LOADED", "AntraktFonts")
assert(not font:IsMenuOpen(), "a late provider must retire the old menu that says to install it")
assert(addon.SelectedFont().path == baseline.path and inviteEdit:GetFont() == baseline.path,
    "an existing saved universal font switches to the provider when it loads")
addon.db.interfaceFont = nil
addon.RefreshAppearance()
local gallery, calls
calls = 0
AntraktFonts.OpenPicker = function(options) gallery = options; return true end
AntraktFonts.SupportsLocale = function(id, code) calls = calls+1; return id == cjk.id and code == "zhCN" end
addon.RefreshAppearance()
font:OpenMenu()
choose(font, "Antrakt Fonts...")
assert(calls > 0 and gallery.locale == "zhCN" and #gallery.choices == 2)
assert(not gallery.onSelect(roman.path, roman.id) and not gallery.onSelect(cjk.path, roman.id))
assert(addon.db.interfaceFont == nil)
assert(gallery.onSelect(cjk.path, cjk.id) and addon.db.interfaceFont == cjk.id)
tick()
assert(not gallery.onSelect(baseline.path, baseline.id))
AntraktFonts.OpenPicker, AntraktFonts.SupportsLocale = nil, nil
addon.db.interfaceFont = nil
addon.RefreshAppearance()
font:OpenMenu()
assert(#font.options == 3 and font.options[3].label == cjk.name)
font.options[3].enter()
assert(inviteEdit:GetFont() == "Blizzard.ttf", "menu callbacks must not repaint live widgets")
tick()
assert(sample:GetFont() == cjk.path and addon.db.interfaceFont == nil)
assert(inviteEdit:GetFont() == cjk.path, "hover previews the font on settings controls")
font.options[2].enter()
font.options[3].leave()
tick()
assert(inviteEdit:GetFont() == addon.BaselineFont().path, "a stale leave cannot undo the next hover")
font.options[2].leave()
tick()
assert(inviteEdit:GetFont() == "Blizzard.ttf" and addon.db.interfaceFont == nil)
font.options[3].enter()
local previousOption = font.options[3]
font:CloseMenu()
tick()
assert(sample:GetFont() ~= cjk.path)
assert(inviteEdit:GetFont() == "Blizzard.ttf")
previousOption.enter()
tick()
assert(inviteEdit:GetFont() == "Blizzard.ttf", "a closed menu cannot start a preview")
font:OpenMenu()
font.options[3].enter()
choose(font, cjk.name)
assert(sample:GetFont() == cjk.path and addon.db.interfaceFont == cjk.id)
assert(inviteEdit:GetFont() == cjk.path)
font:OpenMenu()
font.options[1].enter()
tick()
assert(inviteEdit:GetFont() == "Blizzard.ttf" and addon.db.interfaceFont == cjk.id)
font:CloseMenu()
tick()
assert(inviteEdit:GetFont() == cjk.path, "closing the preview of Automatic restores the saved font")
do
    local original = addon.db.askText
    local value = "Привет ⚔"
    local queries = 0
    AntraktFonts.SupportsText = function(id, text)
        queries = queries + 1
        return text == value and id == cjk.id
    end
    askEdit:SetText(value)
    askEdit.scripts.OnTextChanged(askEdit, true)
    assert(askEdit:GetFont() == cjk.path, "keep a chosen face that covers symbols missing from the baseline")
    loader.scripts.OnEvent(loader, "ADDON_LOADED", "AntraktFonts")
    assert(askEdit:GetFont() == cjk.path and addon.db.askText == value)
    local before = queries
    local name = CreateFrame("FontString")
    addon.TrackFont(name)
    for _ = 1, 50 do addon.PaintContentFont(name, "Игрок") end
    assert(queries == before and name:GetFont() == baseline.path, "redrawing cards must not scan every glyph")
    local originalAccess, originalSecret = canaccessvalue, issecretvalue
    for _, mode in ipairs({ "restricted", "secret" }) do
        local blocked = "unavailable input"
        canaccessvalue = function(input) return mode ~= "restricted" or input ~= blocked end
        issecretvalue = function(input) return mode == "secret" and input == blocked end
        askEdit:SetText(blocked)
        askEdit.scripts.OnTextChanged(askEdit, true)
        assert(addon.db.askText == value and addon.ListingMessage("askText") == value and queries == before,
            "an unreadable edit must not change the message or probe a third-party font")
        assert(addon.Read(blocked, "string") == nil and addon.NeedsContentFont(blocked))
    end
    canaccessvalue, issecretvalue = originalAccess, originalSecret
    askEdit:SetText("Comment: |Kt874|k")
    askEdit.scripts.OnTextChanged(askEdit, true)
    assert(askEdit:GetFont() == baseline.path and before == queries, "never probe protected content")
    AntraktFonts.SupportsText = function() error("unavailable") end
    askEdit:SetText(value)
    askEdit.scripts.OnTextChanged(askEdit, true)
    assert(askEdit:GetFont() == baseline.path)
    AntraktFonts.SupportsText = nil
    askEdit:SetText(original)
    askEdit.scripts.OnTextChanged(askEdit, true)
end
inviteEdit:SetText("Ready? 전사 — 龍 — Игрок")
inviteEdit.scripts.OnTextChanged(inviteEdit, true)
assert(inviteEdit:GetFont() == addon.BaselineFont().path, "custom templates use the mixed-script fallback")
find("Button", "重置").scripts.OnClick()
assert(inviteEdit:GetFont() == cjk.path and addon.db.inviteText == nil, "reset restores the compatible font")

local mixed = CreateFrame("FontString")
addon.TrackFont(mixed)
addon.SetAppearancePreview(nil, fontRecord("decorative", "Decorative", { cyrillic = true, hans = true, hant = true }))
for _, value in ipairs({ "Сандэй", "Júlia", "Αθηνά", "전사", "龍", "カナ", "Hunter |Kt874|k" }) do
    addon.PaintContentFont(mixed, value)
    assert(mixed:GetFont() == addon.BaselineFont().path, value)
end
addon.SetAppearancePreview(nil)
addon.PaintContentFont(mixed, "Mage — 장군 — 龍 — Игрок")
assert(mixed:GetFont() == addon.BaselineFont().path)
addon.PaintContentFont(mixed, "Mage")
assert(mixed:GetFont() == cjk.path, "a pooled label returns to the selected font")
addon.PaintContentFont(mixed, "Comment: |Kt874|k")
assert(mixed:GetFont() == addon.BaselineFont().path, "protected comments use the widest font without decoding the token")

local tooltipLine = CreateFrame("FontString")
addon.TrackFont(tooltipLine, true)
addon.PaintContentFont(tooltipLine, "Игрок")
assert(tooltipLine:GetFont() == baseline.path)
tooltipLine:SetFont("Blizzard.ttf", 11, "")
addon.PaintContentFont(tooltipLine, "龍")
assert(tooltipLine:GetFont() == baseline.path, "a reused tooltip line recovers its font after a native reset")
addon.PaintContentFont(tooltipLine, "Hunter")
assert(tooltipLine:GetFont() == cjk.path, "reused tooltip lines still switch back to the selected font")

addon.SetAppearancePreview(nil, false)
local numeric = CreateFrame("FontString")
numeric:SetFont(44679, 11, "")
addon.TrackFont(numeric)
addon.PaintContentFont(numeric, "Дима")
assert(numeric:GetFont() == addon.BaselineFont().path, "numeric FontAsset participates in fallback")
addon.PaintContentFont(numeric, "Mage")
assert(numeric:GetFont() == 44679, "pooled label restores original numeric FontAsset")
rejectedTestFont = addon.BaselineFont().path
addon.PaintContentFont(numeric, "Дима")
assert(numeric:GetFont() == 44679, "a temporarily unavailable baseline leaves the native face intact")
rejectedTestFont = nil
addon.PaintContentFont(numeric, "Дима")
assert(numeric:GetFont() == addon.BaselineFont().path, "a later repaint retries a failed font load")
rejectedTestFont = 44679
addon.PaintContentFont(numeric, "Mage")
assert(numeric:GetFont() == addon.BaselineFont().path, "failed native restore retains the readable face")
rejectedTestFont = nil
addon.PaintContentFont(numeric, "Mage")
assert(numeric:GetFont() == 44679, "a later repaint retries a failed automatic restore")
do
    local originalTime, now = GetTime, 10
    GetTime = function() return now end
    addon.PaintContentFont(numeric, "Дима")
    rejectedTestFont = 44679
    for i = 1, 2 do addon.PaintContentFont(numeric, "Mage") end
    rejectedTestFont = nil
    now = now + 2
    addon.PaintContentFont(numeric, "Rogue")
    assert(numeric:GetFont() == 44679, "temporary native failures cannot permanently pin the fallback")
    local line = CreateFrame("FontString")
    addon.TrackFont(line, true)
    local get = line.GetFont
    line.GetFont = function() return "cold", nil, "" end
    for i = 1, 2 do addon.PaintContentFont(line, "龍") end
    line.GetFont = get
    now = now + 2
    addon.PaintContentFont(line, "한국어")
    assert(line:GetFont() == baseline.path, "a reused tooltip recovers after temporary unreadable metrics")
    GetTime = originalTime
end

do
    local edit = CreateFrame("EditBox")
    local nativeSet = edit.SetFont
    local style = "MONOCHROME, THICKOUTLINE"
    edit:SetFont("Blizzard.ttf", 12, style)
    addon.TrackFont(edit)
    for _, wrong in ipairs({
        { "Other.ttf", 12, style }, { baseline.path, 12.02, style }, { baseline.path, math.huge, style },
        { baseline.path, 12, "THICKOUTLINE" }, { baseline.path, 12, style .. ", UNKNOWN" },
        { baseline.path, 12, "THICKOUTLINE,,MONOCHROME" },
    }) do
        edit.SetFont = function(self, path, size, flags)
            if path == baseline.path then return nativeSet(self, unpack(wrong)) end
            return nativeSet(self, path, size, flags)
        end
        assert(not addon.PaintFont(edit, baseline), "a successful return cannot override a mismatched font readback")
        local path, size, flags = edit:GetFont()
        assert(path == "Blizzard.ttf" and size == 12 and flags == style, "restore the original after a partial change")
    end
    edit.SetFont = function(self, path, size)
        nativeSet(self, path:upper():gsub("\\", "/"), size + 0.005, "OUTLINE,THICKOUTLINE, MONOCHROME")
    end
    assert(addon.PaintFont(edit, baseline), "effective face, height and effects matter even with a nil setter return")
    edit.SetFont = nativeSet
    assert(addon.PaintFont(edit, nil))

    local attempts, timers = 0, #deferred
    edit.SetFont = function(self, path, ...)
        if path ~= baseline.path then return nativeSet(self, path, ...) end
        attempts = attempts + 1
        if attempts < 5 then addon.PaintContentFont(self, "龍") end
        return true -- a cold file can leave the previous face in place
    end
    for _ = 1, 25 do addon.PaintContentFont(edit, "龍") end
    assert(attempts == 2 and #deferred == timers and edit:GetFont() == "Blizzard.ttf",
        "retry a missing file once on repaint without recursive attempts or timers")
    edit.SetFont = nativeSet
    addon.SetAppearancePreview(nil)
    assert(edit:GetFont() == baseline.path, "a new appearance pass can recover a previously missing file")
    addon.SetAppearancePreview(nil, false)
end

do
    for _, kind in ipairs({ "FontString", "EditBox" }) do
        local control = CreateFrame(kind)
        local get = control.GetFont
        control.GetFont = function() return "cold", nil, "" end
        addon.TrackFont(control)
        addon.PaintContentFont(control, "Игрок 龍")
        assert(get(control) == "Blizzard.ttf", "wait for the original metrics before setting any face")
        control.GetFont = get
        if kind == "FontString" then
            addon.PaintContentFont(control, "Игрок 龍")
        else
            addon.SetAppearancePreview(nil, cjk)
        end
        assert(control:GetFont() == baseline.path, "cold " .. kind .. " must recover on repaint or preview")
        addon.SetAppearancePreview(nil, false)
        addon.PaintContentFont(control, "Mage")
        assert(control:GetFont() == "Blizzard.ttf", "restore the original face after a cold start")
    end
end

local inherited = CreateFrame("FontString")
local inheritedFont = {}
inherited.IsObjectType = function(_, kind) return kind == "FontString" end
inherited.GetFont = function(self) return self.fontPath, 11, "" end
inherited.GetFontObject = function() return inheritedFont end
inherited.SetFontObject = function(self, object)
    assert(object == inheritedFont)
    self.fontPath = nil
end
addon.TrackFont(inherited)
addon.PaintContentFont(inherited, "Дима")
assert(inherited:GetFont() == addon.BaselineFont().path)
addon.PaintContentFont(inherited, "Mage")
assert(inherited:GetFont() == nil, "restores inherited FontString without touching EditBox FontObject")
addon.SetAppearancePreview(nil)
assert(mixed:GetFont() == addon.BaselineFont().path, "menu repaint preserves the safe font on Unicode")

local function dungeonHeaderFace()
    local dropdown = find("DropdownButton", "Scarlet Graveyard")
    addon.SetAppearancePreview("ruRU")
    dropdown:OpenMenu()
    local option, row = dropdown.options[1], CreateFrame("Button")
    row.fontString = row:CreateFontString()
    row.AttachTexture = row.CreateTexture
    local header = row:CreateFontString()
    function row:AttachFontString() return header end
    function header:SetFontObject(face) self.activeFace = face end
    option.initializer(row, option)
    option.resetter(row)
    dropdown:CloseMenu()
    addon.SetAppearancePreview(nil)
    return header.activeFace
end
for _, fault in ipairs({ "height", "effects" }) do
    menuFontFault = fault
    addon.RefreshAppearance()
    language:OpenMenu()
    for _, row in ipairs(language.options) do
        if row.id == "ruRU" then
            assert(row.label == "Russian", "use a readable label if the menu rejected the shared face")
        end
    end
    local option, row = language.options[2], CreateFrame("Frame")
    row.fontString = row:CreateFontString()
    function row.fontString:SetFontObject(face) self.activeFace = face end
    option.initializer(row, option)
    assert(not row.fontString.activeFace, "a menu font with the wrong " .. fault .. " must leave the native face intact")
    language:CloseMenu()
    assert(dungeonHeaderFace() == GameFontHighlightSmall, "a rejected font cannot be used for dungeon counts")
end
menuFontFault = nil
addon.RefreshAppearance()
assert(dungeonHeaderFace():GetFont() == baseline.path, "a validated multilingual face can show dungeon counts")
language:OpenMenu()
assert(menuFontCreations == 1, "SimpleFont:SetFont succeeds without returning a value")
local russian
for _, option in ipairs(language.options) do
    if option.label == "Русский" then russian = option; break end
end
assert(russian)
local russianRow = CreateFrame("Frame")
russianRow.fontString = russianRow:CreateFontString()
russianRow.fontString:SetText(russian.label)
function russianRow.fontString:SetFontObject(font) self.activeFace = font end
function russianRow.fontString:SetTextToFit(value)
    assert(value == russian.label)
    self.sizedFace = self.activeFace
end
russian.initializer(russianRow, russian)
assert(russianRow.fontString.sizedFace and russianRow.fontString.sizedFace == russianRow.fontString.activeFace,
    "measure the menu text after switching to the multilingual face")
russian.resetter(russianRow)
do
    local expected = { enUS=47.5, deDE=53.6, koKR=37.95 }
    for _, option in ipairs(language.options) do
        local measured = expected[option.id]
        if measured then
            local rows = {}
            for _, original in ipairs({ 0, 61 }) do
                local row = CreateFrame("Frame")
                local label = row:CreateFontString()
                row.fontString, row.originalWidth = label, original
                label:SetText(option.label)
                function label:GetUnboundedStringWidth() return measured end
                function label:SetTextToFit() self:SetWidth(math.floor(measured)) end
                label:SetWidth(original)
                local total = option.initializer(row, option)
                assert(label:GetWidth() >= measured + 1 and total >= label:GetWidth() + 30,
                    "leave room for the last character in " .. option.label)
                assert(option.initializer(row, option) == total, "repainting an open menu must not grow a row")
                rows[#rows + 1] = row
            end
            for index = #rows, 1, -1 do
                local row = rows[index]
                option.resetter(row)
                assert(row.fontString:GetWidth() == row.originalWidth, "menu width leaked to the next owner")
            end
        end
    end
end
local savedMessage = addon.ListingMessage("inviteText")
russian.enter()
assert(addon.Translate("Settings") == "设置")
tick()
find("Button", "Настройки")
assert(commentHint:GetText() == "Поле комментария WoW недоступно.")
assert(addon.InterfaceLanguage() == "zhCN" and addon.db.interfaceLanguage == nil)
assert(inviteEdit:GetText() == savedMessage and addon.ListingMessage("inviteText") == savedMessage)
assert(sample:GetFont() == addon.BaselineFont().path)
language:CloseMenu()
tick()
find("Button", "设置")
assert(commentHint:GetText() == "WoW 的备注栏不可用。")
assert(sample:GetFont() == cjk.path)

do
    local heading = find("FontString", addon.Translate("Interface language"))
    local hint = find("FontString", addon.Translate("When off, only your manually picked dungeons stay selected."))
    local reset = find("Button", addon.Translate("Reset")):GetFontString()
    local sound = find("FontString", addon.Translate("New match sound"))
    local whisper = find("FontString", addon.Translate("Whisper on invite"))
    local pane = hint.parent
    local formerWidth = pane.width
    pane:SetWidth(430)
    reset:SetText(addon.Translate("Reset"))
    for _, label in ipairs({ heading, hint, reset, sound }) do
        function label:GetUnboundedStringWidth() return self:GetFont() == cjk.path and 450 or 80 end
    end
    function whisper:GetUnboundedStringWidth() return 75 end
    loader.scripts.OnEvent(loader, "ADDON_LOADED", "AntraktFonts")
    assert(heading:GetFont() == "Blizzard.ttf" and hint:GetFont() == "Blizzard.ttf"
        and reset:GetFont() == "Blizzard.ttf", "show long settings headings, help and actions in full")
    assert(sound:GetFont() == "Blizzard.ttf" and whisper:GetFont() == cjk.path,
        "only the clipped checkbox caption should switch to a narrower font")
    assert(sample:GetFont() == cjk.path, "keep the actual sample in the selected font")
    local function resize(event)
        for _, frame in ipairs(frames) do
            if frame.events and frame.events[event] then frame.scripts.OnEvent(frame, event) end
        end
    end
    local width, message = 174, inviteEdit:GetText()
    function sound:GetUnboundedStringWidth() return self:GetFont() == cjk.path and width or 80 end
    language:OpenMenu()
    local menuLayouts = 0
    language.menu = { ReinitializeAll = function() menuLayouts = menuLayouts + 1 end }
    resize("DISPLAY_SIZE_CHANGED")
    resize("UI_SCALE_CHANGED")
    width = 165
    tick()
    assert(sound:GetFont() == cjk.path, "wait for the new glyph widths before fitting the same label")
    assert(menuLayouts == 1, "reflow the open menu once per frame without recreating the options")
    width = 174
    resize("UI_SCALE_CHANGED")
    tick()
    assert(sound:GetFont() == "Blizzard.ttf" and language:IsMenuOpen() and inviteEdit:GetText() == message,
        "resizing must preserve the open menu and message")
    language:CloseMenu()
    pane:Hide()
    width = 165
    resize("DISPLAY_SIZE_CHANGED")
    tick()
    pane:Show()
    assert(menuLayouts == 2, "a closed menu must not be laid out again")
    language.menu = nil
    assert(sound:GetFont() == cjk.path, "a hidden pane must measure again when shown")
    pane.width = formerWidth
    sound.GetUnboundedStringWidth, whisper.GetUnboundedStringWidth = nil, nil
    heading.GetUnboundedStringWidth, hint.GetUnboundedStringWidth, reset.GetUnboundedStringWidth = nil, nil, nil
    loader.scripts.OnEvent(loader, "ADDON_LOADED", "AntraktFonts")
    assert(sound:GetFont() == cjk.path, "recheck the checkbox when font metrics change")

    find("Button", addon.Translate("Players")).scripts.OnClick()
    local list = find("Button", addon.Translate("List Me"))
    local action = list:GetFontString()
    action:SetText(list:GetText())
    local measure = 50
    function action:GetUnboundedStringWidth() return self:GetFont() == cjk.path and measure or 45 end
    addon.Refresh()
    assert(list:IsVisible() and action:GetFont() == cjk.path)
    measure = 120
    resize("UI_SCALE_CHANGED")
    tick()
    assert(action:GetFont() == "Blizzard.ttf", "fit the listing action even without a new search")
    measure = 50
    resize("DISPLAY_SIZE_CHANGED")
    tick()
    assert(action:GetFont() == cjk.path, "restore the selected font when the action fits again")
    action.GetUnboundedStringWidth = nil
    find("Button", addon.Translate("Settings")).scripts.OnClick()
end

do
    local findRoles = find("FontString", addon.Translate("Find roles"))
    local myRoles = find("FontString", addon.Translate("My roles"))
    local wide, writes, set = true, 0, findRoles.SetFont
    function findRoles:GetUnboundedStringWidth()
        return wide and self:GetFont() == cjk.path and 105 or 46
    end
    function findRoles:SetFont(...)
        writes = writes + 1
        return set(self, ...)
    end
    function myRoles:GetUnboundedStringWidth() return 55 end
    addon.Refresh()
    assert(findRoles:GetFont() == "Blizzard.ttf" and myRoles:GetFont() == cjk.path,
        "an oversized role caption needs a readable face without changing the others")
    local first = writes
    for _ = 1, 25 do addon.Refresh() end
    assert(writes == first, "repeated refreshes must not switch between the two fonts")
    wide = false
    addon.RefreshAppearance()
    addon.Refresh()
    assert(findRoles:GetFont() == cjk.path, "retry the preferred face when its metrics change")
    findRoles.GetUnboundedStringWidth, findRoles.SetFont, myRoles.GetUnboundedStringWidth = nil, nil, nil
end

do
    addon.SetAppearancePreview("ruRU", roman)
    local label = CreateFrame("FontString")
    addon.TrackFont(label)
    label:SetText("Записать группу")
    function label:GetUnboundedStringWidth() return self:GetFont() == roman.path and 135 or 78 end
    rejectedTestFont = baseline.path
    addon.FitCaption(label, 92)
    rejectedTestFont = nil
    addon.FitCaption(label, 92)
    assert(label:GetFont() == baseline.path, "a failed fallback must recover for the same translated caption")
    addon.FitCaption(label, 150)
    assert(label:GetFont() == roman.path, "more space restores the preferred face")
    addon.FitCaption(label, 92)
    label:SetText("Снять")
    label.GetUnboundedStringWidth = function() return 55 end
    addon.FitCaption(label, 92)
    assert(label:GetFont() == roman.path, "a shorter action must not inherit the previous fallback")
    addon.SetAppearancePreview(nil)
end

do
    addon.SetAppearancePreview("ruRU", roman)
    local label = CreateFrame("FontString")
    addon.TrackFont(label)
    local cold, attempts = false, 0
    function label:GetUnboundedStringWidth()
        attempts = attempts + 1
        if self:GetFont() == roman.path then return 74 end
        if not cold then return 120 end
    end
    for _, mode in ipairs({ "rejected", "cold" }) do
        label:SetText(mode)
        cold = mode == "cold"
        if not cold then rejectedTestFont = baseline.path end
        addon.FitCaption(label, 50)
        rejectedTestFont, cold = nil, false
        addon.FitCaption(label, 50)
        assert(label:GetFont() == roman.path, "retry the width comparison after " .. mode .. " fallback")
        local settled = attempts
        for _ = 1, 25 do addon.FitCaption(label, 50) end
        assert(settled == attempts)
    end
    addon.SetAppearancePreview(nil)
end

-- A tab click can precede the timer that restores the language after a hover.
for _, tab in ipairs({ "Players", "Groups" }) do
    language:OpenMenu()
    for _, option in ipairs(language.options) do
        if option.label == "Русский" then option.enter(); break end
    end
    tick()
    local target = find("Button", addon.Translate(tab))
    language:CloseMenu()
    target.scripts.OnClick()
    tick()
    assert(addon.Translate("Settings") == "设置")
    if tab == "Players" then
        find("Button", addon.Translate("Nearby only"))
        -- The client creates a separate named tooltip with reusable text regions.
        local nativeCreate = CreateFrame
        local tooltip, options
        for _, frame in ipairs(frames) do
            if frame.template == "LFGOptionsButton" and frame:IsVisible() then options = frame end
        end
        function GameTooltip:GetName() return "GameTooltip" end
        function CreateFrame(kind, name, ...)
            local frame = nativeCreate(kind, name, ...)
            if kind == "GameTooltip" then
                assert(not tooltip and name == "LFGPartyFinderTooltip")
                tooltip = frame
                function frame:SetOwner(owner) self.owner = owner end
                function frame:GetOwner() return self.owner end
                function frame:NumLines() return self.lines end
                function frame:AddLine(text)
                    self.lines = self.lines + 1
                    local key = name .. "TextLeft" .. self.lines
                    _G[key] = _G[key] or self:CreateFontString()
                    _G[key]:SetText(text)
                end
                function frame:SetText(text) self.lines = 0; self:AddLine(text) end
            end
            return frame
        end
        local saved = addon.db.listingComment
        addon.db.listingComment = "龍 | Игрок"
        options.scripts.OnEnter(options)
        local line = LFGPartyFinderTooltipTextLeft2
        assert(tooltip:GetOwner() == options and line:GetText() == "龍 || Игрок" and line:GetFont() == baseline.path)
        options.scripts.OnLeave(options)
        assert(not tooltip:IsShown())
        addon.db.listingComment = "Hello"
        options.scripts.OnEnter(options)
        assert(line:GetText() == "Hello" and line:GetFont() == cjk.path, "a pooled line returns to the selected font")
        options.scripts.OnLeave(options)
        addon.db.listingComment = saved
        CreateFrame = nativeCreate
    end
    find("FontString", addon.Translate("My roles"))
    find("Button", "设置").scripts.OnClick()
    tick()
end

language:OpenMenu()
local previousFont = addon.db.interfaceFont
for _, option in ipairs(language.options) do
    if option.id == "ruRU" then option.click(option.id); break end
end
language:CloseMenu()
gallery = nil
AntraktFonts.OpenPicker = function(options) gallery = options; return true end
font:OpenMenu()
for _, option in ipairs(font.options) do
    assert(option.label ~= cjk.name, "the menu cannot offer the previous language's fonts even within one frame")
    if option.label == "Antrakt Fonts..." then option.click() end
end
assert(not gallery, "a pending locale change cannot open a gallery with callbacks about to expire")
AntraktFonts.OpenPicker = nil
tick()
assert(addon.db.interfaceFont == previousFont)
assert(not font:IsMenuOpen(), "a stale catalog cannot open the gallery with expired choices")
font:CloseMenu()
assert(addon.InterfaceLanguage() == "ruRU")
assert(sample:GetFont() == addon.BaselineFont().path)
assert(inviteEdit:GetText() == addon.ListingMessage("inviteText"))
find("Button", "Настройки")
assert(sample:GetFont() ~= cjk.path and addon.db.interfaceFont == cjk.id)
assert(addon.db.searchLanguages.ruRU and addon.db.listingComment == "备注 — сохранён")
assert(askEdit:GetText() == "" and addon.db.askText == "" and addon.ListingMessage("askText") == "",
    "an intentionally blank join message stays blank across migration and a language change")

do
    language:OpenMenu()
    language.options[1].enter()
    tick()
    assert(sample:GetFont() == cjk.path)
    language:CloseMenu()
    font:OpenMenu()
    local row = CreateFrame("Frame")
    row.fontString = row:CreateFontString()
    row.AttachTexture = row.CreateTexture
    function row.fontString:SetFontObject(face) self.activeFace = face end
    local automatic = font.options[1]
    automatic.initializer(row, automatic)
    tick()
    assert(automatic.label == addon.TranslateCommitted("Automatic") and row.fontString.activeFace
        and row.fontString.activeFace:GetFont() == baseline.path and sample:GetFont() == baseline.path,
        "both text and script coverage follow the saved language in a new menu")
    font:CloseMenu()
end

language:OpenMenu()
local russianInvite = addon.ListingMessage("inviteText")
language.options[1].enter()
tick()
assert(sample:GetFont() == cjk.path and inviteEdit:GetText() == russianInvite)
assert(language.Text:GetFont() == baseline.path and font.Text:GetFont() == baseline.path,
    "language previews keep the saved Russian dropdown labels readable")
assert(inviteEdit:GetFont() == baseline.path, "a Chinese preview must not put a Chinese-only font on the Russian template")
language.options[1].leave()
tick()
assert(inviteEdit:GetFont() == baseline.path)
choose(language, "Язык игры")
assert(addon.InterfaceLanguage() == "zhCN" and addon.db.interfaceLanguage == nil)
assert(language.Text:GetFont() == cjk.path and font.Text:GetFont() == cjk.path,
    "a committed language restores the compatible font on both dropdowns")
assert(sample:GetFont() == cjk.path)
rejectedTestFont = cjk.path
addon.RefreshAppearance()
assert(inviteEdit:GetFont() ~= cjk.path)
do
    local getTime, now = GetTime, 20
    GetTime = function() return now end
    local heading = find("FontString", addon.Translate("Settings"))
    local function reopen()
        find("Button", addon.Translate("Players")).scripts.OnClick()
        find("Button", addon.Translate("Settings")).scripts.OnClick()
    end
    rejectedTestFont = nil
    now = now + 2
    reopen()
    assert(sample:GetFont() == cjk.path and heading:GetFont() == cjk.path and inviteEdit:GetFont() == cjk.path,
        "reopening settings must retry a temporarily unavailable face for static widgets")
    local original, attempts = heading.SetFont, 0
    heading.SetFont = function(self, path, ...)
        if path == cjk.path then attempts = attempts + 1; return false end
        return original(self, path, ...)
    end
    loader.scripts.OnEvent(loader, "ADDON_LOADED", "AntraktFonts")
    assert(heading:GetFont() == "Blizzard.ttf" and addon.db.interfaceFont == cjk.id)
    for _ = 1, 5 do reopen() end
    assert(attempts == 2, "rapid tab changes must respect font backoff")
    now = now + 2
    reopen()
    assert(attempts == 3)
    heading.SetFont = original
    now = now + 2
    reopen()
    assert(heading:GetFont() == cjk.path)
    GetTime = getTime
end
AntraktFonts.GetCatalog = function() error("unavailable") end
loader.scripts.OnEvent(loader, "ADDON_LOADED", "AntraktFonts")
assert(addon.SelectedFont() == nil and addon.db.interfaceFont == cjk.id)
addon.PaintContentFont(mixed, "Mage")
assert(mixed:GetFont() == "Blizzard.ttf", "automatic font is restored on loss of the provider")
addon.PaintContentFont(mixed, "Игрок 龍")
assert(mixed:GetFont() == "Blizzard.ttf", "mixed text restores its Blizzard font if the provider is unavailable")

local traditional = fontRecord("traditional", "Traditional sample", { region = "zhTW", hant = true })
AntraktFonts.GetCatalog = function() return { formatMajor = 1, fonts = { cjk, traditional } } end
clientLanguage = "zhTW"
addon.RefreshAppearance()
assert(#addon.FontChoices() == 1 and addon.FontChoices()[1].id == traditional.id)
assert(addon.BaselineFont() == nil, "older providers still offer their existing fonts")
addon.SetAppearancePreview(nil, traditional)
addon.PaintContentFont(mixed, "Игрок 龍")
assert(mixed:GetFont() == "Blizzard.ttf", "a legacy provider's selected face is not forced onto mixed text")
addon.SetAppearancePreview(nil)

clientLanguage = "enUS"
local partial = fontRecord("partial", "Partial Latin", { latinLocales = { enUS = true, deDE = true } })
AntraktFonts.GetCatalog = function() return { formatMajor = 1, fonts = { partial }, baseline = baseline } end
addon.db.interfaceFont = partial.id
addon.RefreshAppearance()
assert(addon.EffectiveFont().path == partial.path)
addon.SetAppearancePreview("itIT")
assert(inviteEdit:GetFont() == "Blizzard.ttf", "Italian preview skips a font with only English and German coverage")
addon.SetAppearancePreview("deDE")
assert(inviteEdit:GetFont() == partial.path, "compatible language preview restores the selected font")
addon.db.interfaceLanguage = "itIT"
addon.RefreshAppearance()
assert(#addon.FontChoices() == 0 and not addon.SelectedFont())
AntraktFonts.OpenPicker = function(options) gallery = options; return true end
font:OpenMenu()
for _, option in ipairs(font.options) do
    assert(option.label ~= addon.Translate("Install or enable Antrakt Fonts for more choices."),
        "the provider is already active even when only the shared face matches both languages")
end
choose(font, "Antrakt Fonts...")
assert(gallery.locale == "itIT" and #gallery.choices == 1 and gallery.choices[1] == baseline.id)
addon.SetAppearancePreview("auto")
assert(inviteEdit:GetFont() == partial.path, "game language preview can restore a compatible saved font")
addon.SetAppearancePreview(nil)
assert(inviteEdit:GetFont() == "Blizzard.ttf" and addon.db.interfaceFont == partial.id)
addon.db.interfaceLanguage = nil
addon.db.interfaceFont = nil
addon.RefreshAppearance()

do
    local getTime, now = GetTime, 50
    GetTime = function() return now end
    loader.scripts.OnEvent(loader, "ADDON_LOADED", "AntraktFonts")
    local players = find("Button", addon.Translate("Players"))
    local settings = find("Button", addon.Translate("Settings"))
    local function expectNative()
        assert(language.label == "한국어" and language.Text:GetFont() == baseline.path and addon.InterfaceLanguage() == "koKR",
            "restore native language labels when the shared font loads")
    end
    for _, path in ipairs({ "tab", "window", "hover" }) do
        addon.db.interfaceLanguage, rejectedTestFont, menuFontFault = "koKR", baseline.path, "height"
        loader.scripts.OnEvent(loader, "ADDON_LOADED", "AntraktFonts")
        assert(language.label == "Korean" and language.Text:GetFont() == "Blizzard.ttf",
            "a file in the catalog is not proof that the selected language can be drawn")
        language:OpenMenu()
        assert(language.options[1].label == "Game language", "keep a readable way back to the client language")
        language:CloseMenu()
        if path ~= "hover" then players.scripts.OnClick() end
        if path == "window" then LFGParentFrame:Hide() end
        rejectedTestFont, menuFontFault, now = nil, nil, now + 2
        if path == "window" then SlashCmdList.PARTYFINDERFOREVER("") end
        if path == "hover" then
            language:OpenMenu()
            assert(language.options[1].label == addon.TranslateCommitted("Game language"),
                "the menu can recover its own face before a widget repaints")
            language.options[1].enter()
            tick()
            language:CloseMenu()
            tick()
        else
            settings.scripts.OnClick()
        end
        expectNative()
    end
    addon.db.interfaceLanguage = nil
    loader.scripts.OnEvent(loader, "ADDON_LOADED", "AntraktFonts")
    GetTime = getTime
end

for _, locale in ipairs(addon.searchLocales) do
    clientLanguage = locale[1]
    assert(addon.InterfaceLanguage() == locale[1])
    assert(addon.Translate("%d players found", 8):find("8", 1, true))
    for _, key in ipairs({ "Settings", "Find roles", "Listing comment", "Search failed. Try again." }) do
        assert(locale[1] == "enUS" or addon.Translate(key) ~= key, locale[1] .. " missing " .. key)
    end
    for key in pairs(addon.translations.deDE) do
        assert(locale[1] == "enUS" or addon.translations[locale[1]][key], locale[1] .. " missing " .. key)
        local args = {}
        for token in key:gmatch("%%([ds])%f[%A]") do
            args[#args + 1] = token == "d" and 1 or "test"
        end
        if #args > 0 then
            local _, count = addon.Translate(key):gsub("%%[ds]", "")
            assert(count == #args, locale[1] .. " placeholder count for " .. key)
            addon.Translate(key, unpack(args))
        end
    end
    addon.db.inviteText = nil
    assert(addon.ListingMessage("inviteText"):find("%dungeon%", 1, true))
end
clientLanguage = "unsupported"
assert(addon.InterfaceLanguage() == "enUS")

addon.db.interfaceLanguage = "unsupported"
addon.InitializeSettings()
language:OpenMenu()
local automatic = language.options[1]
assert(automatic.selected(automatic.id), "an unsupported saved locale must show the game language as selected")
language:CloseMenu()
for _, invalid in ipairs({ false, true, 12, {} }) do
    addon.db.inviteText, addon.db.askText = invalid, invalid
    addon.InitializeSettings()
    language:OpenMenu()
    choose(language, addon.InterfaceLanguage() == "ruRU" and "English" or "Русский")
    assert(inviteEdit:GetText() == addon.ListingMessage("inviteText") and askEdit:GetText() == addon.ListingMessage("askText"),
        "invalid saved templates must show the actual outgoing defaults after switching languages")
end
print("Passed automatic locale, live language switch, template preservation, font hover, catalog filtering and fallback")
