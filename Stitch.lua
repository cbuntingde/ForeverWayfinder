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
    if not layersOk or type(layers) ~= "table" then return nil end
    local layer = layers[1]
    if type(layer) ~= "table" or type(layer.layerWidth) ~= "number"
        or type(layer.layerHeight) ~= "number" or type(layer.tileWidth) ~= "number"
        or type(layer.tileHeight) ~= "number" or layer.layerWidth <= 0 or layer.layerHeight <= 0
        or layer.tileWidth <= 0 or layer.tileHeight <= 0 then
        return nil
    end
    local texturesOk, textures = pcall(C_Map.GetMapArtLayerTextures, mapID, 1)
    if not texturesOk or type(textures) ~= "table" then return nil end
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

function Stitch:GetTextures()
    return active
end

function Stitch:GetBuiltFor()
    return builtFor
end

function Stitch:Build(hostMapID)
    self:Clear()
    if not Enabled() or InCombat() or not Supported() then return 0 end

    local frame = WorldMapFrame
    local canvas = frame and type(frame.GetCanvas) == "function" and frame:GetCanvas()
    if not canvas or type(canvas.GetWidth) ~= "function" or type(canvas.GetHeight) ~= "function" then
        return 0
    end

    local infoOk, info = pcall(C_Map.GetMapInfo, hostMapID)
    local hostType = infoOk and type(info) == "table" and info.mapType or nil
    if hostMapID ~= WORLD_MAP and hostType ~= Enum.UIMapType.Continent then return 0 end

    local zonesOk, zones = pcall(C_Map.GetMapChildrenInfo, hostMapID, Enum.UIMapType.Zone, true)
    if not zonesOk or type(zones) ~= "table" or #zones == 0 then return 0 end

    local width, height = canvas:GetWidth(), canvas:GetHeight()
    if type(width) ~= "number" or type(height) ~= "number" or width <= 0 or height <= 0 then
        return 0
    end

    if not root then
        root = CreateFrame("Frame", "ForeverWayfinderStitchedMap", canvas)
        root:SetAllPoints(canvas)
        root:EnableMouse(false)
    end
    root:ClearAllPoints()
    root:SetAllPoints(canvas)
    local level = type(canvas.GetFrameLevel) == "function" and canvas:GetFrameLevel() or 1
    if type(root.SetFrameLevel) == "function" then root:SetFrameLevel(level) end
    root:Show()

    -- Larger rectangles first, so a city or a sub-zone draws over its parent.
    local plans = {}
    for index = 1, #zones do
        local zone = zones[index]
        if type(zone) == "table" and type(zone.mapID) == "number" then
            local ok, minX, maxX, minY, maxY = pcall(C_Map.GetMapRectOnMap, zone.mapID, hostMapID)
            if ok and type(minX) == "number" and type(maxX) == "number"
                and type(minY) == "number" and type(maxY) == "number"
                and maxX > minX and maxY > minY then
                plans[#plans + 1] = {
                    mapID = zone.mapID,
                    minX = minX, maxX = maxX, minY = minY, maxY = maxY,
                    area = (maxX - minX) * (maxY - minY),
                }
            end
        end
        if #plans >= MAX_ZONES then break end
    end
    table.sort(plans, function(a, b) return a.area > b.area end)

    local used = 0
    for planIndex = 1, #plans do
        if used >= MAX_TEXTURES then break end
        local plan = plans[planIndex]
        local layer, textures = GetArt(plan.mapID)
        if layer then
            local cols = math.ceil(layer.layerWidth / layer.tileWidth)
            local rows = math.ceil(layer.layerHeight / layer.tileHeight)
            local rectWidth = plan.maxX - plan.minX
            local rectHeight = plan.maxY - plan.minY
            for row = 1, rows do
                for col = 1, cols do
                    if used >= MAX_TEXTURES then break end
                    local path = textures[(row - 1) * cols + col]
                    if path then
                        local texture = AcquireTexture()
                        texture:ClearAllPoints()
                        texture:SetTexture(path, nil, nil, "TRILINEAR")
                        local fractionX = plan.minX + rectWidth
                            * ((col - 1) * layer.tileWidth / layer.layerWidth)
                        local fractionY = plan.minY + rectHeight
                            * ((row - 1) * layer.tileHeight / layer.layerHeight)
                        local tileWidth = rectWidth * (layer.tileWidth / layer.layerWidth)
                        local tileHeight = rectHeight * (layer.tileHeight / layer.layerHeight)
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
    if not Enabled() then
        self:Clear()
        return 0
    end
    if InCombat() then
        pending = true
        return 0
    end
    pending = false

    local frame = WorldMapFrame
    if not frame or type(frame.IsShown) ~= "function" or not frame:IsShown() then
        self:Clear()
        return 0
    end
    local mapID = type(frame.GetMapID) == "function" and frame:GetMapID() or nil
    if type(mapID) ~= "number" then
        self:Clear()
        return 0
    end
    if builtFor == mapID and #active > 0 then return #active end
    return self:Build(mapID)
end

function Stitch:SetEnabled(value)
    value = value == true
    if ns.db then ns.db.stitchWorld = value end
    if value then
        self:Refresh()
    else
        self:Clear()
    end
    return value
end

local function Attach()
    if attached or not WorldMapFrame then return end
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
            pending = false
        end)
    end

    if eventFrame then
        eventFrame:UnregisterEvent("PLAYER_LOGIN")
        eventFrame:UnregisterEvent("ADDON_LOADED")
        eventFrame:UnregisterEvent("WORLD_MAP_OPEN")
    end
    if Enabled() and type(WorldMapFrame.IsShown) == "function" and WorldMapFrame:IsShown() then
        Stitch:Refresh()
    end
end

eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("WORLD_MAP_OPEN")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if pending then Stitch:Refresh() end
        return
    end
    Attach()
end)

Attach()