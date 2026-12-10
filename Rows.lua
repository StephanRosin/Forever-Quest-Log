local ADDON, ns = ...
local L, Settings, Media = ns.L, ns.Settings, ns.Media
local S = Settings.Get

-- The rows of the list: zone / section headers, quests and recipes. Each
-- row lays itself out for a width and returns its height; Tracker.lua
-- stacks them. Rows are pooled per kind and never destroyed.
local Rows = {}
ns.Rows = Rows

-- Where a row reads its settings: the tracker's own keys, or a frame's
-- prefixed copy of them (Settings.Prefixed, e.g. the focus frame's
-- "focusTitleSize" for "titleSize").
Rows.TRACKER = { get = S, text = Settings.TextStyle }

Rows.POI_W = 28         -- room for Blizzard's map button
Rows.ITEM_W = 30        -- room for a quest item button
Rows.ZONE_H = 22
local LINE_GAP = 3      -- between title and objectives, and between lines
local BAR_GAP = 2       -- between an objective and its bar
local COUNT_GAP = 6
local CHECK_W = 15      -- a check mark and its gap
local TAG_PAD = 4
local LIST_BUTTON = 14
local LIST_BUTTON_ALPHA = 0.7

local function hex(c)
    return ("%02x%02x%02x"):format(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end

-- Lines (an objective: text, count, bar) -----------------------------------

local function newLine(parent)
    local line = {}
    line.text = parent:CreateFontString(nil, "OVERLAY")
    line.text:SetJustifyH("LEFT")
    line.text:SetJustifyV("TOP")
    line.text:SetWordWrap(true)
    line.count = parent:CreateFontString(nil, "OVERLAY")
    line.count:SetJustifyH("RIGHT")
    line.icon = parent:CreateTexture(nil, "OVERLAY")
    line.icon:SetSize(12, 12)
    line.barBg = parent:CreateTexture(nil, "ARTWORK")
    line.bar = parent:CreateTexture(nil, "ARTWORK", nil, 1)
    return line
end

local function hideLine(line)
    line.text:Hide(); line.count:Hide(); line.icon:Hide(); line.barBg:Hide(); line.bar:Hide()
end

-- How far a counted objective is, 0..1; nil for a plain line.
local function progressShare(o)
    local share
    if o.percent then
        share = o.percent / 100
    elseif o.max and o.max > 0 then
        share = (o.cur or 0) / o.max
    else
        return nil
    end
    return math.max(0, math.min(1, share))
end

-- Red at 0 through yellow at half to green at 1, as MonkeyQuest colours
-- objectives.
function Rows.ProgressColor(share)
    if share < 0.5 then return { 1, share * 2, 0 } end
    return { 2 - share * 2, 1, 0 }
end

-- One line at (x, -y) of row, width w. o: { text, cur, max, done, percent }
-- or a plain text line with a style ("done", "failed"). Returns its height.
-- o.check draws o.icon (default the check mark) in front of the text.
local function layoutLine(row, line, o, x, y, w, style, cfg)
    local isDone = o.done
    local textStyle = cfg.text(style or "objective")
    -- The turn-in line stays green on a dark comic paper too.
    textStyle.color = ns.Themes.OnPaper(textStyle.color, style == "done" and ns.Settings.DEFAULTS.doneColor or nil)
    local share = progressShare(o)
    if style == nil and isDone then
        textStyle.color = ns.Themes.OnPaper(cfg.get("objectiveDoneColor"))
    elseif style == nil and share and cfg.get("objectiveProgressColors") then
        textStyle.color = Rows.ProgressColor(share)
    end
    if o.color then textStyle.color = o.color end
    local countText
    if o.percent then
        countText = math.floor(o.percent + 0.5) .. "%"
    elseif o.cur and o.max then
        countText = o.cur .. "/" .. o.max
    end
    local left = x + cfg.get("objectiveIndent")
    if o.check then
        left = math.max(left, x + CHECK_W)
        line.icon:SetTexture(Media.Icon(o.icon or "Check"))
        line.icon:ClearAllPoints()
        -- centred on the first text line, whatever the font size
        line.icon:SetPoint("LEFT", row, "TOPLEFT", left - CHECK_W, -y - textStyle.size / 2)
        local c = textStyle.color
        line.icon:SetVertexColor(c[1], c[2], c[3])
        line.icon:Show()
    else
        line.icon:Hide()
    end
    local countW, textLeft = 0, left
    if countText then
        Media.ApplyText(line.count, textStyle)
        line.count:SetText(countText)
        countW = line.count:GetStringWidth()
        line.count:ClearAllPoints()
        if cfg.get("countFirst") then
            line.count:SetPoint("TOPLEFT", row, "TOPLEFT", left, -y)
            textLeft = left + countW + COUNT_GAP
        else
            line.count:SetPoint("TOPRIGHT", row, "TOPLEFT", x + w, -y)
        end
        line.count:Show()
    else
        line.count:Hide()
    end
    Media.ApplyText(line.text, textStyle)
    local textW = w - (left - x) - (countText and (countW + COUNT_GAP) or 0)
    line.text:SetWidth(math.max(20, textW))
    line.text:SetText(o.text or "")
    line.text:ClearAllPoints()
    line.text:SetPoint("TOPLEFT", row, "TOPLEFT", textLeft, -y)
    line.text:Show()
    local h = math.max(line.text:GetStringHeight(), countText and line.count:GetStringHeight() or 0)
    local showBar = cfg.get("showBars") and not isDone and (o.percent or (o.max and o.max > 1))
    if showBar then
        local barH = cfg.get("barHeight")
        local by = y + h + BAR_GAP
        line.barBg:ClearAllPoints()
        line.barBg:SetPoint("TOPLEFT", row, "TOPLEFT", left, -by)
        line.barBg:SetSize(w - (left - x), barH)
        line.barBg:SetColorTexture(1, 1, 1, cfg.get("barBgAlpha") / 100)
        line.barBg:Show()
        if share > 0 then
            local c = cfg.get("barColor")
            line.bar:ClearAllPoints()
            line.bar:SetPoint("TOPLEFT", line.barBg, "TOPLEFT", 0, 0)
            line.bar:SetSize(math.max(1, (w - (left - x)) * share), barH)
            line.bar:SetTexture(Media.Path("statusbar", cfg.get("barTexture")))
            line.bar:SetVertexColor(c[1], c[2], c[3], 1)
            line.bar:Show()
        else
            line.bar:Hide()
        end
        h = h + BAR_GAP + barH
    else
        line.barBg:Hide()
        line.bar:Hide()
    end
    return h
end

local function lines(row, n)
    row.lines = row.lines or {}
    for i = #row.lines + 1, n do row.lines[i] = newLine(row) end
    for i = n + 1, #row.lines do hideLine(row.lines[i]) end
    return row.lines
end

-- Hover ---------------------------------------------------------------------

local function newHover(row)
    local t = row:CreateTexture(nil, "BACKGROUND")
    t:SetPoint("TOPLEFT", -4, 3)
    t:SetPoint("BOTTOMRIGHT", 4, -3)
    t:SetColorTexture(1, 1, 1, 0.05)
    t:Hide()
    return t
end

-- Zone and section headers ---------------------------------------------------

local function newZoneRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:RegisterForClicks("LeftButtonUp")
    row:EnableMouse(true)
    row.chevron = row:CreateTexture(nil, "OVERLAY")
    -- The icon file has 8 transparent texels around the arrow; cut to the
    -- middle, so the arrow sits flush with the inner margin like the right
    -- edge's numbers (it looked indented).
    row.chevron:SetSize(9, 9)
    row.chevron:SetTexCoord(0.25, 0.75, 0.25, 0.75)
    row.chevron:SetPoint("LEFT", 0, 0)
    row.name = row:CreateFontString(nil, "OVERLAY")
    row.name:SetPoint("LEFT", row.chevron, "RIGHT", 5, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.count = row:CreateFontString(nil, "OVERLAY")
    row.count:SetPoint("RIGHT", 0, 0)
    row.rule = row:CreateTexture(nil, "ARTWORK")
    row.rule:SetHeight(1)
    row.rule:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
    row.rule:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
    row:SetScript("OnClick", function(self) if self.onToggle then self.onToggle(self.key) end end)
    row:SetScript("OnEnter", function(self) self.name:SetAlpha(1); self.chevron:SetAlpha(1) end)
    row:SetScript("OnLeave", function(self) self.name:SetAlpha(0.9); self.chevron:SetAlpha(0.8) end)
    return row
end

-- A small button beside a task list's name.
local function newListButton(row, icon, tooltip)
    local b = CreateFrame("Button", nil, row)
    b:SetSize(LIST_BUTTON, LIST_BUTTON)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexture(Media.Icon(icon))
    b:SetScript("OnEnter", function(self)
        self.icon:SetAlpha(1)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(tooltip, 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
        self.icon:SetAlpha(LIST_BUTTON_ALPHA)
        GameTooltip:Hide()
    end)
    b.icon:SetAlpha(LIST_BUTTON_ALPHA)
    return b
end

local function layoutListButtons(row, entry, color)
    if entry.onAdd and not row.add then
        row.add = newListButton(row, "Plus", L.TIP_TASK_ADD)
        row.add:SetPoint("LEFT", row.name, "RIGHT", 4, 0)
        row.add:SetScript("OnClick", function(self) row.onAdd(self) end)
        row.undock = newListButton(row, "Undock", L.TASK_UNDOCK)
        row.undock:SetPoint("LEFT", row.add, "RIGHT", 1, 0)
        row.undock:SetScript("OnClick", function(self) row.onUndock(self) end)
        row.gear = newListButton(row, "Gear", L.TIP_TASK_MENU)
        row.gear:SetPoint("LEFT", row.undock, "RIGHT", 1, 0)
        row.gear:SetScript("OnClick", function(self) row.onMenu(self) end)
    end
    row.onAdd, row.onMenu, row.onUndock = entry.onAdd, entry.onMenu, entry.onUndock
    if row.add then
        for _, b in ipairs({ row.add, row.undock, row.gear }) do
            b:SetShown(entry.onAdd ~= nil)
            b.icon:SetVertexColor(color[1], color[2], color[3])
        end
    end
    row.rule:SetPoint("LEFT", entry.onAdd and row.gear or row.name, "RIGHT", 6, 0)
end

-- entry: { name, count, collapsed, onAdd, onMenu }, key: what onToggle gets.
function Rows.LayoutZone(row, entry, width, key, onToggle, cfg)
    cfg = cfg or Rows.TRACKER
    row.key, row.onToggle = key, onToggle
    local style = cfg.text("zone")
    Media.ApplyText(row.name, style)
    Media.ApplyText(row.count, style)
    local c = style.color
    row.count:SetTextColor(c[1] * 0.7, c[2] * 0.7, c[3] * 0.7)
    row.name:SetText(entry.kind == "zone" and ns.ZoneLevels.Label(entry.name) or entry.name)
    row.name:SetWidth(0)
    local maxName = width - 60 - (entry.onAdd and 3 * LIST_BUTTON + 6 or 0)
    if row.name:GetStringWidth() > maxName then row.name:SetWidth(maxName) end
    row.count:SetText(entry.count or "")
    local chevron = entry.collapsed and "ChevronRight" or "ChevronDown"
    row.chevron:SetTexture(Media.Icon(chevron))
    -- A theme's own icon is gold already: untinted.
    if Media.ThemeIcon(chevron) then row.chevron:SetVertexColor(1, 1, 1) else row.chevron:SetVertexColor(c[1], c[2], c[3]) end
    layoutListButtons(row, entry, c)
    row.rule:SetColorTexture(1, 1, 1, 1)
    local endTex, aspect = ns.Themes.HeadingEnd()
    -- A theme's scroll at the line's right end (Classic 2.0), made when first asked.
    if not row.ruleEnd then
        row.ruleEnd = row:CreateTexture(nil, "ARTWORK")
        row.ruleEnd:SetPoint("BOTTOMRIGHT", row.rule, "RIGHT", 0, -1)
    end
    row.ruleEnd:SetShown(endTex ~= nil)
    if endTex then
        -- Solid up to the scroll, as the options windows' section lines.
        row.rule:SetGradient("HORIZONTAL", CreateColor(0.78, 0.59, 0.13, 0.55), CreateColor(0.78, 0.59, 0.13, 0.55))
        row.ruleEnd:SetTexture(endTex)
        row.ruleEnd:SetSize(math.floor(8 * aspect + 0.5), 8)
    else
        row.rule:SetGradient("HORIZONTAL", CreateColor(0.78, 0.59, 0.13, 0.4), CreateColor(0.78, 0.59, 0.13, 0))
    end
    row.name:SetAlpha(0.9)
    row.chevron:SetAlpha(0.8)
    local h = math.max(Rows.ZONE_H, row.name:GetStringHeight() + 8)
    row:SetSize(width, h)
    return h
end

-- Tags ----------------------------------------------------------------------

local function newTag(row)
    local tag = CreateFrame("Frame", nil, row)
    tag.text = tag:CreateFontString(nil, "OVERLAY")
    tag.text:SetPoint("CENTER", 0, 0)
    tag.edges = {}
    for i = 1, 4 do
        tag.edges[i] = tag:CreateTexture(nil, "ARTWORK")
        tag.edges[i]:SetColorTexture(1, 0.82, 0.29, 0.45)
    end
    tag.edges[1]:SetPoint("TOPLEFT"); tag.edges[1]:SetPoint("TOPRIGHT"); tag.edges[1]:SetHeight(1)
    tag.edges[2]:SetPoint("BOTTOMLEFT"); tag.edges[2]:SetPoint("BOTTOMRIGHT"); tag.edges[2]:SetHeight(1)
    tag.edges[3]:SetPoint("TOPLEFT"); tag.edges[3]:SetPoint("BOTTOMLEFT"); tag.edges[3]:SetWidth(1)
    tag.edges[4]:SetPoint("TOPRIGHT"); tag.edges[4]:SetPoint("BOTTOMRIGHT"); tag.edges[4]:SetWidth(1)
    return tag
end

local function layoutTag(tag, text, titleStyle)
    if not text then
        tag:Hide()
        return 0
    end
    tag.text:SetFont(Media.FontPath(titleStyle.font), math.max(8, titleStyle.size - 4), "")
    tag.text:SetTextColor(1, 0.82, 0.29)
    tag.text:SetText(text)
    local w = tag.text:GetStringWidth() + 2 * TAG_PAD
    tag:SetSize(w, tag.text:GetStringHeight() + 3)
    tag:Show()
    return w
end

-- POI button: Blizzard's look, our own button. Blizzard's POIButtonTemplate
-- fills the shared QuestCache from our code; the map's quest pins read that
-- cache, so opening the map ran tainted (controller: "action blocked").
local POI_ATLAS = {
    normal = "UI-QuestPoi-QuestNumber", tracked = "UI-QuestPoi-QuestNumber-SuperTracked",
    progress = "Quest-In-Progress-Icon-yellow", progressTracked = "Quest-In-Progress-Icon-Brown",
    complete = "UI-QuestIcon-TurnIn-Normal", highlight = "UI-QuestPoi-InnerGlow",
}

local function newPOI(row)
    local b = CreateFrame("Button", nil, row)
    b:SetSize(20, 20)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetPoint("CENTER")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("CENTER")
    b.glow = b:CreateTexture(nil, "HIGHLIGHT")
    b.glow:SetPoint("CENTER")
    b.glow:SetAtlas(POI_ATLAS.highlight, true)
    b.glow:SetBlendMode("ADD")
    b:SetScript("OnClick", function(self)
        if not self.questID then return end
        -- Like Blizzard's POIButton: a second click on the focused quest clears the focus.
        if C_SuperTrack.GetSuperTrackedQuestID() == self.questID then
            ns.Actions.Focus(nil)
        else
            ns.Actions.Focus(self.questID)
        end
    end)
    return b
end

-- shortcut: one look for all quests (no campaign / legendary shapes), add C_QuestInfoSystem.GetQuestClassification if missed.
local function layoutPOI(poi, quest)
    poi.questID = quest.id
    poi.selected = quest.superTracked and true or false
    poi.complete = quest.isComplete
    poi.bg:SetAtlas(poi.selected and POI_ATLAS.tracked or POI_ATLAS.normal, true)
    local icon = quest.isComplete and POI_ATLAS.complete
        or (poi.selected and POI_ATLAS.progressTracked or POI_ATLAS.progress)
    poi.icon:SetAtlas(icon, true)
end

-- Quests --------------------------------------------------------------------

local function newQuestRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:EnableMouse(true)
    row.hover = newHover(row)
    row.title = row:CreateFontString(nil, "OVERLAY")
    row.title:SetJustifyH("LEFT")
    row.title:SetJustifyV("TOP")
    row.title:SetWordWrap(true)
    row.title:SetMaxLines(2)
    row.tag = newTag(row)
    row.poi = newPOI(row)
    row:SetScript("OnClick", function(self, button)
        if self.suppressClick then
            self.suppressClick = nil
            return
        end
        if self.quest then ns.Actions.QuestClick(self, self.quest, button) end
        if self.recipe then ns.Actions.RecipeClick(self, self.recipe, button) end
    end)
    row:SetScript("OnEnter", function(self)
        self.hover:Show()
        local tc = self.titleColor
        if tc then self.title:SetTextColor(1, 1, 1) end
        if self.quest then ns.Actions.QuestEnter(self, self.quest) end
    end)
    row:SetScript("OnLeave", function(self)
        self.hover:Hide()
        local tc = self.titleColor
        if tc then self.title:SetTextColor(tc[1], tc[2], tc[3]) end
        ns.Actions.Leave()
    end)
    return row
end

-- "45:00", "1:02:33".
function Rows.TimeText(seconds)
    seconds = math.max(0, math.ceil(seconds))
    local h, m, sec = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60
    if h > 0 then return ("%d:%02d:%02d"):format(h, m, sec) end
    return ("%d:%02d"):format(m, sec)
end

-- The objective lines of a quest, as Blizzard's tracker picks them
-- (UpdateSingle): complete quests show only how to turn them in, failed
-- ones "Failed", others the way point (super-tracked), the objectives and
-- money still missing.
function Rows.QuestLines(q, cfg)
    cfg = cfg or Rows.TRACKER
    local list = {}
    if q.timeLeft then
        list[#list + 1] = { text = L.TIME_LEFT:format(Rows.TimeText(q.timeLeft)),
            color = q.timeLeft <= 60 and { 1, 0.25, 0.25 } or nil }
    end
    if q.isComplete then
        if q.isAutoComplete then
            list[#list + 1] = { text = QUEST_WATCH_QUEST_COMPLETE or L.QUEST_COMPLETE, style = "done", check = true }
            list[#list + 1] = { text = QUEST_WATCH_CLICK_TO_COMPLETE or L.CLICK_TO_COMPLETE, style = "done" }
        elseif q.completionText then
            list[#list + 1] = { text = q.completionText, style = "done", check = true }
        elseif q.waypoint then
            list[#list + 1] = { text = q.waypoint, style = "done", check = true }
        else
            list[#list + 1] = { text = QUEST_WATCH_QUEST_READY or L.READY_FOR_TURN_IN, style = "done", check = true }
        end
        return list
    end
    if q.isFailed then
        list[#list + 1] = { text = FAILED or L.FAILED, style = "done", color = { 1, 0.25, 0.25 } }
        return list
    end
    if q.waypoint then
        local fmt = WAYPOINT_OBJECTIVE_FORMAT_OPTIONAL or "%s"
        list[#list + 1] = { text = fmt:format(q.waypoint) }
    end
    for _, o in ipairs(q.objectives) do
        if not o.done or cfg.get("showDoneObjectives") then list[#list + 1] = o end
    end
    if #q.objectives == 0 and q.overview and cfg.get("showOverview") then
        list[#list + 1] = { text = q.overview }
    end
    if q.money then
        local text = GetMoneyString and (GetMoneyString(q.money.have) .. " / " .. GetMoneyString(q.money.need))
            or (q.money.have .. " / " .. q.money.need)
        list[#list + 1] = { text = text }
    end
    return list
end

-- Quests Forever added (NewQuests.lua): above Classic's last id unless one of
-- its events, so later patches' quests count too.
local eventsAbove
function Rows.IsNewQuest(questID)
    if not eventsAbove then
        eventsAbove = {}
        for _, id in ipairs(ns.CLASSIC_EVENTS_ABOVE) do eventsAbove[id] = true end
    end
    return questID > ns.CLASSIC_LAST_QUEST and not eventsAbove[questID]
end

-- Teal like Forever's logo; the glyph is white line art tinted by the markup.
Rows.NEW_QUEST_MARK = "|T" .. Media.OwnIcon("Infinity") .. ":0:0:0:0:32:32:0:32:0:32:77:217:204|t"

-- The title text: "[34] Tiger Mastery", the level in its difficulty colour,
-- and the infinity sign behind a quest Forever added.
function Rows.TitleText(q, cfg)
    cfg = cfg or Rows.TRACKER
    local title = q.title
    if cfg.get("markNewQuests") and q.id and Rows.IsNewQuest(q.id) then
        title = title .. " " .. Rows.NEW_QUEST_MARK
    end
    if not cfg.get("showLevel") or not q.level or q.level <= 0 then return title end
    local level = "[" .. q.level .. "]"
    if cfg.onBanner then  -- the level colours read badly on the banner's red
        level = "|cff" .. hex(ns.Themes.HeaderInk(q.levelColor or { 1, 1, 1 })) .. level .. "|r"
    elseif cfg.get("levelColors") and q.levelColor then
        level = "|cff" .. hex(ns.Themes.TitleInk(q.levelColor)) .. level .. "|r"
    end
    return level .. " " .. title
end

-- Spoken's Play button (addon Spoken_Quests) on quests a voice pack voices.
-- Spoken's public API (Spoken:IsCompatible) has no tracker part; this uses the
-- functions its own tracker buttons call. Spoken's setting "Play in the
-- tracker" decides through ShowsTrackerButton.
local function placePlay(row, q, titleSize, right)
    local spoken, vo = rawget(_G, "Spoken"), rawget(_G, "VoiceOver")
    local ui = type(vo) == "table" and rawget(vo, "QuestOverlayUI")
    if type(spoken) ~= "table" or type(ui) ~= "table" then return 0 end
    if not (spoken:IsCompatible(1) and ui:ShowsTrackerButton(q.id)) then return 0 end
    if not row.play then
        local button = ui:MakePlayButton(row)
        -- Stop and replay like Spoken's own tracker buttons.
        button.setPlayState = ui.FollowQueue
        row.play = button
    end
    local button, size = row.play, titleSize + 4
    button:SetSize(size, size)
    button:SetFrameLevel(row:GetFrameLevel() + 2)
    button:ClearAllPoints()
    button:SetPoint("RIGHT", row, "TOPRIGHT", -right, -titleSize / 2)
    -- Bound once per quest, by our own note: rebinding drops the line it plays.
    if row.playQuest ~= q.id then
        row.playQuest = nil
        button.soundData = nil
        ui:BindPlayButton(button, q.id, q.title, "Forever Quest Log")
        row.playQuest = q.id
    end
    ui:SetPlayButtonState(button)
    button:Show()
    return size + 4
end

-- Lays out the row's Play button; returns the width it takes from the title.
-- Guarded as a whole: a changed Spoken only loses the button, never the row.
local function layoutPlay(row, q, titleSize, right)
    local ok, width = pcall(placePlay, row, q, titleSize, right)
    if ok and width > 0 then return width end
    if row.play then row.play:Hide() end
    return 0
end

-- quest or recipe row. Returns height and whether it wants an item button.
function Rows.LayoutQuest(row, q, width, index, cfg)
    cfg = cfg or Rows.TRACKER
    row.quest, row.recipe = q, nil
    local hasItem = cfg.get("showItems") and q.item ~= nil
    local x = cfg.get("showPOI") and Rows.POI_W or 0
    local colW = width - x - (hasItem and Rows.ITEM_W or 0)

    if cfg.get("showPOI") then
        row.poi:ClearAllPoints()
        -- Centred on the title's first line; the button itself is wider than
        -- the column (the scroll area leaves room to the left).
        row.poi:SetPoint("CENTER", row, "TOPLEFT", Rows.POI_W / 2 - 3, -cfg.get("titleSize") / 2)
        layoutPOI(row.poi, q)
        row.poi:Show()
    else
        row.poi:Hide()
    end

    local titleStyle = cfg.text("title")
    Media.ApplyText(row.title, titleStyle)
    row.titleColor = titleStyle.color
    local tagW = layoutTag(row.tag, cfg.get("showTags") and q.tag or nil, titleStyle)
    local playW = layoutPlay(row, q, titleStyle.size, hasItem and Rows.ITEM_W or 0)
    row.title:SetText(Rows.TitleText(q, cfg))
    local titleW = colW - playW - (tagW > 0 and (tagW + 6) or 0)
    row.title:SetWidth(0)
    local natural = row.title:GetStringWidth()
    row.title:SetWidth(math.max(30, math.min(natural + 1, titleW)))
    row.title:ClearAllPoints()
    row.title:SetPoint("TOPLEFT", row, "TOPLEFT", x, 0)
    if tagW > 0 then
        row.tag:ClearAllPoints()
        row.tag:SetPoint("LEFT", row.title, "TOPRIGHT", 6, -titleStyle.size / 2)
    end
    local y = row.title:GetStringHeight() + (cfg.titleGap or 0)

    local wanted = Rows.QuestLines(q, cfg)
    local pool = lines(row, #wanted)
    for i, o in ipairs(wanted) do
        y = y + LINE_GAP
        y = y + layoutLine(row, pool[i], o, x, y, colW, o.style, cfg)
    end
    if hasItem then y = math.max(y, ns.Items.SIZE) end
    row:SetSize(width, y)
    return y, hasItem
end

-- A tracked recipe: its name as the title, the reagents as objectives.
function Rows.LayoutRecipe(row, r, width, cfg)
    cfg = cfg or Rows.TRACKER
    row.quest, row.recipe = nil, r
    row.poi:Hide()
    row.tag:Hide()
    if row.play then row.play:Hide() end
    local titleStyle = cfg.text("title")
    Media.ApplyText(row.title, titleStyle)
    row.titleColor = titleStyle.color
    row.title:SetWidth(width)
    row.title:SetText(r.name)
    row.title:ClearAllPoints()
    row.title:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    local y = row.title:GetStringHeight()
    local pool = lines(row, #r.reagents)
    for i, o in ipairs(r.reagents) do
        y = y + LINE_GAP
        local line = { text = o.text, cur = o.cur, max = o.max, done = o.done, check = o.done }
        y = y + layoutLine(row, pool[i], line, 0, y, width, nil, cfg)
    end
    row:SetSize(width, y)
    return y
end

-- Task list entries ----------------------------------------------------------

local function newTaskRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:EnableMouse(true)
    row.hover = newHover(row)
    row:SetScript("OnClick", function(self, button)
        local id = self.task.itemID
        if button == "RightButton" then
            ns.TaskUI.EntryMenu(self, self.list, self.task)
        elseif id and IsModifiedClick("CHATLINK") then
            -- Blizzard's shift-click: into the open chat, else the auction house search.
            local link = select(2, C_Item.GetItemInfo(id))
            if link then HandleModifiedItemClick(link) end
        else
            ns.Tasks.Toggle(self.task)
        end
    end)
    row:SetScript("OnEnter", function(self)
        self.hover:Show()
        if self.task.itemID then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetItemByID(self.task.itemID)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function(self)
        self.hover:Hide()
        ns.Actions.Leave()
    end)
    return row
end

-- e: an entry of Tasks.Entries.
function Rows.LayoutTask(row, e, width)
    row.list, row.task = e.list, e.task
    local h = layoutLine(row, lines(row, 1)[1], e.line, 0, 0, width, nil, Rows.TRACKER)
    row:SetSize(width, h)
    return h
end

Rows.NewTaskRow = newTaskRow
Rows.NewZoneRow = newZoneRow
Rows.NewQuestRow = newQuestRow
