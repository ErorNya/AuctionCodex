-- Run after tests/mock.lua and before the addon: makes the simulated widgets remember what a picture
-- of them needs (anchors, sizes, textures, colours, fonts, children), so tools/render/render.py can lay
-- the addon's windows out and draw them. Nothing here changes what the addon does.
local sample = CreateFrame("Frame")
local meta = getmetatable(sample)
local base = meta.__index
local rec = {}

local function list(self, key)
    local l = rawget(self, key)
    if not l then
        l = {}
        rawset(self, key, l)
    end
    return l
end

function rec.SetPoint(self, point, rel, relPoint, x, y)
    if type(rel) == "number" or rel == nil and type(relPoint) ~= "string" then
        x, y, rel, relPoint = rel, relPoint, nil, point
    end
    if type(rel) == "string" then
        rel = _G[rel]
    end
    local pts = list(self, "points")
    -- The game keeps one anchor per point: setting a point again replaces it.
    for i = #pts, 1, -1 do
        if pts[i].point == point then
            table.remove(pts, i)
        end
    end
    pts[#pts + 1] = { point = point, rel = rel, relPoint = relPoint or point, x = x or 0, y = y or 0 }
end
function rec.ClearAllPoints(self)
    rawset(self, "points", {})
end
function rec.SetAllPoints(self, rel)
    rawset(self, "points", { { point = "ALL", rel = rel or rawget(self, "parent") } })
end
-- A size that is not a number (the simulated widgets answer any missing field with a function) is no size.
function rec.SetHeight(self, h)
    self.height = type(h) == "number" and h or self.height
end
function rec.SetWidth(self, w)
    self.width = type(w) == "number" and w or nil
end
function rec.SetSize(self, w, h)
    rec.SetWidth(self, w)
    rec.SetHeight(self, h)
end
function rec.GetWidth(self)
    return rawget(self, "width")
end
function rec.GetHeight(self)
    return rawget(self, "height")
end
function rec.SetTexture(self, path)
    self.tex = path
    self.color = nil
end
function rec.SetColorTexture(self, r, g, b, a)
    self.color = { r, g, b, a or 1 }
    self.tex = nil
end
function rec.SetTexCoord(self, l, r, t, b)
    self.coord = { l, r, t, b }
end
function rec.SetRotation(self, radians)
    self.rotation = radians
end
function rec.SetTextureSliceMargins(self, l, t, r, b)
    self.slice = { l, t, r, b }
end
function rec.SetVertexColor(self, r, g, b, a)
    self.vertex = { r, g, b, a or 1 }
end
function rec.SetAlpha(self, a)
    self.alpha = a
end
function rec.SetGradient(self, orientation, lo, hi)
    self.gradient = { orientation, lo, hi }
end
function rec.SetDrawLayer(self, layer, sub)
    self.layer, self.sub = layer, sub or 0
end
function rec.SetFont(self, file, size, flags)
    self.font = { file, size, flags }
end
function rec.SetFontObject(self, obj)
    if type(obj) == "string" then
        obj = _G[obj]
    end
    self.fontObject = obj
end
function rec.SetNormalFontObject(self, obj)
    if type(obj) == "string" then
        obj = _G[obj]
    end
    self.normalFont = obj
end
function rec.SetTextColor(self, r, g, b, a)
    self.textColor = { r, g, b, a or 1 }
end
function rec.SetJustifyH(self, j)
    self.justify = j
end
-- The game wraps a string that has a width at word ends unless told not to; render.py needs to know.
function rec.SetWordWrap(self, on)
    self.wordWrap = not not on
end
function rec.SetMaxLines(self, n)
    self.maxLines = type(n) == "number" and n or nil
end
function rec.SetFrameLevel(self, n)
    self.level = n
end
function rec.CopyFontObject(self, other)
    if type(other) == "string" then
        other = _G[other]
    end
    if other then
        self.font, self.textColor = other.font, other.textColor
    end
end
function rec.SetShown(self, on)
    self.shown = not not on
end
local function region(kind)
    local make = base(nil, kind == "Texture" and "CreateTexture" or "CreateFontString")
    return function(self, name, layer, template, sub)
        local r = make(self)
        r.layer, r.sub = layer or (kind == "Texture" and "ARTWORK" or "OVERLAY"), sub or 0
        if kind == "FontString" then
            r.isFontString = true
        end
        if kind == "FontString" and type(template) == "string" then
            r.fontObject = _G[template]
        end
        local l = list(self, "regions")
        l[#l + 1] = r
        return r
    end
end
-- The real width of a text, from tools/render/render.py (the mock's own guess is off by default).
local function measured(self)
    local parent = rawget(self, "parent")
    if RENDER_MEASURE and parent and rawget(parent, "fontString") == self and not rawget(self, "text") then
        return RENDER_MEASURE(self)
    end
    if RENDER_MEASURE and rawget(self, "text") then
        return RENDER_MEASURE(self)
    end
    return 0
end
rec.GetStringWidth = measured
rec.GetUnboundedStringWidth = measured
rec.CreateTexture = region("Texture")
rec.CreateFontString = region("FontString")

meta.__index = function(t, k)
    local r = rec[k]
    if r then
        return r
    end
    return base(t, k)
end

local create = CreateFrame
function CreateFrame(kind, name, parent, template)
    local w = create(kind, name, parent, template)
    if parent then
        local l = list(parent, "children")
        l[#l + 1] = w
    end
    w.name = name
    -- A template's own textures that the mock makes outside CreateTexture (a table header's sort
    -- Arrow) are drawn as the game draws them.
    local arrow = rawget(w, "Arrow")
    if type(arrow) == "table" then
        rawset(arrow, "layer", rawget(arrow, "layer") or "OVERLAY")
        local l = list(w, "regions")
        l[#l + 1] = arrow
    end
    if template == "UIPanelScrollFrameTemplate" then
        local bar = CreateFrame("Slider", nil, w)
        bar:SetPoint("TOPLEFT", w, "TOPRIGHT", 6, -16)
        bar:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", 22, 16)
        bar.ThumbTexture = bar:CreateTexture(nil, "ARTWORK")
        bar.ThumbTexture:SetPoint("TOP", bar, "TOP", 0, -6)
        bar.ScrollUpButton = CreateFrame("Button", nil, bar)
        bar.ScrollUpButton:SetPoint("BOTTOM", bar, "TOP", 0, 0)
        bar.ScrollUpButton:SetSize(16, 16)
        bar.ScrollDownButton = CreateFrame("Button", nil, bar)
        bar.ScrollDownButton:SetPoint("TOP", bar, "BOTTOM", 0, 0)
        bar.ScrollDownButton:SetSize(16, 16)
        w.ScrollBar = bar
    end
    return w
end
-- The frames mock.lua made before this ran.
UIParent = CreateFrame("Frame")
UIParent.width, UIParent.height = 1024, 768

function CreateColor(r, g, b, a)
    return { r = r, g = g, b = b, a = a or 1 }
end
fonts = {}
local FontMethods = {}
function FontMethods:SetFont(file, size, flags)
    self.font = { file, size, flags } -- as in the client: no result
end
function FontMethods:GetFont()
    local f = self.font or {}
    return f[1], f[2], f[3]
end
function FontMethods:SetTextColor(r, g, b, a)
    self.textColor = { r, g, b, a or 1 }
end
function FontMethods:CopyFontObject(other)
    if type(other) == "string" then
        other = _G[other]
    end
    if other then
        self.font, self.textColor = other.font, other.textColor
    end
end
local function font(name, size, color)
    local f = setmetatable({ font = { "Fonts\\FRIZQT__.TTF", size, "" }, textColor = color }, { __index = FontMethods })
    _G[name] = f
    return f
end
function CreateFont(name)
    return font(name, 12, { 1, 1, 1, 1 })
end
for name, spec in pairs({
    GameFontNormal = { 14, { 1, 0.82, 0, 1 } },
    GameFontNormalSmall = { 12, { 1, 0.82, 0, 1 } },
    GameFontNormalLarge = { 18, { 1, 0.82, 0, 1 } },
    GameFontHighlight = { 14, { 1, 1, 1, 1 } },
    GameFontHighlightSmall = { 12, { 1, 1, 1, 1 } },
    GameFontHighlightLarge = { 18, { 1, 1, 1, 1 } },
    GameFontDisable = { 14, { 0.5, 0.5, 0.5, 1 } },
    GameFontDisableSmall = { 12, { 0.5, 0.5, 0.5, 1 } },
}) do
    font(name, spec[1], spec[2])
end
