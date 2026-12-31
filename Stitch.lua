local ADDON, ns = ...

-- Experimental Tier 1 map art: draw each zone's own art on the world or
-- continent canvas, positioned by C_Map.GetMapRectOnMap(zone, hostMap). This
-- is the small, conservative version of OpenMap's stitched world: it adds
-- textures only. It does not change the canvas size, zoom levels or scroll
-- extents, so panning, map switching, pins and combat behavior stay Blizzard's.
-- The seamless world-wide zoom-out is intentionally not included.

local Stitch = {}
ns.Stitch = Stitch

local MAX_ZONES = 80
local MAX_TEXTURES = 600
local WORLD_MAP = 947

local root, pool, active = nil, {}, {}
local builtFor, attached, pending = nil, false, false
local invalidated = false
local eventFrame

local function Enabled()
    return ns.db and ns.db.stitchWorld == true
end

local function InCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown()
end

local function Supported()
    return C_Map ~= nil
        and type(C_Map.GetMapChildrenInfo) == "function"
        and type(C_Map.GetMapRectOnMap) == "function"
        and type(C_Map.GetMapArtLayers) == "function"
        and type(C_Map.GetMapArtLayerTextures) == "function"
        and type(C_Map.GetMapInfo) == "function"
        and Enum ~= nil and Enum.UIMapType ~= nil and Enum.UIMapType.Zone ~= nil
end

local function GetArt(mapID)
    local layersOk, layers = pcall(C_Map.GetMapArtLayers, mapID)
    if not layersOk or not ns.ReadableType(layers, "table") then return nil end
    local layer = ns.ReadField(layers, 1)
    if not ns.ReadableType(layer, "table") then return nil end
    -- Copy validated scalars out of the native result.
    local clean = {}
    for _, key in ipairs({ "layerWidth", "layerHeight", "tileWidth", "tileHeight" }) do
        clean[key] = ns.ReadField(layer, key)
        if not ns.ClassificationIsFiniteNumber(clean[key]) then return nil end
    end
    layer = clean
    if layer.layerWidth <= 0 or layer.layerHeight <= 0
        or layer.tileWidth <= 0 or layer.tileHeight <= 0 then
        return nil
    end
    local texturesOk, textures = pcall(C_Map.GetMapArtLayerTextures, mapID, 1)
    if not texturesOk or not ns.ReadableType(textures, "table") then return nil end
    return layer, textures
end

local function AcquireTexture()
    local texture = table.remove(pool)
    if texture then return texture end
    return root:CreateTexture(nil, "ARTWORK")
end

function Stitch:Clear()
    for index = #active, 1, -1 do
        local texture = active[index]
        if texture then
            texture:Hide()
            pool[#pool + 1] = texture
        end
        active[index] = nil
    end
    if root then root:Hide() end
    builtFor = nil
end

function Stitch:Invalidate()
    invalidated = true
end

function Stitch:GetTextures()
    return active
end

function Stitch:GetBuiltFor()
    return builtFor
end

function Stitch:Build(hostMapID)
    if not Enabled() or InCombat() or not Supported() or not ns.ClassificationIsPositiveInteger(hostMapID) then return 0 end
    self:Clear()
    invalidated = false

    local frame = WorldMapFrame
    local canvas = frame and type(frame.GetCanvas) == "function" and frame:GetCanvas()
    if not canvas or type(canvas.GetWidth) ~= "function" or type(canvas.GetHeight) ~= "function" then
        return 0
    end

    local infoOk, info = pcall(C_Map.GetMapInfo, hostMapID)
    local hostType = infoOk and ns.ReadField(info, "mapType") or nil
    if hostMapID ~= WORLD_MAP and hostType ~= Enum.UIMapType.Continent then return 0 end

    local zonesOk, zones = pcall(C_Map.GetMapChildrenInfo, hostMapID, Enum.UIMapType.Zone, true)
    if not zonesOk or not ns.ReadableType(zones, "table") or #zones == 0 then return 0 end

    local width, height = canvas:GetWidth(), canvas:GetHeight()
    if not ns.ClassificationIsFiniteNumber(width) or not ns.ClassificationIsFiniteNumber(height) or width <= 0 or height <= 0 then
        return 0
    end

    if not root then
        root = CreateFrame("Frame", "ForeverWayfinderStitchedMap", canvas)
        root:SetAllPoints(canvas)
        root:EnableMouse(false)
    end
    if root.SetParent then root:SetParent(canvas) end
    root:ClearAllPoints()
    root:SetAllPoints(canvas)
    local level = type(canvas.GetFrameLevel) == "function" and canvas:GetFrameLevel() or 1
    if type(root.SetFrameLevel) == "function" then root:SetFrameLevel(level) end
    root:Show()

    -- Larger rectangles first, so a city or a sub-zone draws over its parent.
    local plans = {}
    for index = 1, math.min(#zones, MAX_ZONES * 3) do
        local mapID = ns.ReadField(ns.ReadField(zones, index), "mapID")
        if ns.ClassificationIsPositiveInteger(mapID) then
            local ok, minX, maxX, minY, maxY = pcall(C_Map.GetMapRectOnMap, mapID, hostMapID)
            if ok and ns.ClassificationIsFiniteNumber(minX) and ns.ClassificationIsFiniteNumber(maxX)
                and ns.ClassificationIsFiniteNumber(minY) and ns.ClassificationIsFiniteNumber(maxY)
                and minX >= 0 and maxX <= 1 and minY >= 0 and maxY <= 1
                and maxX > minX and maxY > minY then
                plans[#plans + 1] = {
                    mapID = mapID,
                    minX = minX, maxX = maxX, minY = minY, maxY = maxY,
                    area = (maxX - minX) * (maxY - minY),
                }
            end
        end
        if #plans >= MAX_ZONES then break end
    end
    table.sort(plans, function(a, b) return a.area > b.area end)

    local used, attempts = 0, 0
    for planIndex = 1, #plans do
        if used >= MAX_TEXTURES or attempts >= MAX_TEXTURES * 2 then break end
        local plan = plans[planIndex]
        local layer, textures = GetArt(plan.mapID)
        if layer then
            local cols = math.ceil(layer.layerWidth / layer.tileWidth)
            local rows = math.ceil(layer.layerHeight / layer.tileHeight)
            local rectWidth = plan.maxX - plan.minX
            local rectHeight = plan.maxY - plan.minY
            for row = 1, math.min(rows, MAX_TEXTURES) do
                if used >= MAX_TEXTURES or attempts >= MAX_TEXTURES * 2 then break end
                for col = 1, math.min(cols, MAX_TEXTURES) do
                    if used >= MAX_TEXTURES or attempts >= MAX_TEXTURES * 2 then break end
                    attempts = attempts + 1
                    local path = ns.ReadField(textures, (row - 1) * cols + col)
                    if ns.ReadableType(path, "string") or ns.ClassificationIsPositiveInteger(path) then
                        local texture = AcquireTexture()
                        texture:ClearAllPoints()
                        texture:SetTexture(path, nil, nil, "TRILINEAR")
                        local fractionX = plan.minX + rectWidth
                            * ((col - 1) * layer.tileWidth / layer.layerWidth)
                        local fractionY = plan.minY + rectHeight
                            * ((row - 1) * layer.tileHeight / layer.layerHeight)
                        local actualWidth = math.min(layer.tileWidth, layer.layerWidth - (col - 1) * layer.tileWidth)
                        local actualHeight = math.min(layer.tileHeight, layer.layerHeight - (row - 1) * layer.tileHeight)
                        local tileWidth = rectWidth * (actualWidth / layer.layerWidth)
                        local tileHeight = rectHeight * (actualHeight / layer.layerHeight)
                        texture:SetTexCoord(0, actualWidth / layer.tileWidth, 0, actualHeight / layer.tileHeight)
                        texture:SetPoint("TOPLEFT", canvas, "TOPLEFT",
                            fractionX * width, -fractionY * height)
                        texture:SetSize(tileWidth * width, tileHeight * height)
                        texture:SetAlpha(1)
                        texture:Show()
                        active[#active + 1] = texture
                        used = used + 1
                    end
                end
            end
        end
    end

    builtFor = hostMapID
    return used
end

function Stitch:Refresh()
    if InCombat() then
        pending = true
        return 0
    end
    if not Enabled() then
        pending = false
        self:Clear()
        return 0
    end
    pending = false

    local frame = WorldMapFrame
    if not frame or type(frame.IsShown) ~= "function" or not frame:IsShown() then
        self:Clear()
        return 0
    end
    local mapID
    if type(frame.GetMapID) == "function" then
        local ok, value = pcall(frame.GetMapID, frame)
        if ok and ns.ClassificationIsPositiveInteger(value) then mapID = value end
    end
    if not ns.ClassificationIsPositiveInteger(mapID) then
        self:Clear()
        return 0
    end
    if not invalidated and builtFor == mapID and #active > 0 then return #active end
    return self:Build(mapID)
end

function Stitch:SetEnabled(value)
    value = value == true
    if ns.db then ns.db.stitchWorld = value end
    self:Refresh()
    return value
end

local function Attach()
    if attached or not WorldMapFrame or InCombat() then return end
    attached = true

    if type(hooksecurefunc) == "function" and type(WorldMapFrame.SetMapID) == "function" then
        pcall(hooksecurefunc, WorldMapFrame, "SetMapID", function()
            if Enabled() then Stitch:Refresh() end
        end)
    end
    if WorldMapFrame.HookScript then
        WorldMapFrame:HookScript("OnShow", function()
            if Enabled() then Stitch:Refresh() end
        end)
        WorldMapFrame:HookScript("OnHide", function()
            if InCombat() then pending = true end
        end)
    end

    if eventFrame then
        eventFrame:UnregisterEvent("PLAYER_LOGIN")
        eventFrame:UnregisterEvent("ADDON_LOADED")
        pcall(eventFrame.UnregisterEvent, eventFrame, "WORLD_MAP_OPEN")
    end
    if Enabled() and type(WorldMapFrame.IsShown) == "function" and WorldMapFrame:IsShown() then
        Stitch:Refresh()
    end
end

eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("ADDON_LOADED")
-- Some client builds do not expose this event. PLAYER_LOGIN and ADDON_LOADED
-- remain the primary attachment paths.
pcall(eventFrame.RegisterEvent, eventFrame, "WORLD_MAP_OPEN")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if not attached then Attach() end
        if pending then Stitch:Refresh() end
        return
    end
    Attach()
end)

Attach()