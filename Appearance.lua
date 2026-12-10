local addonName, addon = ...
local read = addon.Read
local fontRoot = "Interface\\AddOns\\AntraktFonts\\fonts\\"
local baseline = { id = "antrakt-ui-sans", name = "Antrakt UI Sans",
    path = "Interface\\AddOns\\" .. addonName .. "\\fonts\\AntraktUISans.ttf" }
local regional = { ruRU = "cyrillic", zhCN = "hans", zhTW = "hant", koKR = "hangul" }
local localeAliases = { enGB = "enUS" }
local translations = addon.translations
local fonts = setmetatable({}, { __mode = "k" })
local catalog, previewFont, previewLanguage

local function clientLanguage()
    local code = GetLocale and GetLocale() or "enUS"
    code = localeAliases[code] or code
    return translations[code] and code or "enUS"
end

function addon.InterfaceLanguage()
    local saved = addon.db and addon.db.interfaceLanguage
    return translations[saved] and saved or clientLanguage()
end

local function translate(locale, key, ...)
    if not key then return end
    local value = translations[locale][key] or key
    if select("#", ...) == 0 then return value end
    return value:format(...)
end

function addon.Translate(key, ...)
    return translate(previewLanguage or addon.InterfaceLanguage(), key, ...)
end

function addon.TranslateCommitted(key, ...)
    return translate(addon.InterfaceLanguage(), key, ...)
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
            result[#result + 1] = { id = font.id, name = font.name, path = font.path,
                cyrillic = font.cyrillic == true, hans = font.hans == true,
                hant = font.hant == true, hangul = font.hangul == true }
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
    if not id then return end
    if id == baseline.id then return baseline end
    for _, font in ipairs(addon.FontChoices()) do
        if font.id == id then return font end
    end
end

function addon.DefaultFont()
    local locale = previewLanguage or addon.InterfaceLanguage()
    if regional[locale] and locale ~= clientLanguage() then return baseline end
end

function addon.BaselineFont()
    return baseline
end

function addon.EffectiveFont()
    if previewFont == false then return addon.DefaultFont() end
    if previewLanguage and regional[previewLanguage] ~= regional[addon.InterfaceLanguage()] then
        return baseline
    end
    return previewFont or addon.SelectedFont() or addon.DefaultFont()
end

local function fontForText(value, font)
    if not value or font == baseline then return font end
    -- The contents of a Blizzard K-string are only available to the renderer.
    if value:find("|K[rt]%d+|k") then return baseline end
    local coverage = font or {}
    for leading, second, third in value:gmatch("([\208-\211\225-\239])([\128-\191])([\128-\191]?)") do
        local first, nextByte = leading:byte(), second:byte()
        if first < 224 then
            if not coverage.cyrillic then return baseline end
        elseif third ~= "" then
            local point = (first % 16) * 4096 + (nextByte % 64) * 64 + third:byte() % 64
            if (point >= 0x1100 and point <= 0x11FF or point >= 0x3130 and point <= 0x318F
                or point >= 0xAC00 and point <= 0xD7FF) and not coverage.hangul then
                return baseline
            end
            if (point >= 0x3400 and point <= 0x9FFF or point >= 0xF900 and point <= 0xFAFF)
                and not (coverage.hans and coverage.hant) then return baseline end
        end
    end
    return font
end

function addon.PaintFont(control, font)
    local original = fonts[control]
    if not original then return end
    local path, size, flags = control:GetFont()
    local unchangedMetrics = read(size, "number") == original.size and (read(flags, "string") or "") == original.flags
    local function apply(target)
        if target == original.path and unchangedMetrics and read(path, "string") == target then return true end
        local ok, applied = pcall(control.SetFont, control, target, original.size, original.flags)
        return ok and applied
    end
    if font then
        if apply(font.path) then return end
        local fallback = addon.DefaultFont()
        if fallback and fallback ~= font and apply(fallback.path) then return end
    end
    -- Restoring an edit box's returned FontObject can recurse inside Forever.
    apply(original.path)
end

function addon.PaintContentFont(control, value)
    local original = fonts[control]
    if not original then return end
    original.content = read(value, "string")
    local font = fontForText(original.content, addon.EffectiveFont())
    if original.contentFont ~= font then
        original.contentFont = font
        addon.PaintFont(control, font)
    end
end

function addon.TrackFont(control, previewOnly)
    if not control or fonts[control] or not control.GetFont or not control.SetFont then return end
    local path, size, flags = control:GetFont()
    if not read(path, "string") or not read(size, "number") then return end
    fonts[control] = { path = path, size = size, flags = flags or "", previewOnly = previewOnly }
    if not previewOnly then
        local font = addon.EffectiveFont()
        if font then addon.PaintFont(control, font) end
    end
end

local function ApplyFonts()
    local font = addon.EffectiveFont()
    for control, original in pairs(fonts) do
        if not original.previewOnly then
            local effective = fontForText(original.content, font)
            original.contentFont = effective
            addon.PaintFont(control, effective)
        end
    end
end

function addon.SetAppearancePreview(language, font)
    if language == "auto" then language = clientLanguage() end
    if font == previewFont and language == previewLanguage then return end
    previewFont, previewLanguage = font, language
    ApplyFonts()
end

function addon.RefreshAppearance()
    catalog, previewFont, previewLanguage = nil, nil, nil
    ApplyFonts()
end
