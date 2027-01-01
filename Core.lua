local addonName, ns = ...

ns.ADDON_NAME = addonName
ns.TITLE = "RG's Simple Unit Frames"
ns.VERSION = "0.3.0"
ns.FLAT_TEX = "Interface\\BUTTONS\\WHITE8X8"
ns.FONT_PATH = "Fonts\\FRIZQT__.TTF"
ns.RAID_ICON_TEX = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
ns.TRIANGLE_TEX = "Interface\\AddOns\\rg-unit_frames\\Textures\\Triangle"

local pcall = pcall
local pairs = pairs
local type = type
local tostring = tostring
local string_format = string.format
local string_lower = string.lower
local string_match = string.match
local math_floor = math.floor

local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local UnitClass = UnitClass
local UnitIsPlayer = UnitIsPlayer
local UnitReaction = UnitReaction
local UnitPowerType = UnitPowerType
local RAID_CLASS_COLORS = RAID_CLASS_COLORS
local issecretvalue = issecretvalue

ns.DEFAULTS = {
    enabled = true,
    locked = true,
    hideBlizzard = true,
    showPortraits = true,
    showCastbars = true,
    showTargetAuras = true,
    showPlayerAuras = false,
    showThreat = true,
    showStatusIcons = true,
    showRaidIcons = true,
    showToT = true,
    showToTT = true,
    positions = {
        player = { point = "CENTER", relPoint = "CENTER", x = -230, y = -165 },
        target = { point = "CENTER", relPoint = "CENTER", x = 230, y = -165 },
        pet                = { point = "CENTER", relPoint = "CENTER", x = -265, y = -235 },
        targettarget       = { point = "CENTER", relPoint = "CENTER", x = 355, y = -205 },
        targettargettarget = { point = "CENTER", relPoint = "CENTER", x = 355, y = -238 },
    },
}

ns.POWER_COLORS = {
    [0] = { 0.20, 0.56, 0.96 }, -- Mana
    [1] = { 0.90, 0.24, 0.24 }, -- Rage
    [2] = { 0.95, 0.58, 0.22 }, -- Focus
    [3] = { 0.98, 0.86, 0.22 }, -- Energy
    [4] = { 0.85, 0.45, 0.92 }, -- Happiness / generic
}

ns.THREAT_COLORS = {
    [0] = { 0.10, 0.10, 0.12 }, -- No threat (default dark border)
    [1] = { 0.96, 0.86, 0.22 }, -- High threat (yellow)
    [2] = { 0.98, 0.52, 0.14 }, -- Over-nuking / insecure aggro (orange)
    [3] = { 0.96, 0.20, 0.20 }, -- Tanking / aggro (red)
}

function ns.IsSecret(v)
    if v == nil then
        return false
    end
    if type(issecretvalue) == "function" then
        local ok, sec = pcall(issecretvalue, v)
        if ok and sec then
            return true
        end
    end
    return false
end

function ns.SafeString(v)
    if ns.IsSecret(v) or type(v) ~= "string" then
        return nil
    end
    return v
end

function ns.SafeNumber(v)
    if ns.IsSecret(v) or type(v) ~= "number" then
        return nil
    end
    return v
end

function ns.SafeBool(v)
    if ns.IsSecret(v) then
        return nil
    end
    if type(v) == "boolean" then
        return v
    end
    return nil
end

function ns.Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cff5fd38a[RG's Simple Unit Frames]|r " .. tostring(msg))
    end
end

function ns.FormatShortNumber(n)
    n = ns.SafeNumber(n)
    if not n then
        return ""
    end
    if n >= 1000000 then
        return string_format("%.1fm", n / 1000000)
    elseif n >= 10000 then
        return string_format("%.1fk", n / 1000)
    end
    return tostring(math_floor(n + 0.5))
end

function ns.GetHealthColor(unit)
    if UnitIsPlayer then
        local okP, isP = pcall(UnitIsPlayer, unit)
        if okP and ns.SafeBool(isP) == true and UnitClass then
            local okC, _, classToken = pcall(UnitClass, unit)
            classToken = okC and ns.SafeString(classToken) or nil
            if classToken and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classToken] then
                local c = RAID_CLASS_COLORS[classToken]
                return c.r, c.g, c.b
            end
        end
    end
    if UnitReaction then
        local okR, reaction = pcall(UnitReaction, unit, "player")
        reaction = okR and ns.SafeNumber(reaction) or nil
        if reaction then
            if reaction <= 2 then
                return 0.85, 0.24, 0.24 -- Hostile
            elseif reaction == 3 then
                return 0.90, 0.45, 0.20 -- Unfriendly
            elseif reaction == 4 then
                return 0.92, 0.82, 0.24 -- Neutral
            else
                return 0.24, 0.78, 0.38 -- Friendly
            end
        end
    end
    return 0.24, 0.78, 0.38
end

function ns.GetPowerColor(unit)
    if UnitPowerType then
        local ok, pType = pcall(UnitPowerType, unit)
        pType = ok and ns.SafeNumber(pType) or nil
        if pType and ns.POWER_COLORS[pType] then
            local c = ns.POWER_COLORS[pType]
            return c[1], c[2], c[3]
        end
    end
    return 0.20, 0.56, 0.96
end

function ns.CreateFlatBackdrop(frame, bgR, bgG, bgB, bgA)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(frame)
    bg:SetTexture(ns.FLAT_TEX)
    bg:SetVertexColor(bgR or 0.08, bgG or 0.09, bgB or 0.11, bgA or 0.92)
    frame._rgBg = bg

    local borders = {}
    local function mk(p1, p2, w, h)
        local t = frame:CreateTexture(nil, "BORDER")
        t:SetTexture(ns.FLAT_TEX)
        t:SetVertexColor(0.12, 0.12, 0.15, 1)
        t:SetPoint(p1, frame, p1, 0, 0)
        t:SetPoint(p2, frame, p2, 0, 0)
        if w then t:SetWidth(w) end
        if h then t:SetHeight(h) end
        borders[#borders + 1] = t
    end
    mk("TOPLEFT", "TOPRIGHT", nil, 1)
    mk("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
    mk("TOPLEFT", "BOTTOMLEFT", 1, nil)
    mk("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
    frame._rgBorders = borders
end

function ns.ApplyCleanFont(fs, size)
    fs:SetFont(ns.FONT_PATH, size, "")
    if fs.SetShadowOffset then
        fs:SetShadowOffset(0, 0)
    end
    if fs.SetShadowColor then
        fs:SetShadowColor(0, 0, 0, 0)
    end
end

function ns.SetBorderColor(frame, r, g, b, a)
    if not frame or not frame._rgBorders then
        return
    end
    for i = 1, #frame._rgBorders do
        frame._rgBorders[i]:SetVertexColor(r, g, b, a or 1)
    end
end

local function DeepCopyDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(target[k]) ~= "table" then
                target[k] = {}
            end
            DeepCopyDefaults(target[k], v)
        elseif target[k] == nil then
            target[k] = v
        end
    end
end

function ns.InitDB()
    if type(RGUnitFramesDB) ~= "table" then
        RGUnitFramesDB = {}
    end
    DeepCopyDefaults(RGUnitFramesDB, ns.DEFAULTS)
    ns.db = RGUnitFramesDB
end

function ns.SetLocked(locked)
    if not ns.db then
        ns.InitDB()
    end
    ns.db.locked = locked and true or false
    if ns.Frames and ns.Frames.UpdateLockState then
        ns.Frames.UpdateLockState()
    end
    if ns.db.locked then
        ns.Print("Frames locked.")
    else
        ns.Print("Frames unlocked. Drag Player, Target, or Pet frames to move them, then /ruf lock.")
    end
end

function ns.ResetPositions()
    if not ns.db then
        ns.InitDB()
    end
    for unit, p in pairs(ns.DEFAULTS.positions) do
        ns.db.positions[unit] = { point = p.point, relPoint = p.relPoint, x = p.x, y = p.y }
    end
    if ns.Frames and ns.Frames.ApplyAllPositions then
        ns.Frames.ApplyAllPositions()
    end
    ns.Print("Frame positions reset to defaults.")
end

local function HandleSlash(raw)
    if not ns.db then
        ns.InitDB()
    end
    local cmd = string_lower(string_match(raw or "", "^%s*(%S*)") or "")
    if cmd == "unlock" or cmd == "move" then
        ns.SetLocked(false)
    elseif cmd == "lock" then
        ns.SetLocked(true)
    elseif cmd == "reset" then
        ns.ResetPositions()
    elseif cmd == "options" or cmd == "config" then
        if ns.Options and ns.Options.Open then
            ns.Options.Open()
        end
    elseif cmd == "help" then
        ns.Print("Commands:")
        ns.Print("  /ruf - Open settings")
        ns.Print("  /ruf unlock / lock - Toggle dragging frames")
        ns.Print("  /ruf reset - Reset frame positions")
    else
        if ns.Options and ns.Options.Open then
            ns.Options.Open()
        end
    end
end

local evFrame = CreateFrame("Frame")
evFrame:RegisterEvent("ADDON_LOADED")
evFrame:RegisterEvent("PLAYER_LOGIN")
evFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
evFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if ns.SafeString(arg1) == addonName then
            ns.InitDB()
            SLASH_RGUNITFRAMES1 = "/ruf"
            SLASH_RGUNITFRAMES2 = "/rguf"
            SlashCmdList["RGUNITFRAMES"] = HandleSlash
        end
    elseif event == "PLAYER_LOGIN" then
        ns.InitDB()
        if ns.Options and ns.Options.Init then
            ns.Options.Init()
        end
        if ns.Frames and ns.Frames.Init then
            ns.Frames.Init()
        end
        if ns.Frames and ns.Frames.ApplyBlizzardVisibility then
            ns.Frames.ApplyBlizzardVisibility()
        end
        ns.Print(string_format("v%s loaded. Type /ruf for settings or /ruf unlock to move frames.", ns.VERSION))
    elseif event == "PLAYER_REGEN_ENABLED" then
        if ns.Frames and ns.Frames.FlushPending then
            ns.Frames.FlushPending()
        end
    end
end)
