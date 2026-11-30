local ADDON, ns = ...

-- Blizzard's map canvas pans on a left-button drag, but only once the map is
-- zoomed in past the fit scale, and a right-button drag does nothing: right
-- release is reserved for navigate-up and zoom-out. This module adds the
-- missing half by driving the same scroll target and current position from a
-- right drag. It never resizes or re-anchors the canvas, so zoom levels,
-- extents, pins and map switching stay Blizzard's.

local MapDrag = {}
ns.MapDrag = MapDrag

-- Squared distance in pixels below which a press counts as a click. This is
-- the same test MapCanvasScrollControllerMixin:WouldCursorPositionBeClick
-- uses, so a right drag releases without navigating or zooming out.
local CLICK_SLOP_SQ = 20
-- Replaces the recorded press point once a drag starts, so Blizzard's own
-- release test cannot mistake a pan for a click.
local DRAG_START = 100000

local function Clamp(value, low, high)
    if type(low) ~= "number" or type(high) ~= "number" or low > high then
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
    local state = rawget(scroll, "__fwRightDrag")
    if not state then
        state = { down = false, dragging = false, lastX = 0, lastY = 0 }
        rawset(scroll, "__fwRightDrag", state)
    end
    return state
end

-- Apply normalized deltas to the canvas. Current and target both move so the
-- drag tracks the pointer instead of easing behind it, which is how the
-- client's own left-drag path behaves while IsPanning() is true.
function MapDrag:Pan(scroll, deltaX, deltaY)
    if type(scroll.targetScrollX) ~= "number" or type(scroll.targetScrollY) ~= "number" then
        return
    end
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
end

function MapDrag:OnMouseDown(scroll, button)
    local state = StateFor(scroll)
    state.down = button == "RightButton"
    state.dragging = false
    if state.down then
        local x, y = scroll:GetCursorPosition()
        state.lastX, state.lastY = x, y
    end
end

function MapDrag:OnUpdate(scroll)
    local state = rawget(scroll, "__fwRightDrag")
    if not state or not state.down then return end
    local info = scroll.mouseButtonInfo and scroll.mouseButtonInfo.RightButton
    -- The map can close, or the release can land outside the canvas, without
    -- OnMouseUp reaching us; Blizzard clears its own button state in OnHide.
    if not info or not info.down then
        state.down = false
        state.dragging = false
        return
    end

    local x, y = scroll:GetCursorPosition()
    local deltaX, deltaY = state.lastX - x, y - state.lastY
    state.lastX, state.lastY = x, y

    if not state.dragging then
        local startX = info.startX or x
        local startY = info.startY or y
        local pressX, pressY = startX - x, startY - y
        if pressX * pressX + pressY * pressY <= CLICK_SLOP_SQ then return end
        state.dragging = true
        info.startX, info.startY = DRAG_START, DRAG_START
    end

    if type(scroll.CanPan) ~= "function" or not scroll:CanPan() then return end
    local scale = type(scroll.GetCanvasScale) == "function" and scroll:GetCanvasScale() or 1
    if type(scale) ~= "number" or scale <= 0 then return end

    self:Pan(scroll,
        scroll:NormalizeHorizontalSize(deltaX) / scale,
        scroll:NormalizeVerticalSize(deltaY) / scale)
end

function MapDrag:OnMouseUp(scroll, button)
    local state = rawget(scroll, "__fwRightDrag")
    if state and button == "RightButton" then
        state.down = false
        state.dragging = false
    end
end

function MapDrag:Setup()
    local scroll = WorldMapScroll()
    local mixin = _G.MapCanvasScrollControllerMixin
    if not scroll or not mixin or type(hooksecurefunc) ~= "function" then
        return false
    end
    if rawget(scroll, "__fwRightDragInstalled") then return true end
    rawset(scroll, "__fwRightDragInstalled", true)

    local function Scoped(handler)
        return function(target, ...)
            if target == WorldMapScroll() then handler(MapDrag, target, ...) end
        end
    end

    local installed = true
    for _, entry in ipairs({ { "OnMouseDown", "OnMouseDown" },
        { "OnUpdate", "OnUpdate" }, { "OnMouseUp", "OnMouseUp" } }) do
        local ok = pcall(hooksecurefunc, mixin, entry[1], Scoped(self[entry[2]]))
        installed = installed and ok
    end
    if not installed then
        rawset(scroll, "__fwRightDragInstalled", nil)
    end
    return installed
end

local waiter = CreateFrame("Frame")
waiter:RegisterEvent("PLAYER_LOGIN")
waiter:SetScript("OnEvent", function()
    if MapDrag:Setup() then
        waiter:UnregisterEvent("PLAYER_LOGIN")
    end
end)
MapDrag:Setup()