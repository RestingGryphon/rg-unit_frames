local _, ns = ...

local pcall = pcall
local type = type
local math_floor = math.floor

local CreateFrame = CreateFrame
local C_UnitAuras = C_UnitAuras
local UnitBuff = UnitBuff
local UnitDebuff = UnitDebuff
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
    count:SetFont(ns.FONT_PATH, 9, "OUTLINE")
    count:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 1)
    count:SetTextColor(1, 1, 1, 1)
    btn.count = count

    btn:SetScript("OnEnter", function(self)
        if not self._unit or not self._index or not self._filter or not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        pcall(GameTooltip.SetUnitAura, GameTooltip, self._unit, self._index, self._filter)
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

local function ReadAura(unit, index, filter)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local ok, data = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, filter)
        if ok and type(data) == "table" and not ns.IsSecret(data) then
            local tex = ns.SafeNumber(data.icon) or ns.SafeString(data.icon)
            if tex then
                return tex, ns.SafeNumber(data.applications), ns.SafeNumber(data.duration), ns.SafeNumber(data.expirationTime), (filter == "HARMFUL")
            end
        end
        return nil
    end
    local fn = (filter == "HARMFUL") and UnitDebuff or UnitBuff
    if fn then
        local ok, _, tex, apps, _, dur, expTime = pcall(fn, unit, index)
        if ok and tex and not ns.IsSecret(tex) then
            return tex, ns.SafeNumber(apps), ns.SafeNumber(dur), ns.SafeNumber(expTime), (filter == "HARMFUL")
        end
    end
    return nil
end

function Auras.CreateContainer(parentFrame, unit, offsetY)
    local holder = CreateFrame("Frame", nil, parentFrame)
    holder:SetSize((ICON_SIZE + ICON_GAP) * PER_ROW, ICON_SIZE * 4)
    holder:SetPoint("TOPLEFT", parentFrame, "BOTTOMLEFT", 0, offsetY or -24)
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
        local tex, apps, dur, expTime = ReadAura(unit, i, "HELPFUL")
        if tex then
            buffCount = buffCount + 1
            local col = (buffCount - 1) % PER_ROW
            local row = math_floor((buffCount - 1) / PER_ROW)
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", holder, "TOPLEFT", col * (ICON_SIZE + ICON_GAP), -row * (ICON_SIZE + ICON_GAP))
            btn.icon:SetTexture(tex)
            ns.SetBorderColor(btn, 0.20, 0.22, 0.26, 1)
            if apps and apps > 1 then
                btn.count:SetText(apps)
            else
                btn.count:SetText("")
            end
            if dur and dur > 0 and expTime and expTime > 0 then
                btn.cd:SetCooldown(expTime - dur, dur)
            else
                btn.cd:Clear()
            end
            btn._unit = unit
            btn._index = i
            btn._filter = "HELPFUL"
            btn:Show()
        else
            btn:Hide()
        end
    end

    local buffRows = buffCount > 0 and (math_floor((buffCount - 1) / PER_ROW) + 1) or 0
    local debuffStartY = -(buffRows * (ICON_SIZE + ICON_GAP) + (buffRows > 0 and 4 or 0))
    local debuffCount = 0

    for i = 1, MAX_DEBUFFS do
        local btn = holder.debuffs[i]
        local tex, apps, dur, expTime = ReadAura(unit, i, "HARMFUL")
        if tex then
            debuffCount = debuffCount + 1
            local col = (debuffCount - 1) % PER_ROW
            local row = math_floor((debuffCount - 1) / PER_ROW)
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", holder, "TOPLEFT", col * (ICON_SIZE + ICON_GAP), debuffStartY - row * (ICON_SIZE + ICON_GAP))
            btn.icon:SetTexture(tex)
            ns.SetBorderColor(btn, 0.85, 0.22, 0.22, 1)
            if apps and apps > 1 then
                btn.count:SetText(apps)
            else
                btn.count:SetText("")
            end
            if dur and dur > 0 and expTime and expTime > 0 then
                btn.cd:SetCooldown(expTime - dur, dur)
            else
                btn.cd:Clear()
            end
            btn._unit = unit
            btn._index = i
            btn._filter = "HARMFUL"
            btn:Show()
        else
            btn:Hide()
        end
    end
end
