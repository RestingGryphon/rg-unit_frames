local _, ns = ...

local pcall = pcall
local pairs = pairs
local ipairs = ipairs
local type = type
local tostring = tostring
local string_format = string.format
local math_floor = math.floor

local CreateFrame = CreateFrame
local UIParent = UIParent
local InCombatLockdown = InCombatLockdown
local RegisterUnitWatch = RegisterUnitWatch
local UnregisterUnitWatch = UnregisterUnitWatch
local UnitExists = UnitExists
local UnitIsUnit = UnitIsUnit
local IsInRaid = IsInRaid
local IsInGroup = IsInGroup
local GetNumGroupMembers = GetNumGroupMembers
local UnitName = UnitName
local UnitLevel = UnitLevel
local UnitClassification = UnitClassification
local UnitHealth = UnitHealth
local UnitHealthMax = UnitHealthMax
local UnitPower = UnitPower
local UnitPowerMax = UnitPowerMax
local UnitIsDeadOrGhost = UnitIsDeadOrGhost
local UnitIsConnected = UnitIsConnected
local UnitAffectingCombat = UnitAffectingCombat
local IsResting = IsResting
local UnitIsGroupLeader = UnitIsGroupLeader
local GetRaidTargetIndex = GetRaidTargetIndex
local SetRaidTargetIconTexture = SetRaidTargetIconTexture
local UnitThreatSituation = UnitThreatSituation
local UnitDetailedThreatSituation = UnitDetailedThreatSituation
local UnitGUID = UnitGUID
local GetTime = GetTime
local UnitHealthPercent = UnitHealthPercent
local UnitPowerPercent = UnitPowerPercent
local SetPortraitTexture = SetPortraitTexture

local Frames = {}
ns.Frames = Frames

local unitFrames = {}
local pendingPositionApply = false
local pendingBlizzardUpdate = false
local hiddenBlizzard = {}
local threatHistory = {}
local threatTargetKey = nil

local FRAME_CONFIG = {
    player = { globalName = "RGUnitFramesPlayer", width = 220, height = 52, portraitSide = "LEFT",  hasCastbar = true,  hasAuras = true },
    target = { globalName = "RGUnitFramesTarget", width = 220, height = 52, portraitSide = "RIGHT", hasCastbar = true,  hasAuras = true },
    pet                = { globalName = "RGUnitFramesPet",                width = 150, height = 38, portraitSide = "LEFT",  hasCastbar = false, hasAuras = false, compact = false },
    targettarget       = { globalName = "RGUnitFramesTargetTarget",       width = 135, height = 28, portraitSide = "RIGHT", hasCastbar = false, hasAuras = false, compact = true },
    targettargettarget = { globalName = "RGUnitFramesTargetTargetTarget", width = 120, height = 24, portraitSide = "RIGHT", hasCastbar = false, hasAuras = false, compact = true },
}

local function UpdateUnitThreat(uf)
    if not uf then
        return
    end
    if not ns.db or not ns.db.showThreat then
        ns.SetBorderColor(uf, 0.12, 0.12, 0.15, 1)
        if uf.threatText then uf.threatText:SetText("") end
        if uf.threatArrow then uf.threatArrow:Hide() end
        return
    end

    local status = nil
    local pct = nil

    if uf.unit == "player" then
        if UnitThreatSituation then
            local ok, s = pcall(UnitThreatSituation, "player")
            status = ok and ns.SafeNumber(s) or nil
        end
    elseif uf.unit == "target" then
        if UnitDetailedThreatSituation then
            local ok, isTanking, s, scaledPct, rawPct, myVal = pcall(UnitDetailedThreatSituation, "player", "target")
            if ok then
                local tanking = ns.SafeBool(isTanking) == true
                status = ns.SafeNumber(s)
                pct = ns.SafeNumber(scaledPct)
                local rPct = ns.SafeNumber(rawPct)
                local myThreat = ns.SafeNumber(myVal)
                if tanking and myThreat and myThreat > 0 then
                    -- Compute uncapped lead over the next-highest unit (pet / party / raid).
                    local nextThreat = 0
                    local function checkUnit(u)
                        if not u then return end
                        local okE, ex = pcall(UnitExists, u)
                        if not (okE and ns.SafeBool(ex) == true) then return end
                        local okT, _, _, _, _, val = pcall(UnitDetailedThreatSituation, u, "target")
                        if okT then
                            local v = ns.SafeNumber(val)
                            if v and v > nextThreat then nextThreat = v end
                        end
                    end
                    checkUnit("pet")
                    if IsInRaid and IsInRaid() and GetNumGroupMembers then
                        local n = ns.SafeNumber(GetNumGroupMembers()) or 0
                        for i = 1, n do
                            local u = "raid" .. i
                            local okSelf, isMe = pcall(UnitIsUnit, u, "player")
                            if not (okSelf and ns.SafeBool(isMe) == true) then checkUnit(u) end
                        end
                    elseif IsInGroup and IsInGroup() and GetNumGroupMembers then
                        local n = ns.SafeNumber(GetNumGroupMembers()) or 0
                        for i = 1, n do
                            checkUnit("party" .. i)
                            checkUnit("partypet" .. i)
                        end
                    end
                    if nextThreat > 0 then
                        pct = (myThreat / nextThreat) * 100
                    elseif rPct and rPct > 100 then
                        pct = rPct
                    end
                elseif rPct and (not pct or rPct > pct) then
                    pct = rPct
                end
            end
        elseif UnitThreatSituation then
            local ok, s = pcall(UnitThreatSituation, "player", "target")
            status = ok and ns.SafeNumber(s) or nil
        end
    end

    local borderC = (status and ns.THREAT_COLORS[status]) or ns.THREAT_COLORS[0]
    ns.SetBorderColor(uf, borderC[1], borderC[2], borderC[3], 1)
    if uf.threatText then
        if pct and pct > 0 then
            local now = GetTime()
            local okG, guid = pcall(UnitGUID, "target")
            local key = (okG and ns.SafeString(guid)) or "target"
            if key ~= threatTargetKey then
                threatTargetKey = key
                threatHistory = {}
            end
            -- Prune samples older than 2.5s
            local kept = {}
            for i = 1, #threatHistory do
                local s = threatHistory[i]
                if now - s.t <= 2.5 then
                    kept[#kept + 1] = s
                end
            end
            kept[#kept + 1] = { t = now, pct = pct }
            threatHistory = kept

            local trend = 0
            local ref = nil
            for i = 1, #threatHistory do
                local s = threatHistory[i]
                if now - s.t >= 0.4 then
                    ref = s
                    break
                end
            end
            if ref then
                local delta = pct - ref.pct
                if delta > 0.5 then
                    trend = 1
                elseif delta < -0.5 then
                    trend = -1
                end
            end

            local highThreat = (status and status >= 2) or pct >= 85
            local tr, tg, tb = 1.0, 1.0, 1.0
            if highThreat then
                tr, tg, tb = 1.0, 0.25, 0.25
            end
            uf.threatText:SetText(string_format("%d%%", math_floor(pct + 0.5)))
            uf.threatText:SetTextColor(tr, tg, tb, 1)

            if uf.threatArrow then
                if trend == 1 then
                    uf.threatArrow:SetTexCoord(0, 1, 0, 1)
                    uf.threatArrow:SetVertexColor(1.0, 0.30, 0.30, 1)
                    uf.threatArrow:Show()
                elseif trend == -1 then
                    uf.threatArrow:SetTexCoord(0, 1, 1, 0)
                    uf.threatArrow:SetVertexColor(0.35, 0.92, 0.48, 1)
                    uf.threatArrow:Show()
                else
                    uf.threatArrow:Hide()
                end
            end
        else
            uf.threatText:SetText("")
            if uf.threatArrow then uf.threatArrow:Hide() end
        end
    end
end

local function UpdateRaidIcon(uf)
    if not uf or not uf.raidIcon then
        return
    end
    if not ns.db or not ns.db.showRaidIcons or not GetRaidTargetIndex then
        uf.raidIcon:Hide()
        return
    end
    local ok, idx = pcall(GetRaidTargetIndex, uf.unit)
    idx = ok and ns.SafeNumber(idx) or nil
    if idx and idx >= 1 and idx <= 8 and SetRaidTargetIconTexture then
        uf.raidIcon:SetTexture(ns.RAID_ICON_TEX)
        pcall(SetRaidTargetIconTexture, uf.raidIcon, idx)
        uf.raidIcon:Show()
    else
        uf.raidIcon:Hide()
    end
end

local function UpdateStatusIcons(uf)
    if not uf then
        return
    end
    local show = ns.db and ns.db.showStatusIcons
    if uf.combatIcon then
        if show and uf.unit == "player" and UnitAffectingCombat then
            local ok, c = pcall(UnitAffectingCombat, "player")
            if ok and ns.SafeBool(c) == true then
                uf.combatIcon:Show()
            else
                uf.combatIcon:Hide()
            end
        else
            uf.combatIcon:Hide()
        end
    end
    if uf.restIcon then
        if show and uf.unit == "player" and IsResting then
            local ok, r = pcall(IsResting)
            if ok and ns.SafeBool(r) == true then
                uf.restIcon:Show()
            else
                uf.restIcon:Hide()
            end
        else
            uf.restIcon:Hide()
        end
    end
    if uf.leaderIcon then
        if show and UnitIsGroupLeader then
            local ok, l = pcall(UnitIsGroupLeader, uf.unit)
            if ok and ns.SafeBool(l) == true then
                uf.leaderIcon:Show()
            else
                uf.leaderIcon:Hide()
            end
        else
            uf.leaderIcon:Hide()
        end
    end
end

local function UpdatePortraitLayout(uf)
    local cfg = FRAME_CONFIG[uf.unit]
    local showPortrait = (not cfg.compact) and ns.db and ns.db.showPortraits and uf.portrait
    local pSize = cfg.height - 2
    if showPortrait then
        uf.portrait:SetSize(pSize, pSize)
        uf.portrait:Show()
        if uf.portraitBg then uf.portraitBg:Show() end
        if cfg.portraitSide == "LEFT" then
            uf.portrait:ClearAllPoints()
            uf.portrait:SetPoint("LEFT", uf, "LEFT", 1, 0)
            uf.barsHolder:ClearAllPoints()
            uf.barsHolder:SetPoint("TOPLEFT", uf, "TOPLEFT", pSize + 1, -1)
            uf.barsHolder:SetPoint("BOTTOMRIGHT", uf, "BOTTOMRIGHT", -1, 1)
        else
            uf.portrait:ClearAllPoints()
            uf.portrait:SetPoint("RIGHT", uf, "RIGHT", -1, 0)
            uf.barsHolder:ClearAllPoints()
            uf.barsHolder:SetPoint("TOPLEFT", uf, "TOPLEFT", 1, -1)
            uf.barsHolder:SetPoint("BOTTOMRIGHT", uf, "BOTTOMRIGHT", -(pSize + 1), 1)
        end
    else
        if uf.portrait then uf.portrait:Hide() end
        if uf.portraitBg then uf.portraitBg:Hide() end
        uf.barsHolder:ClearAllPoints()
        uf.barsHolder:SetPoint("TOPLEFT", uf, "TOPLEFT", 1, -1)
        uf.barsHolder:SetPoint("BOTTOMRIGHT", uf, "BOTTOMRIGHT", -1, 1)
    end
end

function Frames.UpdateUnit(uf)
    if not uf then
        return
    end
    local unit = uf.unit
    local cfg = FRAME_CONFIG[unit] or {}
    local okE, exists = pcall(UnitExists, unit)
    if not okE or ns.SafeBool(exists) ~= true then
        return
    end

    UpdatePortraitLayout(uf)

    if uf.portrait and uf.portrait:IsShown() and SetPortraitTexture then
        pcall(SetPortraitTexture, uf.portrait, unit)
    end

    -- Name & Level
    local name = ""
    if UnitName then
        local okN, raw = pcall(UnitName, unit)
        name = (okN and ns.SafeString(raw)) or ""
    end
    local lvlText = ""
    if UnitLevel then
        local okL, lvl = pcall(UnitLevel, unit)
        lvl = okL and ns.SafeNumber(lvl) or nil
        if lvl and lvl > 0 then
            lvlText = tostring(lvl)
        elseif lvl == -1 then
            lvlText = "??"
        end
    end
    local tag = ""
    if unit == "target" and UnitClassification then
        local okCl, cls = pcall(UnitClassification, unit)
        cls = okCl and ns.SafeString(cls) or nil
        if cls == "worldboss" then tag = " [B]"
        elseif cls == "rareelite" then tag = " [R+]"
        elseif cls == "elite" then tag = "+"
        elseif cls == "rare" then tag = " [R]"
        end
    end
    uf.nameText:SetText(name)
    if cfg.compact then uf.levelText:SetText("") else uf.levelText:SetText(lvlText .. tag) end

    -- Health (pass raw values straight to StatusBar for 12.x secret-number compatibility)
    local okH, hp = pcall(UnitHealth, unit)
    local okHM, maxHp = pcall(UnitHealthMax, unit)
    if okH and okHM and hp ~= nil and maxHp ~= nil then
        pcall(uf.healthBar.SetMinMaxValues, uf.healthBar, 0, maxHp)
        pcall(uf.healthBar.SetValue, uf.healthBar, hp)
    end
    local hr, hg, hb = ns.GetHealthColor(unit)
    uf.healthBar:SetStatusBarColor(hr * 0.78, hg * 0.78, hb * 0.78, 1)

    local isDead = false
    if UnitIsDeadOrGhost then
        local okD, d = pcall(UnitIsDeadOrGhost, unit)
        isDead = okD and ns.SafeBool(d) == true
    end
    local isOnline = true
    if UnitIsConnected then
        local okC, c = pcall(UnitIsConnected, unit)
        if okC and ns.SafeBool(c) == false then
            isOnline = false
        end
    end

    if not isOnline then
        uf.hpText:SetText("Offline")
    elseif isDead then
        uf.hpText:SetText("Dead")
    else
        local sHp = ns.SafeNumber(hp)
        local sMax = ns.SafeNumber(maxHp)
        if sHp and sMax and sMax > 0 then
            local pct = math_floor((sHp / sMax) * 100 + 0.5)
            uf.hpText:SetText(string_format("%s/%s (%d%%)", ns.FormatShortNumber(sHp), ns.FormatShortNumber(sMax), pct))
        elseif hp ~= nil and maxHp ~= nil then
            local pctVal = nil
            if UnitHealthPercent then
                local okPct, p = pcall(UnitHealthPercent, unit)
                if okPct then pctVal = ns.SafeNumber(p) end
            end
            local okF
            if pctVal then
                okF = pcall(uf.hpText.SetFormattedText, uf.hpText, "%s/%s (%d%%)", hp, maxHp, math_floor(pctVal + 0.5))
            else
                okF = pcall(uf.hpText.SetFormattedText, uf.hpText, "%s/%s", hp, maxHp)
            end
            if not okF then
                local okS = pcall(uf.hpText.SetText, uf.hpText, hp)
                if not okS then uf.hpText:SetText("") end
            end
        else
            uf.hpText:SetText("")
        end
    end

    -- Power
    local okP, pw = pcall(UnitPower, unit)
    local okPM, maxPw = pcall(UnitPowerMax, unit)
    if okP and okPM and pw ~= nil and maxPw ~= nil then
        pcall(uf.powerBar.SetMinMaxValues, uf.powerBar, 0, maxPw)
        pcall(uf.powerBar.SetValue, uf.powerBar, pw)
    end
    local pr, pg, pb = ns.GetPowerColor(unit)
    uf.powerBar:SetStatusBarColor(pr * 0.82, pg * 0.82, pb * 0.82, 1)

    local sPw = ns.SafeNumber(pw)
    local sMaxPw = ns.SafeNumber(maxPw)
    if uf.powerText then
        if sPw and sMaxPw and sMaxPw > 0 then
            local pct = math_floor((sPw / sMaxPw) * 100 + 0.5)
            uf.powerText:SetText(string_format("%s/%s (%d%%)", ns.FormatShortNumber(sPw), ns.FormatShortNumber(sMaxPw), pct))
        elseif sMaxPw == 0 then
            uf.powerText:SetText("")
        elseif pw ~= nil and maxPw ~= nil then
            local pctVal = nil
            if UnitPowerPercent then
                local okPct, p = pcall(UnitPowerPercent, unit)
                if okPct then pctVal = ns.SafeNumber(p) end
            end
            local okF
            if pctVal then
                okF = pcall(uf.powerText.SetFormattedText, uf.powerText, "%s/%s (%d%%)", pw, maxPw, math_floor(pctVal + 0.5))
            else
                okF = pcall(uf.powerText.SetFormattedText, uf.powerText, "%s/%s", pw, maxPw)
            end
            if not okF then
                local okS = pcall(uf.powerText.SetText, uf.powerText, pw)
                if not okS then uf.powerText:SetText("") end
            end
        else
            uf.powerText:SetText("")
        end
    end

    UpdateUnitThreat(uf)
    UpdateRaidIcon(uf)
    UpdateStatusIcons(uf)

    if uf.auraHolder and ns.Auras then
        local showAuras = false
        if unit == "target" then
            showAuras = ns.db and ns.db.showTargetAuras
        elseif unit == "player" then
            showAuras = ns.db and ns.db.showPlayerAuras
        end
        ns.Auras.Update(uf.auraHolder, showAuras)
    end

    if uf.castbar and ns.Castbar then
        ns.Castbar.Refresh(uf.castbar)
    end
end

local function SaveFramePosition(uf)
    local point, _, relPoint, x, y = uf:GetPoint(1)
    if point and relPoint and x and y then
        ns.db.positions[uf.unit] = {
            point = point,
            relPoint = relPoint,
            x = math_floor(x + 0.5),
            y = math_floor(y + 0.5),
        }
    end
end

local function CreateUnitFrame(unit)
    local cfg = FRAME_CONFIG[unit]
    local uf = CreateFrame("Button", cfg.globalName, UIParent, "SecureUnitButtonTemplate")
    uf:SetSize(cfg.width, cfg.height)
    uf:SetAttribute("unit", unit)
    uf:SetAttribute("*type1", "target")
    uf:SetAttribute("*type2", "togglemenu")
    uf:RegisterForClicks("AnyUp")
    uf:SetMovable(true)
    uf:SetClampedToScreen(true)
    uf:RegisterForDrag("LeftButton")
    uf.unit = unit

    ns.CreateFlatBackdrop(uf, 0.07, 0.08, 0.10, 0.92)

    -- Portrait
    local pSize = cfg.height - 6
    local pBg = uf:CreateTexture(nil, "BACKGROUND", nil, 1)
    pBg:SetSize(pSize, pSize)
    pBg:SetTexture(ns.FLAT_TEX)
    pBg:SetVertexColor(0.03, 0.03, 0.04, 1)
    uf.portraitBg = pBg

    local portrait = uf:CreateTexture(nil, "ARTWORK")
    portrait:SetSize(pSize, pSize)
    portrait:SetTexCoord(0.12, 0.88, 0.12, 0.88)
    uf.portrait = portrait
    pBg:SetAllPoints(portrait)

    -- Bars holder
    local barsHolder = CreateFrame("Frame", nil, uf)
    uf.barsHolder = barsHolder

    local powerH = cfg.compact and 4 or ((unit == "pet") and 7 or 10)
    local healthBar = CreateFrame("StatusBar", nil, barsHolder)
    healthBar:SetPoint("TOPLEFT", barsHolder, "TOPLEFT", 0, 0)
    healthBar:SetPoint("BOTTOMRIGHT", barsHolder, "BOTTOMRIGHT", 0, powerH)
    healthBar:SetStatusBarTexture(ns.FLAT_TEX)
    healthBar:SetStatusBarColor(0.24, 0.78, 0.38, 1)
    local hBg = healthBar:CreateTexture(nil, "BACKGROUND")
    hBg:SetAllPoints(healthBar)
    hBg:SetTexture(ns.FLAT_TEX)
    hBg:SetVertexColor(0.12, 0.13, 0.16, 0.9)
    uf.healthBar = healthBar

    local powerBar = CreateFrame("StatusBar", nil, barsHolder)
    powerBar:SetPoint("TOPLEFT", healthBar, "BOTTOMLEFT", 0, 0)
    powerBar:SetPoint("BOTTOMRIGHT", barsHolder, "BOTTOMRIGHT", 0, 0)
    powerBar:SetStatusBarTexture(ns.FLAT_TEX)
    powerBar:SetStatusBarColor(0.20, 0.56, 0.96, 1)
    local pwBg = powerBar:CreateTexture(nil, "BACKGROUND")
    pwBg:SetAllPoints(powerBar)
    pwBg:SetTexture(ns.FLAT_TEX)
    pwBg:SetVertexColor(0.10, 0.11, 0.14, 0.9)
    uf.powerBar = powerBar

    -- Text overlays
    local fontSize = cfg.compact and 9 or ((unit == "pet") and 10 or 11)
    local nameText = healthBar:CreateFontString(nil, "OVERLAY")
    ns.ApplyCleanFont(nameText, fontSize)
    nameText:SetPoint("TOPLEFT", healthBar, "TOPLEFT", 4, -3)
    nameText:SetPoint("RIGHT", healthBar, "RIGHT", (unit == "pet") and -26 or -32, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    uf.nameText = nameText

    local hpText = healthBar:CreateFontString(nil, "OVERLAY")
    ns.ApplyCleanFont(hpText, (unit == "pet") and 9 or 10)
    hpText:SetPoint("BOTTOMRIGHT", healthBar, "BOTTOMRIGHT", -4, 2)
    hpText:SetJustifyH("RIGHT")
    uf.hpText = hpText

    local levelText = healthBar:CreateFontString(nil, "OVERLAY")
    ns.ApplyCleanFont(levelText, 9)
    levelText:SetPoint("TOPRIGHT", healthBar, "TOPRIGHT", -4, -3)
    levelText:SetJustifyH("RIGHT")
    levelText:SetTextColor(1, 0.92, 0.55, 1)
    uf.levelText = levelText

    if (not cfg.compact) and unit ~= "pet" then
        local powerText = powerBar:CreateFontString(nil, "OVERLAY")
        ns.ApplyCleanFont(powerText, 8)
        powerText:SetPoint("RIGHT", powerBar, "RIGHT", -4, 0)
        powerText:SetJustifyH("RIGHT")
        uf.powerText = powerText
    end

    -- Threat percentage text above target frame
    if unit == "target" then
        local threatText = uf:CreateFontString(nil, "OVERLAY")
        ns.ApplyCleanFont(threatText, 10)
        threatText:SetPoint("BOTTOMRIGHT", uf, "TOPRIGHT", -13, 2)
        threatText:SetJustifyH("RIGHT")
        uf.threatText = threatText

        local threatArrow = uf:CreateTexture(nil, "OVERLAY")
        threatArrow:SetSize(8, 8)
        threatArrow:SetPoint("LEFT", threatText, "RIGHT", 2, 0)
        threatArrow:SetTexture(ns.TRIANGLE_TEX)
        threatArrow:Hide()
        uf.threatArrow = threatArrow
    end

    -- Status icons
    local raidIcon = uf:CreateTexture(nil, "OVERLAY")
    raidIcon:SetSize(18, 18)
    raidIcon:SetPoint("TOP", uf, "TOP", 0, 9)
    raidIcon:Hide()
    uf.raidIcon = raidIcon

    if unit == "player" then
        local combatIcon = uf:CreateTexture(nil, "OVERLAY")
        combatIcon:SetSize(16, 16)
        combatIcon:SetPoint("BOTTOMLEFT", uf, "TOPLEFT", 2, 1)
        combatIcon:SetTexture("Interface\\CharacterFrame\\UI-StateIcon")
        combatIcon:SetTexCoord(0.5, 1, 0, 0.49)
        combatIcon:Hide()
        uf.combatIcon = combatIcon

        local restIcon = uf:CreateTexture(nil, "OVERLAY")
        restIcon:SetSize(16, 16)
        restIcon:SetPoint("BOTTOMLEFT", uf, "TOPLEFT", 20, 1)
        restIcon:SetTexture("Interface\\CharacterFrame\\UI-StateIcon")
        restIcon:SetTexCoord(0, 0.5, 0, 0.421875)
        restIcon:Hide()
        uf.restIcon = restIcon
    end

    local leaderIcon = uf:CreateTexture(nil, "OVERLAY")
    leaderIcon:SetSize(14, 14)
    leaderIcon:SetPoint("TOPLEFT", uf, "TOPLEFT", -4, 7)
    leaderIcon:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
    leaderIcon:Hide()
    uf.leaderIcon = leaderIcon

    -- Dragging (Shift+Drag anytime, or plain drag when unlocked)
    uf:SetScript("OnDragStart", function(self)
        if InCombatLockdown and InCombatLockdown() then
            return
        end
        if (ns.db and not ns.db.locked) or (IsShiftKeyDown and IsShiftKeyDown()) then
            self:StartMoving()
        end
    end)
    uf:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SaveFramePosition(self)
    end)

    -- Attached Castbar
    if cfg.hasCastbar and ns.Castbar then
        uf.castbar = ns.Castbar.Create(uf, unit, cfg.width)
    end

    -- Attached Auras
    if cfg.hasAuras and ns.Auras then
        uf.auraHolder = ns.Auras.CreateContainer(uf, unit, -24)
    end

    -- Events
    uf:RegisterEvent("PLAYER_ENTERING_WORLD")
    uf:RegisterEvent("PLAYER_TARGET_CHANGED")
    uf:RegisterEvent("UNIT_HEALTH")
    uf:RegisterEvent("UNIT_MAXHEALTH")
    uf:RegisterEvent("UNIT_POWER_UPDATE")
    uf:RegisterEvent("UNIT_MAXPOWER")
    uf:RegisterEvent("UNIT_DISPLAYPOWER")
    uf:RegisterEvent("UNIT_NAME_UPDATE")
    uf:RegisterEvent("UNIT_LEVEL")
    uf:RegisterEvent("UNIT_PORTRAIT_UPDATE")
    uf:RegisterEvent("UNIT_AURA")
    uf:RegisterEvent("UNIT_THREAT_SITUATION_UPDATE")
    uf:RegisterEvent("UNIT_THREAT_LIST_UPDATE")
    uf:RegisterEvent("RAID_TARGET_UPDATE")
    uf:RegisterEvent("GROUP_ROSTER_UPDATE")
    uf:RegisterEvent("UNIT_PET")
    if unit == "player" then
        uf:RegisterEvent("PLAYER_REGEN_DISABLED")
        uf:RegisterEvent("PLAYER_REGEN_ENABLED")
        uf:RegisterEvent("PLAYER_UPDATE_RESTING")
    end
    if cfg.hasCastbar then
        uf:RegisterEvent("UNIT_SPELLCAST_START")
        uf:RegisterEvent("UNIT_SPELLCAST_STOP")
        uf:RegisterEvent("UNIT_SPELLCAST_FAILED")
        uf:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
        uf:RegisterEvent("UNIT_SPELLCAST_DELAYED")
        uf:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
        uf:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
        uf:RegisterEvent("UNIT_SPELLCAST_CHANNEL_UPDATE")
    end

    uf:SetScript("OnEvent", function(self, event, arg1)
        if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" or event == "UNIT_POWER_UPDATE"
            or event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER" or event == "UNIT_NAME_UPDATE"
            or event == "UNIT_LEVEL" or event == "UNIT_PORTRAIT_UPDATE" or event == "UNIT_AURA"
            or event == "UNIT_THREAT_SITUATION_UPDATE" then
            if ns.SafeString(arg1) ~= self.unit then
                return
            end
        elseif event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_STOP"
            or event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED"
            or event == "UNIT_SPELLCAST_DELAYED" or event == "UNIT_SPELLCAST_CHANNEL_START"
            or event == "UNIT_SPELLCAST_CHANNEL_STOP" or event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
            if ns.SafeString(arg1) == self.unit and self.castbar and ns.Castbar then
                ns.Castbar.Refresh(self.castbar)
            end
            return
        end
        if event == "PLAYER_TARGET_CHANGED" and self.unit == "target" then
            threatHistory = {}
            threatTargetKey = nil
        end
        Frames.UpdateUnit(self)
    end)

    return uf
end

local function SetBlizzardFrameHidden(frameName, hide)
    local f = _G[frameName]
    if not f then
        return
    end
    if hide then
        if not hiddenBlizzard[frameName] then
            hiddenBlizzard[frameName] = true
        end
        if f.UnregisterAllEvents then
            pcall(f.UnregisterAllEvents, f)
        end
        if f.SetAlpha then
            pcall(f.SetAlpha, f, 0)
        end
        if f.Hide then
            pcall(f.Hide, f)
        end
    end
end

function Frames.ApplyBlizzardVisibility()
    if InCombatLockdown and InCombatLockdown() then
        pendingBlizzardUpdate = true
        return
    end
    if ns.db and ns.db.enabled and ns.db.hideBlizzard then
        SetBlizzardFrameHidden("PlayerFrame", true)
        SetBlizzardFrameHidden("TargetFrame", true)
        SetBlizzardFrameHidden("PetFrame", true)
    end
end

function Frames.ApplyAllPositions()
    if InCombatLockdown and InCombatLockdown() then
        pendingPositionApply = true
        return
    end
    for unit, uf in pairs(unitFrames) do
        local p = ns.db and ns.db.positions and ns.db.positions[unit]
        if p and p.point and p.relPoint and p.x and p.y then
            uf:ClearAllPoints()
            uf:SetPoint(p.point, UIParent, p.relPoint, p.x, p.y)
        end
    end
end

function Frames.UpdateLockState()
    local locked = ns.db and ns.db.locked
    for _, uf in pairs(unitFrames) do
        if locked then
            ns.SetBorderColor(uf, 0.12, 0.12, 0.15, 1)
        else
            ns.SetBorderColor(uf, 0.32, 0.85, 0.55, 1)
        end
    end
end

function Frames.RefreshAll()
    for _, uf in pairs(unitFrames) do
        if ns.db and ns.db.enabled then
            Frames.UpdateUnit(uf)
        end
    end
end

function Frames.FlushPending()
    if pendingPositionApply then
        pendingPositionApply = false
        Frames.ApplyAllPositions()
    end
    if pendingBlizzardUpdate then
        pendingBlizzardUpdate = false
        Frames.ApplyBlizzardVisibility()
    end
end

local totPollFrame = nil
local totPollAcc = 0
local function StartToTPoll()
    if totPollFrame then return end
    totPollFrame = CreateFrame("Frame")
    totPollFrame:SetScript("OnUpdate", function(_, elapsed)
        totPollAcc = totPollAcc + elapsed
        if totPollAcc < 0.15 then return end
        totPollAcc = 0
        local tot = unitFrames["targettarget"]
        if tot and tot.IsShown and tot:IsShown() then Frames.UpdateUnit(tot) end
        local tott = unitFrames["targettargettarget"]
        if tott and tott.IsShown and tott:IsShown() then Frames.UpdateUnit(tott) end
    end)
end

function Frames.ApplySecondaryWatches()
    if InCombatLockdown and InCombatLockdown() then return end
    local map = {
        targettarget = (not ns.db) or (ns.db.showToT ~= false),
        targettargettarget = (not ns.db) or (ns.db.showToTT ~= false),
    }
    for unit, want in pairs(map) do
        local uf = unitFrames[unit]
        if uf then
            if want and RegisterUnitWatch then
                RegisterUnitWatch(uf)
            elseif UnregisterUnitWatch then
                UnregisterUnitWatch(uf)
                uf:Hide()
            end
        end
    end
end

function Frames.Init()
    local order = { "player", "target", "pet", "targettarget", "targettargettarget" }
    for i = 1, #order do
        local unit = order[i]
        if not unitFrames[unit] then
            local uf = CreateUnitFrame(unit)
            unitFrames[unit] = uf
            if unit == "player" then
                uf:Show()
            elseif RegisterUnitWatch then
                local enabled = true
                if unit == "targettarget" then enabled = (not ns.db) or (ns.db.showToT ~= false) end
                if unit == "targettargettarget" then enabled = (not ns.db) or (ns.db.showToTT ~= false) end
                if enabled then RegisterUnitWatch(uf) else uf:Hide() end
            end
        end
    end
    Frames.ApplyAllPositions()
    Frames.RefreshAll()
    StartToTPoll()
end
