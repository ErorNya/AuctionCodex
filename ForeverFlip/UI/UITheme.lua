local F = ForeverFlip
local UI = F.UI
local U = F.Util

local T = {}
UI.theme = T

-- The colours of the web model (studio/addon/sketches/forever_flip_web.html), the site's Terminal
-- look: near-black greys, a violet accent, green, red and amber for what a value means.
local function hex(s)
    return { tonumber(s:sub(2, 3), 16) / 255, tonumber(s:sub(4, 5), 16) / 255, tonumber(s:sub(6, 7), 16) / 255 }
end
local C = {
    ink = hex("#0E0E0E"),
    plate = hex("#141414"),
    plateHi = hex("#161616"),
    panel = hex("#181818"),
    panel2 = hex("#222222"),
    head = hex("#1E1E1E"),
    hair = hex("#4A4A4A"),
    line = hex("#2B2B2B"),
    edge = hex("#0E0E0E"),
    grayA = hex("#222222"),
    grayB = hex("#1C1C1C"),
    white = hex("#EEEEEE"),
    bone = hex("#EEEEEE"),
    muted = hex("#A4A4A4"),
    soft = hex("#D0D0D0"),
    off = hex("#7A7A7A"),
    dim = hex("#7A7A7A"),
    gold = hex("#A5A3FF"),
    goldLine = hex("#7775FF"),
    goldFill = hex("#29283B"),
    goldDeep = hex("#141414"),
    accentSoft = hex("#29283B"),
    amber = hex("#E3A008"),
    coin = hex("#E6B84D"),
    blue = hex("#7775FF"),
    word = hex("#A5A3FF"),
    subA = hex("#222222"),
    subB = hex("#1C1C1C"),
    blueA = hex("#5D55D6"),
    blueB = hex("#5149C8"),
    blueEdge = hex("#5D55D6"),
    redA = hex("#FF5A4F"),
    redB = hex("#5A1F1B"),
    redEdge = hex("#FF5A4F"),
    red = hex("#FF5A4F"),
    green = hex("#85CA70"),
    info = hex("#8CACE0"),
}
T.rgb = C
-- CSS measurements in the 1440 x 960 expert panel, projected to the
-- 1180 x 787 addon window. Keep fractions until the outer edge is placed.
local designX = 1180 / 1440
T.metrics = {
    header = { start = 245.86, pad = 16.39, gap = 3.28, icon = 13.11, mark = 18.03, space = 8.19 },
    nav = { icon = 15.57, inset = 9.83, bar = 2.46, trim = 5.74 },
    chip = {
        icon = 15 * designX,
        inset = 12 * designX,
        gap = 6 * designX,
        between = 5 * designX,
        endPad = 5 * designX,
        start = 303 * designX - math.floor(303 * designX + 0.5),
    },
    tile = { gap = 9.83, inset = 13.93, square = 29.5, icon = 15.57, text = 53.27 },
    -- The icon measurement includes the one-pixel item rim at both edges.
    table = { header = 31, row = 35.25, icon = 26.22, rim = 1, gap = 9.83, pad = 11.47 },
}
T.expert = {
    top = 54,
    pad = 12, -- from the window's header to the pages
    bottom = 7,
    inset = 9.5,
    toolbar = 45,
    chips = 28,
    sidebar = 219,
    gap = 9,
    summary = 160,
    menuStep = 34.4,
    menuTop = -0.4,
}

local function code(c)
    return string.format("|cff%02x%02x%02x", c[1] * 255 + 0.5, c[2] * 255 + 0.5, c[3] * 255 + 0.5)
end
T.code = {
    gold = code(C.gold),
    bone = code(C.bone),
    muted = code(C.muted),
    dim = code(C.dim),
    red = code(C.red),
    blue = code(C.blue),
    word = code(C.word),
    white = code(C.white),
}

-- Match the two colours of the header artwork at every text size.
T.name = U.name
function T.wordmark()
    local accent = T.customAccent and T.code.word or "|cffffd277"
    return T.code.bone .. "FOREVER|r " .. accent .. "FLIP|r"
end

local function try(fn, ...)
    local ok, err = pcall(fn, ...)
    return ok, err
end

-- Typography: inherit the client's localized game fonts, including shadows and outlines.
-- Never replace global Blizzard FontObjects; only tint our own copies.
local FONT_MAP = {
    GameFontNormal = { "CodexGold", C.gold },
    GameFontNormalSmall = { "CodexGoldSmall", C.gold },
    GameFontNormalLarge = { "CodexGoldLarge", C.gold },
    GameFontHighlight = { "CodexText", C.white },
    GameFontHighlightSmall = { "CodexTextSmall", C.white },
    GameFontHighlightLarge = { "CodexTextLarge", C.white },
    GameFontDisable = { "CodexOff", C.muted },
    GameFontDisableSmall = { "CodexOffSmall", C.muted },
    GameFontDisableLarge = { "CodexOffLarge", C.muted },
}
-- The concept's text is Inter (SIL OFL, Media/Inter-*.ttf, Latin and Cyrillic): Regular for text and
-- numbers, SemiBold for the violet headings and labels. A client whose language needs other letters
-- keeps the game's fonts.
local INTER = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-Regular.ttf"
local INTER_BOLD = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-SemiBold.ttf"
-- Labels, column names and tab captions are monospaced, as on the site: Cascadia Mono (SIL OFL,
-- Media/CascadiaMono.ttf, Latin and Cyrillic).
local MONO = "Interface\\AddOns\\ForeverFlip\\Media\\CascadiaMono.ttf"
local TRACKED = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-Mono.ttf"
local CHART = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-Chart.ttf"
local CAPTION = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-Caption.ttf"
T.DISPLAY = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-Display.ttf"
local BODY = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-Body.ttf"
local SMALL = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-Small.ttf"
local STATUS = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-Status.ttf"
local FIGURES = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-Figures.ttf"
local LATIN = { enUS = 1, enGB = 1, deDE = 1, esES = 1, esMX = 1, frFR = 1, itIT = 1, ptBR = 1, ruRU = 1 }
local function ownFace(color)
    if type(GetLocale) ~= "function" or not LATIN[GetLocale()] then
        return nil
    end
    return color == C.gold and INTER_BOLD or INTER
end
local function ownMono()
    if type(GetLocale) ~= "function" or not LATIN[GetLocale()] then
        return nil
    end
    return MONO
end
T.INTER, T.INTER_BOLD, T.MONO = INTER, INTER_BOLD, MONO
local fontSpecs, surfaces = {}, setmetatable({}, { __mode = "k" })
local fontLooks = setmetatable({}, { __mode = "k" })
local checkPaint = setmetatable({}, { __mode = "k" })

-- A named FontObject is shared by all its strings. Only snap roles
-- confined to one coordinate system. In particular leave the common
-- controls, game fonts, tooltips and dialogs independent of the auction zoom.
local fontRatios = {}
local function fontGroup(key)
    if
        key:find("^CodexMerchant")
        or key:find("^CodexGoods")
        or key:find("^CodexOffer")
        or key == "CodexBuybackNote"
        or key == "CodexSellStack"
        or key == "CodexSellNote"
    then
        return "merchant"
    end
    if
        key:find("^CodexSimple")
        or key == "CodexSegment"
        or key == "CodexHeadTab"
        or key == "CodexFaction"
        or key == "CodexFactionCut"
        or key == "CodexPurseLabel"
    then
        return "window"
    end
    if
        key:find("^CodexSetting")
        or key:find("^CodexCard")
        or key:find("^CodexKpi")
        or key:find("^CodexInsight")
        or key:find("^CodexCategory")
        or key:find("^CodexSummary")
        or key == "CodexPageTab"
        or key == "CodexCompactTab"
        or key == "CodexStrategyHint"
        or key == "CodexChipCount"
        or key == "CodexKeyBinding"
        or key == "CodexPreference"
        or key == "CodexTable"
        or key == "CodexNumeric"
        or key == "CodexMono"
        or key == "CodexMonoAccent"
        or key == "CodexSubCategory"
        or key == "CodexSidebar"
    then
        return "page"
    end
end

function T.pixelFontHeight(frame, size)
    local ratio = T.pixelRatio(frame)
    if not ratio or math.abs(ratio - 1) < 0.001 then
        return size
    end
    return math.max(1, math.floor(size * ratio + 0.5)) / ratio
end

local pixelSizes = {
    CodexCardHead = 11,
    CodexCardNote = 11,
    CodexPreference = 12,
    CodexSettingDescription = 12,
    CodexHeadTab = 11,
    CodexPurseLabel = 11,
    CodexSummaryCaption = 11,
    CodexSummaryLabel = 11,
    CodexKpiLabel = 10,
    CodexChartTab = 10,
    CodexChipCount = 10,
    CodexCompactTab = 11,
}

local function fontHeight(key, size)
    if not size then
        return
    end
    local ratio = fontRatios[fontGroup(key)]
    if fontRatios.exact then
        if key == "CodexSettingLabel" or key == "CodexSidebar" or key == "CodexPageTab" then
            size = size + 1
        else
            size = pixelSizes[key] or size
        end
        ratio = ratio or 1
        return math.max(1, math.floor(size * ratio + 0.5)) / ratio
    end
    if not ratio or math.abs(ratio - 1) < 0.001 then
        return size
    end
    local physical = size * ratio
    local pixels = math.floor(physical + 0.5)
    -- Give short settings captions one extra pixel when there is room.
    -- Keep long descriptions and numbers within their column widths.
    if key == "CodexPreference" or key == "CodexCardHead" then
        pixels = math.max(pixels, math.min(12, math.floor(physical * 1.10)))
    end
    if pixels < 1 or math.abs(pixels - physical) > physical * 0.101 then
        return size
    end
    return pixels / ratio
end

local function nativeFont(key, base, color, size, flags, fontFile, mono)
    if not base then
        return _G[key]
    end
    fontSpecs[key] = { base, color, size, flags, fontFile, mono }
    if size and size >= 11 and size <= 16 then
        size = size + (T.textDelta or 0)
    end
    local f = _G[key]
    if not f and CreateFont then
        local ok, made = pcall(CreateFont, key)
        if ok then
            f = made or _G[key]
        end
    end
    if not f then
        return base
    end
    -- Set up once per look: copying the game's font back and setting Inter again on every call
    -- made the game redraw each string of that font, which reset their alpha, so the summary's
    -- hidden source text showed under its own lines.
    local height = fontHeight(key, size)
    local crisp = fontRatios.exact and size ~= nil or false
    local look = table.concat({
        tostring(base),
        tostring(color),
        tostring(size),
        tostring(height),
        tostring(crisp),
        tostring(flags),
        tostring(fontFile),
        tostring(mono),
    }, "|")
    if fontLooks[f] == look then
        return f
    end
    local ok = try(function()
        if f.CopyFontObject then
            f:CopyFontObject(base)
        end
        local _, baseSize, inheritedFlags = base:GetFont()
        local file = (crisp and key == "CodexBtnPrimary" and ownFace(color) and INTER_BOLD)
            or (crisp and (mono == "text" or mono == "status") and ownFace(color))
            or (mono == "text" and ownFace(color) and (size < 12 and SMALL or BODY))
            or (mono == "status" and ownFace(color) and STATUS)
            or (mono == "figures" and ownFace(color) and FIGURES)
            or (mono == "caption" and ownMono() and CAPTION)
            or (mono == "chart" and ownMono() and CHART)
            or (mono == "tracked" and ownMono() and TRACKED)
            or (mono == "bold" and ownFace(color) and INTER_BOLD)
            or (mono == true and ownMono())
            or ownFace(color)
            or fontFile
            or "Fonts\\FRIZQT__.TTF"
        f:SetFont(file, height or baseSize or 12, flags or inheritedFlags or "")
        if crisp and f.SetShadowOffset then
            f:SetShadowOffset(0, 0)
        end
        local ink = crisp and color == C.dim and not key:find("Off$") and C.muted or color
        f:SetTextColor(ink[1], ink[2], ink[3])
    end)
    if ok then
        fontLooks[f] = look
    end
    return ok and f or base
end
function T.fontName(name)
    local entry = FONT_MAP[name]
    if not entry or not _G[name] then
        return name
    end
    local f = nativeFont(entry[1], _G[name], entry[2])
    return f and f == _G[entry[1]] and entry[1] or name
end
function T.fontObject(name)
    return _G[T.fontName(name)] or _G[name]
end
local function face(key, size, color, flags)
    local base = size <= 11 and GameFontHighlightSmall or (size >= 14 and GameFontHighlightLarge or GameFontHighlight)
    return nativeFont(key, base or GameFontNormal, color, size, flags)
end
T.face = face
function T.text(key, size, color)
    return nativeFont(key, GameFontHighlight, color or C.white, size, "", nil, "text")
end
function T.statusFont(key, size, color)
    return nativeFont(key, GameFontHighlight, color or C.white, size, "", nil, "status")
end
-- Tracked Cascadia for the navigation and chart selectors. Keep the
-- existing Merchant face and its tab metrics independent of the auction house.
function T.tracked(key, size, color)
    return nativeFont(key, GameFontHighlightSmall, color or C.muted, size, "", nil, "tracked")
end
function T.chartFont()
    return nativeFont("CodexChartTab", GameFontHighlightSmall, C.muted, 8.45, "", nil, "chart")
end
function T.caption(key, size, color)
    return nativeFont(key, GameFontHighlightSmall, color or C.muted, size, "", nil, "caption")
end
function T.strong(key, size, color)
    return nativeFont(key, GameFontHighlight, color or C.white, size, "", nil, "bold")
end

-- Font roles: Inter where the language allows (ownFace), else game-native Friz and Arial Narrow.
function T.figures(key, size)
    return nativeFont(key, GameFontHighlight, C.white, size, "", nil, "figures")
end

function T.tableFont()
    return T.text("CodexTable", 12, C.white)
end
function T.numericFont()
    return T.text("CodexNumeric", 12, C.white)
end
function T.displayFont()
    return nativeFont("CodexDisplay", GameFontHighlightLarge, C.white, 21, "", "Fonts\\ARIALN.TTF")
end
function T.bodyFont()
    return face("CodexBody", 12, C.white)
end
function T.sectionFont()
    return nativeFont("CodexSection", GameFontHighlight, C.gold, 11, "", nil, true)
end
-- Column names and small labels: monospaced and muted, as the site's table heads.
function T.monoFont(color)
    local key = color and "CodexMonoAccent" or "CodexMono"
    return T.tracked(key, 9.25, color)
end

function T.mono(key, size, color)
    return nativeFont(key, GameFontHighlightSmall, color or C.muted, size or 10, "", nil, true)
end

-- The scan summary under the menu is set a size below the menu and a little further apart, as in the
-- concept: at the menu's size its seven lines do not fit above the Simple mode button.
function T.summaryFont()
    return face("CodexSummary", 10, C.white)
end

-- A field's gold label beside its box (Sell at): the concept sets it in the regular weight.
function T.labelFont()
    return nativeFont("CodexLabel", GameFontHighlightSmall, C.gold, 11, "", nil, true)
end

-- Textures
-- A flat rectangle that is ours: the game never owns it, so a strip pass leaves it alone.
function T.rect(frame, layer, sub, color, alpha)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    t.codex = true
    t:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    return t
end

-- A vertical gradient (top to bottom) on one of our textures; flat in the middle colour where the
-- client has no gradients.
local function gradient(tex, top, bottom)
    tex:SetColorTexture(1, 1, 1, 1)
    local ok = false
    if tex.SetGradient and CreateColor then
        ok = pcall(
            tex.SetGradient,
            tex,
            "VERTICAL",
            CreateColor(bottom[1], bottom[2], bottom[3], 1),
            CreateColor(top[1], top[2], top[3], 1)
        )
    end
    if not ok then
        tex:SetColorTexture((top[1] + bottom[1]) / 2, (top[2] + bottom[2]) / 2, (top[3] + bottom[3]) / 2, 1)
    end
end
T.gradient = gradient

-- A violet line that fades out towards one end, with a soft glow under it: the concept's lines beside
-- the house name and under the header. `fade` is the end that goes clear, "LEFT" or "RIGHT".
function T.glowLine(owner, layer, fade, color)
    local c = color or C.word
    local function strip(height, alpha)
        local t = owner:CreateTexture(nil, layer or "ARTWORK")
        t.codex = true
        t:SetHeight(height)
        t:SetColorTexture(c[1], c[2], c[3], alpha)
        if t.SetGradient and CreateColor then
            local clear, full = CreateColor(c[1], c[2], c[3], 0), CreateColor(c[1], c[2], c[3], alpha)
            pcall(t.SetGradient, t, "HORIZONTAL", fade == "LEFT" and clear or full, fade == "LEFT" and full or clear)
        end
        return t
    end
    local glow, line = strip(5, 0.22), strip(1, 0.95)
    glow:SetPoint("LEFT", line, "LEFT", 0, 0)
    glow:SetPoint("RIGHT", line, "RIGHT", 0, 0)
    return line, glow
end

-- WoW reports bounds in the local units of the region being queried.
-- The pages have their own user scale, independent of the window chrome.
local function effectiveScale(region)
    local s = region and region.GetEffectiveScale and region:GetEffectiveScale()
    if type(s) == "number" and s > 0 then
        return s
    end
    -- Some clients only expose GetEffectiveScale on a texture's frame.
    local owner = region and region.GetParent and region:GetParent()
    s = owner and owner.GetEffectiveScale and owner:GetEffectiveScale()
    if type(s) == "number" and s > 0 then
        return s
    end
end

function T.windowTop(target)
    local win = UI.win and UI.win.frame
    local top = win and win.GetTop and win:GetTop()
    if not top then
        return nil, 1
    end
    local outer, inner = effectiveScale(win), effectiveScale(target)
    local factor = outer and inner and outer / inner or 1
    return top * factor, factor
end

-- Use the actual display height, not the user's UI scale alone. If the
-- client cannot report a physical resolution retain the logical material.
function T.pixelRatio(frame)
    if not GetPhysicalScreenSize or not UIParent or not UIParent.GetHeight then
        return
    end
    local _, height = GetPhysicalScreenSize()
    local logical = UIParent:GetHeight()
    local outer, inner = effectiveScale(UIParent), effectiveScale(frame)
    if type(height) == "number" and height > 0 and type(logical) == "number" and logical > 0 and outer and inner then
        return height / logical * inner / outer
    end
end

function T.nativePixels(frame)
    return math.abs((T.pixelRatio(frame) or 1) - 1) < 0.001
end

function T.filteredArt(frame)
    return not (F.db and F.db.settings.pixelPerfect) and T.nativePixels(frame)
end

function T.refreshFonts()
    local win = UI.win and UI.win.frame
    local page = UI.frame or win
    local merchant = UI.merchantWin and UI.merchantWin.frame
    local a, b, c = T.pixelRatio(win), T.pixelRatio(page), T.pixelRatio(merchant)
    local exact = F.db and F.db.settings.pixelPerfect
    if fontRatios.window == a and fontRatios.page == b and fontRatios.merchant == c and fontRatios.exact == exact then
        return
    end
    local changedMode = fontRatios.exact ~= exact
    fontRatios.window, fontRatios.page, fontRatios.merchant, fontRatios.exact = a, b, c, exact
    for key, spec in pairs(fontSpecs) do
        if fontGroup(key) or (changedMode and spec[3]) then
            nativeFont(key, spec[1], spec[2], spec[3], spec[4], spec[5], spec[6])
        end
    end
    if changedMode and UI.fitDealActions then
        UI.fitDealActions()
    end
end

-- Only hard contours use grid snapping. Glows, gradient washes and
-- cropped atlas artwork keep their own texture coordinates.
local function snapContour(t)
    if t.SetRoundLayoutToNearestPixel then
        t:SetRoundLayoutToNearestPixel(true)
    end
    if t.SetSnapToPixelGrid then
        t:SetSnapToPixelGrid(true)
    end
    if t.SetTexelSnappingBias then
        t:SetTexelSnappingBias(0.5)
    end
end

-- A one pixel border around `target` (a frame, or a region of `owner`), `pad` pixels out.
local edgeOwners = setmetatable({}, { __mode = "k" })
local function sizeEdges(owner, edge)
    local width = 1 / (T.pixelRatio(owner) or 1)
    if edge.width == width then
        return
    end
    edge.width = width
    edge[1]:SetHeight(width)
    edge[2]:SetHeight(width)
    edge[3]:SetWidth(width)
    edge[4]:SetWidth(width)
end

function T.refreshEdges()
    T.refreshFonts()
    T.refreshTableRules()
    for owner in pairs(edgeOwners) do
        local edge = rawget(owner, "codexEdge")
        if edge and edge.target then
            sizeEdges(owner, edge)
        end
    end
    for box in pairs(surfaces) do
        if box.art then
            box:show(box.on)
        end
    end
    if T.refreshIcons then
        T.refreshIcons()
    end
    for paint in pairs(checkPaint) do
        paint()
    end
    if UI.refreshSettingPixels then
        UI.refreshSettingPixels()
    end
end

function T.edges(owner, target, color, alpha, pad)
    local edge = rawget(owner, "codexEdge")
    pad = pad or 0
    if not edge or rawget(edge, "target") ~= target then
        edge = { target = target }
        local function line(a, b)
            local t = owner:CreateTexture(nil, "BORDER")
            t.codex = true
            snapContour(t)
            t:SetPoint(a, target, a, a:find("LEFT") and -pad or pad, a:find("TOP") and pad or -pad)
            t:SetPoint(b, target, b, b:find("LEFT") and -pad or pad, b:find("TOP") and pad or -pad)
            edge[#edge + 1] = t
        end
        line("TOPLEFT", "TOPRIGHT")
        line("BOTTOMLEFT", "BOTTOMRIGHT")
        line("TOPLEFT", "BOTTOMLEFT")
        line("TOPRIGHT", "BOTTOMRIGHT")
        owner.codexEdge = edge
        edgeOwners[owner] = true
        sizeEdges(owner, edge)
    end
    for _, t in ipairs(edge) do
        t:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    end
end
-- A panel with no fill and no outline: the model's page and side list sit on the window itself.
function T.bare(frame)
    local bg = rawget(frame, "codexBg")
    if bg and bg.SetAlpha then
        bg:SetAlpha(0)
    end
    for _, t in ipairs(rawget(frame, "codexEdge") or {}) do
        t:SetAlpha(0)
    end
end
function T.border(frame, color, alpha)
    T.edges(frame, frame, color, alpha, 0)
end

-- One anchored surface, rather than nine separately placed image regions.
function T.surface(frame, color, edge)
    local bg = rawget(frame, "codexBg")
    if not bg then
        bg = T.rect(frame, "BACKGROUND", -7, color or C.plate)
        bg:SetAllPoints(frame)
        frame.codexBg = bg
    end
    T.border(frame, edge or C.hair)
    return bg
end

-- The whole look is cut from four files (tools/make_kit.py, tools/icons/render.mjs): Codex-round (a
-- white rounded square), Codex-ring (its 1 px outline), Codex-glow (a soft line) and Codex-icons (every
-- line icon in one sheet). The client slices the rounded ones (SetTextureSliceMargins), so a rounded
-- block of any size is one texture, and SetVertexColor gives it its colour. The emblem is Media/Logo.
local PATH = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-"
T.PATH = PATH
local ICONS = UI.ICONS or {}
local ICON_SHEET = 512

-- Round 45% opacity to the nearest byte for both edit boxes and selectors.
T.fieldDisabledAlpha = 115 / 255

-- What each block of the look is: its fill, and the colour of its outline (none when absent).
-- A fifth field "frame" cuts the block from the windows' deeper corner (Codex-frame*).
local STYLE = {
    window = { C.plate, 1, C.line, 1, "frame" },
    modal = { C.plate, 1, C.hair, 1, "frame" },
    panel = { C.panel, 1, C.line, 0.8 },
    editor = { C.ink, 1, C.line, 1 },
    tooltip = { C.ink, 0.97, C.hair, 1 },
    tile = { C.panel, 1, C.line, 0.8 },
    thead = { C.head, 1, nil },
    status = { C.panel, 1, C.line, 1 },
    field = { C.ink, 1, C.hair, 1 },
    ["field-off"] = { C.ink, T.fieldDisabledAlpha, C.hair, T.fieldDisabledAlpha },
    keycap = { C.ink, 1, C.hair, 1 },
    pager = { C.panel2, 1, C.hair, 1 },
    ["pager-off"] = { C.panel2, 0.35, C.hair, 0.35 },
    ["chart-on"] = { C.blue, 0.12, C.blue, 0.4 },
    ["field-focus"] = { C.ink, 1, C.word, 1 },
    money = { C.ink, 1, C.line, 1 },
    ["btn-gray"] = { C.grayA, 1, C.hair, 1 },
    ["btn-off"] = { C.grayB, 0.42, C.hair, 0.42 },
    ["btn-blue"] = { C.blueA, 1, C.blueA, 1 },
    ["btn-blue-off"] = { C.blueB, 0.42, nil },
    ["btn-red"] = { C.redB, 1, C.red, 1 },
    -- .btn.on (the sniper running): the plain fill in a green edge; .btn.warnb (Stop): an amber one.
    ["btn-on"] = { C.grayA, 1, C.green, 1 },
    ["btn-warn"] = { C.grayA, 1, C.amber, 1 },
    ["btn-light"] = { C.white, 0.04, nil },
    -- .btn:hover: the edge turns the accent.
    ["btn-hover"] = { nil, 0, C.blue, 1 },
    -- The post bar's cells (.cell): the field's black in a grey edge; the chosen one (.cell.on) the
    -- accent's soft fill in its edge.
    ["cell"] = { C.ink, 1, C.hair, 1 },
    ["cell-on"] = { C.accentSoft, 1, C.blue, 1 },
    ["btn-pressed"] = { { 0, 0, 0 }, 0.3, nil },
    ["tab-idle"] = { C.panel, 1, C.line, 1 },
    ["tab-active"] = { C.panel, 1, C.blue, 1 },
    ["tab-flat"] = { C.white, 0.03, nil },
    chip = { C.panel, 1, C.line, 0.78 },
    ["chip-on"] = { C.panel, 1, C.line, 1 },
    ["badge"] = { C.panel2, 1, nil },
    tile = { C.panel, 1, C.line, 0.8 },
    ["tile-icon"] = { C.accentSoft, 1, nil },
    ["badge-on"] = { C.blue, 1, nil },
    ["badge-red"] = { C.red, 1, nil },
    ["nav-select"] = { C.accentSoft, 1, nil },
    ["merchant-slot"] = { C.panel, 1, nil },
    ["merchant-item"] = { C.panel2, 1, nil },
    ["item-rim"] = { nil, 0, C.hair, 1 },
    ["scroll-track"] = { C.white, 0.04, nil },
    ["scroll-thumb"] = { C.hair, 1, nil },
    ["chart-bar"] = { C.white, 1, nil },
}
T.STYLE = STYLE

-- These textures have their own vertical colour ramps in tools/make_kit.py.
local FILL = {
    window = "frame",
    modal = "frame",
    ["btn-gray"] = "btn",
    ["btn-on"] = "btn",
    ["btn-warn"] = "btn",
    ["btn-blue"] = "btn-primary",
    ["btn-blue-off"] = "btn-primary",
    ["btn-off"] = "btn",
}
T.FILL = FILL

-- Old picture names of the controls and steps, and the icon that now draws each.
local ICON_ALIAS = {
    ["control-close"] = "x",
    ["control-favorite"] = "star",
    ["control-left"] = "chevron-left",
    ["control-right"] = "chevron-right",
    ["control-min"] = "minus",
    ["control-refresh"] = "refresh-cw",
    ["scroll-up"] = "chevron-up",
    ["scroll-down"] = "chevron-down",
    ["guide-scan"] = "scan-search",
    ["guide-coins"] = "coins",
    ["guide-bag"] = "shopping-bag",
    ["guide-post"] = "upload",
    ["guide-clock"] = "clock",
    ["guide-craft"] = "hammer",
    ["guide-target"] = "target",
    ["guide-calendar"] = "calendar-days",
    ["chart-dot"] = "dot",
}

-- Pick a mask close to the rendered pixel size. A widget may be created
-- before it has a width. refreshIcons repeats the choice after layout.
function T.iconCoord(name, texture, size)
    name = ICON_ALIAS[name] or (type(name) == "string" and name:gsub("^icon%-", "")) or name
    local n = ICONS[name]
    if not n then
        return nil
    end
    if texture then
        local width = texture.GetWidth and texture:GetWidth()
        local ratio = T.pixelRatio(texture) or 1
        if type(width) == "number" and width > 0 then
            size = width * ratio
        else
            size = 16 * ratio
        end
    end
    local x, y, side = UI.iconPixels(n, size or 16)
    return x / ICON_SHEET, (x + side) / ICON_SHEET, y / ICON_SHEET, (y + side) / ICON_SHEET
end

-- An icon inline in a text, as the game's |T escape: `size` pixels, tinted `color` (0-1 each).
function T.iconText(name, size, color, offsetY, pixels)
    local l, r, t, b = T.iconCoord(name, nil, pixels or size)
    if not l then
        return ""
    end
    local c = color or C.white
    return ("|T%sicons:%d:%d:0:%d:512:512:%d:%d:%d:%d:%d:%d:%d|t"):format(
        PATH,
        size,
        size,
        offsetY or 0,
        l * ICON_SHEET,
        r * ICON_SHEET,
        t * ICON_SHEET,
        b * ICON_SHEET,
        math.floor(c[1] * 255 + 0.5),
        math.floor(c[2] * 255 + 0.5),
        math.floor(c[3] * 255 + 0.5)
    )
end

-- The inline icons and the three editable price boxes share one full-colour sheet.
-- Keep the game textures in Util as a fallback when the UI is not loaded.
local denominations = { "coin-gold", "coin-silver", "coin-copper" }
local untinted = { 1, 1, 1 }
local function moneyIcons(size, font, ratio)
    local pixels = ratio and size * math.floor(font * ratio + 0.5) / 12
    return {
        g = T.iconText(denominations[1], size, untinted, 1, pixels),
        s = T.iconText(denominations[2], size, untinted, 1, pixels),
        c = T.iconText(denominations[3], size, untinted, 1, pixels),
    }
end
local coinPage, coinWindow, coinDelta
local function refreshMoneyIcons()
    if not ICONS["coin-copper"] then
        return
    end
    local window = T.pixelRatio(UI.win and UI.win.frame or UIParent)
    local page = UI.frame and T.pixelRatio(UI.frame) or window
    local delta = T.textDelta or 0
    if page == coinPage and window == coinWindow and delta == coinDelta then
        return
    end
    coinPage, coinWindow, coinDelta = page, window, delta
    U.noteMoneyIcons = moneyIcons(9, 10, page)
    U.moneyIcons = moneyIcons(11, 12 + delta, page)
    U.rowMoneyIcons = U.moneyIcons
    U.tileMoneyIcons = moneyIcons(14, 16 + delta, page)
    U.insightMoneyIcons = moneyIcons(16, 18.8, page)
    U.largeMoneyIcons = moneyIcons(12, 14 + delta, window)
end
refreshMoneyIcons()

function T.priceCoin(texture, index)
    T.asset(texture, denominations[index])
end

-- A posting field always edits one denomination, even with short money.
-- Only change its unit when preferences change, never the number or focus.
local unitFields = setmetatable({}, { __mode = "k" })
local unitColors = { C.coin, hex("#A7BAC9"), hex("#D2874D") }
local function showUnit(box)
    local settings = F.db and F.db.settings
    local coins = U.coins and (not settings or (settings.moneyStyle or "coins") == "coins")
    box.unitCoin:SetShown(coins)
    box.unitLabel:SetShown(not coins)
end

function T.postUnit(box, index, inset)
    local coin = box:CreateTexture(nil, "OVERLAY")
    coin:SetSize(12, 12)
    T.priceCoin(coin, index)
    coin:SetPoint("RIGHT", box, "RIGHT", -inset, 0)
    local letter = box:CreateFontString(nil, "OVERLAY")
    letter:SetFontObject(T.strong("CodexPriceUnit" .. index, 10, unitColors[index]))
    letter:SetPoint("CENTER", coin, "CENTER", 0, 0)
    letter:SetText(("gsc"):sub(index, index))
    box.unitCoin, box.unitLabel = coin, letter
    unitFields[box] = true
    showUnit(box)
end

-- Slice margins of the pictures: the windows' cut is 18 px of a 64 px picture, the cards' 7 px of 32;
-- the window's light keeps its cut corners and the shadow its soft edge.
local MARGIN = { ["window-light"] = 20, ["simple-light"] = 20, shadow = 48 }
local function sliced(texture, file)
    texture:SetTexture(PATH .. file)
    texture:SetTexCoord(0, 1, 0, 1)
    if texture.SetTextureSliceMargins then
        local m = MARGIN[file] or (file:find("^frame") and 20 or 8)
        try(texture.SetTextureSliceMargins, texture, m, m, m, m)
    end
    if texture.SetTextureSliceMode then
        try(texture.SetTextureSliceMode, texture, 0)
    end
end

-- The model's .btn .fill: a light layer over the button from its left edge as far as the work has
-- come, cut to the button's own shape. A plain rectangle stood out over the button's cut corner, so
-- the layer is the button's picture tinted white, shown through a frame that clips it to the width.
function T.progressFill(button)
    local clip = CreateFrame("Frame", nil, button)
    clip:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    clip:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
    clip:SetWidth(1)
    if clip.SetClipsChildren then
        clip:SetClipsChildren(true)
    end
    local inner = CreateFrame("Frame", nil, clip)
    inner:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    inner:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
    local tex = inner:CreateTexture(nil, "ARTWORK")
    tex.codex = true
    sliced(tex, "btn")
    tex:SetAllPoints(inner)
    tex:SetVertexColor(1, 1, 1, 0.18)
    clip:Hide()
    return clip
end

-- Reuse each widget's texture and tint. Header and sidebar art take
-- ownership of the same regions at 1:1, so stop tracking those explicitly.
T.scaledIcons = setmetatable({}, { __mode = "k" })
local iconSizes = setmetatable({}, { __mode = "k" })
function T.releaseIcon(texture)
    T.scaledIcons[texture], iconSizes[texture] = nil, nil
end

local function sizeIcon(texture, sizes)
    local side = fontRatios.exact and sizes[2] or sizes[1]
    texture:SetSize(side, side)
end

function T.refreshIcons()
    refreshMoneyIcons()
    for texture, name in pairs(T.scaledIcons) do
        if iconSizes[texture] then
            sizeIcon(texture, iconSizes[texture])
        end
        texture:SetTexCoord(T.iconCoord(name, texture))
    end
end

-- Paints one texture as a named piece of the look: an icon, a rounded fill, a glow, a bar.
function T.asset(texture, name, side, pixels)
    local sizes = side and { side, pixels or side }
    iconSizes[texture] = sizes
    if sizes then
        sizeIcon(texture, sizes)
    end
    local l, r, t, b = T.iconCoord(name, texture)
    if l then
        T.scaledIcons[texture] = name
        snapContour(texture)
        texture:SetTexture(PATH .. "icons", nil, nil, "LINEAR")
        texture:SetTexCoord(l, r, t, b)
        return
    end
    T.releaseIcon(texture)
    if name == "chart-bar" or name == "progress" then
        texture:SetColorTexture(1, 1, 1, 1)
        return
    end
    if type(name) == "string" and name:find("^fracture") then
        texture:SetTexture(PATH .. "glow")
        texture:SetTexCoord(0, 1, 0, 1)
        return
    end
    local s = STYLE[name]
    if FILL[name] then
        sliced(texture, FILL[name])
        texture:SetVertexColor(1, 1, 1, s and s[2] or 1)
        return
    end
    if s and s[1] == nil then
        sliced(texture, "ring")
        texture:SetVertexColor(s[3][1], s[3][2], s[3][3], s[4] or 1)
        return
    end
    sliced(texture, "round")
    if s then
        texture:SetVertexColor(s[1][1], s[1][2], s[1][3], s[2])
    end
end

local function picture(owner, layer, sub, name, side)
    local t = owner:CreateTexture(nil, layer, nil, sub)
    t.codex = true
    if side then
        t:SetSize(side, side)
    end
    T.asset(t, name)
    return t
end

-- Atlas layout shared with make_kit.weave. Four texels of bleed on
-- every edge keep filtering inside the same material on fractional UI scales.
local function windowMaterial(owner, layer, level, target, simple, surface)
    local file = PATH .. (simple and "weave-small" or "weave")
    local side = simple and 512 or 1024
    local tiles = {}
    local function part(x, y, w, h, u, v)
        local tile = owner:CreateTexture(nil, layer, nil, level)
        tile.codex = true
        tile:SetTexture(file)
        tile:SetTexCoord((u + 4) / side, (u + 4 + w) / side, (v + 4) / side, (v + 4 + h) / side)
        tile:SetPoint("TOPLEFT", target, "TOPLEFT", x, -y)
        tile:SetSize(w, h)
        tiles[#tiles + 1] = tile
    end
    if simple then
        part(0, 0, 400, 504, 0, 0)
        for i = 0, 3 do
            part(i * 100, 504, 100, 95, 408, i * 128)
        end
    else
        part(0, 0, 1016, 787, 0, 0)
        for i = 0, 3 do
            part(1016, i * 197, 164, math.min(197, 787 - i * 197), i * 256, 800)
        end
    end
    return function()
        for _, tile in ipairs(tiles) do
            tile:SetShown(surface.on)
        end
    end
end

-- A rounded block: one sliced fill and one sliced outline over `target` (the owner by default),
-- `outset` pixels out at the sides. With `h` it is that tall and centred on the target; without, it
-- covers the target. `.m` (also `.mid`) is the fill; :set(name) gives it another STYLE.
function T.box(owner, layer, sub, name, target, h, outset)
    target = target or owner
    outset = outset or 0
    local s = {}
    local function piece(file, level)
        local t = owner:CreateTexture(nil, layer, nil, level)
        t.codex = true
        sliced(t, file)
        if h then
            t:SetHeight(h)
            t:SetPoint("LEFT", target, "LEFT", -outset, 0)
            t:SetPoint("RIGHT", target, "RIGHT", outset, 0)
        elseif outset ~= 0 then
            t:SetPoint("TOPLEFT", target, "TOPLEFT", -outset, outset)
            t:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", outset, -outset)
        else
            t:SetAllPoints(target)
        end
        return t
    end
    local shape = (STYLE[name] or {})[5] == "frame" and "frame" or nil
    if shape then
        -- The window is the web model's stack of layers, bottom to top: the drop shadow outside it,
        -- the fill, the fine hatch, the light (glows, lit top edge, inner shade), the header's
        -- sheen, the outline and the two lit corners.
        local shadow = owner:CreateTexture(nil, layer, nil, sub)
        shadow.codex = true
        sliced(shadow, "shadow")
        -- 0 20px 60px rgba(0,0,0,.45): the picture's solid middle starts 48 px in, so it is the
        -- window's size 20 px lower.
        shadow:SetVertexColor(1, 1, 1, 0.45)
        shadow:SetPoint("TOPLEFT", target, "TOPLEFT", -48, 28)
        shadow:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 48, -68)
        s.shadow = shadow
        sub = sub + 1
    end
    s.m = piece(shape or "round", sub)
    local function outlineFile(style)
        if shape then
            return "frame-ring"
        end
        if style == "tile" or style == "panel" or (style and style:match("^btn%-")) then
            return "clip-ring"
        end
        return "ring"
    end
    s.ring = piece(outlineFile(name), math.min(7, sub + (shape and 4 or 1)))
    snapContour(s.ring)
    if shape then
        local simple = rawget(target, "simpleLayout")
        if simple or (rawget(target, "expertLayout") and UI.WINDOW_W == 1180 and UI.WINDOW_H == 787) then
            -- These frames scale as a unit. Pre-filtering the hatch at the
            -- logical size avoids seams, and takes five regions at any zoom.
            s.frameRules = not simple
            s.arrange = windowMaterial(owner, layer, sub + 1, target, simple, s)
        else
            -- Tile in UI units. Cropping the two trailing edges keeps the pitch
            -- constant at different window sizes and avoids a stretched last tile.
            -- One period is 10 CSS pixels along the diagonal. The shared
            -- texture has 22 periods. Project its pitch separately on each axis.
            local pitch = 22 * 10 * math.sqrt(2)
            local tileW = pitch * 1180 / 1440
            local tileH = pitch * 787 / 960
            local tiles = {}
            local function tile(i)
                if not tiles[i] then
                    local part = owner:CreateTexture(nil, layer, nil, sub + 1)
                    part.codex = true
                    part:SetTexture(PATH .. "hatch")
                    part:SetVertexColor(1, 1, 1, 0.013)
                    tiles[i] = part
                end
                return tiles[i]
            end
            s.hatch = tile(1)
            local function arrange()
                local w = (tonumber((target:GetWidth())) or 0) - 2
                local height = (tonumber((target:GetHeight())) or 0) - 2
                local count = 0
                local function band(left, top, right, bottom)
                    for y = math.floor(top / tileH) * tileH, bottom - 0.001, tileH do
                        local y1, y2 = math.max(top, y), math.min(bottom, y + tileH)
                        for x = 0, right - 0.001, tileW do
                            count = count + 1
                            local part = tile(count)
                            local x1, x2 = math.max(left, x), math.min(right, x + tileW)
                            part:ClearAllPoints()
                            part:SetPoint("TOPLEFT", target, "TOPLEFT", x1 + 1, -y1 - 1)
                            part:SetSize(x2 - x1, y2 - y1)
                            part:SetTexCoord((x1 - x) / tileW, (x2 - x) / tileW, (y1 - y) / tileH, (y2 - y) / tileH)
                            part:Show()
                        end
                    end
                end
                if s.on and w > 34 and height > 34 then
                    band(17, 0, w, 17)
                    band(0, 17, w, height - 17)
                    band(0, height - 17, w - 17, height)
                end
                for i = count + 1, #tiles do
                    tiles[i]:Hide()
                end
            end
            s.arrange = arrange
            if target.HookScript then
                target:HookScript("OnSizeChanged", arrange)
            end
            s.light = piece("window-light", sub + 2)
            s.light:SetVertexColor(1, 1, 1, 1)
            local sheen = owner:CreateTexture(nil, layer, nil, sub + 3)
            sheen.codex = true
            sheen:SetHeight(T.expert.top)
            sheen:SetPoint("TOPLEFT", target, "TOPLEFT", 18, -1)
            sheen:SetPoint("TOPRIGHT", target, "TOPRIGHT", -1, -1)
            sheen:SetColorTexture(1, 1, 1, 1)
            local ok = sheen.SetGradient
                and CreateColor
                and pcall(sheen.SetGradient, sheen, "VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.025))
            if not ok then
                sheen:SetColorTexture(1, 1, 1, 0.012)
            end
            s.sheen = sheen
        end
        local edge = owner:CreateTexture(nil, layer, nil, sub + 3)
        edge.codex = true
        edge:SetTexture(PATH .. "edge")
        edge:SetHeight(1)
        edge:SetPoint("TOPLEFT", target, "TOPLEFT", 18, -1)
        edge:SetPoint("TOPRIGHT", target, "TOPRIGHT", -1, -1)
        -- The thinner expert border shares its last pixel with the light.
        s.edgeOpacity = simple and 0.6 or 0.43
        edge:SetVertexColor(C.blue[1], C.blue[2], C.blue[3], s.edgeOpacity)
        s.edgeLight = edge
        if s.frameRules then
            local glint = owner:CreateTexture(nil, layer, nil, sub + 3)
            glint.codex = true
            glint:SetTexture(PATH .. "weave")
            glint:SetTexCoord(4 / 1024, 900 / 1024, 1012 / 1024, 1016 / 1024)
            glint:SetSize(896, 4)
            glint:SetPoint("TOPLEFT", target, "TOPLEFT", 24, 0)
            s.glint = glint
        end
        -- Both diagonals keep their own gradient stops and scale. The
        -- lower corner is fainter, even when using a custom accent.
        local function corner(point, v)
            local mark = owner:CreateTexture(nil, layer, nil, math.min(7, sub + 5))
            local u = s.frameRules and 4 or 36
            mark.codex = true
            mark:SetTexture(PATH .. "frame-lit")
            mark:SetTexCoord(u / 64, (u + 24) / 64, v / 64, (v + 24) / 64)
            mark:SetSize(24, 24)
            mark:SetPoint(point, target, point, 0, 0)
            mark:SetVertexColor(C.blue[1], C.blue[2], C.blue[3], 0.7)
            return mark
        end
        s.lit = corner("TOPLEFT", 4)
        s.litEnd = corner("BOTTOMRIGHT", 36)
    end
    s.mid, s.l, s.r = s.m, s.m, s.m
    s.on = true
    function s:set(style)
        if self.name == style then
            return
        end
        self.name = style
        local st = STYLE[style] or STYLE.panel
        local fill = FILL[style]
        if (style == "btn-blue" or style == "btn-blue-off") and T.customAccent then
            fill = nil
        end
        local square = style == "chip" or style == "field" or style == "field-focus" or style == "field-off"
        local tab = square and "square" or style == "chip-on" and "tab"
        if style == "keycap" or style == "pager" or style == "pager-off" or style == "chart-on" then
            tab = "keycap"
        end
        local file = fill or tab or (shape and "frame" or "round")
        local outline = tab and tab .. "-ring" or outlineFile(style)
        if self.outlineFile ~= outline then
            self.outlineFile = outline
            sliced(self.ring, outline)
        end
        if self.file ~= file then
            self.file = file
            sliced(self.m, file)
        end
        if fill then
            self.m:SetVertexColor(1, 1, 1, st[2])
        elseif st[1] then
            self.m:SetVertexColor(st[1][1], st[1][2], st[1][3], st[2])
        end
        self.hasFill = st[1] ~= nil
        -- Preferences rebuild the palette even while the user is typing.
        local mark = self.fitControl
            and (self.starred and C.coin or self.typing and C.word or rawget(owner, "codexRest"))
        local edge = mark or st[3]
        self.hasRing = edge ~= nil and not self.frameRules
        if edge then
            self.ring:SetVertexColor(edge[1], edge[2], edge[3], mark and 1 or st[4] or 1)
        end
        self:show(self.on)
    end
    -- The outline in another colour (a field that marks a typed price red), until the next :set.
    function s:outline(color, alpha)
        self.hasRing = color ~= nil
        if color then
            self.ring:SetVertexColor(color[1], color[2], color[3], alpha or 1)
        end
        self:show(self.on)
    end
    function s:show(on)
        self.on = on
        -- Keep the neutral toolbar bevel stable as the current page gains
        -- or loses checkable items. The disabled icon and caption still dim.
        local neutral = self.artStyle == "btn-gray" and self.artHeight == 36 and self.name == "btn-off"
        local useArt = on
            and self.art
            and (self.name == self.artStyle or self.name == self.altStyle or neutral or (self.artStyle == "cell" and self.name == "cell-on"))
            and not T.customAccent
        if useArt then
            if self.fitControl then
                useArt = self.fitControl()
            else
                useArt = T.filteredArt(owner)
                    and math.abs((tonumber((owner:GetWidth())) or 0) - self.artWidth) < 0.01
                    and math.abs((tonumber((owner:GetHeight())) or 0) - (self.artHeight or 36)) < 0.01
            end
        end
        if self.art then
            self.art:SetShown(useArt)
        end
        self.m:SetShown(on and not useArt and self.hasFill ~= false)
        self.ring:SetShown(on and not useArt and self.hasRing)
        if self.arrange then
            self.arrange()
        end
        for _, key in ipairs({ "lit", "litEnd", "shadow", "light", "sheen", "edgeLight" }) do
            if self[key] then
                self[key]:SetShown(on)
            end
        end
        if self.glint then
            self.glint:SetShown(on and not T.customAccent)
            self.edgeLight:SetShown(on and T.customAccent == true)
        end
    end
    s:set(name)
    surfaces[s] = true
    return s
end

-- The old shapes, on the box: three pieces of `h` pixels and a nine-piece surface were pictures.
function T.slice3(owner, layer, sub, h, file, target, outset)
    return T.box(owner, layer, sub, file, target, h, outset)
end
function T.slice9(owner, layer, sub, file)
    return T.box(owner, layer, sub, file)
end

-- Ours or already hidden textures are left; every other texture region of a frame is made clear.
local function hideRegions(frame)
    if type(frame) ~= "table" or not frame.GetRegions then
        return
    end
    for _, r in ipairs({ frame:GetRegions() }) do
        if
            type(r) == "table"
            and not rawget(r, "codex")
            and r.SetAlpha
            and r.IsObjectType
            and r:IsObjectType("Texture")
        then
            r:SetAlpha(0)
        end
    end
end
T.hideRegions = hideRegions

local function clear(region)
    if type(region) == "table" and region.SetAlpha then
        region:SetAlpha(0)
    end
end

-- The alternate row is white at 1.5% opacity over the panel. Use a
-- whole alpha step so the same colour survives the client's byte conversion.
C.rowTint = { 1, 1, 1 }
T.rowAlpha = 4 / 255

-- A line between two rows can land between logical pixels. Pick the
-- corresponding filtered stroke from make_kit.table_rules and anchor it
-- relative to the header, so scrolling never moves the row hit targets.
local function projectedRule(rule, y, style, limit)
    local center = math.floor(y + 0.5)
    local offset = y - center + 0.5
    local u, v
    if style < 4 then
        local phase = math.min(959, math.floor(offset * 960 + 0.5))
        u, v = (phase % 256) * 4, math.floor(phase / 256) * 32 + style * 8
    else
        u, v = math.floor(offset * 128) * 4, 128 + (style - 4) * 8
    end
    -- Clip the bottom of a full list to the inside of its card border.
    local tail = limit and math.max(0, math.min(3, math.floor(limit + 0.5) - center)) or 3
    rule:SetTexture(PATH .. "rules")
    rule:SetTexCoord((u + 1) / 1024, (u + 3) / 1024, (v + 1) / 256, (v + 3 + tail) / 256)
    rule:SetHeight(2 + tail)
    return center, tail
end

-- The list caches its logical row positions. A display change can
-- invalidate the stroke alone, with no change in data or hit targets.
local tableRules = setmetatable({}, { __mode = "k" })
local function paintTableRule(rule, spec)
    local header, origin, style = spec.header, spec.origin, spec.style
    local ratio, y = T.pixelRatio(header) or 1, spec.y
    spec.ratio, spec.exact = ratio, fontRatios.exact
    local center, tail, offset
    if not spec.exact and math.abs(ratio - 1) < 0.001 then
        center, tail = projectedRule(rule, y, style, spec.limit)
        offset = origin - center + 2
    else
        local grey = (style == 0 and 43 or style == 1 and 37 or 35) / 255
        snapContour(rule)
        rule:SetColorTexture(grey, grey, grey, 1)
        rule:SetHeight(1 / ratio)
        center = math.floor(y + 0.5)
        tail = spec.limit and math.max(0, math.min(3, math.floor(spec.limit + 0.5) - center)) or 3
        offset = origin - math.floor(y * ratio + 0.5) / ratio
    end
    rule:ClearAllPoints()
    rule:SetPoint("TOPLEFT", header, "BOTTOMLEFT", -3, offset)
    rule:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", spec.gutter + 3, offset)
    return center + tail - origin
end

function T.tableRule(rule, header, origin, depth, style, gutter, limit)
    local spec = tableRules[rule] or {}
    tableRules[rule] = spec
    local scale = 787 / 960
    spec.y = math.floor((origin + depth) / scale + 0.001) * scale
    spec.header, spec.origin, spec.style, spec.gutter, spec.limit = header, origin, style, gutter, limit
    return paintTableRule(rule, spec)
end

function T.refreshTableRules()
    for rule, spec in pairs(tableRules) do
        if spec.exact ~= fontRatios.exact or spec.ratio ~= (T.pixelRatio(spec.header) or 1) then
            paintTableRule(rule, spec)
        end
    end
end

-- A flat separator is snapped to the nearest design pixel. Measure from
-- the same window origin as the rows, even when the frame has been moved.
function T.panelRule(rule, anchor, depth, left, right, style)
    local top = T.windowTop(anchor)
    local start = anchor.GetTop and anchor:GetTop()
    local offset = -depth
    local ratio = T.pixelRatio(anchor)
    if ratio and (fontRatios.exact or math.abs(ratio - 1) >= 0.001) then
        -- The atlas already contains filtered strokes at the design size.
        -- At other scales keep one opaque physical row between controls.
        snapContour(rule)
        rule:SetColorTexture(C.line[1], C.line[2], C.line[3], 1)
        rule:SetHeight(1 / ratio)
        offset = -math.floor(depth * ratio + 0.5) / ratio
    elseif top and start and top >= start then
        local origin, scale = top - start, 787 / 960
        local y = math.floor((origin + depth) / scale + 0.5) * scale
        local center = projectedRule(rule, y, style or 4)
        offset = origin - center + 2
    else
        rule:SetColorTexture(C.line[1], C.line[2], C.line[3], 1)
        rule:SetHeight(1)
    end
    rule:ClearAllPoints()
    rule:SetPoint("TOPLEFT", anchor, "TOPLEFT", left or 0, offset)
    rule:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", right or 0, offset)
end

-- Positions in the border material generated alongside the toolbar. All
-- other baselines still use the fractional stroke for a movable card.
local panelEdges = { [137] = 0, [183] = 2, [737] = 9, [885] = 12, [853] = 21, [273] = 29, [394] = 31, [627] = 34 }
local headEdges = { [183] = 4, [235] = 5, [273] = 6, [229] = 15, [133] = 16, [134] = 17, [253] = 36 }
local footEdges = {
    [170] = 1,
    [260] = 3,
    [693] = 7,
    [724] = 8,
    [872] = 10,
    [873] = 11,
    [942] = 13,
    [930] = 14,
    [840] = 18,
    [892] = 19,
    [932] = 20,
    [914] = 22,
    [381] = 30,
    [614] = 32,
    [563] = 33,
    [853] = 35,
}
local sidebarEdges = { [81] = 23, [914] = 24, [892] = 25, [932] = 26, [708] = 27, [942] = 28 }
local leftEdges = { [19] = 0, [248] = 1, [708] = 2, [887] = 3, [891] = 4, [245] = 5, [358] = 6 }
local rightEdges = { [234] = 7, [698] = 8, [878] = 9, [881] = 10, [1158] = 11, [1161] = 12, [347] = 13 }

-- Only the straight part of a standard column uses the window material.
-- Leave movable cards and both ends of a cut corner on their own outline.
local function cardSide(owner, target, pair, edges, at, y, stop, header)
    local key = header and (edges == leftEdges and "headLeft" or "headRight") or edges
    local side = pair[key]
    local x = at and math.floor(at + 0.5)
    -- The statistics column is anchored on the right. With a scrollbar
    -- its rounded 270-unit width puts the left edge one pixel too far in.
    if
        not header
        and edges == leftEdges
        and x == 888
        and pair.first == 737
        and pair.bottom == 873
        and math.floor(at + pair.width + 0.5) == 1158
    then
        x = 887
    end
    local slot = x and edges[x]
    if not slot or y >= stop or y < 0 or stop > 787 then
        if side then
            side:Hide()
        end
        return
    end
    if not side then
        side = T.rect(owner, "BACKGROUND", pair.house and 0 or 3, C.line)
        side:SetTexture(PATH .. "sides")
        pair[key] = side
    end
    local u = 1 + slot * 9
    local v = header and 704 or 4
    side:SetTexCoord(u / 128, (u + 6) / 128, (y + v) / 1024, (stop + v) / 1024)
    side:SetSize(6, stop - y)
    side:ClearAllPoints()
    side:SetPoint("TOPLEFT", target, "TOPLEFT", x - pair.left - 3, pair.origin - y)
    side:Show()
end

local function hideCardRules(pair)
    if not pair then
        return
    end
    pair.origin = nil
    pair[1]:Hide()
    pair[2]:Hide()
    if pair[leftEdges] then
        pair[leftEdges]:Hide()
    end
    if pair[rightEdges] then
        pair[rightEdges]:Hide()
    end
    if pair.headLeft then
        pair.headLeft:Hide()
    end
    if pair.headRight then
        pair.headRight:Hide()
    end
end

-- A card's edges meet the window gradient. Blend the straight stretches
-- with its local shade and keep the two cut ends on the sliced outline.
-- The optional design height fixes the far edge of bottom-aligned cards.
function T.cardRules(owner, target, hasHead, designHeight, inset, full, house)
    local pair = rawget(owner, "codexRules")
    if not target or fontRatios.exact then
        return hideCardRules(pair)
    end
    local win = UI.win and UI.win.frame
    local top, factor = T.windowTop(target)
    local start = target.GetTop and target:GetTop()
    local finish = target.GetBottom and target:GetBottom()
    if not top or not start or not finish or top < start or start - finish < 10 then
        return hideCardRules(pair)
    end
    local scale = 787 / 960
    local origin = top - start
    local bottom = math.floor((top - finish - (inset or 0)) / scale + 0.5)
    local first = designHeight and bottom - designHeight or math.floor(origin / scale + 0.5)
    -- The fractional height of the price-war summary puts the table at
    -- 253.44 in design units. Its snapped frame origin rounds back to 254.
    if hasHead and first == 254 and bottom == 610 then
        first = 253
    end
    if not pair then
        pair = { T.rect(owner, "BACKGROUND", 4, C.line), T.rect(owner, "BACKGROUND", 4, C.line) }
        owner.codexRules = pair
    end
    local x0 = win.GetLeft and win:GetLeft()
    local x = x0 and target.GetLeft and target:GetLeft()
    local right = x and target.GetRight and target:GetRight()
    local width = right and right - x or tonumber((target:GetWidth())) or 0
    local left = x and x - x0 * factor
    if house then
        local sx = 1180 / 1440
        if
            not left
            or math.abs(left - house[1] * sx) > 2
            or math.abs(origin - house[2] * scale) > 2
            or math.abs(left + width - house[3] * sx) > 2
            or math.abs(top - finish - house[4] * scale) > 2
        then
            return hideCardRules(pair)
        end
        first, bottom = house[2], house[4]
        pair.house = true
    end
    -- Reserve the last two pixels for the filtered header divider. The
    -- alternate side material covers window rows 100..315 in card_sides.
    local y = math.floor(origin + 0.5) + 8
    local stop = math.floor(bottom * scale + 0.5) - 8
    local headBottom = hasHead and owner.GetBottom and owner:GetBottom()
    local split = headBottom and math.floor(top - headBottom + 0.5) - 2
    if not split or split <= y or split > stop or y < 100 or split > 316 then
        split = y
    end
    if
        pair.origin == origin
        and pair.bottom == bottom
        and pair.first == first
        and pair.full == full
        and pair.left == left
        and pair.width == width
        and pair.split == split
    then
        return
    end
    pair.left, pair.width = left, width
    pair.split = split
    pair.origin, pair.bottom, pair.first, pair.full = origin, bottom, first, full
    local column = left and width >= 64 and not rawget(owner, "codexChip") and left
    local startX = house and house[1] * 1180 / 1440 or column
    local endX = house and house[3] * 1180 / 1440 or column and column + width
    cardSide(owner, target, pair, leftEdges, startX, y, split, true)
    cardSide(owner, target, pair, rightEdges, endX, y, split, true)
    cardSide(owner, target, pair, leftEdges, startX, split, stop)
    -- Preserve the highlight at the top right of a totals tile.
    cardSide(owner, target, pair, rightEdges, endX, bottom == 261 and y + 34 or split, stop)
    pair[1]:Show()
    local function place(rule, at, style, slot)
        local center = math.floor(at * scale + 0.5)
        local lead = 2
        local pad = rawget(owner, "codexChip") and 5 or 8
        -- The upper right corner of a totals tile carries its own lit edge.
        local skip = at == first and bottom == 261 and 50 or pad
        local a = left and math.floor(left + pad + 0.5)
        local b = left and math.floor(left + width - skip + 0.5)
        local sidebar = a and a >= 4 and b <= 356 and a < 244
        if sidebar then
            slot = sidebarEdges[at]
        end
        if slot and a and (sidebar or (a >= 244 and b <= 1164)) and a < b then
            local v = 129 + 8 * slot
            local u = sidebar and 0 or 240
            rule:SetTexture(PATH .. "toolbar")
            -- These headers include one more sample on the window side.
            if at == 273 or at == 885 then
                lead = 3
            end
            rule:SetTexCoord((a - u) / 1024, (b - u) / 1024, v / 512, (v + lead + 3) / 512)
            rule:SetHeight(lead + 3)
        else
            projectedRule(rule, at * scale, style)
        end
        rule:ClearAllPoints()
        rule:SetPoint("TOPLEFT", target, "TOPLEFT", pad, origin - center + lead)
        rule:SetPoint("TOPRIGHT", target, "TOPRIGHT", -skip, origin - center + lead)
    end
    local upper = hasHead and (first < 260 and 6 or 7) or (first < 720 and 9 or 8)
    -- The 80 px inset shadow darkens the canvas towards its bottom edge.
    local lower = bottom > 936 and 10 or bottom > 910 and 11 or bottom > 700 and 12 or 13
    place(pair[1], first, upper, (hasHead and headEdges or panelEdges)[first])
    -- If the final row fills the card, leave its own filtered divider in place.
    pair[2]:SetShown(not full)
    if not full then
        local last = bottom - 1
        -- With a scroll gutter the detail row begins at 737 instead of
        -- 736.5. Its half-pixel bottom rounds up in the design grid.
        local edge = left and math.floor(left + width + 0.5)
        if first == 737 and bottom == 873 and (edge == 878 or edge == 1158) then
            last = 873
        end
        place(pair[2], last, lower, footEdges[last])
    end
end

-- Buy, Sell and Auctions use fixed columns sized in design pixels.
-- Rounded frame bounds alone cannot distinguish the two header baselines.
function T.houseRules(owner, target, left, top, right, bottom, hasHead)
    T.cardRules(owner, target, hasHead, nil, nil, nil, { left, top, right, bottom })
end

-- Atlases of the game's chrome, painted flat; the rest stay art.
local ATLAS = {
    ["auctionhouse-rowstripe-1"] = { C.rowTint, T.rowAlpha },
    ["auctionhouse-rowstripe-2"] = { C.rowTint, T.rowAlpha },
    ["auctionhouse-ui-row-highlight"] = { C.goldLine, 0.10 },
    ["auctionhouse-ui-row-select"] = { C.goldFill, 0.85 },
}
-- The scrollbar keeps the game's shapes (a thin track, a thumb, small arrows), drained of colour.
local SCROLL = {
    { "minimal-scrollbar-track", 0.22 },
    { "!minimal-scrollbar-track", 0.22 },
    { "minimal-scrollbar-small-thumb", 0.42 },
    { "minimal-scrollbar-arrow", 0.9 },
}
-- Paints a texture with an atlas of the game's, or flat where the look has a colour for it.
function UI.atlasTexture(texture, name)
    local flat = ATLAS[name]
    if flat then
        texture:SetColorTexture(flat[1][1], flat[1][2], flat[1][3], flat[2])
        texture.atlas = name
        return
    end
    texture:SetAtlas(name)
    for _, p in ipairs(SCROLL) do
        if name:sub(1, #p[1]) == p[1] then
            if texture.SetDesaturated then
                texture:SetDesaturated(true)
            end
            if texture.SetVertexColor then
                texture:SetVertexColor(p[2], p[2], p[2])
            end
            break
        end
    end
end

-- Buttons
local FACES = {
    normal = { "CodexBtn", C.white },
    off = { "CodexBtnOff", C.dim },
    -- The open tab: the same face in gold, so the game's switch to the disabled font colours it.
    tab = { "CodexTabOpen", C.gold },
    primary = { "CodexBtnPrimary", C.white },
}
local function buttonFont(kind)
    local entry = FACES[kind] or FACES.normal
    -- Captions in the regular weight, as on the concept's buttons.
    return T.text(entry[1], 12, entry[2])
end

local function inactiveCaption(variant, small)
    if variant == "filter" then
        return T.text(small and "CodexFilterSmall" or "CodexFilter", small and 10 or 12, C.word)
    end
    return small and face("CodexBtnSmallOff", 10, C.dim) or buttonFont("off")
end

-- The captions that carry a colour: the scan buttons are red, the one action a page is about blue.
local DANGER = { "Reset all", "Delete", "Cancel auction" }
-- The model's Stop (Check all while checks run) is the plain button in an amber edge (.warnb), and
-- Sniper: ON the plain one in a green edge (.on), not a coloured fill.
local WARN = { "Stop" }
local ON = { "Sniper: ON" }
local PRIMARY = {
    "Search",
    "Create Auction",
    "Full scan",
    "Quick scan",
    "Buy",
    "Post all",
    "Post AH-worthy",
    "Continue",
    "Sync now",
}
-- Captions that start like a primary one but are one choice among equals: Buy out on Undercuts and
-- My bids sits beside Wait, Raise or Bid again, so the model draws it plain.
local PLAIN = { "Buy out" }
local function variantFor(text)
    text = tostring(text or "")
    local function matches(key)
        local translated = F.Locale.text(key)
        return text:sub(1, #key) == key or (translated and text:sub(1, #translated) == translated)
    end
    for _, k in ipairs(PLAIN) do
        if matches(k) then
            return nil
        end
    end
    for _, k in ipairs(PRIMARY) do
        if matches(k) then
            return "primary"
        end
    end
    for _, k in ipairs(ON) do
        if matches(k) then
            return "on"
        end
    end
    for _, k in ipairs(WARN) do
        if matches(k) then
            return "warn"
        end
    end
    for _, k in ipairs(DANGER) do
        if matches(k) then
            return "danger"
        end
    end
end

local function look(b)
    local slice = rawget(b, "codexSlice")
    if not slice then
        return
    end
    local enabled = not b.IsEnabled or b:IsEnabled()
    local variant = rawget(b, "codexVariant")
    local name = "btn-gray"
    if variant == "pager" then
        name = enabled and "pager" or "pager-off"
    elseif variant == "select" then
        name = enabled and "field" or "field-off"
    elseif variant == "filter" then
        -- The current filter is selected and has no click action.
        name = enabled and "chip" or "tab-active"
    elseif not enabled then
        name = variant == "primary" and "btn-blue-off" or "btn-off"
    elseif variant == "primary" then
        name = "btn-blue"
    elseif variant == "danger" then
        name = "btn-red"
    elseif variant == "on" then
        name = "btn-on"
    elseif variant == "warn" then
        name = "btn-warn"
    elseif variant == "key" then
        name = "keycap"
    elseif variant == "cell" then
        name = "cell"
    elseif variant == "cell-on" then
        name = "cell-on"
    end
    slice:set(name)
    -- The icon in front of the caption: green while the sniper runs (.btn.on svg), dimmed with the
    -- rest of a disabled button (.btn:disabled at 42%).
    local glyph = rawget(b, "codexIcon")
    if glyph then
        local c = variant == "on" and enabled and C.green or C.white
        if not rawget(glyph, "codexToolbarInk") then
            glyph:SetVertexColor(c[1], c[2], c[3], enabled and 1 or 0.42)
        end
        local spin = rawget(glyph, "codexSpin")
        if spin then
            if variant == "on" and enabled then
                spin:Play()
            else
                spin:Stop()
            end
        end
    end
    if not enabled then
        b.codexPressed:show(false)
    end
    -- A label the fit pass set in the small font (UI.codexButtonFonts) keeps it: in the normal size
    -- it no longer fits the width it was measured for.
    local small = rawget(b, "codexSmall")
    local off = inactiveCaption(variant, small)
    local font = not enabled and off
        or small and face("CodexBtnSmall", 10, C.white)
        or buttonFont(variant == "primary" and "primary" or "normal")
    -- A caption size of the button's own (the simple window's big button), kept through its states.
    if variant == "key" then
        font = T.strong("CodexKeyBinding", 11, C.white)
    end
    local size = rawget(b, "codexSize")
    if size then
        font = face("CodexBtn" .. size .. (enabled and "" or "Off"), size, enabled and C.white or C.dim)
        off = face("CodexBtn" .. size .. "Off", size, C.dim)
    end
    if font and b.SetNormalFontObject then
        b:SetNormalFontObject(font)
        b:SetHighlightFontObject(font)
        b:SetDisabledFontObject(off)
    end
    local fs = b.GetFontString and b:GetFontString()
    if fs and fs.SetTextColor then
        local c = enabled and (variant == "cell" and C.muted or C.white) or (variant == "filter" and C.word or C.dim)
        fs:SetTextColor(c[1], c[2], c[3])
    end
end

function T.button(b, label)
    if rawget(b, "codexSlice") then
        return b
    end
    for _, key in ipairs({ "Left", "Middle", "Right", "Center", "LeftDisabled", "MiddleDisabled", "RightDisabled" }) do
        clear(rawget(b, key))
    end
    for _, getter in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }) do
        if b[getter] then
            local ok, tex = pcall(b[getter], b)
            if ok then
                clear(tex)
            end
        end
    end
    b.codexSlice = T.slice3(b, "BACKGROUND", -6, nil, "btn-gray")
    b.codexFill = b.codexSlice.m
    T.slice3(b, "HIGHLIGHT", 0, nil, "btn-light")
    T.slice3(b, "HIGHLIGHT", 1, nil, "btn-hover")
    local pressed = T.slice3(b, "BACKGROUND", -4, nil, "btn-pressed")
    b.codexPressed = pressed
    pressed:show(false)
    if b.HookScript then
        try(b.HookScript, b, "OnMouseDown", function(self, mouse)
            pressed:show(mouse == "LeftButton" and (not self.IsEnabled or self:IsEnabled()))
        end)
        local function release()
            pressed:show(false)
        end
        try(b.HookScript, b, "OnMouseUp", release)
        try(b.HookScript, b, "OnHide", release)
    end
    b.codexVariant = variantFor(label)
    look(b)
    if hooksecurefunc then
        for _, name in ipairs({ "SetEnabled", "Enable", "Disable" }) do
            try(hooksecurefunc, b, name, look)
        end
        -- A caption that changes (Sniper: OFF / ON, Full scan / Stop) changes the colour with it.
        try(hooksecurefunc, b, "SetText", function(self, text)
            local v = rawget(self, "codexFixed") or variantFor(text)
            if v ~= rawget(self, "codexVariant") then
                self.codexVariant = v
                look(self)
            end
        end)
    end
    return b
end

-- A button given its variant afterwards ("primary", "danger", nil for the plain one); `fixed` keeps
-- it whatever the caption becomes (a page's last button is its primary one, whatever it reads).
function T.variant(b, variant, fixed)
    b.codexVariant = variant
    if fixed then
        b.codexFixed = variant
    end
    look(b)
end

-- The toolbar and deal footer have fixed buttons. Filter the border and gradient as
-- one surface at that size, retaining the regular sliced art for other
-- states, dimensions and palettes. Text, progress and input stay live.
function T.toolbarButton(b, u, width, left, style, v, height)
    local slice = rawget(b, "codexSlice")
    if not slice then
        return
    end
    local art = slice.art
    if not art then
        art = b:CreateTexture(nil, "BACKGROUND", nil, -6)
        art.codex = true
        art:SetTexture(PATH .. "toolbar")
        slice.art = art
        if b.HookScript then
            b:HookScript("OnSizeChanged", function()
                slice:show(slice.on)
            end)
        end
    end
    v, height = v or 4, height or 36
    -- Include the last filter sample below the toolbar on the texture
    -- alone. The button and its input rectangle remain unchanged.
    local tail = v == 4 and 3 or 2
    art:SetTexCoord((u - 2) / 1024, (u + width + 2) / 1024, (v - 2) / 512, (v + height + tail) / 512)
    art:SetSize(width + 4, height + 2 + tail)
    art:SetPoint("TOPLEFT", b, "TOPLEFT", left - 2, 2)
    slice.artStyle, slice.artWidth, slice.artHeight = style, width + left, height
    slice:show(slice.on)
end

-- Only the three fixed-size tabs share the filtered panel background.
-- Keep the sliced fill for wider translations, other scales and palettes.
local chartWidths = { 93.712, 111.934, 118.008 }
function T.chartButton(b, slice, index, card)
    local rules = rawget(card, "codexRules")
    local width = rules and rules.origin and rules.width
    local gutter = width and math.abs(width - 629.72) < 0.5
    if not width or (not gutter and math.abs(width - 633) >= 0.5) then
        slice.artStyle = nil
        return
    end
    slice.artStyle = "chart-on"
    if not slice.art then
        local art = b:CreateTexture(nil, "BACKGROUND", nil, 0)
        art.codex = true
        art:SetTexture(PATH .. "toolbar")
        art:SetPoint("TOPLEFT", b, "TOPLEFT", -2, 2)
        slice.art, slice.artWidth, slice.artHeight = art, chartWidths[index], 18.45
    end
    if slice.gutter == gutter then
        return
    end
    slice.gutter = gutter
    local u, v = 128 * index + 2, gutter and 466 or 434
    local w, h = math.floor(slice.artWidth + 0.5) + 4, gutter and 24 or 23
    slice.art:SetTexCoord(u / 1024, (u + w) / 1024, v / 512, (v + h) / 512)
    slice.art:SetSize(w, h)
end

-- Edit boxes and check boxes
-- A single pass through the window filter keeps the outer and inner
-- edges of these 40px controls on the same baseline. The EditBox still
-- owns input, sizing, selection and the live focus/validation outline.
local controlParts = {
    -- atlas x, y, width, height, anchor x, y, widget width, height, style
    query = { 2, 2, 709, 39, -9, 2, 695, 35, "field" },
    item = { 2, 46, 916, 39, -9, 3, 904, 33, "field" },
    filter = { 738, 2, 94, 37, -3, 2, 88, 33, "btn-gray" },
    search = { 842, 2, 70, 37, -2, 2, 66, 33, "btn-blue" },
    star = { 922, 2, 37, 37, -2, 2, 33, 33, "btn-gray" },
}
-- Price and quantity are real edit boxes. Sale mode and duration are
-- buttons with two matching surfaces, one for each selection state.
for i, width in ipairs({ 57, 57, 57, 57, 58, 57, 58, 57, 57, 58 }) do
    local style = (i >= 3 and i <= 6) and "field" or "cell"
    controlParts[i] = { 2 + (i - 1) * 68, 114, width + 4, 37, -2, 2, width, 33, style }
end
function T.searchControl(owner, role)
    local s = rawget(owner, "codexField") or rawget(owner, "codexSlice")
    if not s then
        return
    end
    local u, v, w, h, x, y, width, height, style = unpack(controlParts[role])
    local t = owner:CreateTexture(nil, "BACKGROUND", nil, -6)
    t.codex = true
    t:SetTexture(PATH .. "search")
    t:SetSize(w, h)
    t:SetPoint("TOPLEFT", owner, "TOPLEFT", x, y)
    s.art, s.artStyle = t, style
    local function region(left, top)
        t:SetTexCoord(left / 1024, (left + w) / 1024, top / 256, (top + h) / 256)
    end
    region(u, v)
    if role == "item" then
        -- Align the fallback with the list, too, including when price
        -- and quantity appear beside the shortened item name field.
        s.m:ClearAllPoints()
        s.m:SetPoint("TOPLEFT", owner, "TOPLEFT", -6, 0)
        s.m:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", 0, 0)
    elseif style == "field" and type(role) == "number" then
        -- The input and the cell have identical bounds. In particular
        -- the input template's left cap must not cover the previous coin.
        s.m:ClearAllPoints()
        s.m:SetAllPoints(owner)
    end
    function s.fitControl()
        if s.typing or rawget(owner, "codexRest") or not T.filteredArt(owner) then
            return false
        end
        if style == "cell" then
            region(u, v + (s.name == "cell-on" and 44 or 0))
        end
        local span = owner:GetWidth()
        if role == "item" then
            local l, r = owner:GetLeft(), owner:GetRight()
            if l and r then
                span = r - l
            end
        end
        return math.abs((span or 0) - width) < 0.5 and owner:GetHeight() == height
    end
    local function fit()
        s:show(s.on)
    end
    local function bind(event, callback)
        if owner:GetScript(event) then
            owner:HookScript(event, callback)
        else
            owner:SetScript(event, callback)
        end
    end
    bind("OnShow", fit)
    bind("OnSizeChanged", fit)
    if style == "field" then
        local function focus(typing)
            s.typing = typing
            s:outline(typing and C.word or rawget(owner, "codexRest") or C.hair)
            local hint = rawget(owner, "ghost")
            if hint and type(role) ~= "number" then
                hint:SetShown(not typing and (owner:GetText() or "") == "")
            end
        end
        bind("OnEditFocusGained", function()
            focus(true)
        end)
        bind("OnEditFocusLost", function()
            focus(false)
        end)
    end
    fit()
    if role == "star" then
        return function(active)
            if active == s.starred then
                return
            end
            s.starred = active
            local left = u + (active and 48 or 0)
            region(left, v)
            s:outline(active and C.coin or C.hair)
        end
    end
    return fit
end

-- Filter the page actions at their normal widths. The reusable Shopping
-- button switches slots when the hidden list is opened. Wider translations
-- and non-native scales continue to use the stretchable button.
local footerSlots = {
    -- enabled u, disabled u/v, button width, artwork width and x offset
    first = { 2, 682, 114, 90, 94, -2 },
    second = { 102, 782, 114, 90, 94, -1 },
    thirdLast = { 202, 882, 114, 95, 99, -3 },
    secondLast = { 310, 682, 158, 90, 95, -3 },
    primary = { 410, 782, 158, 90, 94, -2 },
    cancel = { 510, 882, 158, 112, 116, -2 },
}
function T.footerButton(owner, role)
    local s = rawget(owner, "codexSlice")
    if not s then
        return
    end
    local primary = role == "primary" or role == "cancel"
    s.artStyle = primary and "btn-blue" or "btn-gray"
    s.altStyle = primary and "btn-blue-off" or "btn-off"
    local installed = s.footerSlot
    s.footerSlot = footerSlots[role]
    if installed then
        return s:show(s.on)
    end
    local t = owner:CreateTexture(nil, "BACKGROUND", nil, -6)
    t.codex = true
    t:SetTexture(PATH .. "search")
    s.art = t
    local slot, previous
    function s.fitControl()
        if not T.filteredArt(owner) or owner:GetHeight() ~= 33 then
            return false
        end
        local current = s.footerSlot
        local u, off, row, width, w, dx = unpack(current)
        local left, right = owner:GetLeft(), owner:GetRight()
        local span = left and right and right - left or owner:GetWidth()
        if math.abs((span or 0) - width) >= 0.5 then
            return false
        end
        if current ~= slot then
            t:SetSize(w, 37)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", owner, "TOPLEFT", dx, 2)
        end
        if current ~= slot or previous ~= s.name then
            local v = 202
            if s.name == s.altStyle then
                u, v = off, row
            end
            t:SetTexCoord(u / 1024, (u + w) / 1024, v / 256, (v + 37) / 256)
            slot, previous = current, s.name
        end
        return true
    end
    local function fit()
        s:show(s.on)
    end
    owner:HookScript("OnShow", fit)
    owner:HookScript("OnSizeChanged", fit)
    fit()
end

-- Keep native input box and check button art, checked/disabled states and hit areas.
function T.editbox(e)
    if rawget(e, "codexBg") then
        return e
    end
    -- The template's gold-edged field (InputBoxTemplate's Left, Middle, Right) under ours showed as
    -- a black box with a brown frame: our own edit box, so its pieces are emptied.
    for _, key in ipairs({ "Left", "Middle", "Right", "LeftDisabled", "MiddleDisabled", "RightDisabled" }) do
        local piece = rawget(e, key)
        if type(piece) == "table" and piece.SetAlpha then
            piece:SetAlpha(0)
        end
    end
    -- A dark field with square edges; the outline turns violet while typing and back to its rest colour after.
    local box = T.box(e, "BACKGROUND", -7, "field", e, nil, 0)
    box.m:ClearAllPoints()
    box.m:SetPoint("TOPLEFT", e, "TOPLEFT", -6, -1)
    box.m:SetPoint("BOTTOMRIGHT", e, "BOTTOMRIGHT", 2, 1)
    box.ring:ClearAllPoints()
    box.ring:SetAllPoints(box.m)
    e.codexBg, e.codexField = box.m, box
    if e.HookScript then
        try(e.HookScript, e, "OnEditFocusGained", function()
            if not box.fitControl then
                box:outline(C.blueA)
            end
        end)
        try(e.HookScript, e, "OnEditFocusLost", function()
            if not box.fitControl then
                box:outline(rawget(e, "codexRest") or C.hair)
            end
        end)
    end
    return e
end

-- The outline a field keeps while it is not being typed in (Sell at marks its field red).
function T.fieldOutline(e, color)
    local box = rawget(e, "codexField")
    if box then
        e.codexRest = color
        box:outline(color or C.hair)
    end
end

-- The model's switch: a track 36x20 with a square knob, the accent with the knob at the right when
-- on, grey with it at the left when off. The template's own textures are emptied (this is our own
-- frame); the look follows SetChecked and clicks.
function T.check(box)
    for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetCheckedTexture" }) do
        local t = box[get] and box[get](box)
        if t then
            t:SetAlpha(0)
        end
    end
    local rgb = T.rgb
    local track = box:CreateTexture(nil, "BORDER")
    track:SetSize(36, 20)
    -- A box with its own caption (the game's Buyout Mode) keeps the caption clear: the track,
    -- wider than the box, ends 4 px before the box's right edge and grows to the left.
    if rawget(box, "Text") then
        track:SetPoint("RIGHT", box, "RIGHT", -4, 0)
    else
        track:SetPoint("CENTER", box, "CENTER", 0, 0)
    end
    local knob = box:CreateTexture(nil, "ARTWORK")
    local switch = rawget(box, "codexSwitch")
    snapContour(track)
    snapContour(knob)
    local function show()
        local on = box:GetChecked() and true or false
        local side = fontRatios.exact and 16 or 15
        knob:SetSize(side, side)
        if switch then
            -- The sheet is prefiltered for the design resolution. Reuse
            -- the tintable track and knob at other physical pixel ratios.
            local filtered = not T.customAccent and T.filteredArt(box)
            switch:paint(on, filtered)
            track:SetShown(not filtered)
            knob:SetShown(not filtered)
            if filtered then
                return
            end
        end
        local c = on and rgb.blue or rgb.hair
        track:SetColorTexture(c[1], c[2], c[3], 1)
        local k = on and { 1, 1, 1 } or { 0.86, 0.86, 0.86 }
        knob:SetColorTexture(k[1], k[2], k[3], 1)
        knob:ClearAllPoints()
        knob:SetPoint(on and "RIGHT" or "LEFT", track, on and "RIGHT" or "LEFT", on and -2 or 2, 0)
    end
    local set = box.SetChecked
    box.SetChecked = function(self, on)
        set(self, on)
        show()
    end
    box:SetScript("PostClick", show)
    checkPaint[show] = true
    show()
    return box
end

-- Windows
local CHROME = {
    "NineSlice",
    "Bg",
    "Background",
    "TopTileStreaks",
    "Inset",
    "InsetBorderTop",
    "InsetBorderBottom",
    "InsetBorderLeft",
    "InsetBorderRight",
    "Border",
    "TitleBg",
    "PortraitFrame",
    "TopLeftCorner",
    "TopRightCorner",
    "BotLeftCorner",
    "BotRightCorner",
    "TopBorder",
    "BottomBorder",
    "LeftBorder",
    "RightBorder",
    "Shadows",
}
local function stripChrome(frame)
    for _, key in ipairs(CHROME) do
        clear(rawget(frame, key))
    end
    hideRegions(frame)
end

-- The header of a window: the emblem, the wordmark and, along the window's top edge, a violet line
-- that fades out at both ends, as on the site. `size` is the wordmark's height in pixels.
local function header(w, size, x, y)
    if rawget(w, "codexHeader") then
        return
    end
    w.codexHeader = true
    -- The emblem (Media/Logo.tga, the addon's icon) left of the wordmark, a hairline between them.
    local emblem = w:CreateTexture(nil, "OVERLAY")
    emblem.codex = true
    emblem:SetTexture("Interface\\AddOns\\ForeverFlip\\Media\\Codex-emblem", nil, nil, "TRILINEAR")
    emblem:SetSize(size + 16, size + 16)
    emblem:SetPoint("TOPLEFT", w, "TOPLEFT", x, y - 2)
    w.codexEmblem = emblem
    local rule = T.rect(w, "OVERLAY", 0, C.line)
    rule:SetSize(1, size + 10)
    rule:SetPoint("LEFT", emblem, "RIGHT", 9, 0)
    w.codexRule = rule
    x = x + size + 34
    -- Keep the wordmark legible when the player changes the UI scale.
    local mark = w:CreateFontString(nil, "OVERLAY")
    mark:SetFont(ownFace(C.white) and INTER_BOLD or "Fonts\\FRIZQT__.TTF", size + 4, "")
    mark:SetText(T.wordmark())
    mark:SetJustifyH("LEFT")
    if mark.SetJustifyV then
        mark:SetJustifyV("TOP")
    end
    mark:SetWordWrap(false)
    mark:SetSize(size * 12, size + 12)
    mark:SetPoint("TOPLEFT", w, "TOPLEFT", x, y)
    w.codexMark = mark
    local left, right = T.rect(w, "OVERLAY", 2, C.blue), T.rect(w, "OVERLAY", 2, C.blue)
    for _, piece in ipairs({ left, right }) do
        piece:SetHeight(1)
        if piece.SetGradient and CreateColor then
            local clear, full =
                CreateColor(C.blue[1], C.blue[2], C.blue[3], 0), CreateColor(C.blue[1], C.blue[2], C.blue[3], 0.8)
            try(
                piece.SetGradient,
                piece,
                "HORIZONTAL",
                piece == left and clear or full,
                piece == left and full or clear
            )
        else
            piece:SetAlpha(0.4)
        end
    end
    left:SetPoint("TOPLEFT", w, "TOPLEFT", 20, -1)
    left:SetPoint("TOPRIGHT", w, "TOP", 0, -1)
    right:SetPoint("TOPLEFT", w, "TOP", 0, -1)
    right:SetPoint("TOPRIGHT", w, "TOPRIGHT", -20, -1)
    return mark
end
-- The two straight runs resize with the window. The step between them keeps its shape. The left run
-- starts at `from` (after the tagline, as in the concept) or at the window's edge.
-- The header line as the concept draws it: low from the left edge (`from`) to the first step at `x`
-- (about 28% across the expert window), a long brightening run, a blue stretch, a red step up, and a
-- fading run to the right edge. `row` is the top of the step pictures.
local function headerLine(w, y, offset)
    -- A hairline across the window under the header, and from `x` to the right edge a violet line
    -- with a soft glow under it that fades out to the right, as in the concept.
    local low = T.rect(w, "ARTWORK", 0, C.line)
    low:SetHeight(1)
    w.codexHeaderLow = low
    local glow = picture(w, "ARTWORK", 1, "fracture-run")
    glow:SetHeight(12)
    glow:SetAlpha(0)
    local line = T.rect(w, "ARTWORK", 2, C.goldLine)
    line:SetHeight(1)
    line:SetAlpha(0)
    for _, piece in ipairs({ glow, line }) do
        if piece.SetGradient and CreateColor then
            local c = C.goldLine
            try(
                piece.SetGradient,
                piece,
                "HORIZONTAL",
                CreateColor(c[1], c[2], c[3], 0.9),
                CreateColor(c[1], c[2], c[3], 0)
            )
        else
            piece:SetVertexColor(C.goldLine[1], C.goldLine[2], C.goldLine[3], 0.6)
        end
    end
    local function place(row, x, from)
        low:ClearAllPoints()
        low:SetPoint("TOPLEFT", w, "TOPLEFT", from or 6, row - 11)
        low:SetPoint("TOPRIGHT", w, "TOPRIGHT", -6, row - 11)
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", w, "TOPLEFT", x, row - 11)
        line:SetPoint("TOPRIGHT", w, "TOPRIGHT", -6, row - 11)
        glow:ClearAllPoints()
        glow:SetPoint("LEFT", line, "LEFT", 0, 0)
        glow:SetPoint("RIGHT", line, "RIGHT", 0, 0)
    end
    place(y, offset)
    return place
end

local function footerAccent(w)
    -- The site has no mark at the foot; the lit corner says it.
    return w
end

function T.window(w, background)
    if type(w) ~= "table" or rawget(w, "codexBg") then
        return w
    end
    stripChrome(w)
    local portrait = rawget(w, "PortraitContainer")
    if portrait and portrait.Hide then
        portrait:Hide()
    end
    if background and background.SetColorTexture then
        background:SetColorTexture(0, 0, 0, 0)
    end
    w.codexBg = T.slice9(w, "BACKGROUND", -8, "window").mid
    local title = rawget(w, "TitleContainer")
    local caption = title and rawget(title, "TitleText")
    local name = caption and caption.GetText and caption:GetText() or ""
    if caption then
        -- What the window is called goes small beside the wordmark; the wordmark is the title.
        caption:ClearAllPoints()
        caption:SetPoint("TOPRIGHT", w, "TOPRIGHT", -40, -16)
        caption:SetJustifyH("RIGHT")
        if caption.SetFontObject then
            caption:SetFontObject(T.fontObject("GameFontNormalSmall"))
        end
        local set = caption.SetText
        caption.SetText = function(self, value)
            value = tostring(value or "")
            if value == "ForeverFlip" or value == U.name then
                value = ""
            end
            set(self, T.caps(value))
        end
        caption:SetText(name)
    end
    header(w, 22, 14, -8)
    headerLine(w, -44, 252)
    footerAccent(w)
    local close = rawget(w, "CloseButton") or rawget(w, "close")
    if close then
        T.closeButton(close)
    end
    return w
end

-- The close button, a thin cross.
-- The standard close button retains Blizzard's texture and interaction states.
function T.closeButton(b)
    if rawget(b, "codexBg") then
        return b
    end
    -- Use the standard button hit area and a visible close glyph on the branded shell.
    for _, getter in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }) do
        if b[getter] then
            local ok, tex = pcall(b[getter], b)
            if ok then
                clear(tex)
            end
        end
    end
    b.codexBg = true
    local x = picture(b, "OVERLAY", 0, "control-close")
    x:SetSize(15, 15)
    x:SetPoint("CENTER", b, "CENTER", -1, 0)
    x:SetVertexColor(C.muted[1], C.muted[2], C.muted[3])
    local hover = T.rect(b, "HIGHLIGHT", 0, C.red, 0.25)
    hover:SetAllPoints()
    return b
end

-- The art of a list or table panel: a rounded panel in place of the flat plate.
function T.panelArt(frame, art)
    if art and art.SetAlpha then
        art:SetAlpha(0)
    end
    if not rawget(frame, "codexBg") then
        T.surface(frame, C.plate, C.hair)
    end
end

-- Panels of our own windows (the lists and the pages): flat, with a hairline.
function T.panel(frame, color, line)
    if type(frame) ~= "table" then
        return frame
    end
    stripChrome(frame)
    local bg = rawget(frame, "codexBg")
    local c = color or C.plate
    local card = (not color and line == nil) or (color == C.panel and line == C.line)
    local previousCard = rawget(frame, "codexCard")
    if previousCard then
        -- Re-applying the panel must not replace its cut texture with
        -- a solid rectangle or allocate four new straight edges.
        local fill = card and C.panel or c
        previousCard.m:SetAlpha(1)
        previousCard.m:SetVertexColor(fill[1], fill[2], fill[3], 1)
        previousCard.ring:SetAlpha(1)
        previousCard:outline(line ~= false and (line or C.line) or nil, card and 0.8 or 1)
        return frame
    end
    if not bg and card then
        local panel = T.box(frame, "BACKGROUND", -7, "panel")
        frame.codexCard = panel
        frame.codexBg, frame.codexEdge = panel.m, { panel.ring }
        local previous = 0
        function frame.cardInset(bottom)
            if previous == bottom then
                return
            end
            previous = bottom
            for _, part in ipairs({ panel.m, panel.ring }) do
                part:ClearAllPoints()
                part:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
                part:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, bottom)
            end
        end
        return frame
    end
    if not bg then
        bg = T.rect(frame, "BACKGROUND", -7, c)
        bg:SetAllPoints()
        frame.codexBg = bg
    else
        bg:SetColorTexture(c[1], c[2], c[3], 1)
    end
    if line ~= false then
        T.border(frame, line or C.line)
    end
    return frame
end

-- Pick the active gradient at the current position. The theme can also
-- change while a tab is selected, without opening a different page.
function T.headerSelection(b, x, width)
    local left = math.floor(x + 0.5)
    local right = math.floor(x + width + 0.5)
    if left < 232 or right > 736 or right <= left then
        return
    end
    local wash = b:CreateTexture(nil, "BACKGROUND", nil, 0)
    wash.codex = true
    wash:SetTexture(PATH .. "toolbar")
    wash:SetTexCoord((left - 228) / 1024, (right - 228) / 1024, 60 / 512, 117 / 512)
    wash:SetPoint("TOPLEFT", b, "TOPLEFT", left - x, 0)
    wash:SetSize(right - left, 57)
    wash:Hide()
    b.codexSelection = wash
end

-- The fixed menu has five trading groups followed by the Settings rule.
-- Expanded or scrolled menus keep their own separator at the live row depth.
function T.navRule(rule, anchor, fixed, depth, left, right)
    if not fixed or not T.filteredArt(anchor) then
        T.panelRule(rule, anchor, depth, left, right, 5)
        return
    end
    local y = math.floor((81 + 5 * 42 + 6) * 787 / 960 + 0.5)
    rule:ClearAllPoints()
    rule:SetTexture(PATH .. "toolbar")
    rule:SetTexCoord(16 / 1024, 237 / 1024, 500 / 512, 508 / 512)
    rule:SetPoint("TOPLEFT", anchor, "TOPLEFT", -3, T.expert.top + T.expert.pad - y + 3)
    rule:SetSize(221, 8)
end

function T.navPosition(row, slot, y)
    local selected, bar = row.selected, rawget(row, "codexBar")
    if not bar then
        return
    end
    selected:ClearAllPoints()
    row.codexNavWash = slot and slot <= 6 and not T.customAccent and not fontRatios.exact or false
    bar:SetWidth(fontRatios.exact and 3 or T.metrics.nav.bar)
    if row.codexNavWash then
        local u = 516 + 256 * ((slot - 1) % 2)
        local v = 2 + 42 * math.floor((slot - 1) / 2)
        local start = 81 + 42 * (slot - 1) + (slot == 6 and 16 or 0)
        local offset = T.expert.top + T.expert.pad + y - math.floor(start * 787 / 960 + 0.5)
        selected:SetTexture(PATH .. "toolbar")
        selected:SetVertexColor(1, 1, 1, 1)
        selected:SetTexCoord(u / 1024, (u + 221) / 1024, v / 512, (v + 38) / 512)
        selected:SetPoint("TOPLEFT", row, "TOPLEFT", -3, offset + 3)
        selected:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 3, offset - 3)
    else
        selected:SetTexture(PATH .. "fade")
        selected:SetTexCoord(0, 1, 0, 1)
        selected:SetVertexColor(C.accentSoft[1], C.accentSoft[2], C.accentSoft[3], 1)
        selected:SetAllPoints(row)
    end
    bar:SetColorTexture(C.blue[1], C.blue[2], C.blue[3], 1)
    bar:SetShown(not row.codexNavWash and selected:IsShown())
end

-- Match the two short sides of a page tab to the filtered horizontal rules.
-- Keep the scalable, tintable border for other palettes and sub-tabs.
local function chipEdges(row, on)
    local pair = rawget(row, "codexRules")
    if not pair then
        return
    end
    local scale = 1180 / 1440
    local first = pair.left and math.floor(pair.left / scale + 0.5)
    local last = pair.left and math.floor((pair.left + pair.width) / scale + 0.5)
    local show = pair.origin
        and pair.left
        and pair.first == 137
        and pair.bottom == 171
        and pair.width >= 18
        and first >= 303
        and last <= 1417
        and not T.customAccent
        and T.filteredArt(row)
    if not show then
        if pair.startCap then
            pair.startCap:Hide()
            pair.endCap:Hide()
        end
        return
    end
    if not pair.startCap then
        local function cap()
            local edge = row:CreateTexture(nil, "BACKGROUND", nil, 5)
            edge.codex = true
            edge:SetTexture(PATH .. "chip")
            edge:SetSize(7, 32)
            return edge
        end
        pair.startCap, pair.endCap = cap(), cap()
    end
    -- Both sides follow the direction of the window's diagonal hatch.
    -- The right border sits just inside its snapped design coordinate.
    local function place(edge, boundary, kind)
        local center = math.floor(boundary * scale + 0.5)
        local slot = (boundary - 303) * 3 + kind
        local u, v = 1 + (slot % 113) * 9, 1 + math.floor(slot / 113) * 34
        edge:SetTexCoord(u / 1024, (u + 7) / 1024, v / 1024, (v + 32) / 1024)
        edge:ClearAllPoints()
        edge:SetPoint("TOPLEFT", row, "TOPLEFT", center - pair.left - (kind == 1 and 5 or 2), pair.origin - 110)
        edge:Show()
    end
    place(pair.startCap, first, on and 2 or 0)
    place(pair.endCap, last, 1)
    return true
end

local function chipCountTint(badge, on)
    if not badge then
        return
    end
    local c = on and C.word or C.dim
    badge.text:SetTextColor(c[1], c[2], c[3])
end

local navSlots = {
    tag = 1,
    ["shopping-cart"] = 2,
    coins = 3,
    lightbulb = 4,
    ["chart-no-axes-column-increasing"] = 5,
    settings = 6,
}

-- The first 128 columns hold the sidebar. Each tab icon uses two columns
-- of cells from tools/icons/header.py, one for each selection state.
local chipSlots = {}
for i, name in ipairs({
    "layout-grid",
    "refresh-cw",
    "layers",
    "gavel",
    "shopping-bag",
    "house",
    "sparkles",
    "hammer",
    "trending-up",
    "list",
    "eye-off",
    "coins",
    "clock",
    "down",
    "route",
    "tag",
    "target",
    "sprout",
    "swords",
    "package",
    "chart-no-axes-column-increasing",
    "book",
}) do
    chipSlots[name] = 129 + (i - 1) * 40
end

local function chipInk(row, icon, on, column)
    local pair = rawget(row, "codexRules")
    if
        not column
        or not pair
        or not pair.left
        or not pair.origin
        or pair.first ~= 137
        or pair.bottom ~= 171
        or pair.width < 32
    then
        return false
    end
    -- Selected tabs have a two-pixel leading border. Round in design
    -- units before projecting the icon to the nearest texture sample.
    local design = math.floor(pair.left * 1440 / 1180 + (on and 13 or 12) + 0.5)
    local x = design * 1180 / 1440
    local center = math.floor(x + 0.5)
    local phase = math.floor((x - center) * 24 + 12.5)
    local u, v = column + (on and 20 or 0), 1 + phase * 20
    if not rawget(row, "codexNavProjected") then
        T.releaseIcon(icon)
        icon:SetTexture(PATH .. "sidebar", nil, nil, "TRILINEAR")
        icon:SetVertexColor(1, 1, 1)
        icon:ClearAllPoints()
        icon:SetSize(18, 18)
        row.codexNavProjected = true
    end
    icon:SetTexCoord(u / 1024, (u + 18) / 1024, v / 512, (v + 18) / 512)
    icon:SetPoint("TOPLEFT", row, "TOPLEFT", center - pair.left - 3, pair.origin - 117)
    return true
end

-- Use the tintable line icon for scrolled menus, secondary rows, scaled
-- layouts and alternate palettes.
local function navInk(row, icon, on)
    local name = rawget(row, "codexNavName")
    local slot = navSlots[name]
    local chip = rawget(row, "codexChip")
    local native = UI.WINDOW_W == 1180
        and UI.WINDOW_H == 787
        and not T.customAccent
        and T.textDelta == 0
        and T.filteredArt(row)
    if native and chip and chipInk(row, icon, on, chipSlots[name]) then
        return
    end
    if native and slot and UI.categories and UI.categories[slot] == row and (UI.menuMaxOffset or 0) == 0 then
        local i = slot - 1
        local u, v = 4 + 32 * (i % 3), 4 + 32 * math.floor(i / 3) + (on and 64 or 0)
        if not rawget(row, "codexNavProjected") then
            local m = T.expert
            local top = m.top + m.pad + m.menuTop + i * m.menuStep + (slot == 6 and 13 or 0)
            local glyph = 81 + i * 42 + (slot == 6 and 16 or 0) + 10
            T.releaseIcon(icon)
            icon:SetTexture(PATH .. "sidebar", nil, nil, "TRILINEAR")
            icon:SetVertexColor(1, 1, 1)
            icon:ClearAllPoints()
            icon:SetSize(22, 22)
            icon:SetPoint("TOPLEFT", row, "TOPLEFT", 7, top - math.floor(glyph * 787 / 960 + 0.5) + 3)
            row.codexNavProjected = true
        end
        icon:SetTexCoord(u / 1024, (u + 22) / 1024, v / 512, (v + 22) / 512)
        return
    end
    if rawget(row, "codexNavProjected") then
        icon:ClearAllPoints()
        local m = chip and T.metrics.chip or T.metrics.nav
        T.asset(icon, "icon-" .. name, m.icon, chip and 14 or 18)
        icon:SetPoint("LEFT", row, "LEFT", m.inset + (chip and 0.5 or 0), -1)
        row.codexNavProjected = nil
    end
    local c = on and C.word or C.muted
    icon:SetVertexColor(c[1], c[2], c[3])
end

function T.refreshChipInk()
    for _, chip in ipairs(UI.chips or {}) do
        local paint = rawget(chip.row, "codexPaint")
        if paint then
            paint(chip.on)
        end
    end
end

-- The open page has a violet wash fading to the right and a 3 px accent
-- bar on its left edge. Other pages have muted text and a faint hover.
function T.nav(row)
    -- A translucent highlight follows the open page and its icon.
    local selected, highlight = row.selected, row.highlight
    local function paint(on)
        local bar = rawget(row, "codexBar")
        local capped = rawget(row, "codexChip") and chipEdges(row, on)
        if bar then
            bar:SetShown(on and not capped and not rawget(row, "codexNavWash"))
        end
        if row.label then
            local t = on and C.white or C.soft
            if rawget(row, "codexChip") then
                t = on and C.word or C.muted
            end
            row.label:SetTextColor(t[1], t[2], t[3])
        end
        local box = rawget(row, "codexChipBox")
        if box then
            box:set(on and "chip-on" or "chip")
            chipCountTint(rawget(row, "codexBadge"), on)
        end
        local icon = rawget(row, "codexNavIcon")
        if icon then
            navInk(row, icon, on)
        end
    end
    if not rawget(row, "codexBox") then
        selected:ClearAllPoints()
        selected:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        selected:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
        -- Use a tintable alpha ramp so the wash fades along the x axis.
        local a = C.accentSoft
        selected:SetTexture(PATH .. "fade")
        selected:SetVertexColor(a[1], a[2], a[3])
        local bar = T.rect(row, "ARTWORK", 1, C.blue)
        local trim = rawget(row, "codexChip") and 0 or T.metrics.nav.trim
        bar:SetWidth(T.metrics.nav.bar)
        bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -trim)
        bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, trim)
        row.codexBar = bar
        highlight:ClearAllPoints()
        highlight:SetAllPoints(row)
        T.asset(highlight, "btn-light")
        local show, hide = selected.Show, selected.Hide
        selected.Show = function(self, ...)
            paint(true)
            return show(self, ...)
        end
        selected.Hide = function(self, ...)
            paint(false)
            return hide(self, ...)
        end
        row.codexPaint = paint
        row.codexBox = true
    end
    if row.label then
        row.label:SetFontObject(T.text("CodexSidebar", 12, C.soft) or T.fontObject("GameFontHighlightSmall"))
    end
    paint(selected.IsShown and selected:IsShown() and true or false)
end

-- The line icon in front of a menu entry (Media/Codex-icon-*.tga, drawn by tools/icons from Lucide):
-- grey, and violet while its page is open. The label moves right to make room.
function T.navIcon(row, name)
    if rawget(row, "codexNavIcon") then
        return row.codexNavIcon
    end
    local icon = row:CreateTexture(nil, "ARTWORK", nil, 2)
    icon.codex = true
    T.asset(icon, "icon-" .. name, T.metrics.nav.icon, 18)
    icon:SetPoint("LEFT", row, "LEFT", T.metrics.nav.inset, -1)
    local selected = row.selected
    local on = selected and selected.IsShown and selected:IsShown()
    local c = on and C.word or C.muted
    icon:SetVertexColor(c[1], c[2], c[3])
    row.codexNavIcon, row.codexNavName = icon, name
    if row.label then
        row.label:ClearAllPoints()
        row.label:SetPoint("LEFT", row, "LEFT", T.navLabelInset(row), 0)
        row.label:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    end
    return icon
end

-- A page of the open menu group as the site's chip: a square tab on the panel with a thin outline;
-- the open one has a violet edge on the left and a violet label. The row keeps its menu parts
-- (selected, label, icon), so whatever shows or hides `selected` also paints the chip.
function T.chip(row)
    if rawget(row, "codexChip") then
        return row
    end
    row.codexChip = true
    T.nav(row)
    row.selected:SetAlpha(0)
    row.label:SetFontObject(T.text("CodexPageTab", 11, C.muted) or T.fontObject("GameFontHighlightSmall"))
    -- Keep tab text on one line. The final inset absorbs rounding in hinted
    -- fonts for labels without counters, including the longer Settings titles.
    row.label:SetWordWrap(false)
    row.codexChipBox = T.box(row, "BACKGROUND", -2, "chip")
    local bar = rawget(row, "codexBar")
    if bar then
        bar:ClearAllPoints()
        bar:SetWidth(1.64)
        bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -4.1)
        bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    end
    local icon = rawget(row, "codexNavIcon")
    row.label:ClearAllPoints()
    if icon then
        icon:ClearAllPoints()
        local m = T.metrics.chip
        T.asset(icon, "icon-" .. row.codexNavName, m.icon, 14)
        icon:SetPoint("LEFT", row, "LEFT", m.inset + 0.5, -1)
        -- The transparent fringe of a projected icon is outside the
        -- design box and must not affect the caption's layout.
        row.label:SetPoint("LEFT", row, "LEFT", m.inset + m.icon + m.gap, 0)
    else
        row.label:SetPoint("LEFT", row, "LEFT", 10, 0)
    end
    row.label:SetPoint("RIGHT", row, "RIGHT", -T.metrics.chip.endPad, 0)
    local paint = rawget(row, "codexPaint")
    if paint then
        paint(row.selected:IsShown() and true or false)
    end
    return row
end

-- The model's count in a chip (.chip .b): a small dim figure after the label, violet on the open
-- chip, no box. A missing count hides it.
function T.chipCount(row, value)
    local b = rawget(row, "codexBadge")
    if not b then
        local fs = row:CreateFontString(nil, "OVERLAY")
        fs:SetFontObject(T.text("CodexChipCount", 9, C.dim) or T.fontObject("GameFontHighlightSmall"))
        fs:SetPoint("RIGHT", row, "RIGHT", -9.5, 1)
        b = { text = fs }
        row.codexBadge = b
    end
    local n = tonumber(value)
    local shown = n ~= nil and n >= 0
    b.text:SetText(shown and tostring(n) or "")
    b.text:SetShown(shown)
    -- Reserve the counter even when the row has to compress to fit.
    if shown then
        row.label:SetPoint("RIGHT", b.text, "LEFT", -2, -1)
    else
        row.label:SetPoint("RIGHT", row, "RIGHT", -T.metrics.chip.endPad, 0)
    end
    local on = row.selected and row.selected.IsShown and row.selected:IsShown()
    chipCountTint(b, on)
end

-- Use fractional advances for tab layout. Adding rounded GetStringWidth
-- results across a row of nine controls shifts the last tab by several pixels.
-- These are the printable ASCII advances in tools/advances.json (2048/em)
-- and the kerning pairs in the English navigation. Other scripts and zoomed
-- text use the current client's unbounded measure.
local advances = {
    561,
    582,
    803,
    1210,
    1104,
    1676,
    1639,
    471,
    618,
    618,
    854,
    1401,
    444,
    819,
    444,
    798,
    1104,
    1104,
    1104,
    1104,
    1104,
    1104,
    1104,
    1104,
    1104,
    1104,
    444,
    444,
    1401,
    1401,
    1401,
    918,
    1956,
    1321,
    1174,
    1268,
    1436,
    1036,
    1000,
    1405,
    1454,
    545,
    731,
    1188,
    964,
    1839,
    1532,
    1544,
    1147,
    1544,
    1225,
    1088,
    1073,
    1407,
    1272,
    1913,
    1208,
    1132,
    1168,
    618,
    776,
    618,
    1401,
    850,
    549,
    1042,
    1204,
    946,
    1206,
    1071,
    641,
    1206,
    1159,
    496,
    496,
    1018,
    496,
    1764,
    1159,
    1200,
    1204,
    1206,
    712,
    869,
    694,
    1159,
    981,
    1480,
    940,
    991,
    926,
    618,
    490,
    618,
    1401,
}
local pairsInTabs = { Re = -60, St = -66, To = -200, Wa = -80 }
local function chipTextWidth(fs, size)
    local text = fs:GetText() or ""
    local units = 0
    if (T.textDelta or 0) == 0 and text:match("^[ -~]+$") and ownFace(C.muted) then
        for i = 1, #text do
            units = units + advances[text:byte(i) - 31] + (pairsInTabs[text:sub(i, i + 1)] or 0)
        end
    end
    local measure = fs.GetUnboundedStringWidth or fs.GetStringWidth
    local actual = tonumber((measure(fs))) or 0
    if units > 0 then
        local advance = math.ceil(units / 2048 * size * 64) / 64
        return math.max(advance * designX, actual)
    end
    return actual > 0 and actual or #text * 6
end

function T.navLabelInset(row)
    if rawget(row, "isSub") or T.textDelta ~= 0 or not T.filteredArt(row) then
        return 36
    end
    local fs = row.label
    local width = fs.GetUnboundedStringWidth and tonumber((fs:GetUnboundedStringWidth()))
    if not width or width <= 0 then
        return 36
    end
    -- Add padding, icon and gap before rounding. The sidebar itself starts
    -- at the nearest physical pixel. Centre the hinted run in its advance.
    local left = (23 + 12 + 19 + 13) * designX - math.floor(23 * designX + 0.5)
    return left + U.clamp((chipTextWidth(fs, 15.5) - width) / 2, -1, 1)
end

function T.chipWidth(row, selected, compact)
    if (rawget(row, "codexCompact") or false) ~= (compact or false) then
        row.codexCompact = compact
        row.label:SetFontObject(
            T.text(compact and "CodexCompactTab" or "CodexPageTab", 11, C.muted)
                or T.fontObject("GameFontHighlightSmall")
        )
    end
    local m = T.metrics.chip
    local badge = rawget(row, "codexBadge")
    local count = badge and badge.text:IsShown() and chipTextWidth(badge.text, 11.5) or 0
    if fontRatios.exact then
        return math.ceil(chipTextWidth(row.label, 13.5))
            + 20
            + (rawget(row, "codexNavIcon") and 18 or 0)
            + (count > 0 and math.ceil(count) + 4 or 0)
    end
    return chipTextWidth(row.label, 13.5)
        + 2 * m.inset
        + (selected and designX or 0)
        + (rawget(row, "codexNavIcon") and m.icon + m.gap or 0)
        + (count > 0 and count + m.gap or 0)
end

-- The counter may use some end padding when translated letters need it.
-- Re-evaluate after fitting the whole row, including its new count.
function T.fitChip(row, width, trim)
    local badge = rawget(row, "codexBadge")
    local icon = rawget(row, "codexNavIcon")
    local count = badge and badge.text:IsShown()
    if icon then
        icon:SetShown(not trim or trim <= 22)
    end
    if trim then
        local small = trim > 10
        local side = small and 12 or 14
        local gap = trim <= -6 and 7 or trim > 20 and 2 or small and 3 or 4
        local space = 20 - trim
        if icon and trim > 22 then
            icon = nil
            space = space + 18
            gap = 4
        elseif icon then
            space = space + 18 - side - gap
        end
        local inset = math.max(2, math.floor((space + (count and 4 - gap or 0)) / 2))
        if icon then
            local sizes = iconSizes[icon]
            if sizes and sizes[2] ~= side then
                sizes[2] = side
                sizeIcon(icon, sizes)
                icon:SetTexCoord(T.iconCoord(T.scaledIcons[icon], icon))
            end
            icon:SetPoint("LEFT", row, "LEFT", inset, 0)
        end
        local offset = icon and side + gap or 0
        row.label:SetPoint("LEFT", row, "LEFT", inset + offset, 0)
        if count then
            badge.text:SetPoint("RIGHT", row, "RIGHT", -inset, 0)
            row.label:SetPoint("RIGHT", badge.text, "LEFT", -gap, 0)
        else
            row.label:SetPoint("RIGHT", row, "RIGHT", -inset, 0)
        end
        return
    end
    if not count then
        local m = T.metrics.chip
        row.label:SetPoint("LEFT", row, "LEFT", icon and m.inset + m.icon + m.gap or 10, 0)
        row.label:SetPoint("RIGHT", row, "RIGHT", -m.endPad, 0)
        if icon and not rawget(row, "codexNavProjected") then
            icon:SetPoint("LEFT", row, "LEFT", m.inset + 0.5, -1)
        end
        return
    end
    row.label:SetPoint("RIGHT", badge.text, "LEFT", -2, -1)
    local function measure(fs)
        return tonumber((fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()))
            or tonumber((fs:GetStringWidth()))
            or 0
    end
    local m = T.metrics.chip
    local room = width - measure(row.label) - measure(badge.text) - 3
    local offset = icon and m.icon + m.gap or 0
    local inset = U.clamp((room - offset) / 2, 2, icon and m.inset or 10)
    if icon and not rawget(row, "codexNavProjected") then
        icon:SetPoint("LEFT", row, "LEFT", inset + 0.5, -1)
    end
    row.label:SetPoint("LEFT", row, "LEFT", inset + offset, 0)
    badge.text:SetPoint("RIGHT", row, "RIGHT", -U.clamp(room - inset - offset, 2, 9.5), 1)
end

-- The count at the right of a menu entry (the site's .b): grey, violet on the open entry, red when
-- it asks for action. Nil or zero hides it.
function T.badge(row, value, red)
    local b = rawget(row, "codexBadge")
    if not b then
        b = { text = row:CreateFontString(nil, "OVERLAY") }
        b.text:SetFontObject(T.mono("CodexBadge", 10, C.muted) or T.fontObject("GameFontHighlightSmall"))
        b.text:SetPoint("RIGHT", row, "RIGHT", -10, 0)
        b.box = T.box(row, "ARTWORK", 3, "badge", b.text, 14, 6)
        row.codexBadge = b
    end
    local n = tonumber(value)
    local shown = n ~= nil and n > 0
    b.text:SetText(shown and tostring(n) or "")
    b.text:SetShown(shown)
    local on = row.selected and row.selected.IsShown and row.selected:IsShown()
    b.box:set(red and "badge-red" or on and "badge-on" or "badge")
    b.box:show(shown)
    local c = (red or on) and C.white or C.muted
    b.text:SetTextColor(c[1], c[2], c[3])
    return b
end

-- The site's figure tiles (Deals, All cost, Profit, Expected) in a row across `parent`, `h` high:
-- each a panel with an icon in a violet square, a small grey label and the figure under it.
-- Returns the tiles; tile:set(value, color) writes the figure.
local tileColors = { { "blue", "info", "green", "amber" }, { "green", "blue", "red", "amber" } }
local function tileArt(texture, w, h, u, v)
    texture:SetTexture(PATH .. "orb")
    texture:SetTexCoord(u / 256, (u + w) / 256, v / 256, (v + h) / 256)
    texture:SetSize(w, h)
    texture:SetVertexColor(1, 1, 1, 1)
end
function T.kpis(parent, specs, h)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(h)
    local m = T.metrics.tile
    local band = specs[1][3] == "green" and 2 or 1
    local tiles, gap, lastWidth = {}, m.gap
    local function place()
        -- A newly shown strategy page can still report its initial
        -- 3-unit insets. Use the resolved anchors as soon as they exist.
        local left = row.GetLeft and row:GetLeft()
        local right = row.GetRight and row:GetRight()
        local w = left and right and right - left or tonumber((row:GetWidth())) or 0
        if w <= 0 then
            w = 600
        end
        local each = (w - gap * (#tiles - 1)) / #tiles
        for i, tile in ipairs(tiles) do
            if w ~= lastWidth then
                tile:ClearAllPoints()
                local left = (i - 1) * (each + gap)
                tile:SetPoint("TOPLEFT", row, "TOPLEFT", left, 0)
                tile:SetSize(each, h)
            end
            -- The card's absolute position can change at the same width.
            if each > 64 then
                T.cardRules(tile, tile)
            end
            tile.paint()
        end
        lastWidth = w
    end
    for i, spec in ipairs(specs) do
        local tile = CreateFrame("Frame", nil, row)
        T.box(tile, "BACKGROUND", 0, "tile")
        -- The model's tile colour (--tc): the icon, its square at 16% and the corner glow at 12%.
        local tc = C[spec[3] or "blue"] or C.blue
        -- .tile::after: a 90 px disc at 12%, centred 15 px inside the
        -- upper right corner. Only its lower left 60 x 60 is visible.
        local orb = tile:CreateTexture(nil, "BACKGROUND", nil, 5)
        local edge = tile:CreateTexture(nil, "BACKGROUND", nil, 5)
        orb.codex, edge.codex = true, true
        tile.orb = orb
        -- .ti: 36 px at 0.82, in the middle of the tile's height.
        local square = CreateFrame("Frame", nil, tile)
        square:SetSize(m.square, m.square)
        square:SetPoint("LEFT", tile, "LEFT", m.inset + (band == 1 and 0.24 or 0), 0)
        local fill = square:CreateTexture(nil, "BACKGROUND", nil, 1)
        local icon = square:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("CENTER", square, "CENTER", 0, 0)
        T.asset(icon, "icon-" .. spec[1], m.icon, 18)
        local lastAccent, filtered, lastLeft
        function tile.paint()
            -- GetWidth can still reflect the provisional size during layout.
            -- The card rules have just resolved both anchors against the window.
            local rules = rawget(tile, "codexRules")
            local x = rules and rules.origin and rules.left
            local pitch = band == 1 and 281.5 or 280.5
            local start = (303 + (i - 1) * pitch) * 1180 / 1440
            local useArt = not T.customAccent
                and h == 64
                and x ~= nil
                and math.abs(x - start) < 1
                and math.abs(rules.width - (pitch - 12) * 1180 / 1440) < 1
                and tileColors[band][i] == spec[3]
            local accent = F.db and F.db.settings and F.db.settings.accent
            if filtered == useArt and lastAccent == accent and lastLeft == x then
                return
            end
            filtered, lastAccent, lastLeft = useArt, accent, x
            icon:SetVertexColor(tc[1], tc[2], tc[3])
            fill:ClearAllPoints()
            orb:ClearAllPoints()
            edge:SetShown(useArt)
            if useArt then
                tileArt(edge, 11, 70, ((band - 1) * 4 + i - 1) * 13 + 1, 145)
                edge:ClearAllPoints()
                edge:SetPoint("TOPLEFT", tile, "TOPLEFT", start - x - 3, 3)
                tileArt(orb, 54, 70, (i - 1) * 56 + 1, (band - 1) * 72 + 1)
                orb:SetPoint("TOPRIGHT", tile, "TOPRIGHT", 3, 3)
                tileArt(fill, 36, 36, (i - 1) * 38 + (band == 1 and 105 or 1), band == 1 and 145 or 217)
                fill:SetPoint("TOPLEFT", square, "TOPLEFT", -3, 3)
            else
                local side = math.min(60 * 1180 / 1440, h - 2)
                orb:SetPoint("TOPRIGHT", tile, "TOPRIGHT", -1, -1)
                orb:SetTexture(PATH .. "orb")
                orb:SetTexCoord(0.75, 0.75 + 1 / 6, 1 - 1 / 6, 1)
                orb:SetSize(side, side)
                orb:SetVertexColor(tc[1], tc[2], tc[3], 0.12)
                fill:SetAllPoints(square)
                fill:SetColorTexture(tc[1], tc[2], tc[3], 0.16)
            end
        end
        -- .lbl: the caption in capitals, spaced, dim.
        local label = tile:CreateFontString(nil, "OVERLAY")
        label:SetFontObject(T.caption("CodexKpiLabel", 9.1, C.dim) or T.fontObject("GameFontHighlightSmall"))
        label:SetPoint("TOPLEFT", tile, "TOPLEFT", m.text, -8.83)
        label:SetPoint("RIGHT", tile, "RIGHT", -6, 0)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        label:SetText(T.caps(tostring(spec[2] or "")))
        local value = tile:CreateFontString(nil, "OVERLAY")
        value:SetFontObject(T.strong("CodexKpiValue", 16, C.white) or T.fontObject("GameFontHighlight"))
        value:SetPoint("TOPLEFT", tile, "TOPLEFT", m.text, -21.5)
        value:SetPoint("RIGHT", tile, "RIGHT", -6, 0)
        value:SetJustifyH("LEFT")
        value:SetWordWrap(false)
        -- .sub: one dim line under the figure.
        local sub = tile:CreateFontString(nil, "OVERLAY")
        sub:SetFontObject(T.text("CodexKpiSub", 10, C.dim) or T.fontObject("GameFontHighlightSmall"))
        sub:SetPoint("TOPLEFT", tile, "TOPLEFT", m.text, -41.7)
        sub:SetPoint("RIGHT", tile, "RIGHT", -6, 0)
        sub:SetJustifyH("LEFT")
        sub:SetWordWrap(false)
        tile.label, tile.value, tile.sub = label, value, sub
        function tile:set(text, color, note)
            self.paint()
            local c = color or C.white
            self.value:SetText(text or "")
            self.value:SetTextColor(c[1], c[2], c[3])
            self.sub:SetText(note or "")
        end
        tile:set("-")
        tiles[i] = tile
    end
    row:SetScript("OnSizeChanged", place)
    row:SetScript("OnShow", place)
    row.place = place
    place()
    row.tiles = tiles
    return row
end

-- The 16 px toolbar icons have a three-pixel filtering fringe on each side.
-- Their anchors stay on the FontString so that changes to the countdown or
-- translation move the entire group without having to measure the caption.
local toolbarInk = {
    search = { u = 132, gap = 6 },
    crosshair = { u = 164, gap = 5 },
    check = { u = 196, gap = 4.5 },
}
local function toolbarIcon(button, fs, icon, name)
    local cell, slice = toolbarInk[name], rawget(button, "codexSlice")
    if not cell or not slice or not slice.art or slice.artHeight ~= 36 then
        return
    end
    local function arrange()
        local use = slice.name == slice.artStyle
            and slice.art:IsShown()
            and not T.customAccent
            and not rawget(button, "codexSmall")
            and T.textDelta == 0
            and T.filteredArt(button)
        if use and name == "search" then
            local label = button:GetText()
            use = label ~= F.Locale.text("Stop scan") and label ~= F.Locale.text("Stop quick scan")
        end
        if use == (rawget(icon, "codexToolbarInk") == true) then
            return
        end
        icon.codexToolbarInk = use
        icon:ClearAllPoints()
        if use then
            T.releaseIcon(icon)
            icon:SetTexture(PATH .. "header", nil, nil, "TRILINEAR")
            icon:SetTexCoord(cell.u / 256, (cell.u + 22) / 256, 68 / 128, 90 / 128)
            icon:SetVertexColor(1, 1, 1, 1)
            icon:SetSize(22, 22)
            icon:SetPoint("RIGHT", fs, "LEFT", -cell.gap, 0)
        else
            icon:SetSize(16, 16)
            T.asset(icon, "icon-" .. name)
            icon:SetVertexColor(C.white[1], C.white[2], C.white[3])
            icon:SetPoint("RIGHT", fs, "LEFT", -8, 0)
        end
    end
    slice.arrange = arrange
    if hooksecurefunc then
        try(hooksecurefunc, T, "refreshEdges", arrange)
        if name == "search" then
            try(hooksecurefunc, button, "SetText", arrange)
        end
    end
    if button.HookScript then
        button:HookScript("OnShow", arrange)
    end
    arrange()
end

-- A line icon on the left of a text button (Full scan, Sniper, Check all), the text moved right of it.
function T.buttonIcon(button, name, color, offset)
    if rawget(button, "codexIcon") then
        return button.codexIcon
    end
    -- .btn svg: 20 px, 10 px before the caption, the two centred together (at 0.82: 16 and 8).
    local icon = picture(button, "OVERLAY", 2, "icon-" .. name, 16)
    local c = color or C.white
    icon:SetVertexColor(c[1], c[2], c[3])
    local fs = button.GetFontString and button:GetFontString()
    if fs then
        fs:ClearAllPoints()
        fs:SetPoint("CENTER", button, "CENTER", 12 + (offset or 0), 0)
        icon:SetPoint("RIGHT", fs, "LEFT", -8, 0)
        toolbarIcon(button, fs, icon, name)
    else
        icon:SetPoint("LEFT", button, "LEFT", 9, 0)
    end
    -- .btn.on svg turns once every 3 s while the sniper runs.
    if icon.CreateAnimationGroup then
        local ok, group = pcall(icon.CreateAnimationGroup, icon)
        if ok and group and group.CreateAnimation then
            local turn = group:CreateAnimation("Rotation")
            if turn and turn.SetDegrees then
                turn:SetDegrees(-360)
                turn:SetDuration(3)
                group:SetLooping("REPEAT")
                icon.codexSpin = group
            end
        end
    end
    button.codexIcon = icon
    look(button)
    return icon
end

-- Lua 5.1's string.upper uses the host locale on each byte, including UTF-8
-- continuation bytes. Capitalize only ASCII letters in the visible caption.
local capitals = {}
for code = string.byte("a"), string.byte("z") do
    capitals[string.char(code)] = string.char(code - 32)
end
function T.caps(text)
    if type(text) ~= "string" or not text:find("[a-z]") then
        return text
    end
    if not text:find("|", 1, true) then
        return (text:gsub("[a-z]", capitals))
    end
    local keep = {}
    local function hold(x)
        keep[#keep + 1] = x
        return "" .. #keep .. ""
    end
    text = text:gsub("|T.-|t", hold):gsub("|A.-|a", hold):gsub("|H.-|h", hold)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", hold):gsub("|cn[%w_]+:", hold):gsub("|[rhn]", hold)
    text = text:gsub("[a-z]", capitals)
    return (text:gsub("(%d+)", function(i)
        return keep[tonumber(i)]
    end))
end

-- A column header of a results table: monospaced muted text on the head grey, as on the site.
function T.header(h, sharedBand)
    -- The model's headers are in capitals (thead th: uppercase).
    if not rawget(h, "codexCaps") and h.SetText then
        h.codexCaps = true
        -- GetText still answers the header's own words (the sort and the tests find columns by them).
        local setText, getText = h.SetText, h.GetText
        h.SetText = function(self, value)
            self.codexWords = value
            return setText(self, T.caps(value))
        end
        if getText then
            h.GetText = function(self)
                local words = rawget(self, "codexWords")
                if words ~= nil then
                    return words
                end
                return getText(self)
            end
        end
        local shown = getText and getText(h)
        if shown then
            h:SetText(shown)
        end
    end
    for _, key in ipairs({ "Left", "Middle", "Right" }) do
        clear(rawget(h, key))
    end
    hideRegions(h)
    local font = T.monoFont() or T.fontObject("GameFontHighlightSmall")
    if font and h.SetNormalFontObject then
        h:SetNormalFontObject(font)
        h:SetHighlightFontObject(font)
        h:SetDisabledFontObject(font)
    end
    local fs = h.GetFontString and h:GetFontString()
    if fs and fs.SetFontObject and font then
        fs:SetFontObject(font)
    end
    if fs and fs.SetTextColor then
        fs:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
    end
    if not sharedBand and not rawget(h, "codexTile") then
        h.codexTile = T.rect(h, "BACKGROUND", -6, C.head)
        h.codexTile:SetAllPoints(h)
    end
end

-- The progress strip.
function T.progress(bar)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(C.word[1], C.word[2], C.word[3])
end

-- The track and thumb of our scroll bars are flat strips (the three parts the game's art has join
-- into one); the arrows are chevrons from the icon sheet.
function T.scrollPart(texture, name)
    local s = STYLE[name]
    if s and not T.iconCoord(name) then
        texture:SetColorTexture(s[1][1], s[1][2], s[1][3], s[2])
        return
    end
    T.asset(texture, name)
end

local BUTTON_TEXTURES = { "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }

-- Existing Button click handlers and native hit areas stay in place.
function T.glyph(button, name, size)
    for _, getter in ipairs(BUTTON_TEXTURES) do
        if button[getter] then
            clear(button[getter](button))
        end
    end
    local glyph = picture(button, "ARTWORK", 0, name, size)
    glyph:SetPoint("CENTER", button, "CENTER", 0, 0)
    local hover = picture(button, "HIGHLIGHT", 0, "btn-light")
    hover:SetAllPoints()
    if hooksecurefunc then
        local function tint(b)
            local shade = (not b.IsEnabled or b:IsEnabled()) and 1 or 0.4
            glyph:SetVertexColor(shade, shade, shade)
        end
        for _, method in ipairs({ "SetEnabled", "Enable", "Disable" }) do
            try(hooksecurefunc, button, method, tint)
        end
        tint(button)
    end
    return glyph
end

-- The standard table pitch advances by a quarter pixel each row. Project
-- only the border. The client texture, its tooltip and hit box stay put.
function T.positionItemRim(rim, icon, center, projected, side)
    local step = math.floor(projected * 4 + 0.5)
    local y = 128 + (step % 4) * 32
    local scale = side / (T.metrics.table.icon - 2 * T.metrics.table.rim)
    rim:SetTexCoord(992 / 1024, 1023 / 1024, y / 256, (y + 32) / 256)
    rim:SetSize(31 * scale, 32 * scale)
    rim:SetPoint("CENTER", icon, "CENTER", 0, center - math.floor(step / 4))
end

function T.itemRim(owner, icon, preview, projected)
    snapContour(icon)
    local rim
    if projected then
        rim = owner:CreateTexture(nil, "OVERLAY", nil, 1)
        rim.codex = true
        rim:SetTexture(PATH .. "rules")
        T.positionItemRim(rim, icon, 0, 0, T.metrics.table.icon - 2 * T.metrics.table.rim)
    else
        rim = picture(owner, "OVERLAY", 1, "item-rim")
        if not preview then
            sliced(rim, "item-ring")
            -- The rounded stroke and dark inset share a full-colour nine-slice.
            rim:SetVertexColor(1, 1, 1, 1)
        end
        rim:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
        rim:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
    end
    if hooksecurefunc then
        rim:Hide()
        try(hooksecurefunc, icon, "SetTexture", function(_, asset)
            if not F.Compat.secret(asset) then
                rim:SetShown(asset ~= nil)
            end
        end)
    end
    return rim
end

function T.tab(tab, selected, flat)
    local plate = rawget(tab, "codexTabPlate")
    if not plate then
        for _, field in ipairs({
            "Left",
            "Middle",
            "Right",
            "LeftActive",
            "MiddleActive",
            "RightActive",
            "LeftDisabled",
            "MiddleDisabled",
            "RightDisabled",
            "HighlightTexture",
        }) do
            clear(rawget(tab, field))
        end
        hideRegions(tab)
        plate = T.slice3(tab, "BACKGROUND", -6, flat and 26 or 21, flat and "tab-flat" or "tab-idle")
        tab.codexTabPlate = plate
        T.slice3(tab, "HIGHLIGHT", 0, flat and 26 or 21, "btn-light")
        if flat then
            -- The site's open tab: a violet line under the label.
            local line = T.rect(tab, "ARTWORK", 2, C.blue)
            line:SetHeight(2)
            line:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 12, 3)
            line:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -12, 3)
            tab.codexTabLine = line
        end
    end
    if flat then
        plate:set("tab-flat")
        plate:show(selected and true or false)
        local line = rawget(tab, "codexTabLine")
        if line then
            line:SetShown(selected and true or false)
        end
        return plate
    end
    plate:set(selected and "tab-active" or "tab-idle")
    return plate
end

-- The scroll track and thumb are too thin for a rounded corner: a flat strip, 4 px wide.
local function verticalSlice(bar, name)
    local s = STYLE[name]
    local strip = T.rect(bar, "BACKGROUND", -5, s[1], s[2])
    strip:SetWidth(4)
    strip:SetPoint("TOP", bar, "TOP", 0, 0)
    strip:SetPoint("BOTTOM", bar, "BOTTOM", 0, 0)
end

local sliders = setmetatable({}, { __mode = "k" })
function T.scrollbar(bar)
    if sliders[bar] then
        return
    end
    local thumb = rawget(bar, "ThumbTexture")
    if thumb then
        sliders[bar] = true
        thumb:SetTexCoord(0, 1, 0, 1)
        local s = STYLE["scroll-thumb"]
        thumb:SetColorTexture(s[1][1], s[1][2], s[1][3], s[2])
        thumb:SetSize(4, 24)
        verticalSlice(bar, "scroll-track")
        for _, direction in ipairs({ "Up", "Down" }) do
            local arrow = rawget(bar, "Scroll" .. direction .. "Button")
            if arrow then
                T.glyph(arrow, direction == "Up" and "scroll-up" or "scroll-down", 16)
            end
        end
        return
    end
    local track = rawget(bar, "Track")
    thumb = track and rawget(track, "Thumb")
    if not thumb then
        return
    end
    sliders[bar] = true
    hideRegions(bar)
    hideRegions(track)
    hideRegions(thumb)
    clear(rawget(bar, "Background"))
    verticalSlice(track, "scroll-track")
    verticalSlice(thumb, "scroll-thumb")
    for _, direction in ipairs({ "Up", "Down" }) do
        local arrow = rawget(bar, direction == "Up" and "Back" or "Forward")
        if arrow then
            clear(rawget(arrow, "Texture"))
            clear(rawget(arrow, "Overlay"))
            T.glyph(arrow, direction == "Up" and "scroll-up" or "scroll-down", 16)
        end
    end
end

-- Tooltips and static dialogs are shared with the game. Keep their original visual state per use.
local function mute(region, hidden)
    if region and region.GetAlpha and region.SetAlpha and hidden[region] == nil then
        hidden[region] = region:GetAlpha() or 1
        region:SetAlpha(0)
    end
end

local function scopedSurface(frame, file, size, corner, clearOnTooltip)
    local surface = rawget(frame, "codexSurface")
    if surface then
        return surface
    end
    if not frame.HookScript then
        return
    end
    local art = T.slice9(frame, "BACKGROUND", -5, file, size, corner)
    local hidden, buttons = {}, {}
    local function restore()
        art:show(false)
        for _, piece in ipairs(surface and surface.extra or {}) do
            piece:Hide()
        end
        for widget, alpha in pairs(hidden) do
            widget:SetAlpha(alpha)
            hidden[widget] = nil
        end
        for _, style in pairs(buttons) do
            style.plate:show(false)
            style.hover:show(false)
            style.pressed:show(false)
            style.active = false
        end
    end
    if not try(frame.HookScript, frame, "OnHide", restore) then
        restore()
        return
    end
    if clearOnTooltip and not try(frame.HookScript, frame, "OnTooltipCleared", restore) then
        restore()
        return
    end
    surface = { art = art, hidden = hidden, buttons = buttons }
    frame.codexSurface = surface
    return surface
end

function T.tooltip(tip, item)
    if tip.IsForbidden and tip:IsForbidden() then
        return
    end
    local surface = scopedSurface(tip, "tooltip", 32, 8, true)
    if surface then
        for _, key in ipairs({ "NineSlice", "TopOverlay", "BottomOverlay" }) do
            mute(rawget(tip, key), surface.hidden)
        end
        surface.art:show(true)
        -- GameTooltip can retain GetItem() across SetOwner/SetText.
        -- Hide both regions even if the next item lookup is restricted.
        for _, piece in ipairs(surface.extra or {}) do
            piece:Hide()
        end
        if item then
            try(T.tooltipIcon, tip, surface)
        end
    end
end

-- The item's large icon beside an item tooltip, as in the concept: our own texture on the tooltip's
-- outer left edge; the game's lines are not moved. It goes when the tooltip is cleared or hidden.
function T.tooltipIcon(tip, surface)
    local link = tip.GetItem and select(2, tip:GetItem())
    if F.Compat.secret(link) or type(link) ~= "string" then
        return
    end
    local id = tonumber(link:match("item:(%d+)"))
    local file = id and F.Compat.itemIcon(id)
    if not file then
        return
    end
    local icon = rawget(tip, "codexIcon")
    if not icon then
        icon = tip:CreateTexture(nil, "ARTWORK")
        icon:SetSize(40, 40)
        icon:SetPoint("TOPRIGHT", tip, "TOPLEFT", -3, -1)
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        local rim = picture(tip, "OVERLAY", 1, "item-rim")
        rim:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
        rim:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
        tip.codexIcon, tip.codexIconRim = icon, rim
        surface.extra = { icon, rim }
    end
    icon:SetTexture(file)
    icon:Show()
    tip.codexIconRim:Show()
end

local function popupButton(b, styles, hidden, variant)
    local style = styles[b]
    if not style then
        style = {
            plate = T.slice3(b, "BACKGROUND", -4, 24, variant),
            hover = T.slice3(b, "HIGHLIGHT", 0, 24, "btn-light"),
            pressed = T.slice3(b, "BACKGROUND", -2, 24, "btn-pressed"),
        }
        styles[b] = style
        local function update()
            if style.active then
                style.plate:set(b:IsEnabled() and style.variant or "btn-off")
                if not b:IsEnabled() then
                    style.pressed:show(false)
                end
            end
        end
        style.update = update
        if hooksecurefunc then
            for _, method in ipairs({ "SetEnabled", "Enable", "Disable" }) do
                try(hooksecurefunc, b, method, update)
            end
        end
        try(b.HookScript, b, "OnMouseDown", function(_, mouse)
            style.pressed:show(style.active and b:IsEnabled() and mouse == "LeftButton")
        end)
        try(b.HookScript, b, "OnMouseUp", function()
            style.pressed:show(false)
        end)
    end
    for _, getter in ipairs(BUTTON_TEXTURES) do
        if b[getter] then
            mute(b[getter](b), hidden)
        end
    end
    style.active, style.variant = true, variant
    style.plate:show(true)
    style.hover:show(true)
    style.pressed:show(false)
    style.update()
end

function T.popup(frame, danger)
    local surface = scopedSurface(frame, "modal", 64, 12)
    if not surface then
        return
    end
    for _, key in ipairs({ "NineSlice", "BG", "Background", "FrameGlow" }) do
        mute(rawget(frame, key), surface.hidden)
    end
    surface.art:show(true)
    for index, button in ipairs(rawget(frame, "Buttons") or {}) do
        popupButton(
            button,
            surface.buttons,
            surface.hidden,
            index == 1 and (danger and "btn-red" or "btn-blue") or "btn-gray"
        )
    end
end

function T.editor(frame)
    return T.slice9(frame, "BACKGROUND", -7, "editor", 32, 6)
end

function UI.popup(which, danger)
    local frame = StaticPopup_Show(which)
    if frame then
        try(T.popup, frame, danger)
    end
end

function T.tipRule(width)
    -- A thin pale-gold line that fades out at both ends, the rule of the 10 December build.
    return ("|T%stooltip-rule:2:%d|t"):format(PATH, math.max(1, math.floor(width + 0.5)))
end

-- The status line: gold text in a box of its own with a dark border.
function T.statusBox(label, parent)
    if type(label) ~= "table" or rawget(label, "codexBox") then
        return
    end
    -- The model's .statusline: plain text at the right of the toolbar, no box, in the soft grey.
    label.codexBox = true
    local font = T.statusFont("CodexStatus", 11.9, C.soft)
    if font and label.SetFontObject then
        label:SetFontObject(font)
    end
    if label.SetJustifyH then
        label:SetJustifyH("RIGHT")
    end
end

-- UI.skin falls back here when no other interface add-on restyles our widgets.
function T.skin(kind, frame, background, label)
    if kind == "window" then
        T.window(frame, background)
    elseif kind == "button" then
        T.button(frame, label)
    elseif kind == "editbox" then
        T.editbox(frame)
    elseif kind == "check" then
        T.check(frame)
    elseif kind == "scrollbar" then
        T.scrollbar(frame)
    end
end

-- Retain the native font size chosen by the label-fit pass, including small labels.
function UI.codexButtonFonts(b, normal, highlight, disabled)
    if not rawget(b, "codexSlice") then
        return normal, highlight, disabled
    end
    local small = normal == T.fontObject("GameFontNormalSmall")
    b.codexSmall = small -- for look(), which sets the fonts again on every enable and disable
    local variant = rawget(b, "codexVariant")
    local f = small and face("CodexBtnSmall", 10, C.white) or buttonFont(variant == "primary" and "primary" or "normal")
    local off = inactiveCaption(variant, small)
    return f or normal, f or highlight, off or disabled
end

-- Keep the colour tables shared with STYLE and the chart, including after a
-- preference change. Font objects are shared by all rows with the same role.
local palettes = {
    violet = { "#7775ff", "#a5a3ff", "#29283b", "#5d55d6", "#5149c8" },
    emerald = { "#1fc48a", "#6ee6b8", "#17302a", "#1aa877", "#138a61" },
    amber = { "#e3a008", "#f3c75a", "#3a2f12", "#c98d06", "#a87504" },
    cyan = { "#17b8cc", "#74e4ef", "#123236", "#139fb0", "#0e8291" },
    rose = { "#ec5f9e", "#ffa3cb", "#3a1f2c", "#d24c88", "#b83b72" },
}
function T.swatch(name)
    return hex(palettes[name][1])
end
function T.refreshUnits()
    for box in pairs(unitFields) do
        showUnit(box)
    end
end

function T.applyPreferences()
    local s = F.db and F.db.settings or {}
    local palette = palettes[s.accent] or palettes.violet
    T.customAccent = palette ~= palettes.violet
    local previousDelta = T.textDelta
    T.textDelta = s.textSize == "large" and 1 or s.textSize == "small" and -1 or 0
    refreshMoneyIcons()
    local shades = {
        blue = 1,
        goldLine = 1,
        word = 2,
        gold = 2,
        goldFill = 3,
        accentSoft = 3,
        blueA = 4,
        blueEdge = 4,
        blueB = 5,
    }
    for name, i in pairs(shades) do
        local c = hex(palette[i])
        for j = 1, 3 do
            C[name][j] = c[j]
        end
        if T.code[name] then
            T.code[name] = code(c)
        end
    end
    for key, spec in pairs(fontSpecs) do
        if _G[key] then
            fontLooks[_G[key]] = nil
        end
        nativeFont(key, spec[1], spec[2], spec[3], spec[4], spec[5], spec[6])
    end
    for box in pairs(surfaces) do
        local style = box.name
        box.name = nil
        box:set(style)
        if box.edgeLight then
            box.edgeLight:SetVertexColor(C.blue[1], C.blue[2], C.blue[3], box.edgeOpacity)
        end
        if box.lit then
            box.lit:SetVertexColor(C.blue[1], C.blue[2], C.blue[3], 0.7)
            box.litEnd:SetVertexColor(C.blue[1], C.blue[2], C.blue[3], 0.7)
        end
    end
    for paint in pairs(checkPaint) do
        paint()
    end
    if previousDelta ~= T.textDelta and UI.fitDealActions then
        UI.fitDealActions()
    end
    T.refreshUnits()
    if UI.scanBar then
        UI.scanBar.recolor()
    end
    if UI.merchantWin and UI.merchantWin.refreshLayout then
        UI.merchantWin.refreshLayout()
    end
    if previousDelta ~= T.textDelta and UI.chipBar and UI.chips then
        UI.layoutChips(UI.chips)
    else
        T.refreshChipInk()
    end
    if UI.win and UI.win.refreshMark then
        UI.win.refreshMark()
    end
    if UI.win and UI.win.tabs then
        for key, tab in pairs(UI.win.tabs) do
            tab:select(key == UI.win.view)
        end
    end
end
