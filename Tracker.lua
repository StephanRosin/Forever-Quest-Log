local ADDON, ns = ...
local L, Settings, Media, Rows, Items = ns.L, ns.Settings, ns.Media, ns.Rows, ns.Items
local Position = ns.Position
local S = Settings.Get

-- The tracker frame: a header bar with the buttons, a scrolling list of
-- rows, resize arrows in the four corners while unlocked. Ordinary
-- (insecure) frames only; the quest item buttons are separate (Items.lua).
local Tracker = {}
ns.Tracker = Tracker

local HEADER_H = 32
local BUTTON = 22
local BUTTON_TIGHT = 18  -- header buttons moved together when title and count need the room
local ACCENT = { 0.31, 0.76, 0.97 }          -- the options' blue: unlocked
local IDLE = { 0.73, 0.64, 0.48 }
local HOVER = { 1, 0.88, 0.54 }
local ON = { 1, 0.82, 0.29 }
local OFF = { 0.45, 0.42, 0.36 }
-- The header icons' colours: the theme's (Themes.Icons: its colour's accent, ink
-- on light paper), else the ones above (Classic).
local function icons() return ns.Themes.Icons() or {} end
local function idle() return icons().idle or IDLE end
local function accent() return icons().grip or ACCENT end
local WHEEL_STEP = 40
local GRIP = 12
local GRIP_IN = 5                          -- how far an arrow reaches into the frame: the header's empty margin
local GRIP_BRIGHT = { 0.72, 0.92, 1 }     -- the arrows under the cursor
local CORNERS = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }

local frame, header, scroll, child, grips, outline, readout, empty
local zoneRows, questRows, taskRows = {}, {}, {}
local refreshQueued, layoutPending = false, false
local resizing          -- the dragged corner and where everything started, while a grip is dragged
local lastShape         -- what the rows look like, to see whether combat may relayout
local content, view = 0, 0  -- the list's height and the part that shows
local chipRow = 0       -- the chip's own line under the header; 0 while it fits in it
local CHIP_ROW = 22

-- The header and, when the chip did not fit into it, the chip's line.
local function topHeight() return HEADER_H + chipRow end

local function screenSize()
    return UIParent:GetWidth(), UIParent:GetHeight()
end

local function state() return ns.CharState() end

-- Instances -----------------------------------------------------------------

-- The instance the player is in (a dungeon or raid), else nil.
function Tracker.Instance()
    local inside, kind = IsInInstance()
    if not inside or (kind ~= "party" and kind ~= "raid") then return nil end
    local name = GetInstanceInfo()
    return name, kind
end

-- Called on every PLAYER_ENTERING_WORLD: entering collapses once (when set)
-- and remembers how it was; leaving restores that. A /reload inside keeps
-- whatever the player chose there.
function Tracker.UpdateInstance()
    local st = state()
    local name = Tracker.Instance()
    if name and st.instance ~= name then
        -- From one instance straight into the next (group finder port): keep
        -- the state from outside, not the collapse of the first instance.
        local outside = st.instance == nil
        st.instance = name
        st.onlyHere = S("instanceOnlyHere")
        if S("instanceCollapse") then
            if outside then st.beforeInstance = st.collapsed and true or false end
            st.collapsed = true
        elseif outside then
            st.beforeInstance = nil
        end
    elseif not name and st.instance then
        st.instance, st.onlyHere = nil, nil
        if st.beforeInstance ~= nil then st.collapsed = st.beforeInstance end
        st.beforeInstance = nil
    end
end

-- Placement -----------------------------------------------------------------

local function verticalPoint() return S("grow") == "UP" and "BOTTOM" or "TOP" end

-- The saved point, with its vertical half following the grow direction.
-- The saved point, its vertical half following the grow direction. A
-- centred one (set by the X / Y sliders) has no side.
local function anchorPoint()
    local point = S("point")
    local h = point:find("LEFT") and "LEFT" or (point:find("RIGHT") and "RIGHT" or "")
    return verticalPoint() .. h, h
end
Tracker.VerticalPoint = verticalPoint

local function place()
    if frame.moving then return end
    local point = anchorPoint()
    local s = S("scale") / 100
    frame:SetScale(s)
    frame:ClearAllPoints()
    frame:SetPoint(point, UIParent, point, S("x") / s, S("y") / s)
end

-- After dragging: the point from the side of the screen the frame is on,
-- the offsets in UIParent units.
local function savePosition()
    local s = frame:GetScale()
    local left, right = frame:GetLeft() * s, frame:GetRight() * s
    local top, bottom = frame:GetTop() * s, frame:GetBottom() * s
    local sw, sh = screenSize()
    local h = ((left + right) / 2 < sw / 2) and "LEFT" or "RIGHT"
    local v = verticalPoint()
    local x = (h == "LEFT") and left or (right - sw)
    local y = (v == "TOP") and (top - sh) or bottom
    Settings.SetMany({ point = v .. h, x = math.floor(x + 0.5), y = math.floor(y + 0.5) })
end

local function canMove()
    return not S("locked") or IsControlKeyDown()
end

-- Header ----------------------------------------------------------------------

local function paint(button, color)
    button.icon:SetVertexColor(color[1], color[2], color[3])
end

local function buttonColor(b)
    if b.isActive and b.isActive() then return b.activeColor or icons().on or ON end
    if b.isActive then return icons().off or OFF end
    return idle()
end

local function headerButton(icon, tooltip, onClick, isActive)
    local b = CreateFrame("Button", nil, header)
    b:SetSize(BUTTON, BUTTON)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(14, 14)
    b.icon:SetPoint("CENTER")
    b.icon:SetTexture(Media.Icon(icon))
    b.iconName, b.tooltip, b.isActive = icon, tooltip, isActive
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", function(self, mouse) onClick(self, mouse) end)
    b:SetScript("OnEnter", function(self)
        paint(self, icons().hover or HOVER)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        local text = type(self.tooltip) == "function" and self.tooltip() or self.tooltip
        GameTooltip:SetText(text, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
        paint(self, buttonColor(self))
        GameTooltip:Hide()
    end)
    paint(b, buttonColor(b))
    return b
end

-- The instance chip: "This dungeon" / "All quests".
local function newChip()
    local chip = CreateFrame("Button", nil, header)
    chip:SetHeight(16)
    chip.text = chip:CreateFontString(nil, "OVERLAY")
    chip.text:SetPoint("CENTER", 0, 0)
    chip.edges = {}
    for i = 1, 4 do chip.edges[i] = chip:CreateTexture(nil, "ARTWORK") end
    chip.edges[1]:SetPoint("TOPLEFT"); chip.edges[1]:SetPoint("TOPRIGHT"); chip.edges[1]:SetHeight(1)
    chip.edges[2]:SetPoint("BOTTOMLEFT"); chip.edges[2]:SetPoint("BOTTOMRIGHT"); chip.edges[2]:SetHeight(1)
    chip.edges[3]:SetPoint("TOPLEFT"); chip.edges[3]:SetPoint("BOTTOMLEFT"); chip.edges[3]:SetWidth(1)
    chip.edges[4]:SetPoint("TOPRIGHT"); chip.edges[4]:SetPoint("BOTTOMRIGHT"); chip.edges[4]:SetWidth(1)
    chip.fill = chip:CreateTexture(nil, "BACKGROUND")
    chip.fill:SetAllPoints()
    chip:SetScript("OnClick", function()
        local st = state()
        st.onlyHere = not st.onlyHere
        st.collapsed = false
        Tracker.Refresh()
    end)
    chip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(L.TIP_ONLY_HERE, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    chip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return chip
end

-- Right after the count; when the header is too narrow for that, on a line
-- of its own under it, so it never covers the count or the buttons.
local function layoutChip()
    local chip = header.chip
    local st = state()
    chipRow = 0
    if not st.instance then
        chip:Hide()
        return
    end
    local on = st.onlyHere and true or false
    chip.text:SetFont(Media.FontPath(S("objectiveFont")), 11, "")
    chip.text:SetText(on and L.CHIP_THIS_DUNGEON or L.CHIP_ALL_QUESTS)
    local c = on and ACCENT or { 0.6, 0.57, 0.51 }
    chip.text:SetTextColor(c[1], c[2], c[3])
    for _, e in ipairs(chip.edges) do e:SetColorTexture(c[1], c[2], c[3], on and 0.6 or 0.35) end
    chip.fill:SetColorTexture(c[1], c[2], c[3], on and 0.12 or 0)
    local width = chip.text:GetStringWidth() + 14
    chip:SetWidth(width)

    local titleLeft = S("locked") and 10 or 26
    local countRight = titleLeft + header.title:GetStringWidth() + 6 + header.count:GetStringWidth()
    -- Six buttons from the right edge, 5 px in, 1 px apart.
    local buttonsLeft = S("width") - 5 - 6 * (header.buttonW or BUTTON) - 5
    chip:ClearAllPoints()
    if countRight + 8 + width + 4 <= buttonsLeft then
        chip:SetPoint("LEFT", header, "LEFT", countRight + 8, 0)
    else
        chip:SetPoint("TOPLEFT", header, "BOTTOMLEFT", titleLeft, -3)
        chipRow = CHIP_ROW
    end
    chip:Show()
end

local function toggleCollapse()
    local st = state()
    st.collapsed = not st.collapsed
    st.combatCollapsed = nil
    Tracker.Refresh()
end
Tracker.ToggleCollapse = toggleCollapse

local function createHeader()
    header = CreateFrame("Button", nil, frame)
    header:SetHeight(HEADER_H)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:RegisterForClicks("LeftButtonUp")
    header:EnableMouse(true)
    header.shine = header:CreateTexture(nil, "BACKGROUND", nil, 1)
    header.shine:SetAllPoints()
    header.shine:SetColorTexture(1, 1, 1, 1)
    header.shine:SetGradient("VERTICAL", CreateColor(1, 0.79, 0.19, 0), CreateColor(1, 0.79, 0.19, 0.10))
    header.line = header:CreateTexture(nil, "ARTWORK")
    header.line:SetHeight(1)
    header.line:SetPoint("BOTTOMLEFT")
    header.line:SetPoint("BOTTOMRIGHT")
    header.line:SetColorTexture(0.78, 0.59, 0.13, 0.45)

    header.grip = header:CreateTexture(nil, "OVERLAY")
    header.grip:SetSize(12, 12)
    header.grip:SetPoint("LEFT", 8, 0)
    header.grip:SetTexture(Media.Icon("Grip"))
    header.grip:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3])

    header.title = header:CreateFontString(nil, "OVERLAY")
    header.count = header:CreateFontString(nil, "OVERLAY")
    header.count:SetPoint("BOTTOMLEFT", header.title, "BOTTOMRIGHT", 6, 1)
    -- Hovering the count tells how many of the quests are tracked.
    header.countHover = CreateFrame("Frame", nil, header)
    header.countHover:SetAllPoints(header.count)
    header.countHover:EnableMouse(true)
    header.countHover:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(L.TIP_COUNT:format(self.inLog or 0, self.max or 0), 1, 1, 1)
        GameTooltip:AddLine(L.TIP_TRACKED:format(self.tracked or 0), nil, nil, nil, true)
        GameTooltip:Show()
    end)
    header.countHover:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Right to left.
    local collapse = headerButton("ChevronUp", function()
        return state().collapsed and L.TIP_EXPAND or L.TIP_COLLAPSE
    end, toggleCollapse)
    local options = headerButton("Gear", L.TIP_OPTIONS, function() ns.Window.Toggle() end)
    local lock = headerButton("Lock", function()
        return S("locked") and L.TIP_UNLOCK or L.TIP_LOCK
    end, function() Settings.SetLocked(not S("locked")) end)
    local nextSort = { WATCH = "LEVEL", LEVEL = "RECENT", RECENT = "WATCH" }
    local sort = headerButton("SortWatch", function()
        return L["TIP_SORT_" .. S("sortBy")] or L.TIP_SORT_WATCH
    end, function() Settings.Set("sortBy", nextSort[S("sortBy")] or "WATCH") end)
    local add = headerButton("Plus", L.OPT_TASK_NEW, function() ns.TaskUI.OpenNewList() end)
    local zones = headerButton("Zones", function()
        return S("groupByZone") and L.TIP_ZONES_ON or L.TIP_ZONES_OFF
    end, function() Settings.Set("groupByZone", not S("groupByZone")) end,
        function() return S("groupByZone") end)
    header.collapse, header.options, header.lock, header.sort, header.zones = collapse, options, lock, sort, zones
    header.add = add
    collapse:SetPoint("RIGHT", -5, 0)
    options:SetPoint("RIGHT", collapse, "LEFT", -1, 0)
    lock:SetPoint("RIGHT", options, "LEFT", -1, 0)
    sort:SetPoint("RIGHT", lock, "LEFT", -1, 0)
    zones:SetPoint("RIGHT", sort, "LEFT", -1, 0)
    add:SetPoint("RIGHT", zones, "LEFT", -1, 0)
    header.chip = newChip()

    -- Dragging the header moves the frame (unlocked, or with Ctrl).
    header:SetScript("OnMouseDown", function(_, mouse)
        if mouse == "LeftButton" and canMove() then
            frame:StartMoving()
            frame.moving = true
        end
    end)
    header:SetScript("OnMouseUp", function()
        if frame.moving then
            frame:StopMovingOrSizing()
            frame.moving = nil
            savePosition()
        end
    end)
end

function Tracker.HeaderButtons()
    return { header.collapse, header.options, header.lock, header.sort, header.zones, header.add }
end

-- The count reads like the quest log's: quests in the log / its maximum,
-- red when over it; the tracked number is in the tooltip.
local function layoutHeader(tracked)
    local inLog, max = ns.Data.LogCount()
    local unlocked = not S("locked")
    local headerStyle = Settings.TextStyle("header")
    headerStyle.color = ns.Themes.Accent(headerStyle.color)
    Media.ApplyText(header.title, headerStyle)
    header.title:SetText(L.HEADER_QUESTS)
    header.title:ClearAllPoints()
    -- Past a theme's wedge the grip (or, locked, the title) comes first.
    local indent = ns.Themes.TitleIndent(topHeight(), HEADER_H / 2)
    local gripX = indent > 0 and indent or 8
    -- Inside a material frame the header's middle is half its width lower;
    -- below a strip of stripes (Goblin's band.height) the room under it.
    local inset = ns.Themes.FrameInset(frame)
    local band = (ns.Themes.Spec(ns.Themes.Current()).art or {}).band
    local drop = -(inset + (inset > 0 and band and band.height or 0)) / 2
    local titleLeft = unlocked and gripX + 18 or (indent > 0 and indent or 10)
    header.title:SetPoint("LEFT", titleLeft, drop)
    header.grip:SetPoint("LEFT", gripX, drop)
    header.collapse:ClearAllPoints()
    header.collapse:SetPoint("RIGHT", -5 - inset, drop)
    local g = accent()
    header.grip:SetVertexColor(g[1], g[2], g[3])
    header.grip:SetShown(unlocked)
    local countStyle = Settings.TextStyle("objective")
    countStyle.size = math.max(8, S("headerSize") - 3)
    -- A theme keeps the objectives' colour and outline, made for its backdrop.
    if ns.Themes.Current() == ns.Themes.CLASSIC then
        countStyle.flag = S("countFlag")
        countStyle.color = { 0.56, 0.54, 0.5 }
    end
    countStyle.color = ns.Themes.HeaderInk(ns.Themes.OnPaper(countStyle.color))
    Media.ApplyText(header.count, countStyle)
    local full = max > 0 and inLog >= max
    header.count:SetText((full and "|cffff4040" or "") .. inLog .. " / " .. max .. (full and "|r" or ""))
    header.countHover.inLog, header.countHover.max, header.countHover.tracked = inLog, max, tracked
    -- Too narrow for title and count: the buttons move together, then the count shrinks, and only
    -- then buttons drop from the left (new list, zones, sort are in the options too).
    local function countRight()
        return titleLeft + header.title:GetStringWidth() + 6 + header.count:GetStringWidth() + 4
    end
    local function room(w, n) return S("width") - 5 - inset - n * (w + 1) end
    local w = countRight() <= room(BUTTON, 6) and BUTTON or BUTTON_TIGHT
    header.buttonW = w
    for _, b in ipairs(Tracker.HeaderButtons()) do b:SetWidth(w) end
    while countRight() > room(w, 6) and countStyle.size > 10 do  -- below 10 it is hard to read
        countStyle.size = countStyle.size - 1
        Media.ApplyText(header.count, countStyle)
    end
    local left = room(w, 3)
    for _, b in ipairs({ header.sort, header.zones, header.add }) do
        left = left - w - 1
        b:SetShown(countRight() <= left)
    end
    header.line:SetShown(S("headerLine") and not state().collapsed)
    header.shine:SetShown(S("headerShine"))
    -- The theme may draw its own icons (Media.Icon); the three below change with their state.
    for _, b in ipairs(Tracker.HeaderButtons()) do
        if b.iconName then b.icon:SetTexture(Media.Icon(b.iconName)) end
    end
    header.collapse.icon:SetTexture(Media.Icon(state().collapsed and "ChevronDown" or "ChevronUp"))
    header.lock.icon:SetTexture(Media.Icon(S("locked") and "Lock" or "Unlock"))
    header.lock.activeColor = accent()
    header.lock.isActive = function() return not S("locked") end
    local sortIcon = { LEVEL = "SortLevel", RECENT = "SortRecent" }
    header.sort.icon:SetTexture(Media.Icon(sortIcon[S("sortBy")] or "SortWatch"))
    for _, b in ipairs(Tracker.HeaderButtons()) do
        paint(b, b.isActive and buttonColor(b) or idle())
    end
    if not S("locked") then paint(header.lock, accent()) end
    layoutChip()
end

-- Background and border -------------------------------------------------------

-- With the mouse over it, the background can take another opacity (bgHover):
-- e.g. clear while playing, darker for reading.
local bgHovered = false
local function applyBackground()
    local alpha = (bgHovered and S("bgHover")) and S("bgHoverAlpha") or S("bgAlpha")
    Media.ApplyBackground(frame.bg, S("bgMode"), S("bgColor"), alpha / 100, S("bgTexture"))
end

local function applyLook()
    applyBackground()
    local w, h = frame:GetWidth(), frame:GetHeight()
    local radius = ns.Corners.Clamp(S("cornerRadius"), w, h)
    ns.Corners.Fit(frame.clip, frame, radius, { frame.bg, header.shine })
    local look = {
        style = S("borderStyle"), size = S("borderSize"), color = ns.Themes.Rim(S("borderColor")), radius = radius,
        edge = S("borderTexture"), edgeSize = S("borderEdgeSize"), bgExtend = S("bgExtend"),
        shadow = S("shadowEnabled"), shadowSize = S("shadowSize"), shadowAlpha = S("shadowAlpha") / 100,
    }
    local box = ns.Themes.ArtBox(frame)
    ns.Border.Draw(frame, box, look)
    -- The filigree only in the empty room below the list, never behind it.
    frame.themeWatermark = math.max(0, view - content)
    ns.Themes.DrawArt(frame, box, look, topHeight())
end

-- Unlocked: a blue outline, an arrow in each corner and the size below the frame.
local function layoutUnlocked()
    local unlocked = not S("locked")
    for _, e in ipairs(outline) do e:SetShown(unlocked) end
    for _, g in ipairs(grips) do
        g:SetShown(unlocked)
        paint(g, accent())
    end
    readout:SetShown(unlocked or resizing ~= nil)
    if not unlocked then return end
    local v = anchorPoint():find("TOP") and "BOTTOM" or "TOP"
    readout:ClearAllPoints()
    if v == "BOTTOM" then
        readout:SetPoint("TOP", frame, "BOTTOM", 0, -(GRIP + 4))
    else
        readout:SetPoint("BOTTOM", frame, "TOP", 0, GRIP + 4)
    end
    readout.text:SetText(("%d x %d  ·  %s"):format(S("width"), math.floor(frame:GetHeight() + 0.5), L.UNLOCKED_HINT))
    readout:SetWidth(readout.text:GetStringWidth() + 16)
end

-- Rows -------------------------------------------------------------------------

local function acquire(pool, n, make)
    local row = pool[n]
    if not row then
        row = make(child)
        pool[n] = row
    end
    row:Show()
    return row
end

local function release(pool, from)
    for i = from, #pool do pool[i]:Hide() end
end

-- Dragging tasks and lists -------------------------------------------------

-- A task moves within its list, a list among the lists. While dragging, a
-- line shows where it lands: above the row under the cursor's upper half.
local drag          -- { row, rows } while a row is dragged
local dropLine

local function isListHead(row) return row.onToggle == ns.Tasks.ToggleList end

-- The rows it can land among, top to bottom (the pools are in layout order;
-- a task row knows its pool: the tracker's or a note's).
local function dropRows(row)
    local found = {}
    if row.task then
        for _, r in ipairs(row.dragPool) do
            if r:IsShown() and r.list == row.list then found[#found + 1] = r end
        end
    else
        for _, r in ipairs(zoneRows) do
            if r:IsShown() and isListHead(r) then found[#found + 1] = r end
        end
    end
    return found
end

-- The row it goes in front of, nil for the end.
local function dropTarget()
    local y = select(2, GetCursorPosition()) / drag.row:GetEffectiveScale()
    for _, r in ipairs(drag.rows) do
        if y > (r:GetTop() + r:GetBottom()) / 2 then return r end
    end
end

-- The end of the lists is below the last list's tasks.
local function lastRow()
    if drag.row.task then return drag.rows[#drag.rows] end
    -- Lists move in the tracker only.
    local last = drag.rows[#drag.rows]
    for _, r in ipairs(taskRows) do
        if r:IsShown() and r.list == last.key then last = r end
    end
    return last
end

local function showDrop()
    local target = dropTarget()
    dropLine:ClearAllPoints()
    if target then
        dropLine:SetPoint("BOTTOMLEFT", target, "TOPLEFT", 0, 1)
        dropLine:SetPoint("BOTTOMRIGHT", target, "TOPRIGHT", 0, 1)
    else
        local last = lastRow()
        dropLine:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -1)
        dropLine:SetPoint("TOPRIGHT", last, "BOTTOMRIGHT", 0, -1)
    end
    dropLine:Show()
end

local function startDrag(row)
    if not (row.task or isListHead(row)) then return end
    drag = { row = row, rows = dropRows(row) }
    -- One line, on the frame of the rows being dragged (tracker or note).
    if not dropLine then
        dropLine = child:CreateTexture(nil, "OVERLAY")
        dropLine:SetHeight(2)
        dropLine:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    end
    dropLine:SetParent(row:GetParent())
    row:SetAlpha(0.5)
    row:SetScript("OnUpdate", showDrop)
end

local function stopDrag(row)
    if not drag or drag.row ~= row then return end
    row:SetScript("OnUpdate", nil)
    row:SetAlpha(1)
    dropLine:Hide()
    local target = dropTarget()
    drag = nil
    -- The mouse goes up over the row: no tick or toggle from this drag.
    row.dragEnded = GetTime()
    if row.task then
        ns.Tasks.MoveEntry(row.list, row.task, target and target.task)
    else
        ns.Tasks.MoveList(row.key, target and target.key)
    end
end
Tracker.StartDrag, Tracker.StopDrag = startDrag, stopDrag

-- Task rows and zone heads (only those of lists move) can be dragged; pool:
-- the rows a task row moves among.
local function draggable(make, pool)
    return function(parent)
        local row = make(parent)
        row.dragPool = pool
        row:RegisterForDrag("LeftButton")
        row:SetScript("OnDragStart", startDrag)
        row:SetScript("OnDragStop", stopDrag)
        local click = row:GetScript("OnClick")
        row:SetScript("OnClick", function(self, ...)
            if self.dragEnded == GetTime() then return end
            click(self, ...)
        end)
        return row
    end
end
local newZoneRow, newTaskRow = draggable(Rows.NewZoneRow), draggable(Rows.NewTaskRow, taskRows)
Tracker.Draggable = draggable

local function toggleZone(name)
    local zones = state().zones
    zones[name] = not zones[name] or nil
    Tracker.Refresh()
end

local function toggleSection(key)
    local sections = state().sections
    sections[key] = not sections[key] or nil
    Tracker.Refresh()
end

-- The task lists go on top; "this dungeon" is about the quests there only.
-- Quests without zone headers get one of their own, or they would read as
-- part of the last list.
local function withTaskLists(quests, st)
    local entries = st.instance and st.onlyHere and {} or ns.Tasks.Entries()
    if #entries == 0 then return quests end
    for _, e in ipairs(entries) do
        if e.kind == "list" then
            e.onAdd = function() ns.TaskUI.OpenAdd(e.list) end
            e.onMenu = function(owner) ns.TaskUI.ListMenu(owner, e.list) end
            e.onUndock = function() ns.Tasks.Undock(e.list) end
        end
    end
    local ungrouped = quests[1] and quests[1].kind == "quest"
    local collapsed = ungrouped and st.sections.quests and true or false
    if ungrouped then
        entries[#entries + 1] = { kind = "section", key = "quests", count = #quests, collapsed = collapsed, name = L.HEADER_QUESTS }
    end
    if not collapsed then
        for _, e in ipairs(quests) do entries[#entries + 1] = e end
    end
    return entries
end

-- In a dungeon its own chip decides; outside, "only the current zone".
local function onlyZone(st)
    if st.instance then return st.onlyHere and st.instance or nil end
    return S("currentZoneOnly") and GetRealZoneText and GetRealZoneText() or nil
end

-- The entries to draw: the task lists, quests (grouped / sorted), then the
-- recipes under their own header.
function Tracker.Entries(quests, recipes)
    local st = state()
    local entries = ns.Sort.Build(quests, {
        sortBy = S("sortBy"),
        groupByZone = S("groupByZone"),
        currentZoneFirst = S("currentZoneFirst"),
        currentZone = GetRealZoneText and GetRealZoneText() or nil,
        collapsedZones = st.zones,
        onlyZone = onlyZone(st),
        hideComplete = S("hideCompleteQuests"),
    })
    entries = withTaskLists(entries, st)
    if #recipes > 0 then
        local collapsed = st.sections.recipes and true or false
        entries[#entries + 1] = { kind = "section", key = "recipes", count = #recipes, collapsed = collapsed,
            name = PROFESSIONS_TRACKER_HEADER_PROFESSION or L.SECTION_RECIPES }
        if not collapsed then
            for _, r in ipairs(recipes) do entries[#entries + 1] = { kind = "recipe", recipe = r } end
        end
    end
    return entries
end

-- What the rows are: kinds and ids in order. In combat with item buttons
-- showing, rows may only change their texts, not move (the buttons cannot
-- follow); a new shape waits for the end of combat.
local function shapeOf(entries)
    local parts = {}
    for _, e in ipairs(entries) do
        if e.kind == "quest" then
            local q = e.quest
            local done = {}
            for _, line in ipairs(Rows.QuestLines(q)) do done[#done + 1] = line.done and "1" or "0" end
            parts[#parts + 1] = "q" .. q.id .. (q.isComplete and "c" or "") .. table.concat(done)
        elseif e.kind == "recipe" then
            parts[#parts + 1] = "r" .. e.recipe.id
        elseif e.kind == "task" then
            parts[#parts + 1] = "t" .. e.line.text .. (e.line.done and "1" or "0")
        else
            parts[#parts + 1] = e.kind .. (e.name or "") .. (e.collapsed and "-" or "+")
        end
    end
    return table.concat(parts, ",")
end

-- Places the item buttons at their rows (out of combat), only for rows the
-- scroll area shows.
local function placeItems(itemRows)
    if InCombatLockdown() then return end
    local wanted = {}
    if frame:IsShown() and not state().collapsed then
        local us = UIParent:GetEffectiveScale()
        local top, bottom = scroll:GetTop(), scroll:GetBottom()
        for _, row in ipairs(itemRows) do
            local rTop = row:GetTop()
            if rTop and top and rTop <= top + 1 and rTop - Items.SIZE >= bottom - 1 then
                local es = row:GetEffectiveScale()
                wanted[#wanted + 1] = {
                    item = row.quest.item,
                    x = row:GetRight() * es / us,
                    y = rTop * es / us,
                    scale = frame:GetScale(),
                }
            end
        end
    end
    Items.Place(wanted)
end

local itemRows = {}
local recentMemory = {}
local layoutVisible, hiddenByRules = false, false
local applyVisibility

function Tracker.Layout()
    if not frame then return end
    Tracker.queued = false
    ns.Blizzard.Check()
    ns.Notes.Layout()  -- item counts in the undocked lists follow the same events
    local quests = ns.Data.Quests()
    ns.Sort.Stamp(quests, recentMemory)
    Tracker.hasTimedQuest = false
    for _, q in ipairs(quests) do
        if q.timeLeft then Tracker.hasTimedQuest = true end
    end
    local recipes = S("showRecipes") and ns.Data.Recipes() or {}
    local entries = Tracker.Entries(quests, recipes)
    local st = state()

    local shape = shapeOf(entries)
    if InCombatLockdown() and Items.Count() > 0 and shape ~= lastShape and not st.collapsed then
        -- The list keeps showing the state from before until combat ends;
        -- clicks already act on the current quest data.
        layoutPending = true
        for _, row in ipairs(questRows) do
            if row:IsShown() and row.quest then
                for _, q in ipairs(quests) do
                    if q.id == row.quest.id then row.quest = q end
                end
            end
        end
        return
    end
    lastShape = shape

    local width = S("width")
    local pad = S("padding")
    frame:SetWidth(width)
    layoutHeader(#quests)

    local inner = width - 2 * pad
    -- The scroll area reaches to the frame's left edge and up to the header,
    -- so map buttons (wider than their column, with a glow when focused) are
    -- not cut off; the rows start `pad` in.
    child:SetWidth(inner + pad)
    local y, nz, nq, nt = pad, 0, 0, 0
    itemRows = {}
    local index = 0
    for i, e in ipairs(entries) do
        local row, h
        if e.kind == "zone" or e.kind == "section" or e.kind == "list" then
            nz = nz + 1
            row = acquire(zoneRows, nz, newZoneRow)
            if e.kind == "zone" then
                h = Rows.LayoutZone(row, e, inner, e.name, toggleZone)
            elseif e.kind == "list" then
                h = Rows.LayoutZone(row, e, inner, e.list, ns.Tasks.ToggleList)
            else
                h = Rows.LayoutZone(row, e, inner, e.key, toggleSection)
            end
            if i > 1 then y = y + 4 end
        elseif e.kind == "task" then
            nt = nt + 1
            row = acquire(taskRows, nt, newTaskRow)
            h = Rows.LayoutTask(row, e, inner)
            if i > 1 then y = y + S("questSpacing") end
        else
            nq = nq + 1
            row = acquire(questRows, nq, Rows.NewQuestRow)
            local wantsItem
            if e.kind == "quest" then
                index = index + 1
                h, wantsItem = Rows.LayoutQuest(row, e.quest, inner, index)
            else
                h = Rows.LayoutRecipe(row, e.recipe, inner)
            end
            if wantsItem then itemRows[#itemRows + 1] = row end
            if i > 1 then y = y + S("questSpacing") end
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", child, "TOPLEFT", pad, -y)
        y = y + h
    end
    release(zoneRows, nz + 1)
    release(questRows, nq + 1)
    release(taskRows, nt + 1)

    local unlocked = not S("locked")
    empty:SetShown(#entries == 0)
    if #entries == 0 then y = pad + 20 end
    child:SetHeight(math.max(1, y))

    scroll:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -chipRow)
    local bodyMax = S("height") - topHeight() - pad
    local body = (S("fitContent") and not resizing) and math.min(y, bodyMax) or bodyMax
    if st.collapsed then
        scroll:Hide()
        frame:SetHeight(topHeight())
    else
        scroll:Show()
        frame:SetHeight(topHeight() + pad + math.max(body, 20))
    end
    content, view = y, math.max(body, 20)
    local range = math.max(0, y - body)
    if (scroll:GetVerticalScroll() or 0) > range then scroll:SetVerticalScroll(range) end
    Tracker.UpdateScrollbar()

    -- Nothing tracked and locked: out of the way, as Blizzard's tracker.
    -- Unlocked always shows, so a hidden frame can be found again.
    local hasContent = #entries > 0 or (st.instance and st.onlyHere and #quests > 0)
    layoutVisible = unlocked or (hasContent and not (st.collapsed and Settings.CollapsedHeader() == "HIDE"))
    hiddenByRules = Tracker.HiddenByRules()
    applyVisibility()
    place()
    applyLook()
    layoutUnlocked()
    placeItems(itemRows)
    Tracker.UpdateAlpha()
    layoutPending = false
end

-- Many events come in bursts: one layout on the next frame.
-- Tracker and focus frame, which share the quest rows.
function Tracker.RefreshAll()
    Tracker.Refresh()
    ns.Focus.Refresh()
end

function Tracker.Refresh()
    if not frame or Tracker.queued then return end
    Tracker.queued = true
    C_Timer.After(0, Tracker.Layout)
end

-- Scrolling -------------------------------------------------------------------

-- From the layout's own numbers (content and visible height, set in
-- Layout), not the frames' measured heights: those are snapped to pixels,
-- and the leftover pixel or two showed a bar almost as tall as the list
-- with nothing to scroll.
function Tracker.UpdateScrollbar()
    local thumb = frame.thumb
    local range = content - view
    if range < 2 or view <= 0 or state().collapsed or not S("showScrollbar") then
        thumb:Hide(); frame.grip:Hide(); return
    end
    local thumbH = math.max(16, view * view / (view + range))
    thumb:SetHeight(thumbH)
    thumb:ClearAllPoints()
    thumb:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", S("padding") - 3, -(view - thumbH) * (scroll:GetVerticalScroll() or 0) / range)
    thumb:Show()
    frame.grip:Show()
end

local function scrollTo(v)
    -- Item buttons cannot follow in combat.
    if InCombatLockdown() and Items.Count() > 0 then return end
    scroll:SetVerticalScroll(math.max(0, math.min(math.max(0, content - view), v)))
    Tracker.UpdateScrollbar()
    placeItems(itemRows)
end

local function onWheel(_, delta)
    scrollTo((scroll:GetVerticalScroll() or 0) - delta * WHEEL_STEP)
end

-- The thumb can be dragged as well (reported: a broken mouse wheel). The grip
-- lies over the thin bar, wider so it can be caught; the bar widens under it.
local function gripY() return select(2, GetCursorPosition()) / frame.grip:GetEffectiveScale() end

local function followGrip(grip)
    local free = view - frame.thumb:GetHeight()
    if free > 0 then scrollTo(grip.startScroll + (grip.startY - gripY()) * (content - view) / free) end
end

local function createGrip()
    local grip = CreateFrame("Button", nil, frame)
    grip:SetFrameLevel(frame:GetFrameLevel() + 20)
    grip:SetPoint("TOPRIGHT", frame.thumb, "TOPRIGHT", 3, 0)
    grip:SetPoint("BOTTOMRIGHT", frame.thumb, "BOTTOMRIGHT", 3, 0)
    grip:SetWidth(9)
    local function wide(on) frame.thumb:SetWidth((on or grip.startY) and 4 or 2) end
    grip:SetScript("OnEnter", function() wide(true) end)
    grip:SetScript("OnLeave", function() wide(false) end)
    grip:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        self.startY, self.startScroll = gripY(), scroll:GetVerticalScroll() or 0
        self:SetScript("OnUpdate", followGrip)
    end)
    grip:SetScript("OnMouseUp", function(self)
        self.startY = nil
        self:SetScript("OnUpdate", nil)
        wide(self:IsMouseOver())
    end)
    grip:EnableMouseWheel(true)
    grip:SetScript("OnMouseWheel", onWheel)
    grip:Hide()
    frame.grip = grip
end

-- Resizing ------------------------------------------------------------------

local function cursor()
    local x, y = GetCursorPosition()
    local s = UIParent:GetEffectiveScale()
    return x / s, y / s
end

-- Where the frame sits for a size, the corner opposite the dragged one fixed:
-- the saved point is that fixed side (left or right) and the grow direction's
-- edge; x / y are the edge's distance in UIParent units, as savePosition has them.
local function resizedPlacement(r, w, h)
    local s = r.scale
    local sw, sh = screenSize()
    local fixedLeft = r.corner:find("RIGHT") ~= nil
    local fixedTop = r.corner:find("BOTTOM") ~= nil
    local top = fixedTop and r.top or (r.bottom + h * s)
    local bottom = fixedTop and (r.top - h * s) or r.bottom
    local v = verticalPoint()
    return {
        point = v .. (fixedLeft and "LEFT" or "RIGHT"),
        x = fixedLeft and r.left or (r.right - sw),
        y = (v == "TOP") and (top - sh) or bottom,
        vertical = v,
        edge = (v == "TOP") and top or bottom,
    }
end

local function stopResizing()
    for _, g in ipairs(grips) do g:SetScript("OnUpdate", nil) end
end

local function onResizeUpdate()
    if not resizing then return end
    -- A button released outside the grip may not reach OnMouseUp.
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then Tracker.FinishResize(); return end
    local x, y = cursor()
    local s = resizing.scale
    local dx, dy = (x - resizing.x0) / s, (y - resizing.y0) / s
    local w = resizing.w0 + (resizing.corner:find("RIGHT") and dx or -dx)
    local h = resizing.h0 + (resizing.corner:find("TOP") and dy or -dy)
    local r1, r2 = Settings.RANGES.width, Settings.RANGES.height
    w = math.max(r1[1], math.min(r1[2], math.floor(w + 0.5)))
    h = math.max(r2[1], math.min(r2[2], math.floor(h + 0.5)))
    if w ~= resizing.w or h ~= resizing.h then
        resizing.w, resizing.h = w, h
        local p, db = resizedPlacement(resizing, w, h), ns.DB()
        db.width, db.height, db.point, db.x, db.y = w, h, p.point, p.x, p.y
        Tracker.Layout()
    end
end

-- The drop: written once through Position.Write, so the fixed corner stays
-- where it was. Dragged vertically with fitContent on, the height the player
-- chose wins (fitContent off); a width-only drag leaves fitContent alone.
function Tracker.FinishResize()
    stopResizing()
    local r = resizing
    if not r then return end
    resizing = nil
    if r.w == nil then return end     -- a click without a drag changes nothing
    local w, h = r.w, r.h
    local extra = { width = w, height = h }
    if S("fitContent") and math.abs(h - r.h0) > 2 then extra.fitContent = false end
    local p = resizedPlacement(r, w, h)
    extra.point = p.point
    Position.Write({ point = "point", x = "x", y = "y" }, p.vertical, p.x, p.edge - select(2, screenSize()), extra)
end

local function startResizing(grip)
    -- Moved out of the way of the frame's own anchor: the rectangle on screen.
    local s = frame:GetScale()
    local left, right = frame:GetLeft(), frame:GetRight()
    local top, bottom = frame:GetTop(), frame:GetBottom()
    if not (left and top) then return end
    local x, y = cursor()
    resizing = {
        corner = grip.corner, scale = s, x0 = x, y0 = y,
        left = left * s, right = right * s, top = top * s, bottom = bottom * s,
        w0 = S("width"),
        h0 = math.max(Settings.RANGES.height[1], math.min(Settings.RANGES.height[2], math.floor(frame:GetHeight() + 0.5))),
    }
    grip:SetScript("OnUpdate", onResizeUpdate)
end

local function createGrips()
    grips = {}
    for _, corner in ipairs(CORNERS) do
        local grip = CreateFrame("Button", nil, frame)
        grip.corner = corner
        grip:SetSize(GRIP, GRIP)
        grip:SetFrameLevel(frame:GetFrameLevel() + 20)
        grip.icon = grip:CreateTexture(nil, "OVERLAY")
        grip.icon:SetAllPoints()
        grip.icon:SetTexture(Media.Icon("ArrowCorner"))
        grip.icon:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3])
        -- The icon points to the top right; mirrored for the other corners.
        local flipX, flipY = corner:find("LEFT") ~= nil, corner:find("BOTTOM") ~= nil
        grip.icon:SetTexCoord(flipX and 1 or 0, flipX and 0 or 1, flipY and 1 or 0, flipY and 0 or 1)
        -- Mostly outside the corner; the part inside stays in the 5px margin
        -- around the header buttons, so it covers neither them nor their clicks.
        local inner = (flipY and "TOP" or "BOTTOM") .. (flipX and "RIGHT" or "LEFT")
        grip:SetPoint(inner, frame, corner, flipX and GRIP_IN or -GRIP_IN, flipY and GRIP_IN or -GRIP_IN)
        grip:SetScript("OnMouseDown", function(self, button)
            if button == nil or button == "LeftButton" then startResizing(self) end
        end)
        grip:SetScript("OnMouseUp", function(_, button)
            if button == nil or button == "LeftButton" then Tracker.FinishResize() end
        end)
        grip:SetScript("OnEnter", function(self)
            paint(self, icons().grip and icons().hover or GRIP_BRIGHT)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText(L.TIP_RESIZE, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        grip:SetScript("OnLeave", function(self)
            paint(self, accent())
            GameTooltip:Hide()
        end)
        grips[#grips + 1] = grip
    end
end

-- Fading --------------------------------------------------------------------

function Tracker.UpdateAlpha()
    if not frame then return end
    local hovered = frame:IsMouseOver() and true or false
    local collapsed = state().collapsed
    local alpha = 1
    if S("locked") and not hovered and not (frame.moving or resizing) then
        -- A transparent header still receives mouse-over and can be expanded.
        local hoverOnly = collapsed and Settings.CollapsedHeader() == "HOVER"
        alpha = hoverOnly and 0 or S("fadeAlpha") / 100
    end
    frame:SetAlpha(alpha)
    if hovered ~= bgHovered then
        bgHovered = hovered
        if S("bgHover") then applyBackground() end
    end
    Items.SetAlpha((collapsed or not frame:IsShown()) and 0 or alpha)
    -- Hidden buttons stay clickable: the mouse over one is over the tracker,
    -- which shows them.
    local icons = (S("headerIcons") ~= "HOVER" or hovered or frame.moving or resizing) and 1 or 0
    for _, b in ipairs(Tracker.HeaderButtons()) do b:SetAlpha(icons) end
end

local elapsedSince, timerSince = 0, 0
local function onUpdate(_, elapsed)
    -- Timed quests count down: redraw once a second, only while one is listed.
    timerSince = timerSince + elapsed
    if timerSince >= 1 then
        timerSince = 0
        if Tracker.hasTimedQuest then
            Tracker.Refresh()
            ns.Focus.Refresh()
        end
    end
    elapsedSince = elapsedSince + elapsed
    if elapsedSince < 0.1 then return end
    elapsedSince = 0
    Tracker.UpdateAlpha()
end

-- Building --------------------------------------------------------------------

local function createOutline()
    outline = {}
    for i = 1, 4 do
        local t = frame:CreateTexture(nil, "OVERLAY", nil, 7)
        t:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.85)
        outline[i] = t
    end
    local o = 5
    outline[1]:SetPoint("TOPLEFT", -o, o); outline[1]:SetPoint("TOPRIGHT", o, o); outline[1]:SetHeight(1)
    outline[2]:SetPoint("BOTTOMLEFT", -o, -o); outline[2]:SetPoint("BOTTOMRIGHT", o, -o); outline[2]:SetHeight(1)
    outline[3]:SetPoint("TOPLEFT", -o, o); outline[3]:SetPoint("BOTTOMLEFT", -o, -o); outline[3]:SetWidth(1)
    outline[4]:SetPoint("TOPRIGHT", o, o); outline[4]:SetPoint("BOTTOMRIGHT", o, -o); outline[4]:SetWidth(1)

    readout = CreateFrame("Frame", nil, frame)
    readout:SetHeight(18)
    local bg = readout:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.04, 0.055, 0.07, 0.9)
    readout.text = readout:CreateFontString(nil, "OVERLAY")
    readout.text:SetFont(Media.FontPath("Arial Narrow"), 12, "")
    readout.text:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
    readout.text:SetPoint("CENTER")
end

function Tracker.Build()
    if frame or S("useBlizzard") then return end
    frame = CreateFrame("Frame", "ForeverQuestLogFrame", UIParent)
    frame:SetFrameStrata("LOW")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    -- The position is ours (Settings); the client's layout cache stays out.
    if frame.SetDontSavePosition then frame:SetDontSavePosition(true) end
    frame:SetSize(S("width"), S("height"))
    frame.bg = frame:CreateTexture(nil, "BACKGROUND")
    frame.bg:SetAllPoints()
    frame.clip = {}
    createHeader()
    scroll = CreateFrame("ScrollFrame", "ForeverQuestLogScroll", frame)
    scroll:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -S("padding"), S("padding"))
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", onWheel)
    child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    frame.thumb = frame:CreateTexture(nil, "OVERLAY")
    frame.thumb:SetWidth(2)
    frame.thumb:SetColorTexture(0.55, 0.41, 0.1, 0.9)
    createGrip()
    empty = child:CreateFontString(nil, "OVERLAY")
    empty:SetPoint("TOPLEFT", S("padding"), -S("padding"))
    empty:SetFont(Media.FontPath("Arial Narrow"), 13, "")
    empty:SetTextColor(0.6, 0.58, 0.54)
    empty:SetText(L.EMPTY)
    createGrips()
    createOutline()
    frame:SetScript("OnUpdate", onUpdate)
    Tracker.frame = frame
    Tracker.UpdateInstance()
    Tracker.Layout()
end

-- Re-anchors the scroll area when the padding changes.
local function applyPadding()
    if not scroll then return end
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -chipRow)
    scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -S("padding"), S("padding"))
end

Settings.OnChange(function(key)
    if not frame then return end
    if key == nil or key == "padding" then applyPadding() end
    if key == "minimapShow" or key == "minimapAngle" then return end
    Tracker.Refresh()
end)

-- Visibility rules ------------------------------------------------------------

-- Checkbox -> macro condition. Several conditions in a row match when any does.
Tracker.HIDE_RULES = {
    { "hideInCombat", "[combat]" }, { "hideOutOfCombat", "[nocombat]" },
    { "hideWithTarget", "[@target,exists]" }, { "hideWithoutTarget", "[@target,noexists]" },
    { "hideInGroup", "[group]" }, { "hideSolo", "[nogroup]" },
}
local RULE_CHECK = 0.1  -- seconds between checks; conditions like [mounted] have no event of their own

-- The rules as one macro text, "" without any: the checked conditions hide,
-- then the player's own text. Own conditions without "hide"/"show" hide too.
function Tracker.HideMacro()
    local conds = ""
    for _, rule in ipairs(Tracker.HIDE_RULES) do
        if S(rule[1]) then conds = conds .. rule[2] end
    end
    local own = (S("hideConditions") or ""):match("^%s*(.-)%s*$")
    if own ~= "" and not (own:find("hide") or own:find("show")) then own = own .. " hide" end
    if conds == "" then return own end
    return conds .. " hide" .. (own ~= "" and "; " .. own or "")
end

function Tracker.HiddenByRules()
    local macro = Tracker.HideMacro()
    return macro ~= "" and SecureCmdOptionParse(macro) == "hide"
end

-- The tracker is an ordinary frame (Items.lua keeps the secure buttons
-- apart), so showing and hiding works in combat; the buttons only fade.
function applyVisibility()
    frame:SetShown(layoutVisible and (not S("locked") or not hiddenByRules))
    Tracker.UpdateAlpha()
end

local function checkRules()
    if not frame then return end
    local hidden = Tracker.HiddenByRules()
    if hidden == hiddenByRules then return end
    hiddenByRules = hidden
    -- Out of combat the layout also takes the item buttons away.
    if InCombatLockdown() then applyVisibility() else Tracker.Refresh() end
end

-- Events ----------------------------------------------------------------------

local REFRESH_EVENTS = {
    "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "QUEST_AUTOCOMPLETE", "SUPER_TRACKING_CHANGED",
    "QUEST_TURNED_IN", "QUEST_POI_UPDATE", "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "PLAYER_MONEY",
    "TRACKED_RECIPE_UPDATE", "BAG_UPDATE_DELAYED", "CURRENCY_DISPLAY_UPDATE",
    "UNIT_QUEST_LOG_CHANGED", "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED", "PLAYER_LEVEL_UP",
}
for _, event in ipairs(REFRESH_EVENTS) do ns.On(event, function() Tracker.Refresh() end) end
-- Only the items the list waits for (Data.Awaited), not every item loaded.
ns.On("GET_ITEM_INFO_RECEIVED", function(_, itemID)
    if ns.Data.Awaited(itemID) then Tracker.Refresh() end
end)

ns.On("PLAYER_LOGIN", function()
    ns.RebuildPresets()
    ns.Themes.Upgrade()
    Tracker.Build()
    C_Timer.NewTicker(RULE_CHECK, checkRules)
    -- Spoken loads its voice packs after entering the world; until then no
    -- quest is voiced and the rows drawn so far carry no Play button.
    local spoken = rawget(_G, "Spoken")
    if type(spoken) == "table" and spoken.RegisterCallback then
        pcall(spoken.RegisterCallback, spoken, "VOICE_PACKS_LOADED", Tracker.RefreshAll)
    end
end)

ns.On("PLAYER_ENTERING_WORLD", function()
    if not frame then return end
    Tracker.UpdateInstance()
    Tracker.Refresh()
end)

-- Combat: collapse when set (still allowed here: the lockdown starts after
-- this event), and catch up on what waited.
ns.On("PLAYER_REGEN_DISABLED", function()
    if not frame then return end
    local st = state()
    if S("combatCollapse") and not st.collapsed then
        st.collapsed, st.combatCollapsed = true, true
        Tracker.Layout()
    end
end)

ns.On("PLAYER_REGEN_ENABLED", function()
    if not frame then return end
    local st = state()
    if st.combatCollapsed then
        st.collapsed, st.combatCollapsed = false, nil
    end
    lastShape = nil
    Tracker.Layout()
end)

function Tracker.IsLayoutPending() return layoutPending end


-- Right under the minimap, its right edges in line.
function Tracker.SnapBelowMinimap()
    local map = _G.Minimap
    if not (map and map:GetRight()) then return end
    local scale = map:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local sw, sh = screenSize()
    local right, bottom = map:GetRight() * scale, map:GetBottom() * scale
    Settings.SetMany({ point = "TOPRIGHT", grow = "DOWN", x = math.floor(right - sw + 0.5), y = math.floor(bottom - sh - 16 + 0.5) })
end
