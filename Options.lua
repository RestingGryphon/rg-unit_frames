local _, ns = ...

local pcall = pcall

local Settings = Settings

local Options = {}
ns.Options = Options

local settingsCategory = nil

local function GetRGParentCategory()
    local parentName = "RG's Simple Suite"
    if _G.RGSimpleSuiteOptionsCategory then
        return _G.RGSimpleSuiteOptionsCategory
    end
    if Settings and Settings.GetCategory then
        local ok, existing = pcall(Settings.GetCategory, parentName)
        if ok and existing then
            _G.RGSimpleSuiteOptionsCategory = existing
            return existing
        end
    end
    if Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterAddOnCategory then
        local ok, parent = pcall(Settings.RegisterVerticalLayoutCategory, parentName)
        if ok and parent then
            Settings.RegisterAddOnCategory(parent)
            _G.RGSimpleSuiteOptionsCategory = parent
            return parent
        end
    end
    return nil
end

local function AddCheckbox(cat, var, name, tip, def, getter, setter)
    if not Settings or not Settings.RegisterProxySetting then
        return
    end
    local fn = Settings.CreateCheckbox or Settings.CreateCheckBox
    if not fn then
        return
    end
    local s = Settings.RegisterProxySetting(cat, var, Settings.VarType.Boolean, name, def, getter, setter)
    if s then
        fn(cat, s, tip)
    end
end

function Options.Init()
    if settingsCategory or not Settings or not Settings.RegisterVerticalLayoutSubcategory then
        return
    end
    local parent = GetRGParentCategory()
    if not parent then
        return
    end
    local ok, cat = pcall(Settings.RegisterVerticalLayoutSubcategory, parent, "Simple Unit Frames")
    if not ok or not cat then
        return
    end
    settingsCategory = cat

    AddCheckbox(cat, "RGUF_LOCKED", "Lock Frame Positions",
        "Uncheck to highlight borders in green and drag Player, Target, and Pet frames (or Shift+Drag anytime).",
        true,
        function() return ns.db.locked end,
        function(v) ns.SetLocked(v) end)

    AddCheckbox(cat, "RGUF_HIDE_BLIZZ", "Hide Default Blizzard Frames",
        "Hide Blizzard's built-in Player, Target, and Pet frames (reload UI to restore if unchecked).",
        true,
        function() return ns.db.hideBlizzard end,
        function(v)
            ns.db.hideBlizzard = v and true or false
            if ns.Frames and ns.Frames.ApplyBlizzardVisibility then
                ns.Frames.ApplyBlizzardVisibility()
            end
        end)

    AddCheckbox(cat, "RGUF_PORTRAITS", "Show Portraits",
        "Display 2D unit portraits next to Player, Target, and Pet frames.",
        true,
        function() return ns.db.showPortraits end,
        function(v)
            ns.db.showPortraits = v and true or false
            if ns.Frames then ns.Frames.RefreshAll() end
        end)

    AddCheckbox(cat, "RGUF_CASTBARS", "Show Cast Bars",
        "Display flat cast bars beneath Player and Target frames.",
        true,
        function() return ns.db.showCastbars end,
        function(v)
            ns.db.showCastbars = v and true or false
            if ns.Frames then ns.Frames.RefreshAll() end
        end)

    AddCheckbox(cat, "RGUF_TARGET_AURAS", "Show Target Auras",
        "Display buffs and debuffs beneath the Target frame.",
        true,
        function() return ns.db.showTargetAuras end,
        function(v)
            ns.db.showTargetAuras = v and true or false
            if ns.Frames then ns.Frames.RefreshAll() end
        end)

    AddCheckbox(cat, "RGUF_PLAYER_AURAS", "Show Player Auras",
        "Display buffs and debuffs beneath the Player frame.",
        false,
        function() return ns.db.showPlayerAuras end,
        function(v)
            ns.db.showPlayerAuras = v and true or false
            if ns.Frames then ns.Frames.RefreshAll() end
        end)

    AddCheckbox(cat, "RGUF_THREAT", "Show Threat Border & %",
        "Color the frame border by threat level and show threat percentage above the Target frame.",
        true,
        function() return ns.db.showThreat end,
        function(v)
            ns.db.showThreat = v and true or false
            if ns.Frames then ns.Frames.RefreshAll() end
        end)

    AddCheckbox(cat, "RGUF_STATUS_ICONS", "Show Status Icons",
        "Show combat, resting, and group leader icons.",
        true,
        function() return ns.db.showStatusIcons end,
        function(v)
            ns.db.showStatusIcons = v and true or false
            if ns.Frames then ns.Frames.RefreshAll() end
        end)

    AddCheckbox(cat, "RGUF_SHOW_TOT", "Show Target-of-Target",
        "Display a compact frame showing who your target is targeting.",
        true,
        function() return ns.db.showToT ~= false end,
        function(v)
            ns.db.showToT = v and true or false
            if ns.Frames and ns.Frames.ApplySecondaryWatches then ns.Frames.ApplySecondaryWatches() end
        end)

    AddCheckbox(cat, "RGUF_SHOW_TOTT", "Show Target-of-Target's-Target",
        "Display a compact frame showing who your target's target is targeting.",
        true,
        function() return ns.db.showToTT ~= false end,
        function(v)
            ns.db.showToTT = v and true or false
            if ns.Frames and ns.Frames.ApplySecondaryWatches then ns.Frames.ApplySecondaryWatches() end
        end)

    AddCheckbox(cat, "RGUF_RAID_ICONS", "Show Raid Target Markers",
        "Display raid marker icons (skull, cross, star, etc.) above frames.",
        true,
        function() return ns.db.showRaidIcons end,
        function(v)
            ns.db.showRaidIcons = v and true or false
            if ns.Frames then ns.Frames.RefreshAll() end
        end)
end

function Options.Open()
    if settingsCategory and Settings and Settings.OpenToCategory then
        pcall(Settings.OpenToCategory, settingsCategory:GetID())
    end
end
