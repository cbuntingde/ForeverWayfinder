local ADDON, ns = ...

-- Dungeon and raid entrances plus boat, zeppelin and airship docks. The
-- coordinates are adapted from OpenMap's generated Forever place tables
-- (MIT, Copyright (c) 2026 OpenMap contributors); the full notice is in
-- LICENSE. Flight masters are not repeated here: the NPC
-- scan already indexes them from QuestieDB.

local INSTANCE_ID_BASE = 900000000
local TRANSPORT_ID_BASE = 910000000

-- World continent IDs used by the place tables and GetMapPosFromWorldPos.
local WORLD_CONTINENTS = { [0] = true, [1] = true }

-- { continent, worldX, worldY, { { instanceID, name, isRaid, minLevel, maxLevel }, ... } }
-- or { nil, mapX, mapY, { ... }, map = uiMapID } for a spot on a zone map (0..1).
local INSTANCES = {
    { 0, -231.0, 1571.6, { { 33, "Shadowfang Keep", false, 20, 30 } } },
    { 0, -8762.4, 848.0, { { 34, "Stormwind Stockade", false, 24, 32 } } },
    { 0, -11207.8, 1681.2, { { 36, "Deadmines", false, 17, 26 } } },
    { 1, -751.1, -2209.2, { { 43, "Wailing Caverns", false, 15, 24 } } },
    { 1, -4459.4, -1660.2, { { 47, "Razorfen Kraul", false, 29, 38 } } },
    { 1, 4249.1, 748.4, { { 48, "Blackfathom Deeps", false, 24, 32 } } },
    { 0, -6060.2, -2955.0, { { 70, "Uldaman", false, 41, 51 } } },
    { 0, -5162.7, 931.6, { { 90, "Gnomeregan", false, 29, 38 } } },
    { 0, -10170.1, -3996.0, { { 109, "Sunken Temple", false, 50, 60 } } },
    { 1, -4662.9, -2535.9, { { 129, "Razorfen Downs", false, 37, 46 } } },
    { 0, 2892.2, -811.3, {
        { 189, "Scarlet Monastery - Graveyard", false, 30, 38 },
        { 189, "Scarlet Monastery - Library", false, 33, 41 },
        { 189, "Scarlet Monastery - Armory", false, 36, 44 },
        { 189, "Scarlet Monastery - Cathedral", false, 38, 46 },
    } },
    { 1, -6790.6, -2891.3, { { 209, "Zul'Farrak", false, 44, 54 } } },
    { 0, -7522.5, -1233.0, {
        { 229, "Lower Blackrock Spire", false, 55, 60 },
        { 229, "Upper Blackrock Spire", false, 59, 60 },
        { 409, "Molten Core", true, 60, 60 },
        { 469, "Blackwing Lair", true, 60, 60 },
    } },
    { 0, -7178.1, -928.6, { { 230, "Blackrock Depths", false, 52, 60 } } },
    { 1, -4753.3, -3752.4, { { 249, "Onyxia's Lair", true, 60, 60 } } },
    { 0, 1274.8, -2552.6, { { 289, "Scholomance", false, 58, 60 } } },
    { 0, -11916.1, -1224.6, { { 309, "Zul'Gurub", true, 60, 60 } } },
    { 0, 3392.3, -3378.5, { { 329, "Stratholme", false, 58, 60 } } },
    { 1, -1432.7, 2925.0, { { 349, "Maraudon", false, 46, 55 } } },
    { 1, 1816.8, -4423.4, { { 389, "Ragefire Chasm", false, 13, 18 } } },
    { 1, -3908.0, 1130.0, {
        { 429, "Dire Maul - East", false, 54, 60 },
        { 429, "Dire Maul - West", false, 56, 60 },
        { 429, "Dire Maul - North", false, 56, 60 },
    } },
    { 1, -8114.5, 1526.4, {
        { 509, "Ruins of Ahn'Qiraj", true, 60, 60 },
        { 531, "Ahn'Qiraj Temple", true, 60, 60 },
    } },
    { nil, 0.085, 0.593, { { 2959, "City of Dalaran", false, 28, 35 } }, map = 1416 },
    { nil, 0.213, 0.278, { { 2970, "The Drowned City", false, 35, 42 } }, map = 1434 },
    { nil, 0.386, 0.332, { { 2974, "Blackmaw Hold", false, 55, 60 } }, map = 1447 },
    { nil, 0.753, 0.141, { { 2994, "Alcaz Prison", false, 48, 55 } }, map = 1445 },
    { nil, 0.478, 0.562, { { 2998, "Excavation Site: Wetlands", false, 26, 33 } }, map = 1437 },
    { nil, 0.725, 0.114, { { 2999, "Ruins of Lordaeron", false, 15, 22 } }, map = 1458 },
    { nil, 0.481, 0.061, { { 3001, "Shaper's Terrace", false, 58, 60 } }, map = 1449 },
    { nil, 0.375, 0.373, { { 3039, "Krol'dok Stronghold", false, 40, 47 } }, map = 2548 },
    { nil, 0.277, 0.479, { { 3065, "The Hall of Thanes", false, 13, 20 } }, map = 1455 },
}

-- { kind, route, continent, worldX, worldY, toContinent, toX, toY }
-- Zephras Isle (continent 2991) is not in the UI map set, so its two airship
-- endpoints are not listed; the mainland ends of both routes are.
local TRANSPORTS = {
    { "boat", "Booty Bay - Ratchet", 1, -1005.6, -3841.6, 0, -14277.7, 582.9 },
    { "boat", "Booty Bay - Ratchet", 0, -14277.7, 582.9, 1, -1005.6, -3841.6 },
    { "zeppelin", "Grom'gol - Orgrimmar", 0, -12464.0, 231.6, 1, 1360.9, -4631.3 },
    { "zeppelin", "Grom'gol - Orgrimmar", 1, 1360.9, -4631.3, 0, -12464.0, 231.6 },
    { "boat", "Menethil Ships", 0, -3905.2, -585.8, 1, -4016.4, -4740.6 },
    { "boat", "Menethil Ships", 1, -4016.4, -4740.6, 0, -3905.2, -585.8 },
    { "boat", "Rut'theran - Auberdine", 1, 8532.0, 1023.7, 1, 6594.4, 759.8 },
    { "boat", "Rut'theran - Auberdine", 1, 6594.4, 759.8, 1, 8532.0, 1023.7 },
    { "zeppelin", "Orgrimmar Zeppelins", 0, -12406.9, 211.8, 0, 2062.6, 235.3 },
    { "zeppelin", "Orgrimmar Zeppelins", 0, 2062.6, 235.3, 0, -12406.9, 211.8 },
    { "zeppelin", "Orgrimmar Zeppelins", 1, 1318.1, -4658.0, 0, 2062.4, 293.0 },
    { "zeppelin", "Orgrimmar Zeppelins", 0, 2062.4, 293.0, 1, 1318.1, -4658.0 },
    { "boat", "Feathermoon - Feralas", 1, -4197.3, 3286.6, 1, -4347.8, 2444.4 },
    { "boat", "Feathermoon - Feralas", 1, -4347.8, 2444.4, 1, -4197.3, 3286.6 },
    { "boat", "Menethil - Southshore - Auberdine", 0, -3709.5, -575.1, 0, -1102.6, -554.7 },
    { "boat", "Menethil - Southshore - Auberdine", 0, -1102.6, -554.7, 1, 6406.2, 823.1 },
    { "boat", "Menethil - Southshore - Auberdine", 1, 6406.2, 823.1, 0, -3709.5, -575.1 },
    { "boat", "Steamwheedle Port - Powderfuse Port", 1, -6932.6, -4950.8, 0, -8232.3, -5800.8 },
    { "boat", "Steamwheedle Port - Powderfuse Port", 0, -8232.3, -5800.8, 1, -6932.6, -4950.8 },
    { "airship", "Alterac Mountains - Zephras Isle", 0, 544.8, 424.2, 2991, 1848.3, 569.1 },
    { "airship", "Mulgore - Zephras Isle", 1, -802.0, 366.5, 2991, 1952.5, 1019.1 },
    { "boat", "Stormwind - Auberdine", 1, 6548.3, 942.2, 0, -8654.5, 1344.4 },
    { "boat", "Stormwind - Auberdine", 0, -8654.5, 1344.4, 1, 6548.3, 942.2 },
}

local TRANSPORT_LABELS = {
    boat = "Boat",
    zeppelin = "Zeppelin",
    airship = "Airship",
}

-- A conversion that lands outside the map is a bad conversion, not a point
-- on the edge. The tiny tolerance absorbs float noise in 0..1 positions.
local POSITION_EPSILON = 1e-6

local function Percent(value)
    if not ns.ClassificationIsFiniteNumber(value) then return nil end
    if value < -POSITION_EPSILON or value > 1 + POSITION_EPSILON then return nil end
    if value < 0 then value = 0 elseif value > 1 then value = 1 end
    return value * 100
end

local function MakeEntry(kind, id, name, sub, instanceID)
    return {
        kind = kind,
        id = id,
        name = name,
        sub = sub,
        instanceID = instanceID,
        searchName = ns.ClassificationNormalizeText(name),
        searchSub = ns.ClassificationNormalizeText(sub),
    }
end

-- Pure: flatten the static tables through convert(continent, worldX, worldY)
-- -> uiMapID, mapX, mapY (normalized 0..1). Entries that already carry a map
-- and normalized coordinates skip the converter. A nil or failing converter
-- leaves only those entries, and every dropped place is counted in skipped.
function ns.TravelSpawns(convert, enabled, yieldStep)
    enabled = type(enabled) == "table" and enabled or {}
    local spawns = {}
    local skipped = 0

    local function Add(mapID, mapX, mapY, cats, entry)
        local x, y = Percent(mapX), Percent(mapY)
        if not ns.ClassificationIsPositiveInteger(mapID) or not x or not y then
            skipped = skipped + 1
            return
        end
        spawns[#spawns + 1] = { mapID = mapID, x = x, y = y, cats = cats, entry = entry }
    end

    local function Convert(continent, worldX, worldY)
        if not convert then return nil end
        local ok, mapID, mapX, mapY = pcall(convert, continent, worldX, worldY)
        if not ok then return nil end
        return mapID, mapX, mapY
    end

    local wantDungeons = enabled.dungeon ~= false
    local wantRaids = enabled.raid ~= false
    if wantDungeons or wantRaids then
        for index = 1, #INSTANCES do
            if yieldStep then yieldStep() end
            local row = INSTANCES[index]
            local mapID, mapX, mapY
            if row[1] ~= nil then
                mapID, mapX, mapY = Convert(row[1], row[2], row[3])
            else
                mapID, mapX, mapY = row.map, row[2], row[3]
            end

            if mapID and mapX and mapY then
                local wings = row[4]
                for wing = 1, #wings do
                    local instance = wings[wing]
                    local isRaid = instance[3] == true
                    if (isRaid and wantRaids) or (not isRaid and wantDungeons) then
                        local label = isRaid and "Raid" or "Dungeon"
                        if type(instance[4]) == "number" and type(instance[5]) == "number" then
                            label = ("%s %d-%d"):format(label, instance[4], instance[5])
                        end
                        local cats = { [isRaid and "raid" or "dungeon"] = true }
                        Add(mapID, mapX, mapY, cats,
                            MakeEntry("entrance", INSTANCE_ID_BASE + instance[1] * 10 + wing,
                                instance[2], label, instance[1]))
                    end
                end
            else
                skipped = skipped + #row[4]
            end
        end
    end

    if enabled.boat ~= false then
        for index = 1, #TRANSPORTS do
            if yieldStep then yieldStep() end
            local row = TRANSPORTS[index]
            local kind, route, continent = row[1], row[2], row[3]
            local mapID, mapX, mapY
            if WORLD_CONTINENTS[continent] then
                mapID, mapX, mapY = Convert(continent, row[4], row[5])
            end
            local label = TRANSPORT_LABELS[kind] or "Transport"
            if mapID and mapX and mapY then
                Add(mapID, mapX, mapY, { boat = true },
                    MakeEntry("transport", TRANSPORT_ID_BASE + index, route, label))
            else
                skipped = skipped + 1
            end
        end
    end

    return spawns, { skipped = skipped }
end

function ns.TravelWorldPositionsAvailable()
    return C_Map ~= nil and type(C_Map.GetMapPosFromWorldPos) == "function"
end

function ns:IndexTravel(yieldStep)
    -- The display filters read db.categories; the index itself carries every
    -- travel type so toggling a category works without another scan.
    local convert
    if ns.TravelWorldPositionsAvailable() then
        convert = function(continent, worldX, worldY)
            if not WORLD_CONTINENTS[continent] then return nil end
            -- The client's own call sites pass a plain table; CreateVector2D is
            -- not required and may be absent.
            local ok, uiMapID, position = pcall(C_Map.GetMapPosFromWorldPos,
                continent, { x = worldX, y = worldY })
            if not ok or not ns.ClassificationIsPositiveInteger(uiMapID) or not ns.IsReadable(position) then return nil end
            -- Use the exposed vector accessor or ordinary fields, never a
            -- second representation to recover inaccessible accessor results.
            local mapX, mapY
            local getXY = ns.ReadField(position, "GetXY")
            if type(getXY) == "function" then
                local got, x, y = pcall(getXY, position)
                if not got or not ns.IsReadable(x) or not ns.IsReadable(y) then return nil end
                mapX, mapY = x, y
            else
                mapX, mapY = ns.ReadField(position, "x"), ns.ReadField(position, "y")
            end
            if not ns.ClassificationIsFiniteNumber(mapX) or not ns.ClassificationIsFiniteNumber(mapY) then return nil end
            return uiMapID, mapX, mapY
        end
    end

    local spawns, stats = ns.TravelSpawns(convert, nil, yieldStep)
    local added = 0
    for index = 1, #spawns do
        if yieldStep then yieldStep() end
        local spawn = spawns[index]
        if self:AddSpawn(spawn.mapID, spawn.x, spawn.y, spawn.cats, spawn.entry) then
            added = added + 1
        end
    end

    self.stat.travelAdded = (self.stat.travelAdded or 0) + added
    self.stat.travelSkipped = (self.stat.travelSkipped or 0) + (stats.skipped or 0)
    return added
end

-- The first dungeon/raid entrance at a node. Entrances are the only travel
-- entries that carry a world instance ID.
function ns.FindEntrance(node, enabled)
    if type(node) ~= "table" or type(node.entries) ~= "table" then return nil end
    for index = 1, #node.entries do
        local entry = node.entries[index]
        if type(entry) == "table" and ns.ClassificationIsPositiveInteger(entry.instanceID)
            and (not enabled or (entry.categories and ((entry.categories.dungeon and enabled.dungeon)
                or (entry.categories.raid and enabled.raid)))) then
            return entry
        end
    end
    return nil
end

function ns:GetDungeonMapID(entry)
    local instanceID = type(entry) == "table" and entry.instanceID or nil
    if not ns.ClassificationIsPositiveInteger(instanceID) then return nil end
    local areaID = self.instanceToArea and self.instanceToArea[instanceID]
    local mapID = areaID and self.areaToMap and self.areaToMap[areaID]
    -- QuestieDB includes compatibility aliases. Check that the client map
    -- actually belongs to this instance before sending the player there.
    if mapID and C_Map and type(C_Map.GetWorldPosFromMapPos) == "function" then
        local ok, worldID = pcall(C_Map.GetWorldPosFromMapPos, mapID, { x = 0.5, y = 0.5 })
        if ok and ns.ClassificationIsPositiveInteger(worldID) and worldID == instanceID then return mapID end
    end
end

function ns:OpenDungeonMap(entry)
    if self.MapCompatibility:InCombat() then
        self:Print("Cannot open the dungeon map during combat.")
        return false
    end
    local mapID = self:GetDungeonMapID(entry)
    if not mapID then
        self:Print("No dungeon map is available for this entrance.")
        return false
    end
    local ok, reason = self.MapCompatibility:Open(mapID)
    if not ok then self:Print(reason) end
    return ok
end
