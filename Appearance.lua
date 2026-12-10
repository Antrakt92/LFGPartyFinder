local addonName, addon = ...
local read = addon.Read
local fontRoot = "Interface\\AddOns\\AntraktFonts\\fonts\\"
local baseline = { id = "antrakt-ui-sans", name = "Antrakt UI Sans",
    path = "Interface\\AddOns\\" .. addonName .. "\\fonts\\AntraktUISans.ttf" }
local regional = { ruRU = "cyrillic", zhCN = "hans", zhTW = "hant", koKR = "hangul" }
local localeAliases = { enGB = "enUS" }
local translations = addon.translations
local fonts = setmetatable({}, { __mode = "k" })
local catalog

local function clientLanguage()
    local code = GetLocale and GetLocale() or "enUS"
    code = localeAliases[code] or code
    return translations[code] and code or "enUS"
end

function addon.InterfaceLanguage()
    local saved = addon.db and addon.db.interfaceLanguage
    return translations[saved] and saved or clientLanguage()
end

function addon.Translate(key, ...)
    if not key then return end
    local value = translations[addon.InterfaceLanguage()][key] or key
    if select("#", ...) == 0 then return value end
    return value:format(...)
end

local function supports(font, code)
    if font.region then
        if code == "zhCN" or code == "zhTW" then
            if font.region ~= code then return false end
        elseif font.region == "zhTW" then
            return false
        end
    end
    local script = regional[code]
    if script then return font[script] == true end
    return font.latin == true or type(font.latinLocales) == "table" and font.latinLocales[code] == true
end

local function readFonts()
    local provider = rawget(_G, "AntraktFonts")
    if type(provider) ~= "table" or type(provider.GetCatalog) ~= "function" then return {} end
    local snapshot = provider.GetCatalog()
    if type(snapshot) ~= "table" or snapshot.formatMajor ~= 1 or type(snapshot.fonts) ~= "table"
        or #snapshot.fonts > 256 then return {} end
    local result, seen = {}, {}
    for _, font in ipairs(snapshot.fonts) do
        if type(font) == "table" and read(font.id, "string") and font.id ~= baseline.id and font.id:match("^[a-z0-9][a-z0-9%-]*$")
            and not seen[font.id] and read(font.name, "string") and not font.name:find("[|%c]")
            and read(font.file, "string") and font.file:match("^[A-Za-z0-9_.%-]+%.[to]tf$")
            and font.path == fontRoot .. font.file
            and supports(font, addon.InterfaceLanguage()) and supports(font, clientLanguage()) then
            seen[font.id] = true
            result[#result + 1] = { id = font.id, name = font.name, path = font.path }
        end
    end
    return result
end

function addon.FontChoices()
    if not catalog then
        local ok, available = pcall(readFonts)
        catalog = ok and available or {}
    end
    return catalog
end

function addon.SelectedFont()
    local id = addon.db and addon.db.interfaceFont
    if id == baseline.id then return baseline end
    for _, font in ipairs(addon.FontChoices()) do
        if font.id == id then return font end
    end
end

function addon.DefaultFont()
    local locale = addon.InterfaceLanguage()
    if regional[locale] and locale ~= clientLanguage() then return baseline end
end

function addon.BaselineFont()
    return baseline
end

function addon.PaintFont(control, font)
    local original = fonts[control]
    if not original then return end
    if font then
        local ok, applied = pcall(control.SetFont, control, font.path, original.size, original.flags)
        if ok and applied then return end
        local fallback = addon.DefaultFont()
        if fallback and fallback ~= font then
            ok, applied = pcall(control.SetFont, control, fallback.path, original.size, original.flags)
            if ok and applied then return end
        end
    end
    if original.object then
        control:SetFontObject(original.object)
    else
        control:SetFont(original.path, original.size, original.flags)
    end
end

function addon.TrackFont(control, object, previewOnly)
    if not control or fonts[control] or not control.GetFont or not control.SetFont then return end
    local path, size, flags = control:GetFont()
    if not read(path, "string") or not read(size, "number") then return end
    fonts[control] = { path = path, size = size, flags = flags or "", object = object, previewOnly = previewOnly }
    if not previewOnly then
        local font = addon.SelectedFont() or addon.DefaultFont()
        if font then addon.PaintFont(control, font) end
    end
end

function addon.RefreshAppearance()
    catalog = nil
    local font = addon.SelectedFont() or addon.DefaultFont()
    for control, original in pairs(fonts) do
        if not original.previewOnly then addon.PaintFont(control, font) end
    end
end
