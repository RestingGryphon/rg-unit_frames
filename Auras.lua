local _, ns = ...

local pcall = pcall
local type = type
local ipairs = ipairs
local tostring = tostring
local math_floor = math.floor

local CreateFrame = CreateFrame
local C_UnitAuras = C_UnitAuras
local UnitBuff = UnitBuff
local UnitDebuff = UnitDebuff
local UnitAura = UnitAura
local GameTooltip = GameTooltip

local Auras = {}
ns.Auras = Auras

local ICON_SIZE = 18
local ICON_GAP = 3
local PER_ROW = 8
local MAX_BUFFS = 16
local MAX_DEBUFFS = 16

local function CreateAuraIcon(parent)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(ICON_SIZE, ICON_SIZE)
    ns.CreateFlatBackdrop(btn, 0.05, 0.05, 0.07, 0.95)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    btn.icon = icon

    local cd = CreateFrame("Cooldown", nil, btn, "CooldownFrameTemplate")
    cd:SetAllPoints(icon)
    cd:SetReverse(true)
    cd:SetHideCountdownNumbers(false)
    btn.cd = cd

    local count = btn:CreateFontString(nil, "OVERLAY")
    ns.ApplyCleanFont(count, 9)
    count:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 1)
    count:SetTextColor(1, 1, 1, 1)
    btn.count = count

    btn:SetScript("OnEnter", function(self)
        if not self._unit or not self._index or not self._filter or not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        if GameTooltip.SetUnitBuff and self._filter == "HELPFUL" then
            pcall(GameTooltip.SetUnitBuff, GameTooltip, self._unit, self._index)
        elseif GameTooltip.SetUnitDebuff and self._filter == "HARMFUL" then
            pcall(GameTooltip.SetUnitDebuff, GameTooltip, self._unit, self._index)
        elseif GameTooltip.SetUnitAura then
            pcall(GameTooltip.SetUnitAura, GameTooltip, self._unit, self._index, self._filter)
        end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    btn:Hide()
    return btn
end

-- Returns (exists, rawIcon, rawApps, rawDur, rawExpTime, rawIsHarmful).
-- Leaves fields raw so SetTexture / SetCooldown work natively with 12.x secret values.
local function ReadAura(unit, index, filter)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local ok, data = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, filter)
        if ok and data ~= nil and type(data) == "table" then
            local okI, tex = pcall(function() return data.icon end)
            if okI and tex ~= nil then
                local okA, apps = pcall(function() return data.applications end)
                local okD, dur = pcall(function() return data.duration end)
                local okE, expTime = pcall(function() return data.expirationTime end)
                return true, tex, (okA and apps or nil), (okD and dur or nil), (okE and expTime or nil), (filter == "HARMFUL")
            end
        end
    end
    if C_UnitAuras and C_UnitAuras.GetDebuffDataByIndex and filter == "HARMFUL" then
        local ok, data = pcall(C_UnitAuras.GetDebuffDataByIndex, unit, index)
        if ok and data ~= nil and type(data) == "table" then
            local okI, tex = pcall(function() return data.icon end)
            if okI and tex ~= nil then
                local okA, apps = pcall(function() return data.applications end)
                local okD, dur = pcall(function() return data.duration end)
                local okE, expTime = pcall(function() return data.expirationTime end)
                return true, tex, (okA and apps or nil), (okD and dur or nil), (okE and expTime or nil), true
            end
        end
    end
    if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex and filter == "HELPFUL" then
        local ok, data = pcall(C_UnitAuras.GetBuffDataByIndex, unit, index)
        if ok and data ~= nil and type(data) == "table" then
            local okI, tex = pcall(function() return data.icon end)
            if okI and tex ~= nil then
                local okA, apps = pcall(function() return data.applications end)
                local okD, dur = pcall(function() return data.duration end)
                local okE, expTime = pcall(function() return data.expirationTime end)
                return true, tex, (okA and apps or nil), (okD and dur or nil), (okE and expTime or nil), false
            end
        end
    end
    local fn = (filter == "HARMFUL") and UnitDebuff or UnitBuff
    if fn then
        local ok, _, tex, apps, _, dur, expTime = pcall(fn, unit, index)
        if ok and tex ~= nil then
            return true, tex, apps, dur, expTime, (filter == "HARMFUL")
        end
    elseif UnitAura then
        local ok, _, tex, apps, _, dur, expTime = pcall(UnitAura, unit, index, filter)
        if ok and tex ~= nil then
            return true, tex, apps, dur, expTime, (filter == "HARMFUL")
        end
    end
    return false
end

local function ApplyAuraButton(btn, holder, unit, index, filter, col, row, yOffset, br, bg, bb, tex, apps, dur, expTime)
    btn:ClearAllPoints()
    btn:SetPoint("TOPLEFT", holder, "TOPLEFT", col * (ICON_SIZE + ICON_GAP), yOffset - row * (ICON_SIZE + ICON_GAP))
    pcall(btn.icon.SetTexture, btn.icon, tex)
    ns.SetBorderColor(btn, br, bg, bb, 1)

    local safeApps = ns.SafeNumber(apps)
    if safeApps and safeApps > 1 then
        btn.count:SetText(safeApps)
    else
        btn.count:SetText("")
    end

    local safeDur = ns.SafeNumber(dur)
    local safeExp = ns.SafeNumber(expTime)
    if safeDur and safeDur > 0 and safeExp and safeExp > 0 then
        pcall(btn.cd.SetCooldown, btn.cd, safeExp - safeDur, safeDur)
    elseif dur ~= nil and expTime ~= nil then
        local okCD = pcall(function() btn.cd:SetCooldown(expTime - dur, dur) end)
        if not okCD then btn.cd:Clear() end
    else
        btn.cd:Clear()
    end

    btn._unit = unit
    btn._index = index
    btn._filter = filter
    btn:Show()
end

function Auras.CreateContainer(parentFrame, unit, offsetY)
    local holder = CreateFrame("Frame", nil, parentFrame)
    holder:SetSize((ICON_SIZE + ICON_GAP) * PER_ROW, ICON_SIZE * 4)
    holder:SetPoint("TOPLEFT", parentFrame, "BOTTOMLEFT", 0, offsetY or -24)
    holder:SetFrameLevel((parentFrame:GetFrameLevel() or 1) + 5)
    holder.unit = unit
    holder.buffs = {}
    holder.debuffs = {}

    for i = 1, MAX_BUFFS do
        holder.buffs[i] = CreateAuraIcon(holder)
    end
    for i = 1, MAX_DEBUFFS do
        holder.debuffs[i] = CreateAuraIcon(holder)
    end
    return holder
end

function Auras.Update(holder, show)
    if not holder then
        return
    end
    if not show then
        holder:Hide()
        return
    end
    holder:Show()

    local unit = holder.unit
    local buffCount = 0
    for i = 1, MAX_BUFFS do
        local btn = holder.buffs[i]
        local exists, tex, apps, dur, expTime = ReadAura(unit, i, "HELPFUL")
        if exists then
            buffCount = buffCount + 1
            local col = (buffCount - 1) % PER_ROW
            local row = math_floor((buffCount - 1) / PER_ROW)
            ApplyAuraButton(btn, holder, unit, i, "HELPFUL", col, row, 0, 0.20, 0.22, 0.26, tex, apps, dur, expTime)
        else
            btn:Hide()
        end
    end

    local buffRows = buffCount > 0 and (math_floor((buffCount - 1) / PER_ROW) + 1) or 0
    local debuffStartY = -(buffRows * (ICON_SIZE + ICON_GAP) + (buffRows > 0 and 4 or 0))
    local debuffCount = 0

    for i = 1, MAX_DEBUFFS do
        local btn = holder.debuffs[i]
        local exists, tex, apps, dur, expTime = ReadAura(unit, i, "HARMFUL")
        if exists then
            debuffCount = debuffCount + 1
            local col = (debuffCount - 1) % PER_ROW
            local row = math_floor((debuffCount - 1) / PER_ROW)
            ApplyAuraButton(btn, holder, unit, i, "HARMFUL", col, row, debuffStartY, 0.85, 0.22, 0.22, tex, apps, dur, expTime)
        else
            btn:Hide()
        end
    end
end


function Auras.PrintDebug(unit)
    unit = unit or "target"
    ns.Print("Aura debug (" .. tostring(unit) .. "):")
    local okE, ex = pcall(UnitExists, unit)
    ns.Print("  exists=" .. tostring(okE and ex) .. " C_UnitAuras=" .. tostring(C_UnitAuras ~= nil))
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local ok, r = pcall(C_UnitAuras.GetAuraDataByIndex, unit, 1, "HARMFUL")
        ns.Print("  GetAuraDataByIndex(HARMFUL,1): ok=" .. tostring(ok) .. " res=" .. tostring(type(r) == "table" and "table" or r))
    end
    if C_UnitAuras and C_UnitAuras.GetDebuffDataByIndex then
        local ok, r = pcall(C_UnitAuras.GetDebuffDataByIndex, unit, 1)
        ns.Print("  GetDebuffDataByIndex(1): ok=" .. tostring(ok) .. " res=" .. tostring(type(r) == "table" and "table" or r))
    end
    if C_UnitAuras and C_UnitAuras.GetUnitAuras then
        local ok, r = pcall(C_UnitAuras.GetUnitAuras, unit, "HARMFUL")
        ns.Print("  GetUnitAuras(HARMFUL): ok=" .. tostring(ok) .. " res=" .. tostring(type(r) == "table" and ("table#" .. #r) or r))
    end
    if C_UnitAuras and C_UnitAuras.GetAuraSlots then
        local ok, a, b = pcall(C_UnitAuras.GetAuraSlots, unit, "HARMFUL")
        ns.Print("  GetAuraSlots(HARMFUL): ok=" .. tostring(ok) .. " a=" .. tostring(a) .. " b=" .. tostring(b))
    end
    if UnitDebuff then
        local ok, n, ic = pcall(UnitDebuff, unit, 1)
        ns.Print("  UnitDebuff(1): ok=" .. tostring(ok) .. " n=" .. tostring(n) .. " ic=" .. tostring(ic))
    end
    if C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID then
        ns.Print("  GetAuraDataByAuraInstanceID=exists")
    end
end

