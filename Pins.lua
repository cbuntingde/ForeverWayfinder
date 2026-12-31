local ADDON, ns = ...

local handler = {}

--------------------------------------------------------------------------------------------
-- Map lookup
--------------------------------------------------------------------------------------------

function ns:GetParentChain(mapID)
    local parents = {}
    local current = mapID
    if not (C_Map and type(C_Map.GetMapInfo) == "function") then return parents end
    for _ = 1, 4 do
        local ok, info = pcall(C_Map.GetMapInfo, current)
        if not ok or not ns.ReadableType(info, "table") then break end
        local parent = ns.ReadField(info, "parentMapID")
        if not ns.ClassificationIsPositiveInteger(parent) or parent == current then break end
        parents[#parents + 1] = parent
        current = parent
    end
    return parents
end

function ns:GetDescendantMaps(mapID)
    local cached = self.descCache[mapID]
    if cached then return cached end

    local maps, seen = {}, { [mapID] = true }
    if not (C_Map and type(C_Map.GetMapChildrenInfo) == "function") then
        self.descCache[mapID] = maps
        return maps
    end
    local function walk(id, depth)
        if depth > 3 then return end
        local ok, children = pcall(C_Map.GetMapChildrenInfo, id)
        if not ok or not ns.ReadableType(children, "table") then return end
        for index = 1, #children do
            local childID = ns.ReadField(ns.ReadField(children, index), "mapID")
            if ns.ClassificationIsPositiveInteger(childID) and not seen[childID] then
                seen[childID] = true
                if self.index[childID] then
                    maps[#maps + 1] = childID
                end
                walk(childID, depth + 1)
            end
        end
    end

    walk(mapID, 0)
    self.descCache[mapID] = maps
    return maps
end

function ns:GetMapsFor(uiMapID, minimap)
    if not minimap and self.db.showOnContinent then
        local mapType
        if C_Map and type(C_Map.GetMapInfo) == "function" then
            local ok, info = pcall(C_Map.GetMapInfo, uiMapID)
            if ok then mapType = ns.ReadField(info, "mapType") end
        end
        local isContinent = Enum and Enum.UIMapType and
            (mapType == Enum.UIMapType.Continent or mapType == Enum.UIMapType.World)

        if isContinent then
            local descendants = self:GetDescendantMaps(uiMapID)
            if #descendants > 0 then
                local maps = {}
                if self.index[uiMapID] then
                    maps[1] = uiMapID
                end
                for index = 1, #descendants do
                    maps[#maps + 1] = descendants[index]
                end
                return maps
            end
        end
    end

    if self.index[uiMapID] then
        return { uiMapID }
    end

    local parents = self:GetParentChain(uiMapID)
    for index = 1, #parents do
        if self.index[parents[index]] then
            return { parents[index] }
        end
    end

    return {}
end

--------------------------------------------------------------------------------------------
-- Node iterator
--------------------------------------------------------------------------------------------

function ns:MakeNodeIterator(maps)
    local state = { maps = maps, mapIndex = 0, mapID = nil, nodes = nil, owner = self.index }
    local scale = self.db.pinScale or 1.0

    local function iterate(data, coord)
        if not ns.ready or data.owner ~= ns.index or not ns.db.enabled then return end
        while true do
            -- Only advance to the next map once the current map's nodes are
            -- exhausted; a node without an icon must keep scanning this map.
            if not data.nodes then
                data.mapIndex = data.mapIndex + 1
                data.mapID = data.maps[data.mapIndex]
                if not data.mapID then return end
                data.nodes = data.owner[data.mapID]
                coord = nil
                if not data.nodes then return end
            end

            local node
            coord, node = next(data.nodes, coord)
            if not coord then
                data.nodes = nil
            else
                local icon = ns:GetNodeIcon(node)
                if icon then
                    return coord, data.mapID, icon, scale, 1
                end
            end
        end
    end

    return iterate, state, nil
end

--------------------------------------------------------------------------------------------
-- HandyNotes plugin
--------------------------------------------------------------------------------------------

function handler:GetNodes2(uiMapID, minimap)
    if not ns.ready or not ns.db or not ns.db.enabled then
        return next, {}
    end
    if minimap then
        if not ns.db.showMinimap then return next, {} end
    elseif not ns.db.showWorldMap then
        return next, {}
    end

    local maps = ns:GetMapsFor(uiMapID, minimap)
    if #maps == 0 then
        return next, {}
    end
    return ns:MakeNodeIterator(maps)
end

function handler:OnEnter(uiMapID, coord)
    if not ns.ready or not ns.db.enabled then return end
    local node = ns:GetNode(uiMapID, coord)
    if not node or not ns:GetNodeIcon(node) then return end

    if GameTooltip_SetDefaultAnchor then
        GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
    elseif WorldMapFrame and WorldMapFrame:IsShown() then
        GameTooltip:SetOwner(WorldMapFrame, "ANCHOR_CURSOR")
    else
        GameTooltip:SetOwner(UIParent or WorldMapFrame, "ANCHOR_CURSOR")
    end

    local visible = {}
    for _, entry in ipairs(node.entries) do
        if ns:IsEntryVisible(entry, node) then visible[#visible + 1] = entry end
    end
    local first = visible[1]
    if first then
        GameTooltip:AddLine(first.name, 1.00, 0.82, 0.00)
        if first.sub and first.sub ~= "" then
            GameTooltip:AddLine(first.sub, ns.Colors.muted[1], ns.Colors.muted[2], ns.Colors.muted[3])
        end
    else
        GameTooltip:AddLine("Service NPC", 1.00, 0.82, 0.00)
    end

    -- Keep map tooltips compact even when a crowded coordinate contains many NPCs.
    -- The search window remains the complete discovery surface for every indexed entry.
    local tooltipLimit = 12
    local lastVisible = math.min(#visible, tooltipLimit)
    for index = 2, lastVisible do
        local entry = visible[index]
        local text = entry.name
        if entry.sub and entry.sub ~= "" then
            text = text .. " - " .. entry.sub
        end
        GameTooltip:AddLine(text, 0.86, 0.83, 0.74)
    end
    local remaining = #visible - lastVisible
    if remaining > 0 then
        GameTooltip:AddLine(("%d more locations — use /fw search"):format(remaining),
            0.62, 0.59, 0.52)
    end

    local categories = ns:GetNodeCategoryNames(node, true)
    if categories ~= "" then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(categories, ns.Colors.gold[1], ns.Colors.gold[2], ns.Colors.gold[3])
    end

    GameTooltip:AddLine(("Coordinates: %.1f, %.1f"):format(node.x * 100, node.y * 100), 0.55, 0.55, 0.50)
    if ns.Waypoints:IsAvailable() then
        GameTooltip:AddLine("Right-click to navigate", 0.45, 0.78, 0.45)
    end
    if ns:GetDungeonMapID(ns.FindEntrance(node, ns.db.categories)) then
        GameTooltip:AddLine("Left-click to open the dungeon map", 0.55, 0.70, 1.00)
    end

    GameTooltip:Show()
end

function handler:OnLeave()
    GameTooltip:Hide()
end

function handler:OnClick(button, down, uiMapID, coord)
    if down then return end

    if not ns.ready or not ns.db.enabled then return end
    local node = ns:GetNode(uiMapID, coord)
    if not node or not ns:GetNodeIcon(node) then return end

    if button == "RightButton" then
        local ok, reason = ns.Waypoints:Set(uiMapID, node.x, node.y, ns:GetNodeTitle(node))
        if not ok then ns:Print(reason) end
    elseif button == "LeftButton" then
        local entrance = ns.FindEntrance and ns.FindEntrance(node, ns.db.categories)
        if entrance then ns:OpenDungeonMap(entrance) end
    end
end

function ns:RegisterHandyNotes()
    if self.registered then
        if self.registeredProvider == HandyNotes then return true end
        return false, "HandyNotes provider changed; reload required."
    end

    -- Installed HandyNotes rejects duplicate registrations and registers in several steps.
    if type(HandyNotes.plugins) == "table" and HandyNotes.plugins[self.PLUGIN] ~= nil then
        return false, "HandyNotes plugin registration already exists; reload required."
    end

    local options = {
        type = "toggle",
        name = "Forever Wayfinder",
        desc = "Vendors, trainers, service NPCs, flight masters, dungeon and raid entrances, and boat and zeppelin docks on the world map and minimap.",
        order = 100,
        get = function() return ns.db and ns.db.enabled end,
        set = function(_, value)
            ns.db.enabled = value
            ns:Refresh()
        end,
    }

    local ok, err = pcall(HandyNotes.RegisterPluginDB, HandyNotes, self.PLUGIN, handler, options)
    if not ok or err == false then
        return false, "HandyNotes rejected the plugin registration: " .. tostring(err)
    end

    self.registered = true
    self.registeredProvider = HandyNotes
    return true
end
