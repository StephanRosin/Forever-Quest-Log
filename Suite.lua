local ADDON, ns = ...

-- This character's settings as one table, out and in again, for the suite
-- addon Forever UI, which knows us by this global. Our own storage stays
-- where it is; without the suite nothing here runs. Tested against the
-- suite: ForeverUI/tests/stories.lua.
local api = {}
_G[ADDON] = api

-- Raised when the table's shape changes.
local FORMAT = 1

function api.SuiteProfile() return ns.ActiveProfile() end

-- "NEW": this account had no settings of ours before this login.
function api.SettingsState() return ns.freshInstall and "NEW" or "EXISTING" end

-- Copies: the active profile and its themes' settings. The name is there to read only.
function api.ExportSettings()
    return CopyTable({ format = FORMAT, profileName = ns.ActiveProfile(), profile = ns.DB(), themeSets = ns.ThemeSets() })
end

-- Exported settings onto this character at once, as the profile `name`: no
-- other profile is written, one that exists only with replace. true, or nil
-- and why not, with nothing changed.
function api.ApplySettings(data, name, replace)
    if type(data) ~= "table" or data.format ~= FORMAT or type(data.profile) ~= "table" or type(data.themeSets) ~= "table" then
        return nil, "FORMAT"
    end
    if InCombatLockdown() then return nil, "COMBAT" end
    return ns.PutProfile(name, data.profile, replace, data.themeSets)
end

function api.DockFrame()
    local range = ns.Settings.RANGES.width
    return ns.Tracker.frame, 0, range[1], range[2]
end

function api.DockPlace(_, right, top, width)
    local frame = ns.Tracker.frame
    if not frame or InCombatLockdown() then return end
    local scale = ns.Settings.Get("scale") / 100
    local up = ns.Tracker.VerticalPoint() == "BOTTOM"
    ns.Settings.SetMany({
        point = up and "BOTTOMRIGHT" or "TOPRIGHT",
        x = right - UIParent:GetWidth(),
        y = top - (up and frame:GetHeight() * scale or UIParent:GetHeight()),
        width = width and width / scale,
    })
end

function api.DockHeight(height)
    if height and not InCombatLockdown() then ns.Settings.Set("height", height) end
    return ns.Settings.Get("height")
end
