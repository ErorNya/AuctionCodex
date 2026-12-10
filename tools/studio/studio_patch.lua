-- Run after tests/mock.lua and tools/render/render_patch.lua, before the addon: every widget remembers
-- where in the addon's code it was made (file:line, innermost first), so the studio can open the line
-- behind whatever is clicked in the picture. Nothing here changes what the addon does.
local function where(limit)
    local out, seen = {}, {}
    for level = 3, 60 do
        local info = debug.getinfo(level, "Sl")
        if not info then
            break
        end
        local s = info.source
        if s and s:sub(1, 14) == "@AuctionCodex/" then
            local at = s:sub(2) .. ":" .. tostring(info.currentline)
            if not seen[at] then
                seen[at] = true
                out[#out + 1] = at
                if #out >= (limit or 4) then
                    break
                end
            end
        end
    end
    return out
end

local create = CreateFrame
function CreateFrame(...)
    local w = create(...)
    rawset(w, "_src", where())
    return w
end

local meta = getmetatable(create("Frame"))
local index = meta.__index
local wrapped = {}
for _, name in ipairs({ "CreateTexture", "CreateFontString" }) do
    wrapped[name] = function(self, ...)
        local r = index(self, name)(self, ...)
        rawset(r, "_src", where())
        return r
    end
end
-- Where each anchor and each size was set, so the studio can change those lines when a widget is
-- dragged or resized in the picture: a point's lines by its name, the width's and the height's lines.
local function placed(self)
    local p = rawget(self, "_psrc")
    if not p then
        p = {}
        rawset(self, "_psrc", p)
    end
    return p
end
wrapped.SetPoint = function(self, point, ...)
    local r = index(self, "SetPoint")(self, point, ...)
    placed(self)[point] = where(6)
    return r
end
wrapped.SetAllPoints = function(self, ...)
    local r = index(self, "SetAllPoints")(self, ...)
    rawset(self, "_psrc", { ALL = where(6) })
    return r
end
wrapped.ClearAllPoints = function(self, ...)
    local r = index(self, "ClearAllPoints")(self, ...)
    rawset(self, "_psrc", {})
    return r
end
for name, keys in pairs({ SetSize = { "_wsrc", "_hsrc" }, SetWidth = { "_wsrc" }, SetHeight = { "_hsrc" } }) do
    wrapped[name] = function(self, ...)
        local r = index(self, name)(self, ...)
        local at = where(6)
        for _, key in ipairs(keys) do
            rawset(self, key, at)
        end
        return r
    end
end
-- Where each text was set, so the studio can show text made from data as {variables}.
for _, name in ipairs({ "SetText", "SetFormattedText" }) do
    if index(create("Frame"):CreateFontString(), name) then
        wrapped[name] = function(self, ...)
            local r = index(self, name)(self, ...)
            rawset(self, "_tsrc", where(3))
            return r
        end
    end
end
meta.__index = function(t, k)
    local w = wrapped[k]
    if w then
        return w
    end
    return index(t, k)
end

-- A render that runs away (a loop in code being edited) stops after a few seconds with an error.
studioDeadline = nil
debug.sethook(function()
    if studioDeadline and os.clock() > studioDeadline then
        studioDeadline = nil
        error("studio: the render took too long (a loop that does not end?)", 2)
    end
end, "", 100000)
