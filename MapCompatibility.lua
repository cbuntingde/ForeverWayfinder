local ADDON, ns = ...

-- The Forever client may reject direct addon calls to OpenWorldMap.
-- Dispatch only through the native secure-call boundary when available.
-- This does not grant permissions or make protected operations safe in combat.
local Map = {}
ns.MapCompatibility = Map

function Map:InCombat()
    if type(InCombatLockdown) ~= "function" then return false end
    local ok, value = pcall(InCombatLockdown)
    return not ok or not ns.IsReadable(value) or value == true
end

-- The installed Forever provider also avoids opening or focusing native map
-- UI in gamepad mode. Check the actual input style only when exposed.
function Map:IsGamepadUI()
    local styles = Enum and Enum.InputDeviceInterfaceType
    local getStyle = C_InputInterfaceStyle and C_InputInterfaceStyle.GetCurrentStyle
    if not styles or type(getStyle) ~= "function" then return false end
    local ok, style = pcall(getStyle)
    local gamepad = ns.ReadField(styles, "Gamepad")
    if not ok or not ns.IsReadable(style) then return true end
    return gamepad ~= nil and style == gamepad
end

function Map:IsDisplayed(mapID)
    local frame = WorldMapFrame
    if not frame or type(frame.IsShown) ~= "function" then return false end
    local ok, shown = pcall(frame.IsShown, frame)
    if not ok or not ns.ReadableType(shown, "boolean") or not shown then return false end
    if mapID == nil then return true end
    if type(frame.GetMapID) ~= "function" then return false end
    local got, actual = pcall(frame.GetMapID, frame)
    return got and ns.ClassificationIsPositiveInteger(actual) and actual == mapID
end

-- A success means the requested map is actually visible, not merely that a
-- protected call returned without throwing. Never force Show/SetMapID on a refusal.
function Map:Open(mapID)
    if not ns.IsReadable(mapID) then return false, "Map selection is unavailable." end
    if mapID ~= nil and not ns.ClassificationIsPositiveInteger(mapID) then
        return false, "Invalid map selection."
    end
    if self:InCombat() then return false, "Cannot open the map during combat." end
    if self:IsDisplayed(mapID) then return true end
    if self:IsGamepadUI() then return false, "Open or select the world map manually in gamepad mode." end
    local opener = C_Map and C_Map.OpenWorldMap
    if type(opener) ~= "function" or type(securecallfunction) ~= "function" then
        return false, "Open the world map manually and select the requested area."
    end
    local ok, result = pcall(securecallfunction, opener, mapID)
    if ok and ns.IsReadable(result) and result ~= false and self:IsDisplayed(mapID) then return true end
    return false, "The client did not display the requested map. Open or select it manually and try again."
end
