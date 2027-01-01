local _, addon = ...
local read, isReadable = addon.Read, addon.IsReadable
local fontRoot = "Interface\\AddOns\\AntraktFonts\\fonts\\"
local baselineID, baselineFile = "antrakt-ui-sans", "AntraktUISans.ttf"
local regional = { ruRU = "cyrillic", zhCN = "hans", zhTW = "hant", koKR = "hangul" }
local localeAliases = { enGB = "enUS" }
local translations = addon.translations
local fonts = setmetatable({}, { __mode = "k" })
local pendingFonts = setmetatable({}, { __mode = "k" })
local catalog, catalogLanguage, sharedBaseline, clientFonts, previewFont, previewLanguage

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
        if ok and isReadable(supported) and type(supported) == "boolean" then return supported end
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
    local locale = addon.InterfaceLanguage()
    if not catalog or catalogLanguage ~= locale then
        local ok, available, face, byID = pcall(readFonts)
        catalogLanguage = locale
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
    if not catalog then addon.FontChoices() end
    local font = clientFonts[id]
    if font and font.locales[locale or addon.InterfaceLanguage()] then return font end
end

function addon.DefaultFont()
    local locale = previewLanguage or addon.InterfaceLanguage()
    if regional[locale] and locale ~= clientLanguage() then return addon.BaselineFont() end
end

function addon.BaselineFont()
    if not catalog then addon.FontChoices() end
    return sharedBaseline
end

-- A client unable to load the shared font may only have its own alphabet and Latin.
-- Leave a readable way to select another language and return to the game locale.
local latinNames = { ruRU = "Russian", koKR = "Korean", zhCN = "Chinese (Simplified)", zhTW = "Chinese (Traditional)" }
function addon.LanguageLabel(locale, control, plainMenu)
    local code = locale and locale[1] or addon.InterfaceLanguage()
    if latinNames[code] and code ~= clientLanguage()
        and (not addon.BaselineFont() or plainMenu or (plainMenu == nil and pendingFonts[control])) then
        if locale then return latinNames[code] end
        return translate(clientLanguage(), "Game language")
    end
    return locale and locale[2] or addon.Translate("Game language")
end

function addon.EffectiveFont()
    if previewFont == false then return addon.DefaultFont() end
    return previewFont or addon.SelectedFont(previewLanguage) or addon.DefaultFont()
end

function addon.NeedsContentFont(value)
    if not isReadable(value) then return true end
    -- Coverage metadata is for interface locales. Names and comments can mix any scripts.
    -- A Blizzard K-string can conceal Unicode text until it reaches the renderer.
    return type(value) == "string" and (value:find("[\128-\255]") ~= nil or value:find("|K[rt]%d+|k") ~= nil)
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

local function readFont(control)
    local ok, path, size, flags = pcall(control.GetFont, control)
    if not ok or not isReadable(path) or not isReadable(size) or not isReadable(flags)
        or not read(size, "number") or size <= 0 then return end
    local effects = fontEffects(flags)
    if effects then return size, fontAsset(path), effects, flags or "" end
end

local function matchesFont(control, original, target)
    local size, asset, effects = readFont(control)
    if not size or math.abs(size - original.size) > 0.01 or effects ~= original.effects then return false end
    if not target then
        local ok, object = pcall(control.GetFontObject, control)
        return ok and isReadable(object) and object == original.fontObject and not asset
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
    return ok and isReadable(accepted) and accepted ~= false and matchesFont(control, original, target)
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
        if ok and isReadable(object) and object ~= control then original.fontObject = object end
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
        local fallback = original.needsContentFont and addon.BaselineFont() or addon.DefaultFont()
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
    if not original.previewOnly then pendingFonts[control] = original.failures > 0 and original or nil end
end

-- Retry static labels on demand. Pooled tooltip lines get a new owner and
-- choose their own face each time they are shown.
function addon.RetryPendingFonts()
    for control, original in pairs(pendingFonts) do
        ApplyTrackedFont(control, original, original.contentFont)
    end
end

local function ContentFont(needsContentFont, selected, text)
    if not needsContentFont then return selected end
    local baseline = addon.BaselineFont()
    if not baseline or not selected or selected == baseline or not isReadable(text)
        or type(text) ~= "string" or text:find("|K", 1, true) then return baseline end
    -- Some symbols are only available in the user's face. Both coverage
    -- answers must be definite before departing from the mixed-script font.
    local provider = read(rawget(_G, "AntraktFonts"), "table")
    local test = provider and read(rawget(provider, "SupportsText"), "function")
    if test then
        local ok, covered = pcall(test, baseline.id, text)
        if ok and isReadable(covered) and covered == false then
            ok, covered = pcall(test, selected.id, text)
            if ok and isReadable(covered) and covered == true then return selected end
        end
    end
    return baseline
end

function addon.PaintContentFont(control, value, freeText)
    local original = fonts[control]
    if not original or original.painting then return end
    original.needsContentFont = addon.NeedsContentFont(value)
    -- Check special symbols in free text and hovered tooltip lines only.
    -- Roster names and zone labels can refresh hundreds of times per search.
    local font = ContentFont(original.needsContentFont, addon.EffectiveFont(), (freeText or original.previewOnly) and value)
    -- Tooltip lines can be reset by their owner between two uses of the same font.
    if original.previewOnly or original.failures > 0 or original.contentFont ~= font then
        ApplyTrackedFont(control, original, font)
    end
end

-- A scale or resolution change can alter glyph widths without changing the anchors.
function addon.InvalidateCaptionMetrics()
    for _, original in pairs(fonts) do original.fittedText = nil end
end

-- Measure a fixed-width label once per text, width and appearance. Use
-- the default only if it can show more text than the selected face.
function addon.FitCaption(control, width, content)
    local original = fonts[control]
    if not original or original.painting then return end
    local text = read(content, "string") or read(control:GetText(), "string")
    if text and original.fittedText == text and original.fittedWidth == width then
        if original.failures > 0 then ApplyTrackedFont(control, original, original.contentFont) end
    else
        original.fittedText, original.preferredWidth = nil, nil
        addon.PaintContentFont(control, content)
        if not text or original.needsContentFont or original.failures > 0 then return end
        local size = original.contentFont and read(control:GetUnboundedStringWidth(), "number")
        if original.contentFont and (not size or size <= 0) then return end
        original.fittedText, original.fittedWidth = text, width
        if not size or size <= width then return end
        local fallback = addon.DefaultFont()
        if fallback == original.contentFont then return end
        original.preferredWidth = size
        ApplyTrackedFont(control, original, fallback)
    end
    -- Font loading and its metrics can become available on separate frames.
    if original.preferredWidth and original.failures == 0 then
        local compact = read(control:GetUnboundedStringWidth(), "number")
        if not compact or compact <= 0 then return end
        if compact >= original.preferredWidth then ApplyTrackedFont(control, original, addon.EffectiveFont()) end
        original.preferredWidth = nil
    end
end

function addon.TrackFont(control, previewOnly)
    if not control or fonts[control] or not control.GetFont or not control.SetFont then return end
    -- The first measurement may be unavailable. Keep the control for the next
    -- repaint, but never override a face until we know how to restore it.
    local original = { failures = 0, previewOnly = previewOnly }
    fonts[control] = original
    local font = not previewOnly and addon.EffectiveFont()
    if font then ApplyTrackedFont(control, original, font) else captureOriginal(control, original) end
end

-- A different menu can open before the next frame. Stop supplying
-- preview values immediately and defer live font changes until that frame.
local repaintPending
function addon.EndAppearancePreview()
    if previewLanguage or previewFont ~= nil then
        previewLanguage, previewFont, repaintPending = nil, nil, true
    end
end

local function ApplyFonts()
    repaintPending = nil
    local font = addon.EffectiveFont()
    for control, original in pairs(fonts) do
        original.failures = 0
        original.fittedText = nil
        if not original.previewOnly then
            local effective = ContentFont(original.needsContentFont, font)
            ApplyTrackedFont(control, original, effective)
        end
    end
end

function addon.SetAppearancePreview(language, font)
    if language == "auto" then language = clientLanguage() end
    if not repaintPending and font == previewFont and language == previewLanguage then return end
    previewFont, previewLanguage = font, language
    ApplyFonts()
end

function addon.RefreshAppearance()
    catalog, sharedBaseline, previewFont, previewLanguage = nil, nil, nil, nil
    ApplyFonts()
end
