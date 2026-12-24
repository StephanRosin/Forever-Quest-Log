local ADDON, ns = ...
local L, Settings = ns.L, ns.Settings
local S = Settings.Get

-- The options window, built like Forever Unit Frames' (Style.lua and
-- Widgets.lua are the same): a title bar, the pages on the left with the
-- language at the bottom, the chosen page on the right, a footer. Opened
-- from the tracker's gear, the minimap button or /fql; the page under
-- Interface Options -> AddOns only has a button to open it.
local Window = {}
ns.Window = Window

local Style, Widgets = ns.Style, ns.Widgets

local function num(key, label, unit, step)
    local range = Settings.RANGES[key]
    return {
        label = label, min = range[1], max = range[2], step = step or 1, unit = unit or "px",
        get = function() return S(key) end,
        set = function(v) Settings.Set(key, v) end,
    }
end

local function check(key, label)
    return {
        type = "check", label = label,
        get = function() return S(key) end,
        set = function(v) Settings.Set(key, v) end,
    }
end

-- A dropdown over fixed values, labelled prefix .. value.
local function choice(key, label, values, prefix)
    return {
        type = "select", label = label,
        choices = function()
            local list = {}
            for _, v in ipairs(values) do list[#list + 1] = { label = L[prefix .. v], value = v } end
            return list
        end,
        get = function() return S(key) end,
        set = function(v) Settings.Set(key, v) end,
    }
end

-- A dropdown over the media of a kind (Blizzard's and LibSharedMedia's).
local function media(key, label, kind)
    return {
        type = "select", label = label,
        choices = function()
            local list = {}
            for _, name in ipairs(ns.Media.Names(kind)) do
                list[#list + 1] = { label = name, value = name, font = kind == "font" and name or nil }
            end
            return list
        end,
        -- A font stored under an older name shows under the one listed.
        get = function() return kind == "font" and LibForeverThemes.FontName(S(key)) or S(key) end,
        set = function(v) Settings.Set(key, v) end,
    }
end

local function colorRow(key, label, noOpacity)
    return {
        type = "color", label = label, noOpacity = noOpacity,
        get = function()
            local c = S(key)
            return { c[1], c[2], c[3], c[4] or 1 }
        end,
        set = function(c)
            Settings.Set(key, noOpacity and { c[1], c[2], c[3] } or { c[1], c[2], c[3], c[4] })
        end,
    }
end

-- Shows the row only while cond() holds (the page closes up around it).
local function visibleIf(row, cond)
    row.visible = cond
    return row
end

-- Greys the row out unless cond() holds (the value is still shown).
local function enabledIf(row, cond)
    row.enabled = cond
    return row
end

local function append(rows, more)
    for _, r in ipairs(more) do rows[#rows + 1] = r end
    return rows
end

-- The theme (beta), first on General: it swaps every other setting
-- (Themes.lua). "Take positions from" keeps what it replaced for an undo
-- while the theme stays.
local themeUndo     -- { theme = id, saved = what Themes.CopyPlacement replaced }
local PICK, UNDO = "__pick", "__undo"

-- The hub's texts are the library's, the same in every Forever addon.
local function hubText(key) return function() return LibForeverThemes.Text(key, ns.Locale.Current()) end end

local function themeRefused(why) ns.Print(L["MSG_THEME_" .. why]) end

local function themeRows()
    local Themes = ns.Themes
    local function own() return not Themes.FollowsHub() end
    return {
        { type = "header", label = "OPT_THEME" },
        enabledIf({
            type = "select", label = "OPT_THEME_CHOICE",
            choices = function()
                local list = {}
                -- HD themes are colours of their base (colour menu below).
                for _, id in ipairs(LibForeverThemes.MenuIds(LibForeverThemes.SpecIds(Themes.SPECS))) do
                    list[#list + 1] = { label = L["THEME_" .. id], value = id }
                end
                return list
            end,
            get = function() return LibForeverThemes.BaseTheme(Themes.Current()) end,
            set = function(v)
                -- The base already shown (its HD theme in use): HD stays.
                if v == LibForeverThemes.BaseTheme(Themes.Current()) then return end
                local ok, why = Themes.Switch(v)
                if not ok then themeRefused(why) end
            end,
        }, own),
        visibleIf(enabledIf({
            type = "select", label = "OPT_THEME_COLOR",
            choices = function()
                local Lib, list = LibForeverThemes, {}
                for _, e in ipairs(Lib.MenuColors(Themes.SPECS, Themes.Current())) do
                    local label = L["THEME_COLOR_" .. e.theme .. "_" .. e.color]
                    list[#list + 1] = { label = e.hd and "HD " .. label or label, value = Lib.MenuValue(e.theme, e.color) }
                end
                return list
            end,
            get = function() return LibForeverThemes.MenuValue(Themes.Current(), Themes.Color()) end,
            -- An HD colour switches to the HD theme (same settings), a plain one back.
            set = function(v)
                local theme, color = LibForeverThemes.ParseMenuValue(v)
                local ok, why = Themes.Switch(theme)
                if ok then ok, why = Themes.SetColor(color, theme) end
                if not ok then themeRefused(why) end
            end,
        }, own), function() return #Themes.Colors() > 0 end),
        visibleIf({ type = "text", label = hubText("HUB_FOLLOWS") }, Themes.FollowsHub),
        visibleIf({ type = "buttons", buttons = {
            { label = hubText("HUB_OPEN"), width = 240, onClick = Themes.OpenHub },
        } }, Themes.FollowsHub),
        visibleIf({ type = "text", label = hubText("HUB_MISSING") }, Themes.HubMissing),
        visibleIf({ type = "buttons", buttons = {
            { label = hubText("HUB_LINK"), width = 240, onClick = function() LibForeverThemes.ShowHubLink(nil, ns.Locale.Current()) end },
        } }, Themes.HubMissing),
        { type = "text", label = "OPT_THEME_HINT", height = 88 },
        visibleIf({ type = "buttons", buttons = {
            { label = "OPT_THEME_ALL", width = 240, onClick = function()
                ns.Print(L.MSG_THEME_ALL, Themes.ApplyToAll())
            end },
        } }, function() return Themes.HasOthers() and own() end),
        {
            type = "select", label = "OPT_THEME_COPY",
            choices = function()
                local list = { { value = PICK } }
                if themeUndo and themeUndo.theme == Themes.Current() then
                    list[#list + 1] = { label = L.OPT_THEME_COPY_UNDO, value = UNDO }
                end
                for _, id in ipairs(Themes.Stored()) do list[#list + 1] = { label = L["THEME_" .. id], value = id } end
                list[1].label = #list == 1 and L.OPT_THEME_COPY_NONE or L.OPT_THEME_COPY_PICK
                return list
            end,
            get = function() return PICK end,
            set = function(v)
                if v == PICK then return end
                if v == UNDO then
                    local ok, why = Themes.Restore(themeUndo.saved)
                    if ok then themeUndo = nil else themeRefused(why) end
                    return
                end
                local saved, why = Themes.CopyPlacement(v)
                if not saved then return themeRefused(why) end
                themeUndo = { theme = Themes.Current(), saved = saved }
            end,
        },
        { type = "buttons", buttons = {
            { label = "OPT_THEME_RESET", width = 170, onClick = function()
                local ok, why = Themes.Reset()
                if not ok then themeRefused(why) end
            end },
        } },
    }
end

-- General: what the list shows and how it is ordered.
local function generalRows()
    return append(themeRows(), {
        { type = "header", label = "OPT_LIST" },
        check("groupByZone", "OPT_GROUP_BY_ZONE"),
        visibleIf(check("currentZoneFirst", "OPT_CURRENT_ZONE_FIRST"), function() return S("groupByZone") end),
        check("currentZoneOnly", "OPT_CURRENT_ZONE_ONLY"),
        choice("sortBy", "OPT_SORT_BY", { "WATCH", "LEVEL", "RECENT" }, "SORT_"),
        { type = "header", label = "OPT_SHOW" },
        check("showLevel", "OPT_SHOW_LEVEL"),
        visibleIf(check("levelColors", "OPT_LEVEL_COLORS"), function() return S("showLevel") end),
        check("markNewQuests", "OPT_MARK_NEW_QUESTS"),
        check("showTags", "OPT_SHOW_TAGS"),
        check("zoneLevels", "OPT_ZONE_LEVELS"),
        check("showPOI", "OPT_SHOW_POI"),
        check("showDoneObjectives", "OPT_SHOW_DONE"),
        check("hideCompleteQuests", "OPT_HIDE_COMPLETE"),
        check("showOverview", "OPT_SHOW_OVERVIEW"),
        check("questTooltip", "OPT_QUEST_TOOLTIP"),
        check("showItems", "OPT_SHOW_ITEMS"),
        check("showRecipes", "OPT_SHOW_RECIPES"),
        { type = "header", label = "OPT_TASK_LISTS" },
        check("taskCountBank", "OPT_TASK_COUNT_BANK"),
        { type = "buttons", buttons = {
            { label = "OPT_TASK_NEW", width = 170, onClick = function() ns.TaskUI.OpenNewList() end },
        } },
        { type = "header", label = "OPT_MINIMAP" },
        check("minimapShow", "OPT_MINIMAP_SHOW"),
        { type = "header", label = "OPT_BLIZZARD" },
        { type = "text", label = "OPT_BLIZZARD_HINT", height = 40 },
        check("useBlizzard", "OPT_USE_BLIZZARD"),
    })
end

-- Layout: where it sits, how big, how it grows.
local function layoutRows()
    local pos = ns.Position.Rows({ point = "point", x = "x", y = "y" },
        function() return _G.ForeverQuestLogFrame end, function() return ns.Tracker.VerticalPoint() end)
    return {
        { type = "header", label = "OPT_POSITION" },
        check("locked", "OPT_LOCK"),
        { type = "text", label = "OPT_MOVE_HINT", height = 40 },
        pos[1], pos[2],
        num("width", "OPT_WIDTH"),
        num("height", "OPT_HEIGHT"),
        check("fitContent", "OPT_FIT_CONTENT"),
        {
            type = "select", label = "OPT_COLLAPSED",
            choices = function()
                return {
                    { value = "SHOW", label = L.COLLAPSED_SHOW },
                    { value = "HOVER", label = L.COLLAPSED_HOVER },
                    { value = "HIDE", label = L.COLLAPSED_HIDE },
                }
            end,
            get = Settings.CollapsedHeader,
            set = function(mode)
                Settings.SetMany({ collapseHides = mode == "HIDE", collapseHover = mode == "HOVER" })
            end,
        },
        visibleIf({ type = "text", label = "OPT_COLLAPSE_HIDES_HINT", height = 40 }, function() return S("collapseHides") end),
        choice("grow", "OPT_GROW", { "DOWN", "UP" }, "GROW_"),
        num("scale", "OPT_SCALE", "%", 5),
        { type = "buttons", buttons = {
            { label = "OPT_SNAP_MINIMAP", width = 170, onClick = function() ns.Tracker.SnapBelowMinimap() end },
            { label = "OPT_RESET_POSITION", width = 150, onClick = function()
                Settings.SetMany({ point = Settings.DEFAULTS.point, x = Settings.DEFAULTS.x, y = Settings.DEFAULTS.y })
            end },
        } },
        { type = "header", label = "OPT_SPACING" },
        num("padding", "OPT_PADDING"),
        num("questSpacing", "OPT_QUEST_SPACING"),
        { type = "header", label = "OPT_FADE" },
        num("fadeAlpha", "OPT_FADE_ALPHA", "%"),
    }
end

-- The drawn ring's styles (thickness applies); LSM has an edge size instead.
local function isRing(style) return style == "GOLD" or style == "FLAT" end

-- Appearance: background and border.
local function appearanceRows()
    return {
        { type = "header", label = "OPT_BACKGROUND" },
        choice("bgMode", "OPT_BG_MODE", { "SOLID", "GRADIENT", "TEXTURE" }, "BG_"),
        visibleIf(colorRow("bgColor", "OPT_BG_COLOR", true), function() return S("bgMode") ~= "TEXTURE" end),
        visibleIf(media("bgTexture", "OPT_BG_TEXTURE", "background"), function() return S("bgMode") == "TEXTURE" end),
        num("bgAlpha", "OPT_BG_ALPHA", "%"),
        check("bgHover", "OPT_BG_HOVER"),
        enabledIf(num("bgHoverAlpha", "OPT_BG_HOVER_ALPHA", "%"), function() return S("bgHover") end),
        check("headerLine", "OPT_HEADER_LINE"),
        check("headerShine", "OPT_HEADER_SHINE"),
        choice("headerIcons", "OPT_HEADER_ICONS", { "ALWAYS", "HOVER" }, "ICONS_"),
        check("showScrollbar", "OPT_SCROLLBAR"),
        { type = "header", label = "OPT_BORDER" },
        choice("borderStyle", "OPT_BORDER_STYLE", { "GOLD", "FLAT", "LSM", "NONE" }, "BORDER_"),
        visibleIf(num("borderSize", "OPT_BORDER_SIZE"), function() return isRing(S("borderStyle")) end),
        visibleIf(colorRow("borderColor", "OPT_BORDER_COLOR"), function() return S("borderStyle") == "FLAT" end),
        visibleIf(media("borderTexture", "OPT_BORDER_TEXTURE", "border"), function() return S("borderStyle") == "LSM" end),
        visibleIf(num("borderEdgeSize", "OPT_BORDER_EDGE"), function() return S("borderStyle") == "LSM" end),
        visibleIf(num("bgExtend", "OPT_BG_EXTEND"), function() return S("borderStyle") == "LSM" end),
        visibleIf(colorRow("borderColor", "OPT_BORDER_TINT"), function() return S("borderStyle") == "LSM" end),
        num("cornerRadius", "OPT_CORNER_RADIUS"),
        { type = "header", label = "OPT_SHADOW" },
        check("shadowEnabled", "OPT_SHADOW_SHOW"),
        visibleIf(num("shadowSize", "OPT_SHADOW_SIZE"), function() return S("shadowEnabled") end),
        visibleIf(num("shadowAlpha", "OPT_SHADOW_ALPHA", "%"), function() return S("shadowEnabled") end),
    }
end

-- Text: the five styles, each font, size, outline, colour.
local function flagRow(key, label)
    return {
        type = "select", label = label,
        choices = function()
            return {
                { label = L.OUTLINE_NONE, value = "" },
                { label = L.OUTLINE_SHADOW, value = "SHADOW" },
                { label = L.OUTLINE_NORMAL, value = "OUTLINE" },
                { label = L.OUTLINE_THICK, value = "THICKOUTLINE" },
            }
        end,
        get = function() return S(key) end,
        set = function(v) Settings.Set(key, v) end,
    }
end

-- Font, size, outline and (unless noColor) colour of the text style
-- `key` ("title", "focusTitle", "mapTitle", ...), under a header.
local function textStyleRows(key, header, noColor)
    local rows = {
        { type = "header", label = header },
        media(key .. "Font", "OPT_FONT", "font"),
        num(key .. "Size", "OPT_FONT_SIZE"),
        flagRow(key .. "Flag", "OPT_OUTLINE"),
    }
    if not noColor then rows[#rows + 1] = colorRow(key .. "Color", "OPT_COLOR", true) end
    return rows
end

-- Rows made visible only while cond() holds.
local function onlyWhile(rows, cond)
    for _, r in ipairs(rows) do visibleIf(r, cond) end
    return rows
end

local function textRows()
    local rows = {}
    for _, name in ipairs(Settings.TEXT_STYLES) do
        append(rows, textStyleRows(name, "STYLE_" .. name:upper()))
        if name == "header" then
            -- Themes give the count the objectives' outline; only Classic has its own.
            rows[#rows + 1] = visibleIf(flagRow("countFlag", "OPT_COUNT_OUTLINE"),
                function() return ns.Themes.Current() == ns.Themes.CLASSIC end)
        end
        if name == "objective" then
            rows[#rows + 1] = colorRow("objectiveDoneColor", "OPT_DONE_OBJECTIVE_COLOR", true)
            rows[#rows + 1] = check("objectiveProgressColors", "OPT_PROGRESS_COLORS")
            rows[#rows + 1] = check("countFirst", "OPT_COUNT_FIRST")
            rows[#rows + 1] = num("objectiveIndent", "OPT_OBJECTIVE_INDENT")
        end
    end
    return rows
end

local function barRows()
    return {
        { type = "header", label = "OPT_BARS" },
        check("showBars", "OPT_SHOW_BARS"),
        visibleIf(num("barHeight", "OPT_BAR_HEIGHT"), function() return S("showBars") end),
        visibleIf(media("barTexture", "OPT_BAR_TEXTURE", "statusbar"), function() return S("showBars") end),
        visibleIf(colorRow("barColor", "OPT_BAR_COLOR", true), function() return S("showBars") end),
        visibleIf(num("barBgAlpha", "OPT_BAR_BG_ALPHA", "%"), function() return S("showBars") end),
    }
end

local function questLogRows()
    local function own(row) return visibleIf(row, function() return S("logStyle") == "OWN" end) end
    local rows = {
        { type = "header", label = "OPT_LOG_LOOK" },
        choice("logStyle", "OPT_LOG_STYLE", { "BLIZZARD", "TRACKER", "OWN" }, "MAPSTYLE_"),
        { type = "text", label = "OPT_LOG_HINT", height = 40 },
        own({ type = "header", label = "OPT_BACKGROUND" }),
        own(choice("logBgMode", "OPT_BG_MODE", { "SOLID", "GRADIENT", "TEXTURE" }, "BG_")),
        visibleIf(colorRow("logBgColor", "OPT_BG_COLOR", true),
            function() return S("logStyle") == "OWN" and S("logBgMode") ~= "TEXTURE" end),
        visibleIf(media("logBgTexture", "OPT_BG_TEXTURE", "background"),
            function() return S("logStyle") == "OWN" and S("logBgMode") == "TEXTURE" end),
        own(num("logBgAlpha", "OPT_BG_ALPHA", "%")),
    }
    for _, part in ipairs({ "Header", "Title", "Objective" }) do
        append(rows, {
            own({ type = "header", label = "LOGSTYLE_" .. part:upper() }),
            own(media("log" .. part .. "Font", "OPT_FONT", "font")),
            own(num("log" .. part .. "Size", "OPT_FONT_SIZE")),
            own({
                type = "select", label = "OPT_OUTLINE",
                choices = function()
                    return {
                        { label = L.OUTLINE_NONE, value = "" },
                        { label = L.OUTLINE_SHADOW, value = "SHADOW" },
                        { label = L.OUTLINE_NORMAL, value = "OUTLINE" },
                        { label = L.OUTLINE_THICK, value = "THICKOUTLINE" },
                    }
                end,
                get = function() return S("log" .. part .. "Flag") end,
                set = function(v) Settings.Set("log" .. part .. "Flag", v) end,
            }),
        })
    end
    return rows
end

local function mapRows()
    local mapPos = ns.Position.Rows({ point = "mapPoint", x = "mapX", y = "mapY" },
        function() return _G.WorldMapFrame end, function() return "TOP" end, { mapPlaced = true })
    local function own(row) return visibleIf(row, function() return S("mapStyle") == "OWN" end) end
    local function ownWith(row, cond)
        return visibleIf(row, function() return S("mapStyle") == "OWN" and cond() end)
    end
    return {
        { type = "header", label = "OPT_MAP_POSITION" },
        check("mapMove", "OPT_MAP_MOVE"),
        visibleIf(mapPos[1], function() return S("mapMove") end),
        visibleIf(mapPos[2], function() return S("mapMove") end),
        { type = "text", label = "OPT_MAP_MOVE_HINT", height = 40 },
        { type = "buttons", buttons = {
            { label = "OPT_MAP_RESET", width = 200, onClick = function() ns.WorldMap.ResetPosition() end },
        } },
        num("mapScale", "OPT_SCALE", "%", 5),
        { type = "header", label = "OPT_QUESTDIALOG" },
        check("questDialogMove", "OPT_QUESTDIALOG_MOVE"),
        { type = "text", label = "OPT_QUESTDIALOG_HINT", height = 56 },
        { type = "buttons", buttons = {
            { label = "OPT_MAP_RESET", width = 200, onClick = function() ns.QuestDialog.ResetPosition() end },
        } },
        { type = "header", label = "OPT_MAP_LOOK" },
        choice("mapStyle", "OPT_MAP_STYLE", { "BLIZZARD", "TRACKER", "OWN" }, "MAPSTYLE_"),
        own(choice("mapBorderStyle", "OPT_BORDER_STYLE", { "GOLD", "FLAT", "NONE" }, "BORDER_")),
        ownWith(num("mapBorderSize", "OPT_BORDER_SIZE"), function() return S("mapBorderStyle") ~= "NONE" end),
        ownWith(colorRow("mapBorderColor", "OPT_BORDER_COLOR"), function() return S("mapBorderStyle") == "FLAT" end),
        own(check("mapShadowEnabled", "OPT_SHADOW_SHOW")),
        ownWith(num("mapShadowSize", "OPT_SHADOW_SIZE"), function() return S("mapShadowEnabled") end),
        ownWith(num("mapShadowAlpha", "OPT_SHADOW_ALPHA", "%"), function() return S("mapShadowEnabled") end),
        own(check("mapPortrait", "OPT_MAP_PORTRAIT")),
        own({ type = "header", label = "OPT_MAP_BACKGROUND" }),
        own(choice("mapBgMode", "OPT_BG_MODE", { "SOLID", "GRADIENT", "TEXTURE" }, "BG_")),
        ownWith(colorRow("mapBgColor", "OPT_BG_COLOR", true), function() return S("mapBgMode") ~= "TEXTURE" end),
        ownWith(media("mapBgTexture", "OPT_BG_TEXTURE", "background"), function() return S("mapBgMode") == "TEXTURE" end),
        own(num("mapBgAlpha", "OPT_BG_ALPHA", "%")),
        unpack(onlyWhile(textStyleRows("mapTitle", "OPT_MAP_TITLE"), function() return S("mapStyle") == "OWN" end)),
    }
end

-- The selected quest tracker: everything for its own frame.
local function focusRows()
    local F = Settings.Prefixed("focus")
    local k = F.key
    local function on() return S("focusEnabled") end
    local focusPos = ns.Position.Rows({ point = k("point"), x = k("x"), y = k("y") },
        function() return _G.ForeverQuestLogFocus end, function() return "TOP" end)
    local rows = {
        { type = "header", label = "OPT_FOCUS" },
        check("focusEnabled", "OPT_FOCUS_ENABLED"),
        { type = "text", label = "OPT_FOCUS_HINT", height = 40 },
        check(k("locked"), "OPT_LOCK"),
        focusPos[1], focusPos[2],
        choice(k("fallback"), "OPT_FOCUS_FALLBACK", { "NONE", "FIRST" }, "FALLBACK_"),
        check(k("followProgress"), "OPT_FOCUS_FOLLOW_PROGRESS"),
        check(k("hideInCombat"), "OPT_FOCUS_HIDE_COMBAT"),
        { type = "header", label = "OPT_POSITION" },
        num(k("width"), "OPT_WIDTH"),
        num(k("scale"), "OPT_SCALE", "%", 5),
        num(k("alpha"), "OPT_FOCUS_ALPHA", "%"),
        num(k("padding"), "OPT_PADDING"),
        { type = "header", label = "OPT_SHOW" },
        check(k("showLevel"), "OPT_SHOW_LEVEL"),
        visibleIf(check(k("levelColors"), "OPT_LEVEL_COLORS"), function() return S(k("showLevel")) end),
        check(k("markNewQuests"), "OPT_MARK_NEW_QUESTS"),
        check(k("showTags"), "OPT_SHOW_TAGS"),
        check(k("showPOI"), "OPT_SHOW_POI"),
        check(k("showDoneObjectives"), "OPT_SHOW_DONE"),
        check(k("showOverview"), "OPT_SHOW_OVERVIEW"),
        check(k("showItems"), "OPT_SHOW_ITEMS"),
        { type = "header", label = "OPT_BACKGROUND" },
        choice(k("bgMode"), "OPT_BG_MODE", { "SOLID", "GRADIENT", "TEXTURE" }, "BG_"),
        visibleIf(colorRow(k("bgColor"), "OPT_BG_COLOR", true), function() return S(k("bgMode")) ~= "TEXTURE" end),
        visibleIf(media(k("bgTexture"), "OPT_BG_TEXTURE", "background"), function() return S(k("bgMode")) == "TEXTURE" end),
        num(k("bgAlpha"), "OPT_BG_ALPHA", "%"),
        { type = "header", label = "OPT_BORDER" },
        choice(k("borderStyle"), "OPT_BORDER_STYLE", { "GOLD", "FLAT", "LSM", "NONE" }, "BORDER_"),
        visibleIf(num(k("borderSize"), "OPT_BORDER_SIZE"), function() return isRing(S(k("borderStyle"))) end),
        visibleIf(colorRow(k("borderColor"), "OPT_BORDER_COLOR"), function() return S(k("borderStyle")) == "FLAT" end),
        visibleIf(media(k("borderTexture"), "OPT_BORDER_TEXTURE", "border"), function() return S(k("borderStyle")) == "LSM" end),
        visibleIf(num(k("borderEdgeSize"), "OPT_BORDER_EDGE"), function() return S(k("borderStyle")) == "LSM" end),
        visibleIf(num(k("bgExtend"), "OPT_BG_EXTEND"), function() return S(k("borderStyle")) == "LSM" end),
        visibleIf(colorRow(k("borderColor"), "OPT_BORDER_TINT"), function() return S(k("borderStyle")) == "LSM" end),
        num(k("cornerRadius"), "OPT_CORNER_RADIUS"),
        check(k("shadowEnabled"), "OPT_SHADOW_SHOW"),
        visibleIf(num(k("shadowSize"), "OPT_SHADOW_SIZE"), function() return S(k("shadowEnabled")) end),
        visibleIf(num(k("shadowAlpha"), "OPT_SHADOW_ALPHA", "%"), function() return S(k("shadowEnabled")) end),
    }
    append(rows, textStyleRows(k("title"), "STYLE_TITLE"))
    append(rows, textStyleRows(k("objective"), "STYLE_OBJECTIVE"))
    rows[#rows + 1] = colorRow(k("objectiveDoneColor"), "OPT_DONE_OBJECTIVE_COLOR", true)
    rows[#rows + 1] = check(k("objectiveProgressColors"), "OPT_PROGRESS_COLORS")
    rows[#rows + 1] = check(k("countFirst"), "OPT_COUNT_FIRST")
    rows[#rows + 1] = num(k("objectiveIndent"), "OPT_OBJECTIVE_INDENT")
    append(rows, textStyleRows(k("done"), "STYLE_DONE"))
    append(rows, {
        { type = "header", label = "OPT_BARS" },
        check(k("showBars"), "OPT_SHOW_BARS"),
        visibleIf(num(k("barHeight"), "OPT_BAR_HEIGHT"), function() return S(k("showBars")) end),
        visibleIf(media(k("barTexture"), "OPT_BAR_TEXTURE", "statusbar"), function() return S(k("showBars")) end),
        visibleIf(colorRow(k("barColor"), "OPT_BAR_COLOR", true), function() return S(k("showBars")) end),
        visibleIf(num(k("barBgAlpha"), "OPT_BAR_BG_ALPHA", "%"), function() return S(k("showBars")) end),
    })
    -- Everything but the switch itself only while the frame is on.
    for i = 3, #rows do
        local r = rows[i]
        local cond = r.visible
        r.visible = function() return on() and (not cond or cond()) end
    end
    return rows
end

local HIDE_CONDITIONS_MAX = 200  -- letters; a macro line's room

local function instanceRows()
    return {
        { type = "header", label = "OPT_INSTANCES" },
        check("instanceCollapse", "OPT_INSTANCE_COLLAPSE"),
        check("instanceOnlyHere", "OPT_INSTANCE_ONLY_HERE"),
        { type = "text", label = "OPT_INSTANCE_HINT", height = 40 },
        { type = "header", label = "OPT_COMBAT" },
        check("combatCollapse", "OPT_COMBAT_COLLAPSE"),
        { type = "text", label = "OPT_COMBAT_HINT", height = 40 },
        { type = "header", label = "OPT_VISIBILITY" },
        check("hideInCombat", "OPT_HIDE_IN_COMBAT"),
        check("hideOutOfCombat", "OPT_HIDE_OUT_OF_COMBAT"),
        check("hideWithTarget", "OPT_HIDE_WITH_TARGET"),
        check("hideWithoutTarget", "OPT_HIDE_WITHOUT_TARGET"),
        check("hideInGroup", "OPT_HIDE_IN_GROUP"),
        check("hideSolo", "OPT_HIDE_SOLO"),
        {
            type = "input", label = "OPT_HIDE_CONDITIONS", maxLetters = HIDE_CONDITIONS_MAX,
            get = function() return S("hideConditions") end,
            set = function(v) Settings.Set("hideConditions", v:match("^%s*(.-)%s*$")) end,
        },
        { type = "text", label = "OPT_HIDE_HINT", height = 56 },
    }
end

-- The export/import field; Window.shareField for the tests.
local shareField = {}
Window.shareField = shareField

-- Keys: WoW's own key bindings for the addon's actions (Keys.lua).
local function keyRows()
    local rows = {
        { type = "header", label = "OPT_KEYS" },
        { type = "text", label = "OPT_KEYS_HINT", height = 40 },
    }
    for _, action in ipairs(ns.Keys.ACTIONS) do
        rows[#rows + 1] = {
            type = "key", label = action.label,
            get = function() return ns.Keys.Get(action.id) end,
            set = function(key) ns.Keys.Set(action.id, key) end,
        }
    end
    return rows
end

local function profileRows()
    return {
        { type = "header", label = "OPT_PROFILES" },
        {
            type = "select", label = "OPT_PROFILE_ACTIVE",
            choices = function()
                local list = {}
                for _, name in ipairs(ns.ProfileList()) do
                    local id = ns.PresetId(name)
                    local label = id and (L["PRESET_" .. id] .. " " .. L.PRESET_SUFFIX) or name
                    list[#list + 1] = { label = label, value = name }
                end
                return list
            end,
            get = function() return ns.ActiveProfile() end,
            set = function(v)
                ns.SwitchProfile(v)
                Window.Refresh()
            end,
        },
        { type = "buttons", buttons = {
            { label = "OPT_PROFILE_SAVE_AS", width = 150, onClick = function() ns.AskProfileName() end },
            { label = "OPT_PROFILE_DELETE", width = 110, onClick = function() ns.AskDeleteProfile() end },
        } },
        { type = "header", label = "OPT_SHARE" },
        { type = "text", label = "OPT_SHARE_HINT", height = 40 },
        { type = "edit", ref = shareField },
        { type = "buttons", buttons = {
            { label = "OPT_EXPORT", width = 130, onClick = function()
                local box = shareField.box
                box:SetText(ns.Share.Export())
                box:SetFocus()
                box:HighlightText()
            end },
            { label = "OPT_IMPORT", width = 130, onClick = function()
                local ok = ns.Share.Import(shareField.box:GetText())
                ns.Print(ok and L.MSG_IMPORTED or L.MSG_IMPORT_FAILED)
                if ok then Window.Refresh() end
            end },
        } },
        { type = "header", label = "OPT_RESET" },
        { type = "text", label = "OPT_RESET_HINT" },
        { type = "buttons", buttons = {
            { label = "OPT_RESET_BUTTON", width = 200, onClick = function()
                Settings.ResetProfile()
                Window.Refresh()
            end },
        } },
    }
end

Window.PAGES = {
    { id = "general", label = "PAGE_GENERAL", icon = "IconGeneral", rows = generalRows },
    { id = "layout", label = "PAGE_LAYOUT", icon = "IconLayout", rows = layoutRows },
    { id = "appearance", label = "PAGE_APPEARANCE", icon = "IconBackground", rows = appearanceRows },
    { id = "text", label = "PAGE_TEXT", icon = "IconText", rows = textRows },
    { id = "bars", label = "PAGE_BARS", icon = "IconBars", rows = barRows },
    { id = "instances", label = "PAGE_INSTANCES", icon = "IconDungeon", rows = instanceRows },
    { id = "focus", label = "PAGE_FOCUS", icon = "IconFocus", rows = focusRows },
    { id = "map", label = "PAGE_MAP", icon = "IconMap", rows = function() return append(mapRows(), questLogRows()) end },
    { id = "keys", label = "PAGE_KEYS", icon = "IconKey", rows = keyRows },
    { id = "profiles", label = "PAGE_PROFILES", icon = "IconProfiles", rows = profileRows },
}

-- --------------------------------------------------------------------------
-- Spec rows into widgets
-- --------------------------------------------------------------------------
local WIDTH, HEIGHT = 800, 580
-- The gold frame is about 17 px thick; everything inside starts here.
local FRAME_IN = 15
local TITLE_H, NAV_W, FOOTER_H = 30, 170, 40
local NAV_ROW_H, NAV_TOP, NAV_ICON = 28, 10, 18
local SCROLLBAR_W, WHEEL_STEP = 12, 40
local CONTENT_W = WIDTH - 2 * FRAME_IN - NAV_W - SCROLLBAR_W
-- Rows of the Divider art (texture pixels): tips, a plain line piece, the gem.
local DIVIDER_TOP, DIVIDER_LINE, DIVIDER_GEM, DIVIDER_BOTTOM = { 0, 16 }, { 30, 60 }, { 90, 125 }, { 199, 215 }
local ORNAMENT_ALPHA, ORNAMENT_W = 0.55, 130
local PAGE_TOP, PAGE_BOTTOM, SECTION_GAP, INSET = 4, 16, 8, 16
local TEXT_AREA_H, HINT_ROW_H = 70, 26
local BUTTON_H, BUTTON_W, BUTTON_GAP = 24, 140, 8

-- Abandoned quests: one row per quest, built anew each time the page shows
-- (the list changes outside the window). Rows are pooled, frames cannot go.
local ABANDONED_ROW_H, MAP_BUTTON_W, REMOVE_BUTTON_W = 38, 150, 150
local function buildAbandoned(page)
    local header = Widgets.Header(page, L.ABANDONED_TITLE, "IconAbandoned")
    header:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -PAGE_TOP)
    header:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -PAGE_TOP)
    local hint = Style.Text(page, 11, "muted")
    hint:SetPoint("TOPLEFT", header, "BOTTOMLEFT", INSET, -4)
    hint:SetWidth(CONTENT_W - 2 * INSET)  -- a RIGHT anchor on the page would centre it vertically
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(true)
    hint:SetText(L.ABANDONED_HINT)
    local function reshow() Window.ShowPage("abandoned") end
    local clear = Widgets.Button(page, { text = L.ABANDONED_CLEAR, width = BUTTON_W, onClick = function()
        ns.Abandoned.Clear()
        reshow()
    end })
    page.entries = {}

    local function newRow()
        local row = CreateFrame("Frame", nil, page)
        row:SetHeight(ABANDONED_ROW_H)
        row.title = Style.Text(row, 12, "text")
        row.title:SetPoint("TOPLEFT", row, "TOPLEFT", INSET, -4)
        row.place = Style.Text(row, 11, "muted")
        row.place:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -3)
        row.remove = Widgets.Button(row, { text = L.ABANDONED_FORGET, width = REMOVE_BUTTON_W, onClick = function()
            ns.Abandoned.Remove(row.entry.id)
            reshow()
        end })
        row.remove:SetPoint("RIGHT", row, "RIGHT", -INSET, 0)
        row.map = Widgets.Button(row, { text = L.ABANDONED_SHOW_MAP, width = MAP_BUTTON_W, onClick = function()
            ns.Actions.OpenMap(row.entry.mapID)
        end })
        row.map:SetPoint("RIGHT", row.remove, "LEFT", -BUTTON_GAP, 0)
        return row
    end

    function page.rebuild()
        local list = ns.Abandoned.List()
        hint:SetText(#list == 0 and L.ABANDONED_NONE or L.ABANDONED_HINT)
        -- The hint wraps with the language: rows start below its real height.
        local top = PAGE_TOP + header:GetHeight() + 4 + hint:GetStringHeight() + 12
        for i, e in ipairs(list) do
            local row = page.entries[i] or newRow()
            page.entries[i] = row
            row.entry = e
            row.title:SetText((e.level and ("[" .. e.level .. "] ") or "") .. e.title)
            row.place:SetText(ns.Abandoned.Place(e))
            row.map:SetShown(e.mapID ~= nil)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -(top + (i - 1) * ABANDONED_ROW_H))
            row:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -(top + (i - 1) * ABANDONED_ROW_H))
            row:Show()
        end
        for i = #list + 1, #page.entries do page.entries[i]:Hide() end
        clear:SetShown(#list > 0)
        clear:ClearAllPoints()
        clear:SetPoint("TOPLEFT", page, "TOPLEFT", INSET, -(top + #list * ABANDONED_ROW_H + 6))
        page.height = top + #list * ABANDONED_ROW_H + BUTTON_H + 12 + PAGE_BOTTOM
    end
    page.rows = {}
    page.rebuild()
end
table.insert(Window.PAGES, #Window.PAGES, { id = "abandoned", label = "PAGE_ABANDONED", icon = "IconQuest", build = buildAbandoned })

-- A label: a locale key or a function (read again on refresh).
local function labelText(label)
    if type(label) == "function" then return label() end
    return L[label]
end

-- Stacks rows top to bottom; a header after other rows gets a gap.
local function newStack(page)
    local stack = { y = PAGE_TOP, rows = {} }
    function stack.add(row, height)
        if row.isSection and #stack.rows > 0 then stack.y = stack.y + SECTION_GAP end
        row:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -stack.y)
        row:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -stack.y)
        row:SetHeight(height or row:GetHeight())
        stack.rows[#stack.rows + 1] = row
        stack.y = stack.y + (height or row:GetHeight())
    end
    return stack
end

-- A muted line of explanation.
local function hintRow(page, opt)
    local row = CreateFrame("Frame", nil, page)
    row.text = Style.Text(row, 11, "muted")
    row.text:SetPoint("TOPLEFT", row, "TOPLEFT", INSET, -4)
    row.text:SetPoint("RIGHT", row, "RIGHT", -INSET, 0)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(true)
    row.text:SetText(labelText(opt.label))
    function row:Refresh() end
    function row:SetEnabled() end
    return row, opt.height or HINT_ROW_H
end

-- Several buttons side by side.
local function buttonsRow(page, opt)
    local row = CreateFrame("Frame", nil, page)
    local x = INSET
    row.buttons = {}
    for _, b in ipairs(opt.buttons) do
        local button = Widgets.Button(row, { text = labelText(b.label), width = b.width or BUTTON_W,
            onClick = b.onClick })
        button:SetPoint("LEFT", row, "LEFT", x, 0)
        x = x + (b.width or BUTTON_W) + BUTTON_GAP
        row.buttons[#row.buttons + 1] = button
    end
    function row:Refresh() end
    function row:SetEnabled(on) for _, button in ipairs(row.buttons) do button:SetEnabled(on) end end
    return row, BUTTON_H + 12
end

-- A text area to copy from or paste into (export / import).
local function editRow(page, opt)
    local row = CreateFrame("Frame", nil, page)
    local area = Widgets.TextArea(row, { width = CONTENT_W - 2 * INSET, height = TEXT_AREA_H })
    area:SetPoint("TOPLEFT", row, "TOPLEFT", INSET, -4)
    -- The buttons use it like an edit box.
    function area:SetFocus() area.edit:SetFocus() end
    function area:HighlightText() area.edit:HighlightText() end
    if opt.ref then opt.ref.box = area end
    function row:Refresh() end
    function row:SetEnabled() end
    return row, TEXT_AREA_H + 12
end

-- A section's icon: its own, else one matching a word of its label key,
-- else its page's.
local HEADER_KEYWORDS = {
    { "HIDDEN", "IconHide" },
    { "HIDE", "IconHide" },
    { "VISIBILITY", "IconDisplay" },
    { "SHOW", "IconDisplay" },
    { "REPUTATION", "IconReputation" },
    { "WHISPER", "IconWhisper" },
    { "IGNORE", "IconIgnore" },
    { "ADVANCED", "IconAdvanced" },
    { "WEIGHTS", "IconWeights" },
    { "MEMORY", "IconMemory" },
    { "SEARCH", "IconSearch" },
    { "BLIZZARD", "IconBlizzard" },
    { "FOCUS", "IconFocus" },
    { "TASK", "IconQuest" },
    { "PROFILE", "IconProfiles" },
    { "MINIMAP", "IconMinimap" },
    { "THEME", "IconTheme" },
    { "SHADOW", "IconShadow" },
    { "BORDER", "IconBorder" },
    { "BACKGROUND", "IconBackground" },
    { "BACKDROP", "IconBackground" },
    { "COLO", "IconColors" },
    { "FONT", "IconText" },
    { "TEXT", "IconText" },
    { "FADE", "IconOpacity" },
    { "OPACITY", "IconOpacity" },
    { "ALPHA", "IconOpacity" },
    { "POSITION", "IconPosition" },
    { "ANCHOR", "IconPosition" },
    { "SCALE", "IconScale" },
    { "SIZE", "IconSizes" },
    { "SPACING", "IconSpacing" },
    { "LOCK", "IconLock" },
    { "KEY", "IconKey" },
    { "BIND", "IconKey" },
    { "COMBAT", "IconCombat" },
    { "THREAT", "IconWarning" },
    { "REPORT", "IconReport" },
    { "TEST", "IconTest" },
    { "PREVIEW", "IconTest" },
    { "SHARE", "IconShare" },
    { "EXPORT", "IconShare" },
    { "IMPORT", "IconShare" },
    { "RESET", "IconReset" },
    { "LANGUAGE", "IconLanguage" },
    { "QUEST", "IconQuest" },
    { "DUNGEON", "IconDungeon" },
    { "INSTANCE", "IconDungeon" },
    { "RAID", "IconDungeon" },
    { "LOOT", "IconLoot" },
    { "TOOLTIP", "IconWindows" },
    { "WINDOW", "IconWindows" },
    { "BUTTON", "IconButtons" },
    { "LAYOUT", "IconLayout" },
    { "BAR", "IconBars" },
    { "MAP", "IconMap" },
    { "XP", "IconLevel" },
    -- Later additions: only headers nothing above matches (no icon while an addon lacks the art).
    { "DETAIL", "IconBreakdown" },
    { "_AGE", "IconCastbar" },
    { "COPY", "IconCopy" },
}

local function headerIcon(page, opt)
    local icon = opt.icon
    if type(icon) == "function" then icon = icon() end
    if icon then return icon end   -- plain: an art name or texture from our spec
    if type(opt.label) == "string" then
        for _, k in ipairs(HEADER_KEYWORDS) do
            if opt.label:find(k[1], 1, true) and ns.GoldArt[k[2]] then return k[2] end
        end
    end
    return page.icon
end

-- The widget for one spec row, and its height (nil: the widget's own).
local function widgetFor(page, opt)
    local kind = opt.type or "slider"
    if kind == "header" then
        local row = Widgets.Header(page, labelText(opt.label), headerIcon(page, opt))
        row.isSection = true
        return row
    elseif kind == "text" then
        return hintRow(page, opt)
    elseif kind == "buttons" then
        return buttonsRow(page, opt)
    elseif kind == "edit" then
        return editRow(page, opt)
    end
    local o = { label = labelText(opt.label), get = opt.get, set = opt.set }
    local row
    if kind == "check" then
        row = Widgets.Checkbox(page, o)
    elseif kind == "input" then
        o.maxLetters = opt.maxLetters
        row = Widgets.TextInput(page, o)
    elseif kind == "select" then
        o.items = function()
            local items = {}
            for _, c in ipairs(opt.choices()) do
                items[#items + 1] = { value = c.value, text = c.label, font = c.font }
            end
            return items
        end
        row = Widgets.Dropdown(page, o)
    elseif kind == "color" then
        o.noOpacity = opt.noOpacity
        row = Widgets.Color(page, o)
    elseif kind == "key" then
        o.combination = ns.Keys.Combination
        row = Widgets.Keybind(page, o)
    else
        o.min, o.max, o.step = opt.min, opt.max, opt.step or 1
        row = Widgets.Slider(page, o)
    end
    -- A label that follows the settings (e.g. "X" for a free level).
    if type(opt.label) == "function" then
        local refresh = row.Refresh
        function row:Refresh()
            row:SetLabel(opt.label())
            refresh(self)
        end
    end
    return row
end

local function buildRows(page, spec)
    local stack = newStack(page)
    page.allRows = {}
    for _, opt in ipairs(spec) do
        local row, height = widgetFor(page, opt)
        stack.add(row, height)
        row.stackHeight, row.visibleIf, row.enabledIf = height or row:GetHeight(), opt.visible, opt.enabled
        page.allRows[#page.allRows + 1] = row
    end
    page.rows, page.height = stack.rows, stack.y + PAGE_BOTTOM
end

-- Rows with a `visible` condition (e.g. the texture only for a texture
-- background) come and go; the rows below close up.
local function stackVisible(page)
    if not page.allRows then return end
    local y, rows = PAGE_TOP, {}
    for _, row in ipairs(page.allRows) do
        local shown = not row.visibleIf or row.visibleIf()
        row:SetShown(shown)
        if row.enabledIf then row:SetEnabled(row.enabledIf()) end
        if shown then
            if row.isSection and #rows > 0 then y = y + SECTION_GAP end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -y)
            row:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -y)
            rows[#rows + 1] = row
            y = y + row.stackHeight
        end
    end
    page.rows, page.height = rows, y + PAGE_BOTTOM
    page:SetHeight(page.height)
end

-- --------------------------------------------------------------------------
-- The window
-- --------------------------------------------------------------------------
local frame, current
local pages = {}

local function line(parent, colorKey)
    local t = parent:CreateTexture(nil, "BORDER")
    t:SetColorTexture(unpack(Style.COLORS[colorKey]))
    return t
end

local function horizontalLine(parent, anchor)
    local t = line(parent, "border")
    t:SetHeight(1)
    t:SetPoint(anchor .. "LEFT"); t:SetPoint(anchor .. "RIGHT")
    return t
end

local function pageFor(id)
    if pages[id] then return pages[id] end
    local spec
    for _, p in ipairs(Window.PAGES) do if p.id == id then spec = p end end
    if not spec then return nil end
    local page = CreateFrame("Frame", "ForeverQuestLogPage" .. id, frame.scrollChild)
    page:SetPoint("TOPLEFT", frame.scrollChild, "TOPLEFT", 0, 0)
    page:SetWidth(CONTENT_W)
    page.icon = spec.icon
    if spec.build then spec.build(page) else buildRows(page, spec.rows()) end
    page:SetHeight(page.height)
    page:Hide()
    pages[id] = page
    return page
end

-- Scrolling: a gold thumb in a gold track. Besides the
-- wheel it can be dragged, and a click on the track above or below it turns
-- a page (reported: a broken wheel left the lower options out of reach).
local function setScroll(v)
    local scroll = frame.scroll
    scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScrollRange() or 0, v)))
end

local function updateScrollbar()
    local scroll, thumb = frame.scroll, frame.scrollThumb
    local range, view = scroll:GetVerticalScrollRange() or 0, scroll:GetHeight() or 0
    if range <= 0 or view <= 0 then thumb:Hide(); return end
    local thumbH = view * view / (view + range)
    thumb:SetHeight(thumbH)
    thumb:ClearAllPoints()
    thumb:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", SCROLLBAR_W - 2,
        -(view - thumbH) * (scroll:GetVerticalScroll() or 0) / range)
    thumb:Show()
end

local function onWheel(scroll, delta)
    setScroll((scroll:GetVerticalScroll() or 0) - delta * WHEEL_STEP)
    updateScrollbar()
end

local function cursorY(region)
    return select(2, GetCursorPosition()) / region:GetEffectiveScale()
end

-- While dragging: the thumb moves with the cursor, the page in proportion.
local function followDrag(thumb)
    local scroll = frame.scroll
    local range, view = scroll:GetVerticalScrollRange() or 0, scroll:GetHeight() or 0
    local free = view - thumb:GetHeight()
    if free > 0 then
        setScroll(thumb.startScroll + (thumb.startY - cursorY(thumb)) * range / free)
        updateScrollbar()
    end
end

-- The thumb: gold, lit up while hovered or dragged.
local function createThumb(body)
    local thumb = CreateFrame("Button", nil, body)
    thumb:SetWidth(SCROLLBAR_W - 4)
    thumb:SetFrameLevel(body:GetFrameLevel() + 5)
    local skin = Style.Slice(thumb, "ScrollThumb", "ARTWORK")
    local function wide(on)
        local v = (on or thumb.dragging) and 1 or 0.8
        skin:SetVertexColor(v, v, v)
    end
    wide(false)
    thumb:SetScript("OnEnter", function() wide(true) end)
    thumb:SetScript("OnLeave", function() wide(false) end)
    thumb:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        self.dragging, self.startY, self.startScroll = true, cursorY(self), frame.scroll:GetVerticalScroll() or 0
        self:SetScript("OnUpdate", followDrag)
    end)
    thumb:SetScript("OnMouseUp", function(self)
        self.dragging = nil
        self:SetScript("OnUpdate", nil)
        wide(self:IsMouseOver())
    end)
    thumb:EnableMouseWheel(true)
    thumb:SetScript("OnMouseWheel", function(_, delta) onWheel(frame.scroll, delta) end)
    thumb:Hide()
    return thumb
end

-- The track beside the page: a click above or below the thumb turns a page.
local function createTrack(body, scroll)
    local track = CreateFrame("Frame", nil, body)
    track:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 0, 0)
    track:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
    local groove = CreateFrame("Frame", nil, track)
    groove:SetPoint("TOPRIGHT", track, "TOPRIGHT", -2, 0)
    groove:SetPoint("BOTTOMRIGHT", track, "BOTTOMRIGHT", -2, 0)
    groove:SetWidth(SCROLLBAR_W - 4)
    Style.Slice(groove, "ScrollTrack")
    track:EnableMouse(true)
    track:EnableMouseWheel(true)
    track:SetScript("OnMouseWheel", function(_, delta) onWheel(scroll, delta) end)
    track:SetScript("OnMouseDown", function(self, button)
        local thumb = frame.scrollThumb
        if button ~= "LeftButton" or not thumb:IsShown() then return end
        local down = cursorY(self) < thumb:GetBottom()
        setScroll((scroll:GetVerticalScroll() or 0) + (down and 1 or -1) * (scroll:GetHeight() - WHEEL_STEP))
        updateScrollbar()
    end)
end

local function createScroll(body)
    local scroll = CreateFrame("ScrollFrame", "ForeverQuestLogOptionsScroll", body)
    scroll:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -SCROLLBAR_W, 0)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", onWheel)
    scroll:SetScript("OnScrollRangeChanged", updateScrollbar)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(CONTENT_W, 1)
    scroll:SetScrollChild(child)
    createTrack(body, scroll)
    frame.scroll, frame.scrollChild, frame.scrollThumb = scroll, child, createThumb(body)
end

-- Navigation ----------------------------------------------------------------------
local function paintNav()
    for id, b in pairs(frame.navButtons) do
        local selected = id == current
        Style.Paint(b.text, selected and "accent" or "text")
        b.selected = selected
        b.selectedArt:SetShown(selected)
        if b.icon then b.icon:SetAlpha(selected and 1 or 0.6) end   -- plain: a texture of ours
    end
    -- The ornament only where the page list leaves room for it.
    local ornament, lowest = nil, math.huge
    for _, b in pairs(frame.navButtons) do
        ornament = b:GetParent().ornament
        if b:IsShown() then lowest = math.min(lowest, b:GetBottom() or lowest) end
    end
    if ornament then ornament:SetShown((ornament:GetTop() or 0) < lowest - 8) end
end

local function navButton(nav, page, y)
    local b = CreateFrame("Button", "ForeverQuestLogNav" .. page.id, nav)
    b:SetHeight(NAV_ROW_H)
    b:SetPoint("TOPLEFT", nav, "TOPLEFT", 0, -y)
    b:SetPoint("TOPRIGHT", nav, "TOPRIGHT", -1, -y)
    b.hover = Style.Fill(b, "hover", "ARTWORK")
    b.hover:Hide()
    b.selectedArt = Style.Slice(b, "NavSelected", "BORDER")
    b.selectedArt:Hide()
    b.text = Style.Text(b, 13, "text")
    b.text:SetPoint("LEFT", b, "LEFT", INSET, 0)
    b.text:SetText(L[page.label])
    if page.icon then   -- plain: an art name from PAGES
        b.icon = Style.Image(b, page.icon, "ARTWORK", NAV_ICON, NAV_ICON)
        b.icon:SetPoint("RIGHT", b, "RIGHT", -INSET, 0)
        b.text:SetPoint("RIGHT", b.icon, "LEFT", -4, 0)
        b.text:SetJustifyH("LEFT")
        b.text:SetWordWrap(false)
    end
    b:SetScript("OnEnter", function(self) self.hover:Show() end)
    b:SetScript("OnLeave", function(self) self.hover:Hide() end)
    b:SetScript("OnClick", function() Window.ShowPage(page.id) end)
    frame.navButtons[page.id] = b
end

-- The language, at the bottom of the navigation: a label above a dropdown
-- as wide as the column; the list opens upwards.
local LANGUAGE_BUTTON_H, LANGUAGE_LABEL_H, LANGUAGE_BOTTOM = 22, 18, 10

local function languageRow(nav)
    local row = Widgets.Dropdown(nav, {
        label = L.OPT_LANGUAGE,
        items = function()
            local list = { { value = "AUTO", text = L.LANGUAGE_AUTO } }
            for _, c in ipairs(ns.Locale.CHOICES) do list[#list + 1] = { value = c.value, text = c.label } end
            return list
        end,
        get = function() return ns.Locale.Setting() end,
        set = function(v) ns.Locale.Set(v) end,
        listAbove = true,
    })
    row:SetHeight(LANGUAGE_LABEL_H + LANGUAGE_BUTTON_H)
    row:SetPoint("BOTTOMLEFT", nav, "BOTTOMLEFT", INSET, LANGUAGE_BOTTOM)
    row:SetPoint("BOTTOMRIGHT", nav, "BOTTOMRIGHT", -INSET, LANGUAGE_BOTTOM)
    row:EnableMouse(false)
    row.hover:SetAlpha(0)
    row.label:ClearAllPoints()
    row.label:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    Style.Paint(row.label, "muted")
    row.button:ClearAllPoints()
    row.button:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.button:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    row.button:SetHeight(LANGUAGE_BUTTON_H)
    row:Refresh()
    frame.languageRow = row
end

-- The gold line on the navigation's right edge, its gem in the middle.
local function divider(nav)
    local a = ns.GoldArt.Divider
    local w = a.w / 2
    local function piece(rows, layer)
        local t = nav:CreateTexture(nil, layer or "BORDER")
        t:SetTexture(Style.ArtPath("Divider"))
        t:SetTexCoord(0, a.w / a.tw, rows[1] / a.th, rows[2] / a.th)
        t:SetWidth(w)
        return t, (rows[2] - rows[1]) / 2
    end
    local top, topH = piece(DIVIDER_TOP)
    top:SetPoint("TOPRIGHT", nav, "TOPRIGHT", w / 2, 0); top:SetHeight(topH)
    local bottom, bottomH = piece(DIVIDER_BOTTOM)
    bottom:SetPoint("BOTTOMRIGHT", nav, "BOTTOMRIGHT", w / 2, 0); bottom:SetHeight(bottomH)
    local gem, gemH = piece(DIVIDER_GEM, "ARTWORK")
    gem:SetPoint("RIGHT", nav, "RIGHT", w / 2, 0); gem:SetHeight(gemH)
    local upper = piece(DIVIDER_LINE)
    upper:SetPoint("TOP", top, "BOTTOM"); upper:SetPoint("BOTTOM", gem, "TOP")
    local lower = piece(DIVIDER_LINE)
    lower:SetPoint("TOP", gem, "BOTTOM"); lower:SetPoint("BOTTOM", bottom, "TOP")
end

-- The ornament above the language; hidden where the page list reaches it.
local function ornament(nav)
    local o = Style.Image(nav, "NavOrnament", "BORDER")
    local a = ns.GoldArt.NavOrnament
    o:SetSize(ORNAMENT_W, ORNAMENT_W * a.h / a.w)
    o:SetPoint("BOTTOM", frame.languageRow, "TOP", 0, 16)
    o:SetAlpha(ORNAMENT_ALPHA)
    nav.ornament = o
end

local function createNav(parent)
    local nav = CreateFrame("Frame", nil, parent)
    nav:SetWidth(NAV_W)
    Style.Tile(nav, "NavBackground")
    divider(nav)
    frame.navButtons = {}
    for i, page in ipairs(Window.PAGES) do navButton(nav, page, NAV_TOP + (i - 1) * NAV_ROW_H) end
    languageRow(nav)
    ornament(nav)
    return nav
end

-- Footer: lock or unlock the strip (drag it while unlocked).
local function refreshFooter()
    if frame and frame.lockButton then
        frame.lockButton.text:SetText(S("locked") and L.OPT_UNLOCK_FRAME or L.OPT_LOCK_FRAME)
    end
end

local function createFooter(parent)
    local footer = CreateFrame("Frame", nil, parent)
    footer:SetHeight(FOOTER_H)
    footer:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", FRAME_IN, FRAME_IN)
    footer:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -FRAME_IN, FRAME_IN)
    Style.Tile(footer, "NavBackground")
    horizontalLine(footer, "TOP")
    local lock = Widgets.Button(footer, { text = L.OPT_UNLOCK_FRAME, width = 160,
        onClick = function() Settings.SetLocked(not S("locked")) end })
    lock:SetPoint("LEFT", footer, "LEFT", 12, 0)
    frame.lockButton = lock
    refreshFooter()
    return footer
end

-- Title bar with the version and the gold close button.
local CLOSE_SIZE = 22

local function closeButton(titleBar)
    local b = CreateFrame("Button", nil, titleBar)
    b:SetSize(CLOSE_SIZE, CLOSE_SIZE)
    b:SetPoint("RIGHT", titleBar, "RIGHT", -6, 0)
    local normal = Style.Image(b, "Close", "ARTWORK", CLOSE_SIZE, CLOSE_SIZE)
    local hover = Style.Image(b, "CloseHover", "ARTWORK", CLOSE_SIZE, CLOSE_SIZE)
    normal:SetPoint("CENTER"); hover:SetPoint("CENTER")
    hover:Hide()
    b:SetScript("OnEnter", function() hover:Show(); normal:Hide() end)
    b:SetScript("OnLeave", function() hover:Hide(); normal:Show() end)
    b:SetScript("OnClick", function() frame:Hide() end)
    return b
end

local function createTitleBar(parent)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(TITLE_H)
    bar:SetPoint("TOPLEFT", parent, "TOPLEFT", FRAME_IN, -FRAME_IN)
    bar:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -FRAME_IN, -FRAME_IN)
    Style.Slice(bar, "TitleBar")
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() frame:StartMoving() end)
    bar:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        Window.SavePosition()
    end)
    local title = Style.Text(bar, 16, "accent")
    title:SetPoint("LEFT", bar, "LEFT", INSET, 0)
    title:SetText(L.ADDON_NAME)
    local getMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local version = Style.Text(bar, 11, "muted")
    version:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 8, 1)
    version:SetText("v" .. ((getMetadata and getMetadata(ADDON, "Version")) or ""))
    bar.close = closeButton(bar)
    return bar
end

local WINDOW_NAME = "ForeverQuestLogOptions"

-- Where the options window was dragged to: account wide, outside the
-- profiles ({ x, y }: centre from the screen's centre, top from the
-- screen's top, as Position.Read gives them). A new window (another
-- language) opens there too.
function Window.SavePosition()
    local x, y = ns.Position.Read(frame, "TOP")
    if x then ns.AccountDB().optionsPosition = { x = x, y = y } end
end

local function placeWindow()
    local pos = ns.AccountDB().optionsPosition
    frame:ClearAllPoints()
    if type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number" then
        frame:SetPoint("TOP", UIParent, "TOP", pos.x, pos.y)
    else
        frame:SetPoint("CENTER")
    end
end

local function createWindow()
    frame = CreateFrame("Frame", WINDOW_NAME, UIParent)
    frame:SetSize(WIDTH, HEIGHT)
    placeWindow()
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    Style.Tile(frame, "Background")
    frame.titleBar = createTitleBar(frame)
    local footer = createFooter(frame)
    local nav = createNav(frame)
    nav:SetPoint("TOPLEFT", frame.titleBar, "BOTTOMLEFT", 0, 0)
    nav:SetPoint("BOTTOMLEFT", footer, "TOPLEFT", 0, 0)
    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", frame.titleBar, "BOTTOMLEFT", NAV_W, 0)
    body:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", 0, 0)
    frame.body = body
    createScroll(body)
    -- The gold frame lies over everything; it takes no clicks.
    local border = CreateFrame("Frame", nil, frame)
    border:SetAllPoints(frame)
    border:SetFrameLevel(frame:GetFrameLevel() + 50)
    Style.Slice(border, "Frame", "OVERLAY")
    -- Its rim moves the window, as the title bar does.
    Style.DragRim(frame, frame.titleBar)
    -- Hiding the window (ESC, the cross) takes an open dropdown list along.
    frame:SetScript("OnHide", function() Widgets.CloseList() end)
    frame:SetScript("OnShow", function() Window.Refresh() end)
    frame:Hide()
    if UISpecialFrames then
        local listed = false
        for _, name in ipairs(UISpecialFrames) do if name == WINDOW_NAME then listed = true end end
        if not listed then table.insert(UISpecialFrames, WINDOW_NAME) end
    end
end

local function ensureWindow()
    if not frame then createWindow() end
end

-- Public API ----------------------------------------------------------------------

function Window.ShowPage(id)
    ensureWindow()
    local page = pageFor(id)
    if not page then return end
    Widgets.CloseList()
    for _, p in pairs(pages) do if p ~= page then p:Hide() end end
    current = id
    if page.rebuild then
        page.rebuild()
        page:SetHeight(page.height)
    end
    frame.scrollChild:SetHeight(page.height)
    frame.scroll:SetVerticalScroll(0)
    page:Show()
    stackVisible(page)
    frame.scrollChild:SetHeight(page.height)
    for _, row in ipairs(page.rows or {}) do row:Refresh() end
    paintNav()
    updateScrollbar()
end

-- Fetches every value on the visible page again.
function Window.Refresh()
    if not frame or not current then return end
    local page = pages[current]
    if not page then return end
    stackVisible(page)
    frame.scrollChild:SetHeight(page.height)
    for _, row in ipairs(page.rows or {}) do row:Refresh() end
    updateScrollbar()
    if frame.languageRow then frame.languageRow:Refresh() end
    refreshFooter()
end
ns.RefreshOptions = Window.Refresh

function Window.Open(pageID)
    ensureWindow()
    frame:Show()
    Window.ShowPage(pageID or current or "general")
end

function Window.Toggle()
    if Window.IsShown() then frame:Hide() else Window.Open() end
end

function Window.IsShown()
    return frame ~= nil and frame:IsShown()
end

-- A change from elsewhere (dragging, a slash command, a profile) shows on
-- the page.
Settings.OnChange(function()
    if frame and frame:IsShown() then Window.Refresh() end
end)

-- Every label is set when its widget is built: a new language gets a new
-- window. Frames cannot be destroyed, so the old one stays hidden and
-- unreferenced; the new one takes over its global name and page.
ns.Locale.OnChange(function()
    if not frame then return end
    local wasOpen, page = frame:IsShown(), current
    Window.SavePosition()   -- the new window opens where this one is
    frame:Hide()
    frame, pages = nil, {}
    if wasOpen then Window.Open(page) end
end)
