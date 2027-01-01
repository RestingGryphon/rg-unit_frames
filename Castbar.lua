local _, ns = ...

local pcall = pcall
local string_format = string.format

local CreateFrame = CreateFrame
local GetTime = GetTime
local UnitCastingInfo = UnitCastingInfo
local UnitChannelInfo = UnitChannelInfo

local Castbar = {}
ns.Castbar = Castbar

local function GetActiveCast(unit)
    if UnitCastingInfo then
        local ok, name, _, tex, startMS, endMS, _, _, notInt = pcall(UnitCastingInfo, unit)
        if ok and name and not ns.IsSecret(name) then
            local s = ns.SafeNumber(startMS)
            local e = ns.SafeNumber(endMS)
            if s and e and e > s then
                return false, ns.SafeString(name) or "", ns.SafeNumber(tex) or ns.SafeString(tex), s / 1000, e / 1000, ns.SafeBool(notInt) == true
            end
        end
    end
    if UnitChannelInfo then
        local ok, name, _, tex, startMS, endMS, _, notInt = pcall(UnitChannelInfo, unit)
        if ok and name and not ns.IsSecret(name) then
            local s = ns.SafeNumber(startMS)
            local e = ns.SafeNumber(endMS)
            if s and e and e > s then
                return true, ns.SafeString(name) or "", ns.SafeNumber(tex) or ns.SafeString(tex), s / 1000, e / 1000, ns.SafeBool(notInt) == true
            end
        end
    end
    return nil
end

function Castbar.Create(parentFrame, unit, width)
    local cb = CreateFrame("Frame", nil, parentFrame)
    cb:SetSize(width, 16)
    cb:SetPoint("TOPLEFT", parentFrame, "BOTTOMLEFT", 0, -4)
    ns.CreateFlatBackdrop(cb, 0.06, 0.07, 0.09, 0.94)
    cb.unit = unit

    local icon = cb:CreateTexture(nil, "ARTWORK")
    icon:SetSize(14, 14)
    icon:SetPoint("LEFT", cb, "LEFT", 1, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    cb.icon = icon

    local bar = CreateFrame("StatusBar", nil, cb)
    bar:SetPoint("TOPLEFT", icon, "TOPRIGHT", 1, 0)
    bar:SetPoint("BOTTOMRIGHT", cb, "BOTTOMRIGHT", -1, 1)
    bar:SetStatusBarTexture(ns.FLAT_TEX)
    bar:SetStatusBarColor(0.28, 0.68, 0.96, 1)
    cb.bar = bar

    local text = bar:CreateFontString(nil, "OVERLAY")
    text:SetFont(ns.FONT_PATH, 10, "OUTLINE")
    text:SetPoint("LEFT", bar, "LEFT", 4, 0)
    text:SetPoint("RIGHT", bar, "RIGHT", -34, 0)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    cb.text = text

    local timer = bar:CreateFontString(nil, "OVERLAY")
    timer:SetFont(ns.FONT_PATH, 10, "OUTLINE")
    timer:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
    timer:SetJustifyH("RIGHT")
    cb.timer = timer

    cb:SetScript("OnUpdate", function(self)
        if not self._casting then
            self:Hide()
            return
        end
        local now = GetTime()
        if self._channel then
            local rem = self._endTime - now
            if rem <= 0 then
                self._casting = false
                self:Hide()
                return
            end
            self.bar:SetValue(rem)
            self.timer:SetText(string_format("%.1f", rem))
        else
            local elapsed = now - self._startTime
            local rem = self._endTime - now
            if rem <= 0 then
                self._casting = false
                self:Hide()
                return
            end
            self.bar:SetValue(elapsed)
            self.timer:SetText(string_format("%.1f", rem))
        end
    end)

    cb:Hide()
    return cb
end

function Castbar.Refresh(cb)
    if not cb then
        return
    end
    if not ns.db or not ns.db.enabled or not ns.db.showCastbars then
        cb._casting = false
        cb:Hide()
        return
    end
    local isChannel, name, tex, startT, endT, notInt = GetActiveCast(cb.unit)
    if isChannel == nil then
        cb._casting = false
        cb:Hide()
        return
    end
    local dur = endT - startT
    if dur <= 0 then
        cb._casting = false
        cb:Hide()
        return
    end
    cb._casting = true
    cb._channel = isChannel
    cb._startTime = startT
    cb._endTime = endT
    cb.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
    cb.text:SetText(name)
    cb.bar:SetMinMaxValues(0, dur)
    if notInt then
        cb.bar:SetStatusBarColor(0.58, 0.58, 0.62, 1)
    elseif isChannel then
        cb.bar:SetStatusBarColor(0.32, 0.82, 0.58, 1)
    else
        cb.bar:SetStatusBarColor(0.28, 0.68, 0.96, 1)
    end
    cb:Show()
end
