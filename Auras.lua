local _, ns = ...

local pcall = pcall
local type = type

local CreateFrame = CreateFrame
local C_AddOns = C_AddOns
local C_UnitAuras = C_UnitAuras

local Auras = {}
ns.Auras = Auras

local ICON_SIZE = 24
local MAX_DEBUFFS = 12
local MAX_BUFFS = 8

local function EnsureAuraContainerLoaded()
    if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.LoadAddOn then
        local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, "Blizzard_AuraContainer")
        if not (ok and loaded) then
            pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer")
        end
    end
end

local auraDurationFormatter = nil
local function GetAuraDurationFormatter()
    if auraDurationFormatter ~= nil then return auraDurationFormatter end
    if C_StringUtil and C_StringUtil.CreateNumericRuleFormatter and Enum and Enum.NumericRuleFormatRounding then
        local ok, fmt = pcall(C_StringUtil.CreateNumericRuleFormatter)
        if ok and fmt and fmt.SetBreakpoints then
            local okB = pcall(fmt.SetBreakpoints, fmt, {
                { threshold = 0, format = "%d", step = 1, rounding = Enum.NumericRuleFormatRounding.Up },
                { threshold = 60, format = ">60", step = 60, rounding = Enum.NumericRuleFormatRounding.Down },
            })
            if okB then
                auraDurationFormatter = fmt
                return fmt
            end
        end
    end
    auraDurationFormatter = false
    return false
end

local function InitAuraButton(button, br, bg, bb)
    button:SetSize(ICON_SIZE, ICON_SIZE)
    ns.CreateFlatBackdrop(button, 0.05, 0.05, 0.07, 0.95)
    ns.SetBorderColor(button, br, bg, bb, 1)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    pcall(button.SetIcon, button, icon)

    local cd = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    cd:SetAllPoints(icon)
    cd:SetReverse(true)
    local durFmt = GetAuraDurationFormatter()
    if durFmt and button.SetDurationText then
        cd:SetHideCountdownNumbers(true)
        pcall(button.SetDurationCooldown, button, cd)
        local dt = cd:CreateFontString(nil, "OVERLAY")
        ns.ApplyCleanFont(dt, 9)
        dt:SetPoint("CENTER", button, "CENTER", 0, 0)
        dt:SetTextColor(1, 1, 1, 1)
        pcall(button.SetDurationText, button, dt, { textFormatter = durFmt })
    else
        cd:SetHideCountdownNumbers(false)
        if cd.GetRegions then
            local r = cd:GetRegions()
            if r and r.SetFont then pcall(r.SetFont, r, ns.FONT_PATH, 9, "OUTLINE") end
        end
        pcall(button.SetDurationCooldown, button, cd)
    end

    local count = button:CreateFontString(nil, "OVERLAY")
    ns.ApplyCleanFont(count, 9)
    count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 1)
    count:SetTextColor(1, 1, 1, 1)
    if button.SetApplicationCount then
        pcall(button.SetApplicationCount, button, count, {})
    end
end

function Auras.CreateContainer(parentFrame, unit, offsetY)
    EnsureAuraContainerLoaded()
    local okC, container = pcall(CreateFrame, "AuraContainer", nil, parentFrame, "CustomAuraContainerTemplate")
    if not okC or not container then
        return nil
    end
    container:SetPoint("TOPLEFT", parentFrame, "BOTTOMLEFT", 0, offsetY or -24)
    container:SetSize(1, 1)
    container:SetFrameLevel((parentFrame:GetFrameLevel() or 1) + 5)
    container._rgUnit = unit
    container._rgIsNative = true

    -- Engine-side debuff group (zero Lua reads of secret aura data!)
    if container.AddAuraGroup then
        pcall(container.AddAuraGroup, container, "debuffs", "HARMFUL", {
            maxFrameCount = MAX_DEBUFFS,
            initializeFrame = function(button)
                InitAuraButton(button, 0.85, 0.22, 0.22)
            end,
        })
        pcall(container.AddAuraGroup, container, "buffs", "HELPFUL", {
            maxFrameCount = MAX_BUFFS,
            initializeFrame = function(button)
                InitAuraButton(button, 0.22, 0.24, 0.28)
            end,
        })
    end

    if container.SetUnit then
        pcall(container.SetUnit, container, unit)
    end
    container:Hide()
    return container
end

function Auras.Update(holder, show)
    if not holder then
        return
    end
    if not show then
        if holder.IsShown and holder:IsShown() then
            holder:Hide()
        end
        return
    end
    if holder.SetUnit and holder._rgUnit then
        pcall(holder.SetUnit, holder, holder._rgUnit)
    end
    holder:Show()
end

