-- The bug report: one block of text to copy into a message, with what a fix usually needs. English
-- only (it is read by the developer), never a character's name, and short enough for a chat post.
local F = AuctionCodex
local U = F.Util
local R = {}
F.Report = R

R.MAX = 1900

-- The character's own name and the account folder of a Lua error's path stay out.
local function private(text)
    text = tostring(text):gsub("Account[/\\][^/\\]+[/\\]", "Account/…/")
    local name = UnitName and UnitName("player")
    if type(name) == "string" and #name > 1 then
        text = text:gsub((name:gsub("%W", "%%%0")), "(me)")
    end
    return text
end

local function clip(text, limit)
    text = private(text):gsub("[\r\n]+", " / ")
    if #text <= limit then
        return text
    end
    -- Never in the middle of a UTF-8 character.
    local cut = limit
    while cut > 0 and (text:byte(cut + 1) or 0) >= 128 and text:byte(cut + 1) < 192 do
        cut = cut - 1
    end
    return text:sub(1, cut) .. "…"
end

local function changedSettings()
    local out = {}
    for key, value in pairs(F.db.settings) do
        local default = F.Data.DEFAULTS[key]
        local plain = type(value) ~= "table" and type(value) ~= "string"
        if key == "language" or plain and value ~= default then
            out[#out + 1] = key .. "=" .. tostring(value)
        end
    end
    table.sort(out)
    return table.concat(out, ", ")
end

-- The sections in the order they matter: what does not fit is cut from the end.
function R.text()
    local lines = {}
    local function add(line)
        lines[#lines + 1] = line
    end
    local version, build, _, interface = "?", "?", nil, "?"
    if GetBuildInfo then
        version, build, _, interface = GetBuildInfo()
    end
    add(
        string.format(
            "Auction Codex %s, game %s.%s (%s), %s",
            F.version,
            version,
            build,
            tostring(interface),
            GetLocale()
        )
    )
    add("Auction house: " .. F.Engine.scope())
    local last = F.Scan.last
    add(
        last and string.format("Last full scan: %s, %d auctions", U.stamp(last.at), last.total or 0)
            or "Last full scan: none"
    )
    add("Changed settings: " .. clip(changedSettings(), 300))
    add("Other add-ons: " .. clip(table.concat(F.Compat.loadedAddons(), ", "), 250))
    local errors = type(F.db.errors) == "table" and F.db.errors or {}
    add(#errors == 0 and "Errors: none" or "Errors:")
    for i = 1, math.min(3, #errors) do
        local e = errors[i]
        add(string.format("  %s %s %s", U.stamp(e.at), tostring(e.version), clip(e.message, 200)))
    end
    for i, b in ipairs(type(F.db.blockedActions) == "table" and F.db.blockedActions or {}) do
        if i > 2 then
            break
        end
        add(clip(string.format("Blocked: %s %s %s", tostring(b.event), tostring(b.func), tostring(b.doing)), 120))
    end
    for i, e in ipairs(F.db.scanLog or {}) do
        if i > 3 then
            break
        end
        add(string.format("Scan %s: %s, %d", U.stamp(e.at), tostring(e.outcome), e.count or 0))
    end
    local requests = {}
    for i = 1, math.min(8, #F.AH.requestLog) do
        local r = F.AH.requestLog[i]
        requests[#requests + 1] = string.format("%s(%s) %ds", r.name, r.by, U.finite(r.at) and F.Engine.clock() - r.at)
    end
    if #requests > 0 then
        add("Auction requests, newest first: " .. table.concat(requests, ", "))
    end
    local history = F.Log.history
    if #history > 0 then
        add("Messages, newest first:")
        for i = #history, math.max(1, #history - 9), -1 do
            add("  " .. clip(history[i].text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""), 120))
        end
    end
    local out, size = {}, 0
    for _, line in ipairs(lines) do
        if size + #line + 1 > R.MAX then
            break
        end
        out[#out + 1], size = line, size + #line + 1
    end
    return table.concat(out, "\n")
end
