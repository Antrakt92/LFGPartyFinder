local _, addon = ...
local read = addon.Read
local fontRoot = "Interface\\AddOns\\AntraktFonts\\fonts\\"
local baselineID, baselineFile = "antrakt-ui-sans", "AntraktUISans.ttf"
local regional = { ruRU = "cyrillic", zhCN = "hans", zhTW = "hant", koKR = "hangul" }
local localeAliases = { enGB = "enUS" }
local translations = addon.translations
local fonts = setmetatable({}, { __mode = "k" })
local catalog, sharedBaseline, clientFonts, previewFont, previewLanguage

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
    local provider = rawget(_G, "AntraktFonts")
    local test = read(provider, "table") and read(rawget(provider, "SupportsLocale"), "function")
    if test then
        local ok, supported = pcall(test, font.id, code)
        if ok and canaccessvalue(supported) and type(supported) == "boolean" then return supported end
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
    local result, byID = {}, {}
    for _, font in ipairs(snapshot.fonts) do
        if type(font) == "table" and read(font.id, "string") and font.id ~= baselineID and font.id:match("^[a-z0-9][a-z0-9%-]*$")
            and not byID[font.id] and read(font.name, "string") and not font.name:find("[|%c]")
            and read(font.file, "string") and font.file:match("^[A-Za-z0-9_.%-]+%.[to]tf$")
            and font.path == fontRoot .. font.file
            and supports(font, clientLanguage()) then
            local choice = { id = font.id, name = font.name, path = font.path, locales = {} }
            for code in pairs(translations) do
                choice.locales[code] = supports(font, code)
            end
            byID[font.id] = choice
            if choice.locales[addon.InterfaceLanguage()] then result[#result + 1] = choice end
        end
    end
    local face = read(snapshot.baseline, "table")
    if face and read(face.id, "string") == baselineID and read(face.file, "string") == baselineFile
        and read(face.path, "string") == fontRoot .. baselineFile and read(face.name, "string") == "Antrakt UI Sans" then
        return result, { id = baselineID, name = face.name, path = face.path }, byID
    end
    return result, nil, byID
end

function addon.FontChoices()
    if not catalog then
        local ok, available, face, byID = pcall(readFonts)
        catalog = ok and available or {}
        clientFonts = ok and byID or {}
        sharedBaseline = ok and face or nil
    end
    return catalog
end

function addon.SelectedFont(locale)
    local id = addon.db and addon.db.interfaceFont
    if not id then return end
    if id == baselineID then return addon.BaselineFont() end
    addon.FontChoices()
    local font = clientFonts[id]
    if font and font.locales[locale or addon.InterfaceLanguage()] then return font end
end

function addon.DefaultFont()
    local locale = previewLanguage or addon.InterfaceLanguage()
    if regional[locale] and locale ~= clientLanguage() then return addon.BaselineFont() end
end

function addon.BaselineFont()
    addon.FontChoices()
    return sharedBaseline
end

function addon.EffectiveFont()
    if previewFont == false then return addon.DefaultFont() end
    return previewFont or addon.SelectedFont(previewLanguage) or addon.DefaultFont()
end

function addon.NeedsContentFont(value)
    if not canaccessvalue(value) then return true end
    local text = read(value, "string")
    -- Coverage metadata is for interface locales. Names and comments can mix any scripts.
    -- A Blizzard K-string can conceal Unicode text until it reaches the renderer.
    return text ~= nil and (text:find("[\128-\255]") ~= nil or text:find("|K[rt]%d+|k") ~= nil)
end

local function fontAsset(value)
    local path = read(value, "string")
    if path then return path end
    local id = read(value, "number")
    if id and id > 0 and id % 1 == 0 then return id end
end

local function fontEffects(flags)
    if flags == nil then return 0 end
    if type(flags) ~= "string" or #flags > 128 then return end
    if flags:match("^%s*$") then return 0 end
    local seen = {}
    for part in (flags .. ","):gmatch("(.-),") do
        local token = part:match("^%s*(%u+)%s*$")
        if (token ~= "OUTLINE" and token ~= "THICKOUTLINE" and token ~= "MONOCHROME") or seen[token] then return end
        seen[token] = true
    end
    -- The client can report both outline bits when only THICKOUTLINE was requested.
    return (seen.THICKOUTLINE and 2 or seen.OUTLINE and 1 or 0) + (seen.MONOCHROME and 4 or 0)
end

local function readable(value)
    return canaccessvalue(value) and (not issecretvalue or not issecretvalue(value))
end

local function readFont(control)
    local ok, path, size, flags = pcall(control.GetFont, control)
    if not ok or not readable(path) or not readable(size) or not readable(flags)
        or not read(size, "number") or size <= 0 then return end
    local effects = fontEffects(flags)
    if effects then return size, fontAsset(path), effects, flags or "" end
end

local function matchesFont(control, original, target)
    local size, asset, effects = readFont(control)
    if not size or math.abs(size - original.size) > 0.01 or effects ~= original.effects then return false end
    if not target then
        local ok, object = pcall(control.GetFontObject, control)
        return ok and readable(object) and object == original.fontObject and not asset
    end
    return asset == target or type(asset) == "string" and type(target) == "string"
        and asset:gsub("/", "\\"):lower() == target:gsub("/", "\\"):lower()
end

local function applyFont(control, original, target)
    if target == original.asset and matchesFont(control, original, target) then return true end
    local ok, accepted
    if target then
        ok, accepted = pcall(control.SetFont, control, target, original.size, original.flags)
    elseif original.fontObject then
        ok = pcall(control.SetFontObject, control, original.fontObject)
    end
    -- A setter can leave the old face or only change part of the style.
    return ok and readable(accepted) and accepted ~= false and matchesFont(control, original, target)
end

function addon.ApplyMenuFont(control, reference, path)
    local size, _, effects, flags = readFont(reference)
    if not size then return false end
    -- SimpleFont:SetFont has no return value on Forever. Verify the resulting face before using it on a row.
    return applyFont(control, { size = size, flags = flags, effects = effects }, path)
end

local function captureOriginal(control, original)
    local size, asset, effects, flags = readFont(control)
    if not size then return false end
    -- Some FontStrings inherit their face without a concrete asset. Edit boxes
    -- always restore via SetFont to avoid the Forever SetFontObject recursion.
    if not asset and control.IsObjectType and control:IsObjectType("FontString") and control.GetFontObject then
        local ok, object = pcall(control.GetFontObject, control)
        if ok and readable(object) and object ~= control then original.fontObject = object end
    end
    if not asset and not original.fontObject then return false end
    original.asset, original.size, original.flags, original.effects = asset, size, flags, effects
    return true
end

function addon.PaintFont(control, font)
    local original = fonts[control]
    if not original or original.painting then return false end
    if not original.size and not captureOriginal(control, original) then return false end
    original.painting = true
    local applied = applyFont(control, original, font and font.path or original.asset)
    if font and not applied then
        local fallback = addon.DefaultFont()
        if not fallback or fallback.path == font.path or not applyFont(control, original, fallback.path) then
            applyFont(control, original, original.asset)
        end
    end
    original.painting = nil
    return applied
end

local function ApplyTrackedFont(control, original, font)
    if original.painting then return end
    if original.contentFont ~= font then original.failures = 0 end
    -- One immediate retry, then at most one per second on demand. A pooled
    -- label can outlive a temporarily unavailable file or unreadable metrics.
    if original.failures >= 2 and GetTime() < original.retryAfter then return end
    original.contentFont = font
    original.failures = addon.PaintFont(control, font) and 0 or math.min(2, original.failures + 1)
    if original.failures == 2 then original.retryAfter = GetTime() + 1 end
end

local function ContentFont(needsContentFont, selected)
    if needsContentFont then return addon.BaselineFont() end
    return selected
end

function addon.PaintContentFont(control, value)
    local original = fonts[control]
    if not original or original.painting then return end
    original.needsContentFont = addon.NeedsContentFont(value)
    local font = ContentFont(original.needsContentFont, addon.EffectiveFont())
    -- Tooltip lines can be reset by their owner between two uses of the same font.
    if original.previewOnly or original.failures > 0 or original.contentFont ~= font then
        ApplyTrackedFont(control, original, font)
    end
end

function addon.TrackFont(control, previewOnly)
    if not control or fonts[control] or not control.GetFont or not control.SetFont then return end
    -- The first measurement may be unavailable. Keep the control for the next
    -- repaint, but never override a face until we know how to restore it.
    local original = { failures = 0, previewOnly = previewOnly }
    fonts[control] = original
    if captureOriginal(control, original) and not previewOnly then
        local font = addon.EffectiveFont()
        if font then ApplyTrackedFont(control, original, font) end
    end
end

local function ApplyFonts()
    local font = addon.EffectiveFont()
    for control, original in pairs(fonts) do
        original.failures = 0
        if not original.previewOnly then
            local effective = ContentFont(original.needsContentFont, font)
            ApplyTrackedFont(control, original, effective)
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
    catalog, sharedBaseline, previewFont, previewLanguage = nil, nil, nil, nil
    ApplyFonts()
end
