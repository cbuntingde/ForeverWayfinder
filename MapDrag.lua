local ADDON, ns = ...

-- Blizzard's map canvas pans on a left-button drag, but only once the map is
-- zoomed in past the fit scale, and a right-button drag does nothing: right
-- release is reserved for navigate-up and zoom-out. This module adds the
-- missing half by driving the same scroll target and current position from a
-- right drag. It never resizes or re-anchors the canvas, so zoom levels,
-- extents, pins and map switching stay Blizzard's.

local MapDrag = {}
ns.MapDrag = MapDrag

-- Store addon state outside Blizzard's frames. Only opt-in, out-of-combat
-- right drags are allowed to touch the private controller.
local states = setmetatable({}, { __mode = "k" })
local function Enabled()
    return not MapDrag.failed and ns.db and ns.db.rightDrag == true and not ns.MapCompatibility:InCombat()
end
local function Reset(scroll)
    states[scroll] = nil
end
local function CanUse(scroll)
    return type(scroll.GetCursorPosition) == "function"
        and type(scroll.CanPan) == "function"
        and type(scroll.GetCanvasScale) == "function"
        and type(scroll.NormalizeHorizontalSize) == "function"
        and type(scroll.NormalizeVerticalSize) == "function"
        and type(scroll.SetNormalizedHorizontalScroll) == "function"
        and type(scroll.SetNormalizedVerticalScroll) == "function"
        and ns.ClassificationIsFiniteNumber(scroll.targetScrollX)
        and ns.ClassificationIsFiniteNumber(scroll.targetScrollY)
        and ns.ClassificationIsFiniteNumber(scroll.currentScrollX)
        and ns.ClassificationIsFiniteNumber(scroll.currentScrollY)
        and ns.ClassificationIsFiniteNumber(scroll.scrollXExtentsMin)
        and ns.ClassificationIsFiniteNumber(scroll.scrollXExtentsMax)
        and ns.ClassificationIsFiniteNumber(scroll.scrollYExtentsMin)
        and ns.ClassificationIsFiniteNumber(scroll.scrollYExtentsMax)
        and scroll.scrollXExtentsMin <= scroll.scrollXExtentsMax
        and scroll.scrollYExtentsMin <= scroll.scrollYExtentsMax
end

-- Squared distance in pixels below which a press counts as a click. This is
-- the same test MapCanvasScrollControllerMixin:WouldCursorPositionBeClick
-- uses, so a right drag releases without navigating or zooming out.
local CLICK_SLOP_SQ = 20
-- Replaces the recorded press point once a drag starts, so Blizzard's own
-- release test cannot mistake a pan for a click.
local DRAG_START = 100000

local function Clamp(value, low, high)
    if not ns.ClassificationIsFiniteNumber(low) or not ns.ClassificationIsFiniteNumber(high) or low > high then
        return value
    end
    if value < low then return low end
    if value > high then return high end
    return value
end

local function WorldMapScroll()
    local frame = WorldMapFrame
    return frame and frame.ScrollContainer
end

local function StateFor(scroll)
    local state = states[scroll]
    if not state then
        state = { down = false, dragging = false, lastX = 0, lastY = 0 }
        states[scroll] = state
    end
    return state
end

-- Apply normalized deltas to the canvas. Current and target both move so the
-- drag tracks the pointer instead of easing behind it, which is how the
-- client's own left-drag path behaves while IsPanning() is true.
function MapDrag:Pan(scroll, deltaX, deltaY)
    if not Enabled() or not CanUse(scroll)
        or not ns.ClassificationIsFiniteNumber(deltaX) or not ns.ClassificationIsFiniteNumber(deltaY) then return false end
    local x = Clamp(scroll.targetScrollX + deltaX, scroll.scrollXExtentsMin, scroll.scrollXExtentsMax)
    local y = Clamp(scroll.targetScrollY + deltaY, scroll.scrollYExtentsMin, scroll.scrollYExtentsMax)
    scroll.targetScrollX, scroll.targetScrollY = x, y
    scroll.currentScrollX, scroll.currentScrollY = x, y
    if type(scroll.SetNormalizedHorizontalScroll) == "function" then
        scroll:SetNormalizedHorizontalScroll(x)
    end
    if type(scroll.SetNormalizedVerticalScroll) == "function" then
        scroll:SetNormalizedVerticalScroll(y)
    end
    if type(scroll.MarkAreaTriggersDirty) == "function" then
        scroll:MarkAreaTriggersDirty()
    end
    if type(scroll.MarkViewRectDirty) == "function" then
        scroll:MarkViewRectDirty()
    end
    local map = type(scroll.GetMap) == "function" and scroll:GetMap()
    if map and type(map.OnCanvasPanChanged) == "function" then
        map:OnCanvasPanChanged()
    end
    return true
end

function MapDrag:OnMouseDown(scroll, button)
    Reset(scroll)
    if not Enabled() or button ~= "RightButton" or not CanUse(scroll) then return end
    local x, y = scroll:GetCursorPosition()
    if not ns.ClassificationIsFiniteNumber(x) or not ns.ClassificationIsFiniteNumber(y) then return end
    local state = StateFor(scroll)
    state.down, state.lastX, state.lastY = true, x, y
end

function MapDrag:OnUpdate(scroll)
    local state = states[scroll]
    if not state or not state.down then return end
    if not Enabled() or not CanUse(scroll) then Reset(scroll); return end
    local info = ns.ReadField(ns.ReadField(scroll, "mouseButtonInfo"), "RightButton")
    if not ns.ReadableType(info, "table") or ns.ReadField(info, "down") ~= true then
        Reset(scroll)
        return
    end

    local x, y = scroll:GetCursorPosition()
    if not ns.ClassificationIsFiniteNumber(x) or not ns.ClassificationIsFiniteNumber(y) then Reset(scroll); return end
    local deltaX, deltaY = state.lastX - x, y - state.lastY
    state.lastX, state.lastY = x, y
    local canPan = scroll:CanPan()
    if not ns.ReadableType(canPan, "boolean") or not canPan then return end
    local scale = scroll:GetCanvasScale()
    if not ns.ClassificationIsFiniteNumber(scale) or scale <= 0 then Reset(scroll); return end
    local dx, dy = scroll:NormalizeHorizontalSize(deltaX), scroll:NormalizeVerticalSize(deltaY)
    if not ns.ClassificationIsFiniteNumber(dx) or not ns.ClassificationIsFiniteNumber(dy) then Reset(scroll); return end

    if not state.dragging then
        local startX, startY = ns.ReadField(info, "startX"), ns.ReadField(info, "startY")
        if not ns.ClassificationIsFiniteNumber(startX) or not ns.ClassificationIsFiniteNumber(startY) then Reset(scroll); return end
        local pressX, pressY = startX - x, startY - y
        if pressX * pressX + pressY * pressY <= CLICK_SLOP_SQ then return end
        -- Only suppress the native click when a valid pan was actually performed.
        if not self:Pan(scroll, dx / scale, dy / scale) then Reset(scroll); return end
        state.dragging = true
        info.startX, info.startY = DRAG_START, DRAG_START
        return
    end
    self:Pan(scroll, dx / scale, dy / scale)
end

function MapDrag:OnMouseUp(scroll, button)
    if button == "RightButton" then Reset(scroll) end
end

function MapDrag:Setup()
    if ns.MapCompatibility:InCombat() then return false end
    local scroll = WorldMapScroll()
    local mixin = _G.MapCanvasScrollControllerMixin
    if not scroll or not mixin or type(hooksecurefunc) ~= "function" then
        return false
    end
    -- Hooks belong to the global mixin, not an individual scroll frame.
    -- Track each successful hook separately so a retry cannot stack handlers.
    self.installedHooks = self.installedHooks or {}
    local hooks = self.installedHooks

    local function Scoped(handler)
        return function(target, ...)
            if target ~= WorldMapScroll() then return end
            -- An unsupported private controller must not break the native map.
            local ok = pcall(handler, MapDrag, target, ...)
            if not ok then
                Reset(target)
                MapDrag.failed = true
                if ns.db then ns.db.rightDrag = false end
            end
        end
    end

    local installed = true
    for _, entry in ipairs({ { "OnMouseDown", "OnMouseDown" },
        { "OnUpdate", "OnUpdate" }, { "OnMouseUp", "OnMouseUp" } }) do
        if not hooks[entry[1]] and type(mixin[entry[1]]) == "function" then
            hooks[entry[1]] = pcall(hooksecurefunc, mixin, entry[1], Scoped(self[entry[2]]))
        end
        installed = installed and hooks[entry[1]]
    end
    return installed
end

local waiter = CreateFrame("Frame")
waiter:RegisterEvent("PLAYER_LOGIN")
waiter:RegisterEvent("ADDON_LOADED")
waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
waiter:SetScript("OnEvent", function()
    if MapDrag:Setup() then
        waiter:UnregisterEvent("PLAYER_LOGIN")
        waiter:UnregisterEvent("ADDON_LOADED")
        waiter:UnregisterEvent("PLAYER_REGEN_ENABLED")
    end
end)
if MapDrag:Setup() then
    waiter:UnregisterEvent("PLAYER_LOGIN")
    waiter:UnregisterEvent("ADDON_LOADED")
    waiter:UnregisterEvent("PLAYER_REGEN_ENABLED")
end
