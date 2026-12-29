--[[---------------------------------------------------------------------------
Profiles.lua -- named profiles: position, size, look and behaviour of the
tracker.

Split like AceDB and Details! do it:

    ForeverQuestLogProfiles   account wide   the profiles themselves
    ForeverQuestLogChar       per character  which profile is active

A character stores only the NAME of its profile, so two characters can share
one profile: they point to the same entry, not to a copy.
-----------------------------------------------------------------------------]]

local ADDON, ns = ...
local L = ns.L

-- Every character starts on this one.
local DEFAULT = "Default"
ns.DEFAULT_PROFILE = DEFAULT

local ready = false

-- Deep copy. Profiles must not share sub tables, or a change to one would
-- silently change the profile it was copied from.
local function Copy(t)
    if type(t) ~= "table" then return t end
    local new = {}
    for k, v in pairs(t) do new[k] = Copy(v) end
    return new
end

local function Init()
    if ready then return end
    ready = true

    ns.freshInstall = ForeverQuestLogProfiles == nil
    ForeverQuestLogProfiles = ForeverQuestLogProfiles or {}
    ForeverQuestLogProfiles.profiles = ForeverQuestLogProfiles.profiles or {}
    ForeverQuestLogChar = ForeverQuestLogChar or {}

    local profiles, char = ForeverQuestLogProfiles.profiles, ForeverQuestLogChar
    if not char.active then
        char.active = DEFAULT
    end
    -- A new character, or its profile was deleted on another character:
    -- start from an empty profile (the defaults) rather than from nothing.
    if not profiles[char.active] then
        profiles[char.active] = {}
    end
end

-- The active profile's settings. Initialised lazily, so it does not matter
-- who asks first.
function ns.DB()
    Init()
    return ForeverQuestLogProfiles.profiles[ForeverQuestLogChar.active]
end

-- The settings of the active profile's themes not in use (Themes.lua):
-- theme id -> settings, plus the revision they were made under.
function ns.ThemeSets()
    Init()
    local all = ForeverQuestLogProfiles.themeSets
    if type(all) ~= "table" then
        all = {}
        ForeverQuestLogProfiles.themeSets = all
    end
    local name = ForeverQuestLogChar.active
    if type(all[name]) ~= "table" then all[name] = {} end
    return all[name]
end

-- A profile's theme sets go where its settings go (nil: dropped).
local function moveThemeSets(from, to)
    local all = ForeverQuestLogProfiles.themeSets
    if type(all) ~= "table" then return end
    if to then all[to] = Copy(all[from]) else all[from] = nil end
end

-- Account wide values outside the profiles (the language).
function ns.AccountDB()
    Init()
    return ForeverQuestLogProfiles
end

function ns.ActiveProfile()
    Init()
    return ForeverQuestLogChar.active
end

-- This character's view state, not part of any profile: collapsed tracker,
-- sections and zones, and the instance it is in.
function ns.CharState()
    Init()
    local state = ForeverQuestLogChar.state
    if type(state) ~= "table" then
        state = {}
        ForeverQuestLogChar.state = state
    end
    state.sections = state.sections or {}
    state.zones = state.zones or {}
    return state
end

-- Presets are profiles too, read-only: stored under "@" .. their id and
-- rebuilt from Settings.PRESETS when chosen and at every load, so changes
-- to them last only until the next reload. What is the player's own (lock,
-- position, minimap button) stays across rebuilds.
local PRESET_MARK = "@"
function ns.IsPreset(name) return type(name) == "string" and name:sub(1, 1) == PRESET_MARK end
function ns.PresetName(id) return PRESET_MARK .. id end
function ns.PresetId(name) return ns.IsPreset(name) and name:sub(2) or nil end

local OWN = { "locked", "point", "x", "y", "width", "height", "minimapShow", "minimapAngle",
    "mapPlaced", "mapPoint", "mapX", "mapY", "questDialogPlaced", "questDialogPoint", "questDialogX", "questDialogY",
    "focusLocked", "focusPoint", "focusX", "focusY", "focusWidth" }

local function buildPreset(preset, keepFrom)
    local t = Copy(preset.values)
    for _, k in ipairs(OWN) do
        if keepFrom and keepFrom[k] ~= nil then t[k] = Copy(keepFrom[k]) end
    end
    -- Values equal to the default need not be stored.
    local defaults = ns.Settings.DEFAULTS
    for k, v in pairs(t) do
        if type(v) ~= "table" and v == defaults[k] then t[k] = nil end
    end
    return t
end

-- Rebuilds every preset profile (keepFrom: where the player's own values
-- come from; each preset's own stored ones by default).
function ns.RebuildPresets(keepFrom)
    Init()
    if not (ns.Settings and ns.Settings.PRESETS) then return end
    local profiles = ForeverQuestLogProfiles.profiles
    for _, preset in ipairs(ns.Settings.PRESETS) do
        local name = PRESET_MARK .. preset.id
        profiles[name] = buildPreset(preset, keepFrom or profiles[name])
    end
end

-- The player's own profiles (sorted), then the presets in their order.
function ns.ProfileList()
    Init()
    local list = {}
    for name in pairs(ForeverQuestLogProfiles.profiles) do
        if not ns.IsPreset(name) then list[#list + 1] = name end
    end
    table.sort(list)
    for _, preset in ipairs((ns.Settings and ns.Settings.PRESETS) or {}) do
        list[#list + 1] = PRESET_MARK .. preset.id
    end
    return list
end

-- The player's own profiles only (the last one cannot be deleted).
function ns.OwnProfileCount()
    local n = 0
    for _, name in ipairs(ns.ProfileList()) do
        if not ns.IsPreset(name) then n = n + 1 end
    end
    return n
end

-- Another profile's theme replaced ours: the hub "Forever Themes" puts its
-- theme back on a following addon.
local function applyLook()
    -- Its theme sets may still be apart from before (HD merge), as at login.
    if ns.Themes then ns.Themes.Upgrade() end
    if ns.Settings then ns.Settings.Changed(nil) end
    LibForeverThemes.HubSync()
end

-- Switches to a profile. A name that does not exist yet is created from the
-- CURRENT settings, so "save as" is the same operation.
function ns.SwitchProfile(name)
    if type(name) ~= "string" or name == "" then return false end
    Init()
    if ns.IsPreset(name) then
        -- Fresh from the code; the player's own values come along from the
        -- profile being left when that is one of theirs.
        local id = ns.PresetId(name)
        local from = ns.DB()
        for _, preset in ipairs(ns.Settings.PRESETS) do
            if preset.id == id then
                ForeverQuestLogProfiles.profiles[name] = buildPreset(preset,
                    ns.IsPreset(ForeverQuestLogChar.active) and ForeverQuestLogProfiles.profiles[name] or from)
            end
        end
        if not ForeverQuestLogProfiles.profiles[name] then return false end
    elseif not ForeverQuestLogProfiles.profiles[name] then
        ForeverQuestLogProfiles.profiles[name] = Copy(ns.DB())
        moveThemeSets(ForeverQuestLogChar.active, name)
    end
    ForeverQuestLogChar.active = name
    applyLook()
    return true
end

-- settings as the profile `name`, and onto it (Suite.lua). A name in use is
-- refused unless replace says it is the caller's own.
function ns.PutProfile(name, settings, replace, sets)
    Init()
    local profiles = ForeverQuestLogProfiles.profiles
    if profiles[name] and not replace then return nil, "TAKEN" end
    profiles[name] = Copy(settings)
    ForeverQuestLogProfiles.themeSets = ForeverQuestLogProfiles.themeSets or {}
    ForeverQuestLogProfiles.themeSets[name] = Copy(sets)
    ForeverQuestLogChar.active = name
    applyLook()
    return true
end

-- Copies another profile into the active one; you stay on your own profile.
function ns.CopyProfileFrom(name)
    Init()
    local source = ForeverQuestLogProfiles.profiles[name]
    if not source or name == ForeverQuestLogChar.active then return false end
    ForeverQuestLogProfiles.profiles[ForeverQuestLogChar.active] = Copy(source)
    moveThemeSets(name, ForeverQuestLogChar.active)
    applyLook()
    return true
end

-- Deletes a profile. If it was the active one, the character falls back to
-- the default profile instead of pointing to nothing.
function ns.DeleteProfile(name)
    Init()
    if ns.IsPreset(name) then return false end   -- presets stay
    local profiles = ForeverQuestLogProfiles.profiles
    if not profiles[name] then return false end
    local wasActive = (ForeverQuestLogChar.active == name)
    profiles[name] = nil
    moveThemeSets(name, nil)
    if wasActive then
        profiles[DEFAULT] = profiles[DEFAULT] or {}
        ForeverQuestLogChar.active = DEFAULT
        applyLook()
    end
    return true
end

-- Tests only: forget the lazy start.
function ns.ResetProfileState() ready = false end

-- ---------------------------------------------------------------------------
-- The dialogs behind the two profile buttons in the options. Written after
-- Blizzard's own dialogs: `hasEditBox = 1` and `dialog:GetEditBox()`. Their
-- text is set when they open, so it follows the chosen language.
-- ---------------------------------------------------------------------------
-- The options window (Options/Window.lua) sets ns.RefreshOptions.
local function refreshOptions()
    if ns.RefreshOptions then pcall(ns.RefreshOptions) end
end

local function saveAs(name)
    if name and name ~= "" then
        ns.SwitchProfile(name)
        refreshOptions()
    end
end

if StaticPopupDialogs then
    StaticPopupDialogs["FOREVERQUESTLOG_PROFILE_NEW"] = {
        text = "",
        button1 = SAVE or "Save",
        button2 = CANCEL or "Cancel",
        hasEditBox = 1,
        maxLetters = 40,
        OnAccept = function(dialog)
            local box = dialog.GetEditBox and dialog:GetEditBox()
            saveAs(box and box:GetText())
        end,
        EditBoxOnEnterPressed = function(editBox)
            saveAs(editBox:GetText())
            editBox:GetParent():Hide()
        end,
        EditBoxOnEscapePressed = function(editBox) editBox:GetParent():Hide() end,
        timeout = 0, whileDead = true, hideOnEscape = true, exclusive = true,
    }

    StaticPopupDialogs["FOREVERQUESTLOG_PROFILE_DELETE"] = {
        text = "",
        button1 = DELETE or "Delete",
        button2 = CANCEL or "Cancel",
        OnAccept = function(_, name)
            ns.DeleteProfile(name)
            refreshOptions()
        end,
        timeout = 0, whileDead = true, hideOnEscape = true, exclusive = true,
    }
end

function ns.AskProfileName()
    if not StaticPopup_Show then return end
    StaticPopupDialogs["FOREVERQUESTLOG_PROFILE_NEW"].text = L.POPUP_PROFILE_NAME
    StaticPopup_Show("FOREVERQUESTLOG_PROFILE_NEW")
end

function ns.AskDeleteProfile()
    local name = ns.ActiveProfile()
    if ns.IsPreset(name) then
        if DEFAULT_CHAT_FRAME then
            DEFAULT_CHAT_FRAME:AddMessage("|cffffd100" .. L.ADDON_NAME .. ":|r " .. L.MSG_PRESET_NO_DELETE)
        end
        return
    end
    -- The last profile stays, or the character would have none.
    if ns.OwnProfileCount() <= 1 then
        if DEFAULT_CHAT_FRAME then
            DEFAULT_CHAT_FRAME:AddMessage("|cffffd100" .. L.ADDON_NAME .. ":|r " .. L.MSG_LAST_PROFILE)
        end
        return
    end
    if not StaticPopup_Show then return end
    StaticPopupDialogs["FOREVERQUESTLOG_PROFILE_DELETE"].text = L.POPUP_PROFILE_DELETE
    StaticPopup_Show("FOREVERQUESTLOG_PROFILE_DELETE", name, nil, name)
end
