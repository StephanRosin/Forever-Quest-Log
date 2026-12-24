local ADDON, ns = ...

-- Every user setting, its default and its range. The active profile
-- (Profiles.lua) stores only what differs from the default; Get falls back to
-- DEFAULTS. Set writes the profile and tells the listeners (the tracker, the
-- minimap button, the options window).
local Settings = {}
ns.Settings = Settings

-- The five text styles; each has <prefix>Font, Size, Flag and Color.
Settings.TEXT_STYLES = { "header", "zone", "title", "objective", "done" }

-- The shipped look is the author's own setup (05.10.2026): no border, the
-- texture background faded out, sorted by level, one list. The gold frame of
-- the other Forever addons is the "Forever" preset below.
Settings.DEFAULTS = {
    -- The theme in use (Themes.lua). Changed only through Themes.Switch: it
    -- swaps every other setting for the theme's own set.
    theme = "CLASSIC",

    -- Off: Blizzard's own tracker stays, ours is not built (after /reload).
    useBlizzard = false,

    -- Position: `point` of the frame at `point` of the screen, plus x / y.
    -- Dragging picks the point from the side of the screen the frame is on
    -- and from the grow direction (TOP growing down, BOTTOM growing up).
    point = "TOPRIGHT",
    x = -3,
    y = -287,
    width = 288,
    height = 564,           -- the most it grows to
    grow = "DOWN",          -- DOWN (top edge fixed) or UP (bottom edge fixed)
    fitContent = false,      -- shrink to the content, never above height
    collapseHides = false,   -- collapsed hides the header too
    collapseHover = false,   -- keep the header available on mouse-over
    locked = true,
    scale = 100,            -- percent

    -- What the list shows and how it is ordered.
    groupByZone = false,
    currentZoneFirst = true,
    currentZoneOnly = false, -- only the quests under the header of the zone the player is in
    sortBy = "LEVEL",       -- WATCH (Blizzard's order), LEVEL or RECENT (last progress first)
    showLevel = true,
    levelColors = true,     -- difficulty colours for "[34]"; else the title colour
    markNewQuests = true,   -- infinity sign behind quests Forever added
    showTags = true,        -- Elite, Dungeon, ...
    taskCountBank = false,  -- task lists: the bank counts as having an item
    zoneLevels = true,      -- zones and dungeons: "(30-40)", coloured by difficulty
    showPOI = true,         -- map buttons (Blizzard's look) in front of the titles
    showBars = true,        -- a thin bar under each counted objective
    showDoneObjectives = true,
    hideCompleteQuests = false,
    showOverview = true,    -- the quest's short text when it has no objectives
    questTooltip = true,    -- the quest's short text on hover (party progress in a group)
    showItems = true,
    showRecipes = true,

    -- Instances and combat
    instanceCollapse = true,
    instanceOnlyHere = true,
    combatCollapse = false,
    -- Visibility rules (locked only): the tracker hides while one matches.
    -- They are macro conditions, so they also work in combat.
    hideInCombat = false,
    hideOutOfCombat = false,
    hideWithTarget = false,
    hideWithoutTarget = false,
    hideInGroup = false,
    hideSolo = false,
    hideConditions = "",    -- own macro conditions, e.g. "[mounted]" or "[mod:shift] show; hide"
    fadeAlpha = 100,        -- percent, while the mouse is not over it

    -- Frame look
    borderStyle = "NONE",   -- NONE, FLAT, GOLD or LSM (an edge file)
    borderSize = 1,
    borderColor = { 0, 0, 0, 1 },   -- FLAT and LSM
    borderTexture = "Blizzard Tooltip", -- LSM: Media.Names("border")
    borderEdgeSize = 16,    -- LSM
    bgExtend = 0,           -- LSM: background reaching out under the border, px
    cornerRadius = 10,
    shadowEnabled = true,
    shadowSize = 9,
    shadowAlpha = 65,       -- percent
    bgMode = "TEXTURE",     -- SOLID, GRADIENT or TEXTURE
    bgColor = { 0.216, 0.62, 0.718 },
    bgAlpha = 0,            -- percent
    bgHover = false,        -- another background opacity while the mouse is over it
    bgHoverAlpha = 85,      -- percent
    bgTexture = "Blizzard Dialog Background Gold",
    headerLine = true,      -- the gold line under the header
    headerShine = true,     -- the soft gold gradient behind the header
    headerIcons = "ALWAYS", -- the header's buttons: ALWAYS or HOVER (while the mouse is over the tracker)
    showScrollbar = true,   -- off: the wheel still scrolls

    -- Text styles. Flags: "" none, OUTLINE, THICKOUTLINE, SHADOW.
    headerFont = "Friz Quadrata",
    headerSize = 18,
    headerFlag = "SHADOW",
    headerColor = { 1, 0.82, 0.29 },
    countFlag = "",         -- the quest count next to the header title (Classic only)
    zoneFont = "Friz Quadrata",
    zoneSize = 14,
    zoneFlag = "",
    zoneColor = { 0.73, 0.64, 0.48 },
    titleFont = "Friz Quadrata",
    titleSize = 12,
    titleFlag = "SHADOW",
    titleColor = { 1, 0.82, 0 },
    objectiveFont = "Friz Quadrata",
    objectiveSize = 11,
    objectiveFlag = "",
    objectiveColor = { 0.84, 0.82, 0.78 },
    objectiveDoneColor = { 0.5, 0.54, 0.5 },
    objectiveProgressColors = false,   -- open counted objectives red -> yellow -> green
    countFirst = false,                -- "1/10 Bear Asses" instead of "Bear Asses 1/10"
    objectiveIndent = 0,    -- px; a check mark sits in front of the text, so from 15 all lines align
    doneFont = "Arial Narrow",
    doneSize = 13,
    doneFlag = "",
    doneColor = { 0.37, 0.83, 0.42 },

    -- Objective bars
    barHeight = 5,
    barTexture = "Blizzard",
    barColor = { 0.455, 1, 0.471 },
    barBgAlpha = 9,         -- percent

    -- Spacing
    padding = 10,           -- inside the frame
    questSpacing = 11,      -- between quests

    -- The NPC's quest window: moved by its title bar (placed once dragged).
    questDialogMove = true,
    questDialogPlaced = false,
    questDialogPoint = "TOPLEFT",
    questDialogX = 0,
    questDialogY = 0,

    -- World map: moved by its title bar (mapPlaced once dragged), and its
    -- frame: BLIZZARD (unchanged), TRACKER (the tracker's border and
    -- shadow) or OWN (the map* values below).
    mapMove = true,
    mapPlaced = true,
    mapPoint = "TOPLEFT",
    mapX = 475,
    mapY = -124,
    mapStyle = "BLIZZARD",
    mapBorderStyle = "GOLD",
    mapBorderSize = 2,
    mapBorderColor = { 0, 0, 0, 1 },
    mapShadowEnabled = false,
    mapShadowSize = 9,
    mapShadowAlpha = 29,

    -- The quest list in the world map: BLIZZARD (unchanged), TRACKER (the
    -- tracker's background and zone / title / objective fonts) or OWN.
    logStyle = "OWN",
    logBgMode = "SOLID",
    logBgColor = { 0.047, 0.047, 0.055 },
    logBgAlpha = 90,
    logBgTexture = "Blizzard Dialog Background Dark",
    logHeaderFont = "Friz Quadrata",
    logHeaderSize = 13,
    logHeaderFlag = "",
    logTitleFont = "Friz Quadrata",
    logTitleSize = 12,
    logTitleFlag = "",
    logObjectiveFont = "Arial Narrow",
    logObjectiveSize = 13,
    logObjectiveFlag = "",

    -- The selected quest tracker (Focus.lua): the focused quest in a frame
    -- of its own. Its keys mirror the tracker's with the prefix "focus".
    focusEnabled = true,
    focusLocked = true,
    focusFallback = "NONE",     -- nothing focused: NONE (hide) or FIRST (first tracked quest)
    focusHideInCombat = false,
    focusFollowProgress = false, -- show the quest whose objective moved last (the focus itself stays)
    focusPoint = "TOPRIGHT",
    focusX = -533,
    focusY = -427,
    focusWidth = 290,
    focusScale = 100,
    focusAlpha = 100,
    focusPadding = 7,
    focusShowLevel = true,
    focusLevelColors = true,
    focusMarkNewQuests = true,
    focusShowTags = true,
    focusShowPOI = true,
    focusShowItems = true,
    focusShowDoneObjectives = true,
    focusShowOverview = true,
    focusBorderStyle = "GOLD",
    focusBorderSize = 1,
    focusBorderColor = { 0, 0, 0, 1 },
    focusBorderTexture = "Blizzard Tooltip",
    focusBorderEdgeSize = 16,
    focusBgExtend = 0,
    focusCornerRadius = 10,
    focusShadowEnabled = true,
    focusShadowSize = 7,
    focusShadowAlpha = 65,
    focusBgMode = "SOLID",
    focusBgColor = { 0.047, 0.047, 0.055 },
    focusBgAlpha = 57,
    focusBgTexture = "Blizzard Dialog Background Gold",
    focusTitleFont = "Friz Quadrata",
    focusTitleSize = 15,
    focusTitleFlag = "SHADOW",
    focusTitleColor = { 1, 0.82, 0 },
    focusObjectiveFont = "Arial Narrow",
    focusObjectiveSize = 13,
    focusObjectiveFlag = "",
    focusObjectiveColor = { 0.84, 0.82, 0.78 },
    focusObjectiveDoneColor = { 0.5, 0.54, 0.5 },
    focusObjectiveProgressColors = false,
    focusCountFirst = false,
    focusObjectiveIndent = 0,
    focusDoneFont = "Arial Narrow",
    focusDoneSize = 13,
    focusDoneFlag = "",
    focusDoneColor = { 0.37, 0.83, 0.42 },
    focusShowBars = true,
    focusBarHeight = 4,
    focusBarTexture = "Solid",
    focusBarColor = { 1, 0.79, 0.19 },
    focusBarBgAlpha = 10,

    -- More of the world map's own frame (mapStyle OWN): the title, the
    -- portrait, the frame's background behind the map; and its scale.
    mapTitleFont = "Friz Quadrata",
    mapTitleSize = 14,
    mapTitleFlag = "SHADOW",
    mapTitleColor = { 1, 0.82, 0 },
    mapPortrait = false,
    mapBgMode = "SOLID",
    mapBgColor = { 0.047, 0.047, 0.055 },
    mapBgAlpha = 100,
    mapBgTexture = "Blizzard Dialog Background Dark",
    mapScale = 100,

    -- Minimap button
    minimapShow = true,
    minimapAngle = 357,
}

-- Slider ranges, used by the options window and to clamp typed values.
Settings.RANGES = {
    width = { 180, 800 },
    height = { 80, 1400 },
    scale = { 50, 200 },
    x = { -4000, 4000 },
    y = { -3000, 3000 },
    fadeAlpha = { 0, 100 },
    borderSize = { 1, 8 },
    borderEdgeSize = { 4, 32 },
    bgExtend = { 0, 32 },
    cornerRadius = { 0, 12 },
    shadowSize = { 1, 24 },
    shadowAlpha = { 0, 100 },
    bgAlpha = { 0, 100 },
    bgHoverAlpha = { 0, 100 },
    headerSize = { 8, 30 },
    zoneSize = { 8, 30 },
    titleSize = { 8, 30 },
    objectiveSize = { 8, 30 },
    doneSize = { 8, 30 },
    barHeight = { 1, 12 },
    barBgAlpha = { 0, 100 },
    padding = { 0, 30 },
    logBgAlpha = { 0, 100 },
    logHeaderSize = { 8, 20 },
    logTitleSize = { 8, 24 },
    logObjectiveSize = { 8, 24 },
    focusX = { -4000, 4000 },
    focusY = { -3000, 3000 },
    focusWidth = { 140, 800 },
    focusScale = { 50, 250 },
    focusAlpha = { 10, 100 },
    focusPadding = { 0, 30 },
    focusBorderSize = { 1, 8 },
    focusBorderEdgeSize = { 4, 32 },
    focusBgExtend = { 0, 32 },
    focusCornerRadius = { 0, 12 },
    focusShadowSize = { 1, 24 },
    focusShadowAlpha = { 0, 100 },
    focusBgAlpha = { 0, 100 },
    focusTitleSize = { 8, 36 },
    focusObjectiveSize = { 8, 30 },
    objectiveIndent = { 0, 40 },
    focusObjectiveIndent = { 0, 40 },
    focusDoneSize = { 8, 30 },
    focusBarHeight = { 1, 12 },
    focusBarBgAlpha = { 0, 100 },
    mapTitleSize = { 8, 24 },
    mapBgAlpha = { 0, 100 },
    mapScale = { 50, 150 },
    mapX = { -4000, 4000 },
    mapY = { -3000, 3000 },
    questDialogX = { -4000, 4000 },
    questDialogY = { -3000, 3000 },
    mapBorderSize = { 1, 8 },
    mapShadowSize = { 1, 24 },
    mapShadowAlpha = { 0, 100 },
    questSpacing = { 0, 30 },
}

local listeners = {}

function Settings.OnChange(fn)
    listeners[#listeners + 1] = fn
end

-- key nil: everything may have changed (profile switch, reset).
function Settings.Changed(key)
    for _, fn in ipairs(listeners) do fn(key) end
end

function Settings.Get(key)
    local v = ns.DB()[key]
    if v == nil then v = Settings.DEFAULTS[key] end
    return v
end

-- A preset is read-only: changes last until the next reload. Said once.
local presetHintShown = false
local function presetHint()
    if presetHintShown or not ns.IsPreset or not ns.IsPreset(ns.ActiveProfile()) then return end
    presetHintShown = true
    if ns.Print then ns.Print(ns.L.MSG_PRESET_READONLY) end
end

local function sameValue(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for i = 1, math.max(#a, #b) do
        if a[i] ~= b[i] then return false end
    end
    return true
end

Settings.SameValue = sameValue

function Settings.Set(key, value)
    presetHint()
    local range = Settings.RANGES[key]
    if range and type(value) == "number" then
        value = math.max(range[1], math.min(range[2], math.floor(value + 0.5)))
    end
    if sameValue(value, Settings.DEFAULTS[key]) then value = nil end
    ns.DB()[key] = value
    Settings.Changed(key)
end

-- Several values in one go, one change for all (dragging writes position
-- and size together).
function Settings.SetMany(values)
    local db = ns.DB()
    for key, value in pairs(values) do
        local range = Settings.RANGES[key]
        if range and type(value) == "number" then
            value = math.max(range[1], math.min(range[2], math.floor(value + 0.5)))
        end
        if sameValue(value, Settings.DEFAULTS[key]) then value = nil end
        db[key] = value
    end
    Settings.Changed(nil)
end

-- Keep the original hide flag for existing profiles and shared settings.
function Settings.CollapsedHeader()
    if Settings.Get("collapseHides") then return "HIDE" end
    return Settings.Get("collapseHover") and "HOVER" or "SHOW"
end

-- Locks or unlocks the tracker and the focus frame together (the header's
-- lock button, the minimap button, /fql lock / unlock). The focus page keeps
-- its own checkbox for unlocking that frame alone.
function Settings.SetLocked(locked)
    Settings.SetMany({ locked = locked and true or false, focusLocked = locked and true or false })
end

-- A text style as one table: font, size, flag, color.
function Settings.TextStyle(name)
    return {
        font = Settings.Get(name .. "Font"),
        size = Settings.Get(name .. "Size"),
        flag = Settings.Get(name .. "Flag"),
        color = Settings.Get(name .. "Color"),
    }
end

-- A frame's own copy of the tracker's settings under a prefix: get("titleSize")
-- reads "<prefix>TitleSize", text("title") the style "<prefix>Title".
function Settings.Prefixed(prefix)
    local function key(k) return prefix .. k:sub(1, 1):upper() .. k:sub(2) end
    return {
        get = function(k) return Settings.Get(key(k)) end,
        text = function(name) return Settings.TextStyle(key(name)) end,
        key = key,
    }
end

-- Presets: ready-made looks, offered as read-only profiles (Profiles.lua):
-- the values here, everything else at its default.
Settings.PRESETS = {
    -- The look of the other Forever addons: gold frame, dark background,
    -- zones, Blizzard's order (the first defaults, as in the mockup).
    { id = "FOREVER", values = {
        groupByZone = true, sortBy = "WATCH", instanceOnlyHere = false,
        borderStyle = "GOLD", borderSize = 2, bgMode = "SOLID", bgColor = { 0.047, 0.047, 0.055 }, bgAlpha = 82,
        bgTexture = "Blizzard Dialog Background Dark",
        headerSize = 15, zoneSize = 11, titleFont = "Arial Narrow", titleSize = 14,
        objectiveFont = "Arial Narrow", objectiveSize = 13,
        barHeight = 3, barTexture = "Solid", barColor = { 1, 0.79, 0.19 }, barBgAlpha = 8,
        padding = 8, questSpacing = 6,
    } },
    -- The shipped defaults.
    { id = "DEFAULT", values = {} },
    -- Close to Blizzard's: no border, a faint background, no zones.
    { id = "MINIMAL", values = {
        borderStyle = "NONE", shadowEnabled = false, bgAlpha = 35, cornerRadius = 0,
        groupByZone = false, showBars = false, headerLine = false,
        titleFont = "Friz Quadrata", titleSize = 13, objectiveFont = "Friz Quadrata", objectiveSize = 12,
    } },
}

-- Back to the defaults (the language is not in the profile). The theme
-- stays: the reset set is that theme's, CLASSIC's stored set stays as it is.
function Settings.ResetProfile()
    local db = ns.DB()
    local theme = db.theme
    for k in pairs(db) do db[k] = nil end
    db.theme = theme
    Settings.Changed(nil)
    LibForeverThemes.HubSync()
end
