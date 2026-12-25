local root = arg[1] or "."
local clientLanguage = "zhCN"
GetLocale = function() return clientLanguage end
local menuFontCreations = 0
GameFontHighlight = { GetFont = function() return "Blizzard.ttf", 11, "" end }
function CreateFont()
    menuFontCreations = menuFontCreations + 1
    local path, size, flags
    return {
        SetFont = function(_, file, height, style) path, size, flags = file, height, style end,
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
font:OpenMenu()
assert(#font.options == 2 and font.options[2].title and addon.BaselineFont() == nil)
font:CloseMenu()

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
loader.scripts.OnEvent(loader, "ADDON_LOADED", "AntraktFonts")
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
    if tab == "Players" then find("Button", addon.Translate("Nearby only")) end
    find("FontString", addon.Translate("My roles"))
    find("Button", "设置").scripts.OnClick()
    tick()
end

language:OpenMenu()
choose(language, "Русский")
assert(addon.InterfaceLanguage() == "ruRU")
assert(sample:GetFont() == addon.BaselineFont().path)
assert(inviteEdit:GetText() == addon.ListingMessage("inviteText"))
find("Button", "Настройки")
assert(sample:GetFont() ~= cjk.path and addon.db.interfaceFont == cjk.id)
assert(addon.db.searchLanguages.ruRU and addon.db.listingComment == "备注 — сохранён")
assert(addon.ListingMessage("askText") == "")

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
addon.SetAppearancePreview("auto")
assert(inviteEdit:GetFont() == partial.path, "game language preview can restore a compatible saved font")
addon.SetAppearancePreview(nil)
assert(inviteEdit:GetFont() == "Blizzard.ttf" and addon.db.interfaceFont == partial.id)
addon.db.interfaceLanguage = nil
addon.db.interfaceFont = nil
addon.RefreshAppearance()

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
print("Passed automatic locale, live language switch, template preservation, font hover, catalog filtering and fallback")
