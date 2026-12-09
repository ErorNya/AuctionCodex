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

-- The colours sampled from the concept.
local function hex(s)
    return { tonumber(s:sub(2, 3), 16) / 255, tonumber(s:sub(4, 5), 16) / 255, tonumber(s:sub(6, 7), 16) / 255 }
end
local C = {
    ink = hex("#0d0d0d"), -- the window
    plate = hex("#131313"), -- the table and the pages
    panel = hex("#181818"), -- a sub-menu box
    hair = hex("#3a3a3a"), -- the window's frame
    line = hex("#262626"), -- rules inside
    edge = hex("#141414"), -- a button's dark border
    grayA = hex("#363636"), -- a gray button, top
    grayB = hex("#222222"), -- a gray button, bottom
    white = hex("#f6f6f4"), -- the concept's text is near white, not light gray
    bone = hex("#e9e7df"),
    muted = hex("#8f8f8f"),
    off = hex("#6b6b6b"),
    dim = hex("#a4a4a4"), -- a disabled button's caption: quieter than white, still readable
    gold = hex("#efdc92"), -- headings and menu text: the concept's pale gold, not a saturated yellow
    goldLine = hex("#ecd88f"), -- the selected box's border
    goldFill = hex("#1d1b14"), -- the selected sub-menu box
    goldDeep = hex("#13110f"), -- the selected top box
    amber = hex("#e2d49e"), -- the status line, the concept's pale gold
    blue = hex("#3f7ee6"), -- links, headings, the house name
    word = hex("#3b5cf0"), -- CODEX in the wordmark
    subA = hex("#2b2b2b"), -- a sub-menu box, top
    subB = hex("#161616"), -- bottom
    blueA = hex("#3b52f0"), -- the Buy button, top
    blueB = hex("#1a2db0"), -- the Buy button, bottom
    blueEdge = hex("#5a70ff"),
    redA = hex("#8f1b1b"), -- the scan buttons, top
    redB = hex("#450909"), -- bottom
    redEdge = hex("#6a0d0d"),
    red = hex("#ff4938"),
}
T.rgb = C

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

-- Fonts -------------------------------------------------------------------------------------------
-- The concept's text is a narrow humanist sans in the manner of Calibri, not the game's serif: Carlito
-- (SIL OFL, in Media/, metric-compatible with Calibri, with Latin and Cyrillic) is the face; Arial Narrow,
-- which ships with every client, stands in if the file is missing. In a client whose language needs other
-- glyphs the game's fonts stay.
local LATIN = { enUS = 1, enGB = 1, deDE = 1, esES = 1, esMX = 1, frFR = 1, itIT = 1, ptBR = 1, ruRU = 1 }
local function ownFace()
    return type(GetLocale) == "function" and LATIN[GetLocale()] and true or false
end
local FACE = "Interface\\AddOns\\AuctionCodex\\Media\\Carlito-Regular.ttf"
-- The concept's headings, buttons and gold labels are set heavier: Carlito Bold (same licence).
local BOLD = "Interface\\AddOns\\AuctionCodex\\Media\\Carlito-Bold.ttf"
local FALLBACK = "Fonts\\ARIALN.TTF"
-- Sets our face on a font object, over the stand-in: a file that cannot be read leaves the stand-in.
-- The client's SetFont returns nothing, so the old test of its result ("if not SetFont(FACE)") took
-- the stand-in every time, and every text was drawn in Arial Narrow.
-- Carlito's letters are smaller on the same size than the game's fonts, so every size asked for is set
-- a twelfth larger: a 12 becomes the 13 whose capitals match the concept's.
local SCALE = 13 / 12
local function setFace(f, size, flags, bold)
    size = math.floor(size * SCALE + 0.5)
    f:SetFont(FALLBACK, size, flags or "")
    pcall(f.SetFont, f, FACE, size, flags or "")
    if bold then
        pcall(f.SetFont, f, BOLD, size, flags or "")
    end
    if f.GetFont and not f:GetFont() then
        f:SetFont(FALLBACK, size, flags or "")
    end
    -- The concept's text sits on a soft dark shadow, one pixel down and right: it keeps the thin face
    -- readable on the gradients and the buttons.
    if f.SetShadowOffset then
        f:SetShadowOffset(1, -1)
        f:SetShadowColor(0, 0, 0, 1)
    end
end
-- Our name for each of the game's fonts, its size, its colour, and whether it is the heavier face
-- (the gold labels and headings are, as in the concept).
local FONT_MAP = {
    GameFontNormal = { "CodexGold", 12, C.gold, true },
    GameFontNormalSmall = { "CodexGoldSmall", 12, C.gold, true },
    GameFontNormalLarge = { "CodexGoldLarge", 14, C.gold, true },
    GameFontHighlight = { "CodexText", 12, C.white },
    GameFontHighlightSmall = { "CodexTextSmall", 12, C.white },
    GameFontHighlightLarge = { "CodexTextLarge", 14, C.white },
    GameFontDisable = { "CodexOff", 12, C.muted },
    GameFontDisableSmall = { "CodexOffSmall", 12, C.muted },
    GameFontDisableLarge = { "CodexOffLarge", 14, C.muted },
}
local made = {}
function T.fontName(name)
    local entry = FONT_MAP[name]
    if not entry or not CreateFont then
        return name
    end
    local mine = entry[1]
    if not made[mine] then
        made[mine] = true
        if _G[mine] == nil then
            local ok = try(function()
                local f = CreateFont(mine)
                if ownFace() then
                    setFace(f, entry[2], "", entry[4])
                elseif _G[name] then
                    f:CopyFontObject(_G[name])
                end
                f:SetTextColor(entry[3][1], entry[3][2], entry[3][3])
            end)
            if not ok then
                return name
            end
        end
    end
    return _G[mine] and mine or name
end
function T.fontObject(name)
    return _G[T.fontName(name)] or _G[name]
end

-- A face of our own at one size and colour (the wordmark, the buttons).
local function face(key, size, color, flags, bold)
    if _G[key] == nil and CreateFont then
        try(function()
            local f = CreateFont(key)
            if ownFace() then
                setFace(f, size, flags, bold)
            elseif GameFontNormalSmall then
                f:CopyFontObject(GameFontNormalSmall)
            end
            f:SetTextColor(color[1], color[2], color[3])
        end)
    end
    return _G[key]
end
T.face = face

-- The scan summary under the menu is set a size below the menu and a little further apart, as in the
-- concept: at the menu's size its seven lines do not fit above the Simple mode button.
function T.summaryFont()
    return face("CodexSummary", 11, C.white)
end

-- A field's gold label beside its box (Sell at): the concept sets it in the regular weight.
function T.labelFont()
    return face("CodexLabel", 12, C.gold)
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
function T.border(frame, color, alpha)
    T.edges(frame, frame, color, alpha, 0)
end

-- Rounded blocks are pictures (tools/make_textures.py): a block in three pieces (the ends keep their
-- shape, the middle stretches) or in nine. `target` is what it is laid around (the frame itself by
-- default); the art is `h` pixels high and is centred on the target.
local PATH = "Interface\\AddOns\\AuctionCodex\\Media\\Codex-"
function T.asset(texture, name)
    texture:SetTexture(PATH .. name)
end

local function picture(owner, layer, sub, name)
    local t = owner:CreateTexture(nil, layer, nil, sub)
    t.codex = true
    T.asset(t, name)
    return t
end

function T.slice3(owner, layer, sub, h, file, target, outset)
    target = target or owner
    outset = outset or 0
    local s = {}
    local v = h / 32
    local function piece(a, b)
        local t = owner:CreateTexture(nil, layer, nil, sub)
        t.codex = true
        t:SetHeight(h)
        t:SetTexCoord(a, b, 0, v)
        return t
    end
    s.l, s.r, s.m = piece(0, 0.125), piece(0.875, 1), piece(0.125, 0.875)
    s.l:SetWidth(8)
    s.r:SetWidth(8)
    s.l:SetPoint("LEFT", target, "LEFT", -outset, 0)
    s.r:SetPoint("RIGHT", target, "RIGHT", outset, 0)
    s.m:SetPoint("LEFT", s.l, "RIGHT", 0, 0)
    s.m:SetPoint("RIGHT", s.r, "LEFT", 0, 0)
    function s:set(name)
        if self.name ~= name then
            self.name = name
            for _, t in ipairs({ self.l, self.m, self.r }) do
                t:SetTexture(PATH .. name)
            end
        end
    end
    function s:show(on)
        self.l:SetShown(on)
        self.m:SetShown(on)
        self.r:SetShown(on)
    end
    s:set(file)
    return s
end

-- Nine pieces over a frame: `size` is the picture's side, `c` the corner's.
function T.slice9(owner, layer, sub, file, size, c)
    local f = c / size
    local s = {}
    local function piece(l, r, t, b)
        local x = owner:CreateTexture(nil, layer, nil, sub)
        x.codex = true
        x:SetTexture(PATH .. file)
        x:SetTexCoord(l, r, t, b)
        return x
    end
    local tl, tr = piece(0, f, 0, f), piece(1 - f, 1, 0, f)
    local bl, br = piece(0, f, 1 - f, 1), piece(1 - f, 1, 1 - f, 1)
    for _, x in ipairs({ tl, tr, bl, br }) do
        x:SetSize(c, c)
    end
    tl:SetPoint("TOPLEFT", owner, "TOPLEFT", 0, 0)
    tr:SetPoint("TOPRIGHT", owner, "TOPRIGHT", 0, 0)
    bl:SetPoint("BOTTOMLEFT", owner, "BOTTOMLEFT", 0, 0)
    br:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", 0, 0)
    local top, bottom = piece(f, 1 - f, 0, f), piece(f, 1 - f, 1 - f, 1)
    local left, right = piece(0, f, f, 1 - f), piece(1 - f, 1, f, 1 - f)
    local mid = piece(f, 1 - f, f, 1 - f)
    top:SetPoint("TOPLEFT", tl, "TOPRIGHT", 0, 0)
    top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("TOPLEFT", bl, "TOPRIGHT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT", 0, 0)
    left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT", 0, 0)
    left:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT", 0, 0)
    right:SetPoint("TOPLEFT", tr, "BOTTOMLEFT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT", 0, 0)
    mid:SetPoint("TOPLEFT", tl, "BOTTOMRIGHT", 0, 0)
    mid:SetPoint("BOTTOMRIGHT", br, "TOPLEFT", 0, 0)
    s.mid = mid
    local pieces = { tl, tr, bl, br, top, bottom, left, right, mid }
    function s:show(on)
        for _, piece in ipairs(pieces) do
            piece:SetShown(on)
        end
    end
    return s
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
    ["auctionhouse-rowstripe-1"] = { C.white, 0.02 },
    ["auctionhouse-rowstripe-2"] = { C.white, 0.02 },
    ["auctionhouse-ui-row-highlight"] = { C.white, 0.07 },
    ["auctionhouse-ui-row-select"] = { C.hair, 0.7 },
    ["auctionhouse-background-categories"] = { C.ink, 1 },
    ["auctionhouse-background-index"] = { C.plate, 1 },
    ["auctionhouse-nav-button"] = { C.ink, 0 },
    ["auctionhouse-nav-button-secondary"] = { C.ink, 0 },
    ["auctionhouse-nav-button-select"] = { C.goldFill, 0.6 },
    ["auctionhouse-nav-button-secondary-select"] = { C.goldFill, 0.6 },
    ["auctionhouse-nav-button-highlight"] = { C.white, 0.08 },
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
    tab = { "CodexTabOpen", C.amber },
    -- The one blue action (Buy) is captioned in bold, a size up, as the concept sets it.
    primary = { "CodexBtnPrimary", C.white, 13, true },
}
local function buttonFont(kind)
    local entry = FACES[kind] or FACES.normal
    -- Captions in the regular weight, as on the concept's buttons.
    return face(entry[1], entry[3] or 12, entry[2], nil, entry[4])
end

-- The captions that carry a colour: the scan buttons are red, the one action a page is about blue.
local DANGER = { "Full scan", "Quick scan", "Sniper: OFF", "Simple mode", "Stop", "Reset all" }
local PRIMARY = { "Buy", "Post all", "Post AH-worthy", "Sniper: ON", "Continue", "Sync now" }
local function variantFor(text)
    text = tostring(text or "")
    for _, k in ipairs(PRIMARY) do
        if text:sub(1, #k) == k then
            return "primary"
        end
    end
    for _, k in ipairs(DANGER) do
        if text:sub(1, #k) == k then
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
    end
    slice:set(name)
    if not enabled then
        b.codexPressed:show(false)
    end
    local font = buttonFont(enabled and (variant == "primary" and "primary" or "normal") or "off")
    if font and b.SetNormalFontObject then
        b:SetNormalFontObject(font)
        b:SetHighlightFontObject(font)
        b:SetDisabledFontObject(buttonFont("off"))
    end
    local fs = b.GetFontString and b:GetFontString()
    if fs and fs.SetTextColor then
        local c = enabled and C.white or C.dim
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
    b.codexSlice = T.slice3(b, "BACKGROUND", -6, 22, "btn-gray")
    b.codexFill = b.codexSlice.m
    T.slice3(b, "HIGHLIGHT", 0, 22, "btn-light")
    local pressed = T.slice3(b, "BACKGROUND", -4, 22, "btn-pressed")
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
            local v = variantFor(text)
            if v ~= rawget(self, "codexVariant") then
                self.codexVariant = v
                look(self)
            end
        end)
    end
    return b
end

-- A button given its variant afterwards ("primary", "danger", nil for the plain one).
function T.variant(b, variant)
    b.codexVariant = variant
    look(b)
end

-- Edit boxes and check boxes --------------------------------------------------------------------------
function T.editbox(e)
    if rawget(e, "codexBg") then
        return e
    end
    for _, key in ipairs({ "Left", "Middle", "Right" }) do
        clear(rawget(e, key))
    end
    hideRegions(e)
    -- Keep the plate on the edit box itself. A child frame would draw above its text and caret.
    local slice = T.slice3(e, "BACKGROUND", -6, 24, "field", nil, 1)
    e.codexBg = slice.m
    if e.HookScript then
        try(e.HookScript, e, "OnEditFocusGained", function()
            slice:set("field-focus")
        end)
        try(e.HookScript, e, "OnEditFocusLost", function()
            slice:set("field")
        end)
    end
    if e.SetTextColor then
        e:SetTextColor(C.white[1], C.white[2], C.white[3])
    end
    return e
end

function T.check(box)
    if rawget(box, "codexBg") then
        return box
    end
    for _, getter in ipairs({
        "GetNormalTexture",
        "GetPushedTexture",
        "GetDisabledTexture",
        "GetDisabledCheckedTexture",
    }) do
        if box[getter] then
            local ok, tex = pcall(box[getter], box)
            if ok then
                clear(tex)
            end
        end
    end
    local bg = picture(box, "BACKGROUND", -6, "check-box")
    bg:SetSize(16, 16)
    bg:SetPoint("CENTER", box, "CENTER", 0, 0)
    box.codexBg = bg
    local function mark(set, get, shade)
        if set and get then
            set(box, PATH .. "check-mark")
            local tex = get(box)
            tex:ClearAllPoints()
            tex:SetAllPoints(bg)
            tex:SetVertexColor(shade, shade, shade)
        end
    end
    mark(box.SetCheckedTexture, box.GetCheckedTexture, 1)
    mark(box.SetDisabledCheckedTexture, box.GetDisabledCheckedTexture, 0.55)
    local hover = T.rect(box, "HIGHLIGHT", 0, C.white, 0.08)
    hover:SetAllPoints(bg)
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

-- The header of a window: the wordmark, the tagline under it and the thin line with a glint of blue
-- and red, as in the concept. `size` is the wordmark's height in pixels.
local function header(w, size, x, y)
    if rawget(w, "codexHeader") then
        return
    end
    w.codexHeader = true
    -- The wordmark and the tagline are one picture (a bold sans the game has no font for).
    local mark = picture(w, "OVERLAY", 0, "wordmark")
    mark:SetSize(size * 8.6, size * 8.6 / 4)
    mark:SetPoint("TOPLEFT", w, "TOPLEFT", x - 6, y)
    w.codexMark = mark
    return mark
end
-- The two straight runs resize with the window. The step between them keeps its shape. The left run
-- starts at `from` (after the tagline, as in the concept) or at the window's edge.
-- The header line as the concept draws it: low from the left edge (`from`) to the first step at `x`
-- (about 28% across the expert window), a long brightening run, a blue stretch, a red step up, and a
-- fading run to the right edge. `row` is the top of the step pictures.
local function headerLine(w, y, offset)
    local low = T.rect(w, "ARTWORK", 0, C.hair)
    low:SetHeight(1)
    local lowEdge = T.rect(w, "ARTWORK", 0, { 0, 0, 0 }, 0.65)
    lowEdge:SetHeight(1)
    local step = picture(w, "ARTWORK", 1, "fracture-step")
    step:SetSize(16, 16)
    local run = picture(w, "ARTWORK", 1, "fracture-run")
    run:SetHeight(4)
    local accent = picture(w, "ARTWORK", 1, "fracture-header")
    accent:SetSize(64, 16)
    local tail = picture(w, "ARTWORK", 1, "fracture-run")
    tail:SetHeight(4)
    tail:SetTexCoord(1, 0, 0, 1)
    local function place(row, x, from)
        low:SetPoint("TOPLEFT", w, "TOPLEFT", from or 6, row - 11)
        low:SetPoint("TOPRIGHT", step, "TOPLEFT", 0, -11)
        lowEdge:SetPoint("TOPLEFT", low, "BOTTOMLEFT", 0, 0)
        lowEdge:SetPoint("TOPRIGHT", low, "BOTTOMRIGHT", 0, 0)
        step:SetPoint("TOPLEFT", w, "TOPLEFT", x, row)
        accent:SetPoint("TOPLEFT", w, "TOPLEFT", x + 127, row + 6)
        run:SetPoint("TOPLEFT", step, "TOPRIGHT", 0, -4)
        run:SetPoint("TOPRIGHT", accent, "TOPLEFT", 0, -10)
        tail:SetPoint("TOPLEFT", accent, "TOPRIGHT", 0, -4)
        tail:SetPoint("TOPRIGHT", w, "TOPRIGHT", -6, row + 2)
    end
    place(y, offset)
    return place
end

local function footerAccent(w)
    local accent = picture(w, "OVERLAY", 1, "fracture-footer")
    accent:SetSize(64, 16)
    -- Its notch is set into the bottom rim, ending where the corner's cut begins; hung under the rim
    -- it read in game as a stray piece outside the window.
    accent:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", 7, -6)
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
    w.codexBg = T.slice9(w, "BACKGROUND", -8, "window", 64, 16).mid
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
    headerLine(w, -44, 196)
    footerAccent(w)
    local close = rawget(w, "CloseButton") or rawget(w, "close")
    if close then
        T.closeButton(close)
    end
    return w
end

-- The close button, a thin cross.
function T.closeButton(b)
    if rawget(b, "codexBg") then
        return b
    end
    for _, getter in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }) do
        if b[getter] then
            local ok, tex = pcall(b[getter], b)
            if ok then
                clear(tex)
            end
        end
    end
    b.codexBg = true
    -- The concept's cross sits further in from the corner than the game's button, and is larger.
    local x = picture(b, "OVERLAY", 0, "control-close")
    x:SetSize(17, 17)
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
        frame.codexBg = T.slice9(frame, "BACKGROUND", -7, "panel", 32, 6).mid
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

-- The side menu: boxes, as in the concept. A top entry has gold text, a sub entry white; the page that
-- is open has a gold border and an olive fill.
function T.nav(row, sub)
    clear(row.normal)
    local selected, highlight = row.selected, row.highlight
    for _, t in ipairs({ selected, highlight }) do
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", row, "TOPLEFT", 1, -1)
        t:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -1, 1)
    end
    selected:SetColorTexture(0, 0, 0, 0)
    highlight:SetColorTexture(0, 0, 0, 0)
    if not rawget(row, "codexBox") then
        local box = T.slice3(row, "BACKGROUND", -6, 21, sub and "nav-sub" or "nav-top")
        row.codexBox = box
        T.slice3(row, "HIGHLIGHT", 0, 21, "nav-light")
        local show, hide = selected.Show, selected.Hide
        local function mark(on)
            box:set((sub and "nav-sub" or "nav-top") .. (on and "-sel" or ""))
            if row.label and row.label.SetTextColor then
                local c = on and (sub and C.white or C.gold) or (sub and C.white or C.gold)
                row.label:SetTextColor(c[1], c[2], c[3])
            end
        end
        selected.Show = function(self, ...)
            mark(true)
            return show(self, ...)
        end
        selected.Hide = function(self, ...)
            mark(false)
            return hide(self, ...)
        end
        mark(false)
    end
    -- The concept's menu text is as large as the table's (11).
    if row.label then
        row.label:SetFontObject(T.fontObject(sub and "GameFontHighlight" or "GameFontNormal"))
    end
end

-- A column header of a results table: a dark tile with white text, as in the concept.
function T.header(h)
    for _, key in ipairs({ "Left", "Middle", "Right" }) do
        clear(rawget(h, key))
    end
    hideRegions(h)
    -- The template's small serif becomes the table's own face, as large as the rows under it and in
    -- the same regular weight, as the concept's column names are.
    local font = face("CodexHead", 12, C.white) or T.fontObject("GameFontHighlight")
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
        fs:SetTextColor(C.white[1], C.white[2], C.white[3])
    end
    if not rawget(h, "codexTile") then
        h.codexTile = T.slice3(h, "BACKGROUND", -6, 20, "tile", nil, 0).m
    end
end

-- The progress strip.
function T.progress(bar)
    bar:SetStatusBarTexture(PATH .. "progress")
    bar:SetStatusBarColor(1, 1, 1)
end

function T.scrollPart(texture, name, part)
    T.asset(texture, name)
    if part then
        local edges = { 0, 0.25, 0.75, 1 }
        texture:SetTexCoord(0, 1, edges[part], edges[part + 1])
    end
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
    hover:SetTexCoord(0.125, 0.875, 0, 0.75)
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

function T.tab(tab, selected)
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
        plate = T.slice3(tab, "BACKGROUND", -6, 21, "tab-idle")
        tab.codexTabPlate = plate
        T.slice3(tab, "HIGHLIGHT", 0, 21, "btn-light")
    end
    plate:set(selected and "tab-active" or "tab-idle")
    return plate
end

local function merchantSlot(prefix)
    local row = _G[prefix]
    if not row then
        return
    end
    local slot = rawget(row, "SlotTexture") or _G[prefix .. "SlotTexture"]
    local label = rawget(row, "NameFrame") or _G[prefix .. "NameFrame"]
    if slot then
        T.asset(slot, "merchant-slot")
    end
    if label then
        T.asset(label, "merchant-item")
    end
end

function T.merchantTabs(open)
    local selected = rawget(MerchantFrame, "selectedTab") or 1
    for i = 1, 2 do
        local tab = _G["MerchantFrameTab" .. i]
        if tab then
            T.tab(tab, not open and selected == i)
        end
    end
    if UI.merchantTab then
        T.tab(UI.merchantTab, open)
    end
end

function T.merchantFrame(frame)
    if rawget(frame, "codexBg") then
        return
    end
    for _, key in ipairs({ "NineSlice", "Bg", "Inset", "Border", "TopTileStreaks" }) do
        clear(rawget(frame, key))
    end
    for _, key in ipairs({
        "BuybackBG",
        "MerchantFrameBottomLeftBorder",
        "MerchantFrameBottomRightBorder",
        "MerchantMoneyInset",
        "MerchantMoneyBg",
        "MerchantExtraCurrencyInset",
        "MerchantExtraCurrencyBg",
    }) do
        clear(_G[key])
    end
    frame.codexBg = T.slice9(frame, "BACKGROUND", -8, "window", 64, 16).mid
    headerLine(frame, -36, 166)
    footerAccent(frame)
    local close = rawget(frame, "CloseButton")
    if close then
        T.closeButton(close)
    end
    for i = 1, 12 do
        merchantSlot("MerchantItem" .. i)
    end
    merchantSlot("MerchantBuyBackItem")
    local controls = {
        MerchantPrevPageButton = "control-left",
        MerchantNextPageButton = "control-right",
        MerchantSellAllJunkButton = "guide-bag",
        MerchantRepairAllButton = "guide-craft",
        MerchantRepairItemButton = "guide-craft",
        MerchantGuildBankRepairButton = "guide-craft",
    }
    for global, art in pairs(controls) do
        local button = _G[global]
        if button then
            hideRegions(button)
            T.slice3(button, "BACKGROUND", -6, 24, "btn-gray")
            T.glyph(button, art, 18)
        end
    end
    local money = _G.MerchantMoneyBg or _G.MerchantMoneyFrame
    if money then
        T.slice3(frame, "BACKGROUND", -4, 22, "money", money)
    end
end

local function verticalSlice(bar, name)
    local top = picture(bar, "BACKGROUND", -5, name)
    local bottom = picture(bar, "BACKGROUND", -5, name)
    local middle = picture(bar, "BACKGROUND", -5, name)
    top:SetSize(8, 8)
    top:SetPoint("TOP", bar, "TOP", 0, 0)
    top:SetTexCoord(0, 1, 0, 0.25)
    bottom:SetSize(8, 8)
    bottom:SetPoint("BOTTOM", bar, "BOTTOM", 0, 0)
    bottom:SetTexCoord(0, 1, 0.75, 1)
    middle:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, 0)
    middle:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT", 0, 0)
    middle:SetTexCoord(0, 1, 0.25, 0.75)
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
        T.asset(thumb, "scroll-thumb")
        thumb:SetSize(8, 24)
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
    return ("|T%s:2:%d|t"):format(PATH .. "tooltip-rule.tga", math.max(1, math.floor(width + 0.5)))
end

-- The status line: gold text in a box of its own with a dark border.
function T.statusBox(label, parent)
    if type(label) ~= "table" or rawget(label, "codexBox") then
        return
    end
    label.codexBox = T.slice3(parent, "BACKGROUND", -6, 31, "status", label, 8).m
    -- The concept sets the status in the regular weight and a paler gold.
    local font = face("CodexStatus", 12, C.amber)
    if font and label.SetFontObject then
        label:SetFontObject(font)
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
    if type(frame) ~= "table" or seen[frame] or rawget(frame, "codexSkip") then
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
local function houseTabLook(tab)
    if type(tab) ~= "table" then
        return
    end
    local open = tab.IsEnabled and not tab:IsEnabled()
    T.tab(tab, open)
    -- The game gives the open tab (a disabled button) a smaller font and drops its label 3 px (top
    -- tabs, Auctions and Bids, 8 px when closed); the concept's tabs keep one size and a centred
    -- label, white when closed and gold when open.
    local font, gold = buttonFont("normal"), buttonFont("tab")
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
        local need = math.max(TAB_MIN, math.ceil(tonumber((fs:GetStringWidth())) or 0) + TAB_PAD)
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
            houseTabLook(tab)
        end
    end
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
    -- One header on every tab, the addon's and the game's: the concept's wordmark, 228 wide, 33 from
    -- the window's left and 10 down, and the line from the window's edge a little under the tagline,
    -- stepping up 28% across. The game's pages start lower to make room (houseDrop).
    local mark = house.codexMark
    local width, x, y = 228, 33, -10
    mark:SetSize(width, width / 4)
    mark:SetPoint("TOPLEFT", house, "TOPLEFT", x, y)
    house.codexHeaderLine(math.floor(y - width / 4 * 0.6 + 1), 221)
    T.houseDrop(house)
end

-- The game's pages hang from three frames pinned to the window's top: the search bar (Buy), the sell
-- form (Sell) and the auctions page. Everything else is anchored to them or to the money frame, so
-- moving those three tops down makes room for the full header, and the lists under them grow
-- shorter. Only their own anchors move, through the widget API, once.
local HOUSE_DROP = 28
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
    local font = face("CodexMoney", 14, C.white, nil, true)
    local f = CreateFrame("Frame", nil, house)
    f:SetAllPoints(border)
    f:SetFrameLevel((border.GetFrameLevel and border:GetFrameLevel() or 1) + 2)
    local text = f:CreateFontString(nil, "OVERLAY")
    text:SetFontObject(font or T.fontObject("GameFontHighlightLarge"))
    text:SetPoint("RIGHT", f, "RIGHT", -10, 0)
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
            house.codexBg = T.slice9(house, "BACKGROUND", -8, "window", 64, 16).mid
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
                -- In from the window's edge and a little narrower than the game's frame, as in the concept.
                T.slice3(house, "BACKGROUND", -5, 22, "money", money, -4)
                T.houseMoney(house, money)
            end
            local foot = T.rect(house, "ARTWORK", 0, C.hair, 1)
            foot:SetPoint("BOTTOMLEFT", house, "BOTTOMLEFT", 2, 30)
            foot:SetPoint("BOTTOMRIGHT", house, "BOTTOMRIGHT", -2, 30)
            foot:SetHeight(1)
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

-- A themed button keeps its face when the label's size is re-measured (UI.lua fonts()).
function UI.codexButtonFonts(b, normal, highlight, disabled)
    if not rawget(b, "codexSlice") then
        return normal, highlight, disabled
    end
    local font = buttonFont("normal")
    return font or normal, font or highlight, buttonFont("off") or disabled
end
