-- The Auction Codex look, as the in-game concept draws it: a near-black window with a hairline
-- frame, a big AUCTION CODEX wordmark, glossy dark-gray, red and blue buttons, gold menu boxes and
-- headings, blue links and white table text. It restyles our own widgets (UI.skin calls in here)
-- and, once the auction house opens, the game's own auction house window: only by recolouring
-- textures and fonts. No game method is called on its frames and no row is written into; a change
-- in the client leaves a widget with the game's look, never breaks it. Every call is wrapped.
local F = AuctionCodex
local UI = F.UI
local U = F.Util

local T = {}
UI.theme = T

-- The colours of the web model (studio/addon/sketches/auction_codex_web.html), the site's Terminal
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
-- The expert window's layout, on an 8 px rhythm.
T.expert = {
    top = 44,
    pad = 12, -- from the window's header to the pages
    bottom = 7,
    inset = 9,
    toolbar = 46,
    chips = 28,
    sidebar = 215,
    gap = 10,
    summary = 160,
    menuStep = 34,
    menuTop = 0,
}

local function code(c)
    return string.format("|cff%02x%02x%02x", c[1] * 255 + 0.5, c[2] * 255 + 0.5, c[3] * 255 + 0.5)
end
T.code = {
    gold = code(C.gold),
    bone = code(C.bone),
    muted = code(C.muted),
    red = code(C.red),
    blue = code(C.blue),
    word = code(C.word),
    white = code(C.white),
}

-- The name and the wordmark: AUCTION in white, CODEX in blue.
T.name = U.name
function T.wordmark()
    return T.code.bone .. "AUCTION|r " .. T.code.word .. "CODEX|r"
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
local INTER = "Interface\\AddOns\\AuctionCodex\\Media\\Inter-Regular.ttf"
local INTER_BOLD = "Interface\\AddOns\\AuctionCodex\\Media\\Inter-SemiBold.ttf"
-- Labels, column names and tab captions are monospaced, as on the site: Cascadia Mono (SIL OFL,
-- Media/CascadiaMono.ttf, Latin and Cyrillic).
local MONO = "Interface\\AddOns\\AuctionCodex\\Media\\CascadiaMono.ttf"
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
local fontLooks = setmetatable({}, { __mode = "k" })

local function nativeFont(key, base, color, size, flags, fontFile, mono)
    if not base then
        return _G[key]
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
    local look = table.concat({
        tostring(base),
        tostring(color),
        tostring(size),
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
        local file = mono and ownMono() or ownFace(color) or fontFile or "Fonts\\FRIZQT__.TTF"
        f:SetFont(file, size or baseSize or 12, flags or inheritedFlags or "")
        f:SetTextColor(color[1], color[2], color[3])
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

-- Font roles: Inter where the language allows (ownFace), else game-native Friz and Arial Narrow.
function T.tableFont()
    return nativeFont("CodexTable", GameFontHighlight, C.white, 12, "", "Fonts\\ARIALN.TTF")
end
function T.numericFont()
    return nativeFont("CodexNumeric", GameFontHighlight, C.white, 12, "", "Fonts\\ARIALN.TTF")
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
    return nativeFont(key, GameFontHighlightSmall, color or C.muted, 10, "", nil, true)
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

-- Textures -----------------------------------------------------------------------------------------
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

-- A one pixel border around `target` (a frame, or a region of `owner`), `pad` pixels out.
function T.edges(owner, target, color, alpha, pad)
    local edge = rawget(owner, "codexEdge")
    pad = pad or 0
    if not edge or rawget(edge, "target") ~= target then
        edge = { target = target }
        local function line(a, b, horizontal)
            local t = owner:CreateTexture(nil, "BORDER")
            t.codex = true
            t:SetPoint(a, target, a, a:find("LEFT") and -pad or pad, a:find("TOP") and pad or -pad)
            t:SetPoint(b, target, b, b:find("LEFT") and -pad or pad, b:find("TOP") and pad or -pad)
            if horizontal then
                t:SetHeight(1)
            else
                t:SetWidth(1)
            end
            edge[#edge + 1] = t
        end
        line("TOPLEFT", "TOPRIGHT", true)
        line("BOTTOMLEFT", "BOTTOMRIGHT", true)
        line("TOPLEFT", "BOTTOMLEFT", false)
        line("TOPRIGHT", "BOTTOMRIGHT", false)
        owner.codexEdge = edge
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
local PATH = "Interface\\AddOns\\AuctionCodex\\Media\\Codex-"
T.PATH = PATH
local ICONS = UI.ICONS or {}
local ICON_GRID, ICON_CELL = 8, 1 / 8

-- What each block of the look is: its fill, and the colour of its outline (none when absent).
-- A fifth field "frame" cuts the block from the windows' deeper corner (Codex-frame*).
local STYLE = {
    window = { C.plate, 1, C.line, 1, "frame" },
    modal = { C.plate, 1, C.hair, 1, "frame" },
    panel = { C.panel, 1, C.line, 1 },
    editor = { C.ink, 1, C.line, 1 },
    tooltip = { C.ink, 0.97, C.hair, 1 },
    tile = { C.panel, 1, C.line, 1 },
    thead = { C.head, 1, nil },
    status = { C.ink, 1, C.line, 1 },
    field = { C.ink, 1, C.hair, 1 },
    ["field-focus"] = { C.ink, 1, C.word, 1 },
    money = { C.ink, 1, C.line, 1 },
    ["btn-gray"] = { C.grayA, 1, C.hair, 1 },
    ["btn-off"] = { C.grayB, 0.6, C.line, 1 },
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
    chip = { C.panel, 1, C.line, 1 },
    ["chip-on"] = { C.panel, 1, C.line, 1 },
    ["badge"] = { C.panel2, 1, nil },
    tile = { C.panel, 1, C.line, 1 },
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

-- Blocks whose fill is a picture in its own colours, a CSS gradient drawn by tools/make_kit.py, not
-- the white shape tinted: the buttons' top-to-bottom gradients.
local FILL = {
    ["btn-gray"] = "btn",
    ["btn-on"] = "btn",
    ["btn-warn"] = "btn",
    ["btn-blue"] = "btn-primary",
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

-- The texture coordinates of an icon's cell in Codex-icons, or nil for a name the sheet has not.
function T.iconCoord(name)
    name = ICON_ALIAS[name] or (type(name) == "string" and name:gsub("^icon%-", "")) or name
    local n = ICONS[name]
    if not n then
        return nil
    end
    local col, row = n % ICON_GRID, math.floor(n / ICON_GRID)
    return col * ICON_CELL, (col + 1) * ICON_CELL, row * ICON_CELL, (row + 1) * ICON_CELL
end

-- An icon inline in a text, as the game's |T escape: `size` pixels, tinted `color` (0-1 each).
function T.iconText(name, size, color)
    local l, r, t, b = T.iconCoord(name)
    if not l then
        return ""
    end
    local c = color or C.white
    return ("|T%sicons:%d:%d:0:0:256:256:%d:%d:%d:%d:%d:%d:%d|t"):format(
        PATH,
        size,
        size,
        l * 256,
        r * 256,
        t * 256,
        b * 256,
        math.floor(c[1] * 255 + 0.5),
        math.floor(c[2] * 255 + 0.5),
        math.floor(c[3] * 255 + 0.5)
    )
end

-- Slice margins of the pictures: the windows' cut is 18 px of a 64 px picture, the cards' 7 px of 32;
-- the window's light keeps its cut corners and the shadow its soft edge.
local MARGIN = { ["window-light"] = 20, shadow = 48 }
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

-- Paints one texture as a named piece of the look: an icon, a rounded fill, a glow, a bar.
function T.asset(texture, name)
    local l, r, t, b = T.iconCoord(name)
    if l then
        -- Trilinear: the client samples the sheet's smaller copies, so a 32 px icon drawn at 13-19 px
        -- keeps whole, smooth strokes instead of the broken, jagged ones plain filtering leaves.
        texture:SetTexture(PATH .. "icons", nil, nil, "TRILINEAR")
        texture:SetTexCoord(l, r, t, b)
        return
    end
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

local function picture(owner, layer, sub, name)
    local t = owner:CreateTexture(nil, layer, nil, sub)
    t.codex = true
    T.asset(t, name)
    return t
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
    s.ring = piece(shape and "frame-ring" or "ring", math.min(7, sub + (shape and 4 or 1)))
    if shape then
        local hatch = owner:CreateTexture(nil, layer, nil, sub + 1)
        hatch.codex = true
        hatch:SetTexture(PATH .. "hatch", "REPEAT", "REPEAT")
        if hatch.SetHorizTile then
            hatch:SetHorizTile(true)
            hatch:SetVertTile(true)
        end
        hatch:SetVertexColor(1, 1, 1, 0.013)
        hatch:SetPoint("TOPLEFT", target, "TOPLEFT", 2, -2)
        hatch:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", -2, 2)
        s.hatch = hatch
        s.light = piece("window-light", sub + 2)
        s.light:SetVertexColor(1, 1, 1, 1)
        local sheen = owner:CreateTexture(nil, layer, nil, sub + 3)
        sheen.codex = true
        -- linear-gradient(180deg, rgba(255,255,255,.025), transparent) over the header.
        sheen:SetHeight(T.expert.top)
        sheen:SetPoint("TOPLEFT", target, "TOPLEFT", 1, -1)
        sheen:SetPoint("TOPRIGHT", target, "TOPRIGHT", -1, -1)
        sheen:SetColorTexture(1, 1, 1, 1)
        local ok = sheen.SetGradient
            and CreateColor
            and pcall(sheen.SetGradient, sheen, "VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.025))
        if not ok then
            sheen:SetColorTexture(1, 1, 1, 0.012)
        end
        s.sheen = sheen
        -- The window's two cut corners lit in the accent, as on the site.
        s.lit = piece("frame-lit", math.min(7, sub + 5))
        s.lit:SetVertexColor(C.blue[1], C.blue[2], C.blue[3], 0.7)
    end
    s.mid, s.l, s.r = s.m, s.m, s.m
    s.on = true
    function s:set(style)
        if self.name == style then
            return
        end
        self.name = style
        local st = STYLE[style] or STYLE.panel
        local file = FILL[style] or (shape and "frame" or "round")
        if self.file ~= file then
            self.file = file
            sliced(self.m, file)
        end
        if FILL[style] then
            self.m:SetVertexColor(1, 1, 1, st[2])
        elseif st[1] then
            self.m:SetVertexColor(st[1][1], st[1][2], st[1][3], st[2])
        end
        self.hasFill = st[1] ~= nil
        self.hasRing = st[3] ~= nil
        if st[3] then
            self.ring:SetVertexColor(st[3][1], st[3][2], st[3][3], st[4] or 1)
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
        self.m:SetShown(on and self.hasFill ~= false)
        self.ring:SetShown(on and self.hasRing)
        for _, key in ipairs({ "lit", "shadow", "hatch", "light", "sheen" }) do
            if self[key] then
                self[key]:SetShown(on)
            end
        end
    end
    s:set(name)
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

-- Atlases of the game's chrome, painted flat; the rest stay art.
local ATLAS = {
    ["auctionhouse-rowstripe-1"] = { C.white, 0.025 },
    ["auctionhouse-rowstripe-2"] = { C.white, 0.025 },
    ["auctionhouse-ui-row-highlight"] = { C.goldLine, 0.10 },
    ["auctionhouse-ui-row-select"] = { C.goldFill, 0.85 },
    ["auctionhouse-background-categories"] = { C.ink, 1 },
    ["auctionhouse-background-index"] = { C.plate, 1 },
    ["auctionhouse-nav-button"] = { C.ink, 0 },
    ["auctionhouse-nav-button-secondary"] = { C.ink, 0 },
    ["auctionhouse-nav-button-select"] = { C.goldFill, 0.9 },
    ["auctionhouse-nav-button-secondary-select"] = { C.goldFill, 0.9 },
    ["auctionhouse-nav-button-highlight"] = { C.goldLine, 0.10 },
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

-- Buttons -------------------------------------------------------------------------------------------
local FACES = {
    normal = { "CodexBtn", C.white },
    off = { "CodexBtnOff", C.dim },
    -- The open tab: the same face in gold, so the game's switch to the disabled font colours it.
    tab = { "CodexTabOpen", C.gold },
    -- The one blue action (Buy) is captioned a size up, as the concept sets it.
    primary = { "CodexBtnPrimary", C.white, 13 },
}
local function buttonFont(kind)
    local entry = FACES[kind] or FACES.normal
    -- Captions in the regular weight, as on the concept's buttons.
    return face(entry[1], entry[3] or 12, entry[2])
end

-- The captions that carry a colour: the scan buttons are red, the one action a page is about blue.
local DANGER = { "Reset all", "Delete", "Cancel auction" }
-- The model's Stop (Check all while checks run) is the plain button in an amber edge (.warnb), and
-- Sniper: ON the plain one in a green edge (.on), not a coloured fill.
local WARN = { "Stop" }
local ON = { "Sniper: ON" }
local PRIMARY = { "Full scan", "Quick scan", "Buy", "Post all", "Post AH-worthy", "Continue", "Sync now" }
local function variantFor(text)
    text = tostring(text or "")
    local function matches(key)
        local translated = F.Locale.text(key)
        return text:sub(1, #key) == key or (translated and text:sub(1, #translated) == translated)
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
    if not enabled then
        name = variant == "primary" and "btn-blue-off" or "btn-off"
    elseif variant == "primary" then
        name = "btn-blue"
    elseif variant == "danger" then
        name = "btn-red"
    elseif variant == "on" then
        name = "btn-on"
    elseif variant == "warn" then
        name = "btn-warn"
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
        glyph:SetVertexColor(c[1], c[2], c[3], enabled and 1 or 0.42)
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
    local off = small and face("CodexBtnSmallOff", 10, C.dim) or buttonFont("off")
    local font = small and (enabled and face("CodexBtnSmall", 10, C.white) or off)
        or buttonFont(enabled and (variant == "primary" and "primary" or "normal") or "off")
    -- A caption size of the button's own (the simple window's big button), kept through its states.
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
        local c = enabled and (variant == "cell" and C.muted or C.white) or C.dim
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

-- Edit boxes and check boxes --------------------------------------------------------------------------
-- Keep native input box and check button art, checked/disabled states and hit areas.
function T.editbox(e)
    if rawget(e, "codexBg") then
        return e
    end
    -- A rounded dark field; the outline turns violet while typing and back to its rest colour after.
    local box = T.box(e, "BACKGROUND", -7, "field", e, nil, 0)
    box.m:ClearAllPoints()
    box.m:SetPoint("TOPLEFT", e, "TOPLEFT", -6, -1)
    box.m:SetPoint("BOTTOMRIGHT", e, "BOTTOMRIGHT", 2, 1)
    box.ring:ClearAllPoints()
    box.ring:SetAllPoints(box.m)
    e.codexBg, e.codexField = box.m, box
    if e.HookScript then
        try(e.HookScript, e, "OnEditFocusGained", function()
            box:outline(C.blueA)
        end)
        try(e.HookScript, e, "OnEditFocusLost", function()
            box:outline(rawget(e, "codexRest") or C.hair)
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

-- Check boxes keep the game's own art: the theme has no box of its own for them.
-- The model's switch: a track 38x18 with a square knob, the accent with the knob at the right when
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
    track:SetSize(38, 18)
    track:SetPoint("CENTER", box, "CENTER", 0, 0)
    local knob = box:CreateTexture(nil, "ARTWORK")
    knob:SetSize(14, 14)
    local function show()
        local on = box:GetChecked() and true or false
        local c = on and rgb.blue or rgb.panel2
        track:SetColorTexture(c[1], c[2], c[3], 1)
        local k = on and rgb.white or rgb.muted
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
    show()
    return box
end

-- Windows ------------------------------------------------------------------------------------------------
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
    emblem:SetTexture("Interface\\AddOns\\AuctionCodex\\Media\\Logo")
    emblem:SetSize(size + 16, size + 16)
    emblem:SetPoint("TOPLEFT", w, "TOPLEFT", x, y - 2)
    w.codexEmblem = emblem
    local rule = T.rect(w, "OVERLAY", 0, C.line)
    rule:SetSize(1, size + 10)
    rule:SetPoint("LEFT", emblem, "RIGHT", 9, 0)
    w.codexRule = rule
    x = x + size + 34
    -- The wordmark in Inter SemiBold (Friz where Inter has no letters); CODEX is a text colour.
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
            if value == "AuctionCodex" or value == U.name then
                value = ""
            end
            set(self, value:upper())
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
    x:SetPoint("CENTER", b, "CENTER", -4, -2)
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
    if not bg and not color and line == nil then
        frame.codexBg = T.slice9(frame, "BACKGROUND", -7, "panel", 32, 6).mid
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

-- The side menu, as on the site: the open page has a violet wash fading to the right and a 3 px bar
-- in the accent on its left edge; the others are muted text with a faint hover.
function T.nav(row)
    -- The open page sits in a violet rounded pill with a white label and icon; others are muted
    -- text on the panel, with a faint pill on hover.
    clear(row.normal)
    local selected, highlight = row.selected, row.highlight
    local function paint(on)
        local c = on and C.word or C.muted
        local bar = rawget(row, "codexBar")
        if bar then
            bar:SetShown(on)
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
        end
        local icon = rawget(row, "codexNavIcon")
        if icon then
            icon:SetVertexColor(c[1], c[2], c[3])
        end
    end
    if not rawget(row, "codexBox") then
        selected:ClearAllPoints()
        selected:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        selected:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
        selected:SetTexture(nil)
        selected:SetColorTexture(C.accentSoft[1], C.accentSoft[2], C.accentSoft[3], 1)
        if selected.SetGradient and CreateColor then
            local a = C.accentSoft
            try(
                selected.SetGradient,
                selected,
                "HORIZONTAL",
                CreateColor(a[1], a[2], a[3], 1),
                CreateColor(a[1], a[2], a[3], 0)
            )
        end
        local bar = T.rect(row, "ARTWORK", 1, C.blue)
        bar:SetWidth(3)
        bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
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
        row.label:SetFontObject(T.fontObject("GameFontHighlightSmall"))
    end
    paint(selected.IsShown and selected:IsShown() and true or false)
end

-- The line icon in front of a menu entry (Media/Codex-icon-*.tga, drawn by tools/icons from Lucide):
-- grey, and violet while its page is open. The label moves right to make room.
function T.navIcon(row, name)
    if rawget(row, "codexNavIcon") then
        return row.codexNavIcon
    end
    local icon = picture(row, "ARTWORK", 2, "icon-" .. name)
    icon:SetSize(13, 13)
    icon:SetPoint("LEFT", row, "LEFT", 9, 0)
    local selected = row.selected
    local on = selected and selected.IsShown and selected:IsShown()
    local c = on and C.word or C.muted
    icon:SetVertexColor(c[1], c[2], c[3])
    row.codexNavIcon = icon
    if row.label then
        row.label:ClearAllPoints()
        row.label:SetPoint("LEFT", row, "LEFT", 28, 0)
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
    row.codexChipBox = T.box(row, "BACKGROUND", -2, "chip")
    local bar = rawget(row, "codexBar")
    if bar then
        bar:SetWidth(2)
    end
    local icon = rawget(row, "codexNavIcon")
    row.label:ClearAllPoints()
    if icon then
        icon:ClearAllPoints()
        icon:SetSize(12, 12)
        icon:SetPoint("LEFT", row, "LEFT", 9, 0)
        row.label:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    else
        row.label:SetPoint("LEFT", row, "LEFT", 10, 0)
    end
    row.label:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    local paint = rawget(row, "codexPaint")
    if paint then
        paint(row.selected:IsShown() and true or false)
    end
    return row
end

-- The model's count in a chip (.chip .b): a small dim figure after the label, violet on the open
-- chip, no box. Nil or zero hides it.
function T.chipCount(row, value)
    local b = rawget(row, "codexBadge")
    if not b then
        local fs = row:CreateFontString(nil, "OVERLAY")
        fs:SetFontObject(T.mono("CodexChipCount", 9, C.dim) or T.fontObject("GameFontHighlightSmall"))
        fs:SetPoint("RIGHT", row, "RIGHT", -10, 0)
        b = { text = fs, box = { set = function() end } }
        row.codexBadge = b
    end
    local n = tonumber(value)
    local shown = n ~= nil and n > 0
    b.text:SetText(shown and tostring(n) or "")
    b.text:SetShown(shown)
    local on = row.selected and row.selected.IsShown and row.selected:IsShown()
    local c = on and C.word or C.dim
    b.text:SetTextColor(c[1], c[2], c[3])
end

-- The width a chip needs for its label (and icon).
function T.chipWidth(row)
    local w = tonumber((row.label:GetStringWidth())) or 0
    if w <= 0 then
        w = #(row.label:GetText() or "") * 6
    end
    -- A count (the model's .b, as on Journal's strategy chips) takes its width and a gap more.
    local badge = rawget(row, "codexBadge")
    local count = badge and badge.text:IsShown() and (tonumber((badge.text:GetStringWidth())) or 0) or 0
    if badge and badge.text:IsShown() and count <= 0 then
        count = #(badge.text:GetText() or "") * 6
    end
    return math.ceil(w) + (rawget(row, "codexNavIcon") and 44 or 28) + (count > 0 and math.ceil(count) + 10 or 0)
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
function T.kpis(parent, specs, h)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(h)
    local tiles, gap = {}, 8
    local function place()
        local w = tonumber((row:GetWidth())) or 0
        if w <= 0 then
            w = 600
        end
        local each = (w - gap * (#tiles - 1)) / #tiles
        for i, tile in ipairs(tiles) do
            tile:ClearAllPoints()
            tile:SetPoint("TOPLEFT", row, "TOPLEFT", math.floor((i - 1) * (each + gap)), 0)
            tile:SetSize(math.floor(each), h)
        end
    end
    for i, spec in ipairs(specs) do
        local tile = CreateFrame("Frame", nil, row)
        T.box(tile, "BACKGROUND", 0, "tile")
        -- The model's tile colour (--tc): the icon, its square at 16% and the corner glow at 12%.
        local tc = C[spec[3] or "blue"] or C.blue
        -- .tile::after: a 90 px disc of the accent at 12%, its centre 15 px out of the top right
        -- corner, cut by the tile; the part inside is the disc's lower left 60 x 60.
        local orb = tile:CreateTexture(nil, "BACKGROUND", nil, 2)
        orb.codex = true
        orb:SetTexture(PATH .. "orb")
        orb:SetTexCoord(0, 60 / 90, 30 / 90, 1)
        orb:SetSize(math.min(60, h - 2), math.min(60, h - 2))
        orb:SetPoint("TOPRIGHT", tile, "TOPRIGHT", -1, -1)
        orb:SetVertexColor(tc[1], tc[2], tc[3], 0.12)
        tile.orb = orb
        -- .ti: 36 px at 0.82, in the middle of the tile's height.
        local square = CreateFrame("Frame", nil, tile)
        -- At 0.903: the icon square 30 px, 14 in; the caption 10 from the top, the figure 20, the
        -- line under it 41, all 9 right of the square (the model's .tile, .ti, .lbl, .v, .sub).
        square:SetSize(30, 30)
        square:SetPoint("LEFT", tile, "LEFT", 14, 0)
        local fill = square:CreateTexture(nil, "BACKGROUND", nil, 1)
        fill:SetAllPoints(square)
        fill:SetColorTexture(tc[1], tc[2], tc[3], 0.16)
        local icon = square:CreateTexture(nil, "ARTWORK")
        icon:SetSize(17, 17)
        icon:SetPoint("CENTER", square, "CENTER", 0, 0)
        T.asset(icon, "icon-" .. spec[1])
        icon:SetVertexColor(tc[1], tc[2], tc[3])
        -- .lbl: the caption in capitals, spaced, dim.
        local label = tile:CreateFontString(nil, "OVERLAY")
        label:SetFontObject(T.mono("CodexKpiLabel", 10, C.dim) or T.fontObject("GameFontHighlightSmall"))
        label:SetPoint("TOPLEFT", tile, "TOPLEFT", 53, -10)
        label:SetPoint("RIGHT", tile, "RIGHT", -6, 0)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        label:SetText(tostring(spec[2] or ""):upper())
        local value = tile:CreateFontString(nil, "OVERLAY")
        value:SetFontObject(face("CodexKpiValue", 18, C.white) or T.fontObject("GameFontHighlight"))
        value:SetPoint("TOPLEFT", tile, "TOPLEFT", 53, -20)
        value:SetPoint("RIGHT", tile, "RIGHT", -6, 0)
        value:SetJustifyH("LEFT")
        value:SetWordWrap(false)
        -- .sub: one dim line under the figure.
        local sub = tile:CreateFontString(nil, "OVERLAY")
        sub:SetFontObject(face("CodexKpiSub", 11, C.dim) or T.fontObject("GameFontHighlightSmall"))
        sub:SetPoint("TOPLEFT", tile, "TOPLEFT", 53, -41)
        sub:SetPoint("RIGHT", tile, "RIGHT", -6, 0)
        sub:SetJustifyH("LEFT")
        sub:SetWordWrap(false)
        tile.label, tile.value, tile.sub = label, value, sub
        function tile:set(text, color, note)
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

-- A line icon on the left of a text button (Full scan, Sniper, Check all), the text moved right of it.
function T.buttonIcon(button, name, color)
    if rawget(button, "codexIcon") then
        return button.codexIcon
    end
    -- .btn svg: 20 px, 10 px before the caption, the two centred together (at 0.82: 16 and 8).
    local icon = picture(button, "OVERLAY", 2, "icon-" .. name)
    icon:SetSize(16, 16)
    local c = color or C.white
    icon:SetVertexColor(c[1], c[2], c[3])
    local fs = button.GetFontString and button:GetFontString()
    if fs then
        fs:ClearAllPoints()
        fs:SetPoint("CENTER", button, "CENTER", 12, 0)
        icon:SetPoint("RIGHT", fs, "LEFT", -8, 0)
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

-- A text in capitals, its colour and texture escapes left as they are (the model's labels are
-- text-transform: uppercase). string.upper leaves letters outside ASCII alone.
function T.caps(text)
    if type(text) ~= "string" then
        return text
    end
    local keep = {}
    local function hold(x)
        keep[#keep + 1] = x
        return "" .. #keep .. ""
    end
    text = text:gsub("|T.-|t", hold):gsub("|c%x%x%x%x%x%x%x%x", hold):gsub("|r", hold)
    text = text:upper()
    return (text:gsub("(%d+)", function(i)
        return keep[tonumber(i)]
    end))
end

-- A column header of a results table: monospaced muted text on the head grey, as on the site.
function T.header(h)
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
    if not rawget(h, "codexTile") then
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
    local glyph = picture(button, "ARTWORK", 0, name)
    glyph:SetSize(size, size)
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

function T.itemRim(owner, icon)
    local rim = picture(owner, "OVERLAY", 1, "item-rim")
    rim:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
    rim:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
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

function T.tooltip(tip)
    if tip.IsForbidden and tip:IsForbidden() then
        return
    end
    local surface = scopedSurface(tip, "tooltip", 32, 8, true)
    if surface then
        for _, key in ipairs({ "NineSlice", "TopOverlay", "BottomOverlay" }) do
            mute(rawget(tip, key), surface.hidden)
        end
        surface.art:show(true)
        try(T.tooltipIcon, tip, surface)
    end
end

-- The item's large icon beside an item tooltip, as in the concept: our own texture on the tooltip's
-- outer left edge; the game's lines are not moved. It goes when the tooltip is cleared or hidden.
function T.tooltipIcon(tip, surface)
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
    local link = tip.GetItem and select(2, tip:GetItem())
    local id = type(link) == "string" and not F.Compat.secret(link) and tonumber(link:match("item:(%d+)"))
    local file = id and F.Compat.itemIcon(id)
    if file then
        icon:SetTexture(file)
    end
    icon:SetShown(file ~= nil)
    tip.codexIconRim:SetShown(file ~= nil)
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
    local font = face("CodexStatus", 13, C.soft)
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

-- The game's auction house ----------------------------------------------------------------------------
local HOUSE_PANELS = {
    "CategoriesList",
    "BrowseResultsFrame",
    "ItemList",
    "CommoditiesBuyFrame",
    "ItemBuyFrame",
    "CommoditiesSellFrame",
    "ItemSellFrame",
    "CommoditiesSellList",
    "ItemSellList",
    "WoWTokenResults",
    "AuctionsFrame",
    "BidsFrame",
    "SearchBar",
    "MoneyFrameBorder",
    "MoneyFrameInset",
}
local PLATE_ATLAS = {
    "^auctionhouse%-background",
    "^auctionhouse%-nav%-button$",
    "^auctionhouse%-nav%-button%-",
    "^auctionhouse%-ui%-",
    "^UI%-Frame",
    "^ui%-frame",
    "^_UI%-Frame",
    "^UI%-Panel",
    "^Options_",
    "^common%-bg",
    "^auctionhouse%-itemicon%-border",
    "^auctionhouse%-ui%-moneyframe",
    "^auctionhouse%-moneyframe",
}
local function plateTexture(r)
    if not (r.GetAtlas and r.GetTexture) then
        return false
    end
    local atlas = r:GetAtlas()
    if type(atlas) == "string" then
        for _, p in ipairs(PLATE_ATLAS) do
            if atlas:find(p) then
                return true
            end
        end
        return false
    end
    local file = r:GetTexture()
    return type(file) == "string"
            and (file:find("Parchment") or file:find("Marble") or file:find("UI%-Frame") or file:find("DialogFrame"))
            and true
        or false
end

-- Clears the plates among a frame's regions, and the same in its children down to `depth`.
local function strip(frame, depth, seen)
    if
        type(frame) ~= "table"
        or seen[frame]
        or rawget(frame, "codexSkip")
        or frame == UI.frame
        or frame == UI.simple
    then
        return
    end
    seen[frame] = true
    if frame.GetRegions then
        for _, r in ipairs({ frame:GetRegions() }) do
            if
                type(r) == "table"
                and not rawget(r, "codex")
                and r.IsObjectType
                and r:IsObjectType("Texture")
                and plateTexture(r)
            then
                r:SetAlpha(0)
            end
        end
    end
    for _, key in ipairs({ "NineSlice", "Bg", "Background", "Inset", "TopTileStreaks", "Border" }) do
        clear(rawget(frame, key))
    end
    if depth > 0 and frame.GetChildren then
        for _, child in ipairs({ frame:GetChildren() }) do
            strip(child, depth - 1, seen)
        end
    end
end

-- A button or an edit box of the game's: recognised by the pieces of its template.
local HOUSE_GLYPHS = { RefreshButton = { "control-refresh", 17 }, ClearFiltersButton = { "control-close", 12 } }
local function restyleChildren(frame, depth, seen)
    if
        type(frame) ~= "table"
        or seen[frame]
        or rawget(frame, "codexSkip")
        or frame == UI.frame
        or frame == UI.simple
    then
        return
    end
    seen[frame] = true
    local scroll = rawget(frame, "ScrollBar")
    if type(scroll) == "table" then
        try(T.scrollbar, scroll)
    end
    for key, asset in pairs(HOUSE_GLYPHS) do
        local control = rawget(frame, key)
        if control and not rawget(control, "codexGlyph") then
            control.codexGlyph = T.glyph(control, asset[1], asset[2])
        end
    end
    local favorites = rawget(frame, "FavoritesSearchButton")
    local icon = favorites and rawget(favorites, "Icon")
    if icon then
        T.asset(icon, "control-favorite")
    end
    local buyout = rawget(frame, "BuyoutModeCheckButton")
    if buyout then
        T.check(buyout)
    end
    local kind = frame.GetObjectType and frame:GetObjectType()
    if kind == "Button" and rawget(frame, "Left") and rawget(frame, "Middle") and rawget(frame, "Right") then
        -- A tab (it has an active face) is not a button: as one it took the gray caption of a
        -- disabled button whenever it was the open tab, and a second plate under its own.
        local tab = rawget(frame, "LeftActive") or rawget(frame, "isTopTab") or rawget(frame, "codexTabPlate")
        if not (rawget(frame, "codexGlyph") or tab) then
            T.button(frame)
        end
    elseif kind == "EditBox" and rawget(frame, "Left") and rawget(frame, "Middle") then
        T.editbox(frame)
    elseif
        (kind == "DropdownButton" or (kind == "Button" and frame.SetupMenu and rawget(frame, "Background")))
        and not rawget(frame, "codexDropdown")
    then
        -- An intrinsic DropdownButton reports itself as a Button in some clients: the Filter button
        -- then kept no plate at all. A filter is pressed like a button and takes the gray face.
        local filter = rawget(frame, "ClearFiltersButton") or rawget(frame, "ResetButton")
        clear(rawget(frame, "Background"))
        frame.codexDropdown = T.slice3(frame, "BACKGROUND", -6, 24, filter and "btn-gray" or "field")
        T.slice3(frame, "HIGHLIGHT", 0, 24, "btn-light")
        local label = rawget(frame, "Text")
        if filter and label and label.SetTextColor then
            label:SetTextColor(C.white[1], C.white[2], C.white[3])
        end
        local arrow = rawget(frame, "Arrow")
        if arrow then
            T.asset(arrow, "scroll-down")
        end
    end
    if depth > 0 and frame.GetChildren then
        for _, child in ipairs({ frame:GetChildren() }) do
            restyleChildren(child, depth - 1, seen)
        end
    end
end

-- Put the plates on each tab so Blizzard's label draws above them.
local TAB_MIN, TAB_PAD = 84, 36
local function houseTabLook(tab, sub)
    if type(tab) ~= "table" then
        return
    end
    local open = tab.IsEnabled and not tab:IsEnabled()
    T.tab(tab, open, not sub)
    -- The game gives the open tab (a disabled button) a smaller font and drops its label 3 px (top
    -- tabs, Auctions and Bids, 8 px when closed); the concept's tabs keep one size and a centred
    -- label, white when closed and gold when open.
    local font, gold = buttonFont("normal"), buttonFont("tab")
    if not sub then
        -- The header's tabs are the site's: monospaced captions, grey, white while open.
        font = T.mono("CodexTabFlat", 11, C.muted) or font
        gold = T.mono("CodexTabFlatOpen", 11, C.white) or gold
    end
    local fs = tab.GetFontString and tab:GetFontString()
    local function settle()
        if rawget(tab, "codexSettling") then
            return
        end
        tab.codexSettling = true
        if font and tab.SetNormalFontObject then
            tab:SetNormalFontObject(font)
            tab:SetHighlightFontObject(font)
            tab:SetDisabledFontObject(gold or font)
        end
        if fs and fs.SetPoint then
            fs:ClearAllPoints()
            fs:SetPoint("CENTER", tab, "CENTER", 0, 1)
        end
        tab.codexSettling = nil
    end
    settle()
    if not rawget(tab, "codexTabHooked") and hooksecurefunc then
        tab.codexTabHooked = true
        -- Whatever order the game's tab code and ours run in, the last word on the font and the
        -- label's place is ours.
        try(hooksecurefunc, tab, "SetDisabledFontObject", settle)
        try(hooksecurefunc, tab, "SetNormalFontObject", settle)
        if fs then
            try(hooksecurefunc, fs, "SetPoint", settle)
        end
    end
    -- The game sizes its tabs when the window first shows, before our font is on them, and pins
    -- the label to that width: the first open cut the names short and a reopen did not. Each tab is
    -- sized here from its label in our font, so both look the same.
    if fs and fs.GetStringWidth and tab.SetWidth then
        if fs.SetWidth then
            pcall(fs.SetWidth, fs, 0)
        end
        local need = math.max(sub and TAB_MIN or 60, math.ceil(tonumber((fs:GetStringWidth())) or 0) + TAB_PAD)
        if math.abs(need - (tonumber((tab:GetWidth())) or 0)) > 0.5 then
            pcall(tab.SetWidth, tab, need)
        end
    end
end
function T.tabs()
    local house = AuctionHouseFrame
    for _, tab in ipairs(house and house.Tabs or {}) do
        houseTabLook(tab)
    end
    local lib = UI.tabLib
    local state = type(lib) == "table" and lib.internalState
    for _, tab in ipairs(type(state) == "table" and state.Tabs or {}) do
        houseTabLook(tab)
    end
    if type(UI.tab) == "table" then
        houseTabLook(UI.tab)
    end
    local sub = house and rawget(house, "AuctionsFrame")
    for _, key in ipairs({ "AuctionsTab", "BidsTab" }) do
        local tab = type(sub) == "table" and rawget(sub, key)
        if tab then
            houseTabLook(tab, true)
        end
    end
    T.houseTabsUp(house)
end

-- The house's display tabs (Buy, Sell, Auctions; ours and other addons' follow them) sit in the
-- header row after the wordmark, as on the site, instead of hanging under the window. Only the first
-- tab's own anchor moves, through the widget API: the others are chained to it by the game.
T.TABS_X, T.TABS_Y = 186, -6
function T.houseTabsUp(house)
    local first = type(house) == "table" and house.Tabs and house.Tabs[1]
    if type(first) ~= "table" or not first.SetPoint or rawget(first, "codexUp") then
        return
    end
    first.codexUp = true
    try(function()
        first:ClearAllPoints()
        first:SetPoint("TOPLEFT", house, "TOPLEFT", T.TABS_X, T.TABS_Y)
    end)
end

function T.houseBrand()
    local house = AuctionHouseFrame
    if not (house and rawget(house, "codexHeaderLine")) then
        return
    end
    if rawget(house, "codexBranded") then
        return
    end
    house.codexBranded = true
    -- One header row on every tab, the addon's and the game's, as on the site: a small emblem and
    -- wordmark at the left, the house's tabs after them (houseTabsUp), the house and the gold at the
    -- right, a hairline under the row. The game's pages start lower to make room (houseDrop).
    local mark = house.codexMark
    local x, y = 14, -11
    local emblem = rawget(house, "codexEmblem")
    if emblem then
        emblem:SetSize(24, 24)
        emblem:ClearAllPoints()
        emblem:SetPoint("TOPLEFT", house, "TOPLEFT", x, y + 3)
        x = x + 32
    end
    local rule = rawget(house, "codexRule")
    if rule then
        rule:Hide()
    end
    mark:SetFont(ownFace(C.white) and INTER_BOLD or "Fonts\\FRIZQT__.TTF", 14, "")
    mark:SetSize(140, 20)
    mark:ClearAllPoints()
    mark:SetPoint("TOPLEFT", house, "TOPLEFT", x, y)
    house.codexHeaderLine(-29, 6)
    T.houseTabsUp(house)
    T.houseDrop(house)
end

-- The game's pages hang from three frames pinned to the window's top: the search bar (Buy), the sell
-- form (Sell) and the auctions page. Everything else is anchored to them or to the money frame, so
-- moving those three tops down makes room for the full header, and the lists under them grow
-- shorter. Only their own anchors move, through the widget API, once.
local HOUSE_DROP = 16
function T.houseDrop(house)
    for _, key in ipairs({ "SearchBar", "ItemSellFrame", "AuctionsFrame" }) do
        local f = rawget(house, key)
        if type(f) == "table" and f.GetNumPoints and not rawget(f, "codexDropped") then
            f.codexDropped = true
            for i = 1, f:GetNumPoints() do
                local point, rel, relPoint, x, y = f:GetPoint(i)
                if rel == house and type(relPoint) == "string" and relPoint:find("TOP") then
                    f:SetPoint(point, rel, relPoint, x, (y or 0) - HOUSE_DROP)
                end
            end
        end
    end
end

local function houseBuyDialog(dialog)
    if not dialog or rawget(dialog, "codexBg") then
        return
    end
    clear(rawget(dialog, "Border"))
    dialog.codexBg = T.slice9(dialog, "BACKGROUND", -5, "modal", 64, 12).mid
    for _, key in ipairs({ "BuyNowButton", "CancelButton", "OkayButton" }) do
        local b = rawget(dialog, key)
        if b then
            T.button(b, key == "BuyNowButton" and "Buy" or nil)
        end
    end
end

-- The player's gold under the menu, in the Codex face and a size up, as the concept shows it. The
-- game's own display stays where it is, only see-through: its fonts and widths are the game's to
-- keep, so ours is a separate string on our own frame, read from GetMoney.
function T.houseMoney(house, border)
    local display = rawget(border, "MoneyFrame")
    if rawget(house, "codexMoney") or type(display) ~= "table" or not CreateFrame then
        return
    end
    local font = face("CodexMoney", 13, C.white, nil, true)
    local f = CreateFrame("Frame", nil, house)
    f:SetSize(150, 20)
    local close = rawget(house, "CloseButton")
    if type(close) == "table" and close.GetObjectType then
        f:SetPoint("RIGHT", close, "LEFT", -36, 0)
    else
        f:SetPoint("TOPRIGHT", house, "TOPRIGHT", -64, -10)
    end
    f:SetFrameLevel((border.GetFrameLevel and border:GetFrameLevel() or 1) + 2)
    local text = f:CreateFontString(nil, "OVERLAY")
    text:SetFontObject(font or T.fontObject("GameFontHighlightLarge"))
    text:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    text:SetJustifyH("RIGHT")
    f.text = text
    local function update()
        text:SetText(U.wallet(GetMoney and GetMoney() or 0))
    end
    f:SetScript("OnShow", update)
    f:SetScript("OnEvent", update)
    if f.RegisterEvent then
        f:RegisterEvent("PLAYER_MONEY")
    end
    update()
    if display.SetAlpha then
        display:SetAlpha(0)
    end
    house.codexMoney = f
end

local houseHooked
function T.house()
    local house = AuctionHouseFrame
    if type(house) ~= "table" then
        return
    end
    try(function()
        if not rawget(house, "codexBg") then
            stripChrome(house)
            for _, key in ipairs({ "PortraitContainer", "PortraitFrame" }) do
                local p = rawget(house, key)
                if type(p) == "table" and p.Hide then
                    p:Hide()
                end
            end
            house.codexBg = T.slice9(house, "BACKGROUND", -8, "window").mid
            -- The wordmark where the game's portrait and title were.
            local title = rawget(house, "TitleContainer")
            local caption = title and rawget(title, "TitleText")
            if caption then
                clear(caption)
            end
            header(house, 21, 32, 0)
            house.codexHeaderLine = headerLine(house, -29, 262)
            footerAccent(house)
            -- The rule above the money frame, and the one between the menu and the pages.
            local money = rawget(house, "MoneyFrameBorder")
            if type(money) == "table" and money.GetObjectType then
                T.houseMoney(house, money)
            end
            local close = rawget(house, "CloseButton")
            if close then
                T.closeButton(close)
            end
        end
        try(houseBuyDialog, rawget(house, "BuyDialog"))
        for _, key in ipairs({ "MoneyFrameBorder", "MoneyFrameInset" }) do
            local piece = rawget(house, key)
            if type(piece) == "table" then
                stripChrome(piece)
            end
        end
        local seen = {}
        strip(house, 4, seen)
        for _, key in ipairs(HOUSE_PANELS) do
            local panel = rawget(house, key)
            if type(panel) == "table" and panel.GetRegions then
                stripChrome(panel)
            end
        end
        restyleChildren(house, 6, {})
        T.tabs()
        T.houseBrand()
    end)
    if not houseHooked and hooksecurefunc then
        houseHooked = true
        for _, name in ipairs({
            "PanelTemplates_SelectTab",
            "PanelTemplates_DeselectTab",
            "PanelTemplates_UpdateTabs",
            "PanelTemplates_TabResize",
        }) do
            if type(_G[name]) == "function" then
                try(hooksecurefunc, name, function()
                    try(T.tabs)
                end)
            end
        end
        if house.SetDisplayMode then
            try(hooksecurefunc, house, "SetDisplayMode", function()
                try(T.house)
            end)
        end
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
    local off = small and face("CodexBtnSmallOff", 10, C.dim) or buttonFont("off")
    return f or normal, f or highlight, off or disabled
end
