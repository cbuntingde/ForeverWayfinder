-- Headless tests for the WoW-free modules. Run with:
--   lua5.1 tests/run.lua
-- from the addon directory.

local failures, checks = 0, 0

local function check(name, ok, detail)
    checks = checks + 1
    if not ok then
        failures = failures + 1
        print(("FAIL %s%s"):format(name, detail and (" - " .. tostring(detail)) or ""))
    end
end

local function eq(name, actual, expected)
    check(name, actual == expected, ("expected %s, got %s"):format(tostring(expected), tostring(actual)))
end

local function loadModule(path)
    local chunk, err = loadfile(path)
    assert(chunk, err)
    return chunk
end

local ns = {}
loadModule("Classification.lua")("ForeverWayfinder", ns)
loadModule("Location.lua")("ForeverWayfinder", ns)
loadModule("Travel.lua")("ForeverWayfinder", ns)

-- Classification ------------------------------------------------------------

eq("IsPositiveInteger(3)", ns.ClassificationIsPositiveInteger(3), true)
eq("IsPositiveInteger(0)", ns.ClassificationIsPositiveInteger(0), false)
eq("IsPositiveInteger(1.5)", ns.ClassificationIsPositiveInteger(1.5), false)
eq("IsPositiveInteger(nan)", ns.ClassificationIsPositiveInteger(0 / 0), false)
eq("IsNonNegativeInteger(0)", ns.ClassificationIsNonNegativeInteger(0), true)
eq("IsNonNegativeInteger(-1)", ns.ClassificationIsNonNegativeInteger(-1), false)

eq("TrainerCategory(warrior)", ns.ClassificationTrainerCategory("Warrior Trainer"), "classTrainer")
eq("TrainerCategory(alchemy)", ns.ClassificationTrainerCategory("Alchemy Trainer"), "profession")
eq("TrainerCategory(bear)", ns.ClassificationTrainerCategory("Bear Trainer"), "pet")
eq("TrainerCategory(riding)", ns.ClassificationTrainerCategory("Riding Trainer"), "profession")
eq("TrainerCategory(combat)", ns.ClassificationTrainerCategory("Combat Trainer"), "otherTrainer")
eq("TrainerCategory(portal)", ns.ClassificationTrainerCategory("Portal Trainer"), "portal")

local bits = {
    VENDOR = 1, REPAIR = 2, INNKEEPER = 4, AUCTIONEER = 8, BANKER = 16,
    FLIGHT_MASTER = 32, STABLEMASTER = 64, SPIRIT_HEALER = 128,
    BATTLEMASTER = 256, BARBER = 512, TRANSMOGRIFIER = 1024,
    TABARD_DESIGNER = 2048, TRAINER = 4096,
}
local function band(flags, flag) return math.floor(flags / flag) % 2 end
local vendor = ns.ClassificationCategoriesForNpc(1, "Trade Supplies", bits, band)
eq("vendor category", vendor.vendor, true)
eq("vendor repair flag", vendor.repair, nil)
local demon = ns.ClassificationCategoriesForNpc(0, "Demon Trainer", bits, band)
eq("title-only trainer", demon.otherTrainer, true)
eq("non-numeric flags", next(ns.ClassificationCategoriesForNpc("x", "Vendor", bits, band)), nil)

-- Cursor mapping ------------------------------------------------------------

local cx, cy = ns.Location:MapCursorPosition(500, 300, 100, 700, 800, 400)
eq("cursor x", cx, 50)
eq("cursor y", cy, 100)
eq("cursor outside", ns.Location:MapCursorPosition(50, 300, 100, 700, 800, 400), nil)
eq("cursor zero width", ns.Location:MapCursorPosition(500, 300, 100, 700, 0, 400), nil)
eq("cursor nil input", ns.Location:MapCursorPosition(nil, 300, 100, 700, 800, 400), nil)

-- Distance formatting -------------------------------------------------------

eq("FormatDistance(0)", ns.Location:FormatDistance(0), "0 yd")
eq("FormatDistance(42.6)", ns.Location:FormatDistance(42.6), "42 yd")
eq("FormatDistance(999)", ns.Location:FormatDistance(999), "999 yd")
eq("FormatDistance(1234)", ns.Location:FormatDistance(1234), "1.2k yd")
eq("FormatDistance(nil)", ns.Location:FormatDistance(nil), nil)
eq("FormatDistance(-1)", ns.Location:FormatDistance(-1), nil)

-- Location ------------------------------------------------------------------

local function vector(x, y)
    return { x = x, y = y, GetXY = function(self) return self.x, self.y end }
end

local state = { mapID = 1415, zone = "Elwynn Forest", sub = "", pos = vector(0.25, 0.5) }
C_Map = {
    GetBestMapForUnit = function() return state.mapID end,
    GetMapInfo = function() return { name = "Elwynn Forest" } end,
    GetPlayerMapPosition = function() return state.pos end,
}
GetZoneText = function() return state.zone end
GetSubZoneText = function() return state.sub end

local info = ns.Location:Read()
eq("Read mapID", info.mapID, 1415)
eq("Read zone", info.zoneName, "Elwynn Forest")
eq("Read x", info.x, 25)
eq("Read y", info.y, 50)
eq("Format", ns.Location:Format(info), "You  ·  Elwynn Forest  25.0, 50.0")
eq("Format compact", ns.Location:Format(info, true), "Elwynn Forest  25.0, 50.0")
eq("Format no coords", ns.Location:Format(info, false, false), "You  ·  Elwynn Forest")

state.sub = "Goldshire"
eq("Format subzone", ns.Location:Format(ns.Location:Read(), true), "Goldshire  25.0, 50.0")
state.sub = "A subzone name that is far too long to show"

state.pos = { x = 0.1, y = 0.2 }
local plain = ns.Location:Read()
eq("plain x fallback", plain.x, 10)
eq("plain y fallback", plain.y, 20)

state.pos = vector(0, 0)
local origin = ns.Location:Read()
eq("(0,0) rejected x", origin.x, nil)
eq("(0,0) rejected y", origin.y, nil)
check("Format coords fallback", ns.Location:Format(origin):find("Elwynn Forest", 1, true) ~= nil)

C_Map.GetPlayerMapPosition = function() error("boom") end
local broken = ns.Location:Read()
eq("pcall failure x", broken.x, nil)
state.pos = vector(0.5, 0.5)

C_Map = nil
GetZoneText = function() return nil end
GetSubZoneText = function() return nil end
eq("no C_Map format", ns.Location:Format(ns.Location:Read(), true), "Location unavailable")

-- Travel --------------------------------------------------------------------

local function travelConvert(continent, worldX, worldY)
    return 1415 + continent, 0.5, 0.5
end

local travel, travelStats = ns.TravelSpawns(travelConvert,
    { dungeon = true, raid = true, boat = true })
eq("travel spawn count", #travel, 63)
eq("travel converts every row", travelStats.skipped, 0)

local counts = { dungeon = 0, raid = 0, boat = 0 }
local names, ids = {}, {}
local wellFormed, uniqueIds = true, true
for index = 1, #travel do
    local spawn = travel[index]
    local entry = spawn.entry
    if not ns.ClassificationIsPositiveInteger(spawn.mapID)
        or not ns.ClassificationIsCoordinate(spawn.x)
        or not ns.ClassificationIsCoordinate(spawn.y)
        or type(spawn.cats) ~= "table" or type(entry) ~= "table"
        or type(entry.name) ~= "string" or entry.name == ""
        or not ns.ClassificationIsFiniteNumber(entry.id) then
        wellFormed = false
    end
    for key in pairs(spawn.cats) do
        if counts[key] then counts[key] = counts[key] + 1 end
    end
    names[entry.name] = (names[entry.name] or 0) + 1
    if ids[entry.id] then uniqueIds = false end
    ids[entry.id] = true
end
check("travel spawns are well formed", wellFormed)
check("travel entry ids are unique", uniqueIds)
eq("travel dungeon wings", counts.dungeon, 34)
eq("travel raid wings", counts.raid, 6)
eq("travel docks", counts.boat, 23)
eq("travel includes Shadowfang Keep", names["Shadowfang Keep"], 1)
eq("travel lists all Scarlet Monastery wings",
    (names["Scarlet Monastery - Graveyard"] or 0) + (names["Scarlet Monastery - Library"] or 0)
    + (names["Scarlet Monastery - Armory"] or 0) + (names["Scarlet Monastery - Cathedral"] or 0), 4)
eq("travel lists both Booty Bay docks", names["Booty Bay - Ratchet"], 2)
eq("travel labels Orgrimmar's zeppelin docks", names["Orgrimmar Zeppelins"], 4)

for index = 1, #travel do
    if travel[index].entry.name == "Molten Core" then
        eq("raid label carries the level range", travel[index].entry.sub, "Raid 60-60")
        eq("raid category", travel[index].cats.raid, true)
    end
end

-- A spot already on a zone map needs no world conversion, so it still indexes
-- when the client lacks GetMapPosFromWorldPos.
local zoneOnly, zoneStats = ns.TravelSpawns(nil, { dungeon = true, raid = true, boat = true })
eq("zone-only travel spawns", #zoneOnly, 9)
eq("zone-only travel skips the world rows", zoneStats.skipped, 54)
eq("zone-only first map", zoneOnly[1].mapID, 1416)

local broken = ns.TravelSpawns(function() error("boom") end,
    { dungeon = true, raid = false, boat = false })
eq("failing conversion keeps zone rows", #broken, 9)

local dungeonsOnly = ns.TravelSpawns(travelConvert,
    { dungeon = true, raid = false, boat = false })
eq("dungeon-only spawns", #dungeonsOnly, 34)
local raidsOnly = ns.TravelSpawns(travelConvert,
    { dungeon = false, raid = true, boat = false })
eq("raid-only spawns", #raidsOnly, 6)
local boatsOnly = ns.TravelSpawns(travelConvert,
    { dungeon = false, raid = false, boat = true })
eq("boat-only spawns", #boatsOnly, 23)
local none = ns.TravelSpawns(travelConvert,
    { dungeon = false, raid = false, boat = false })
eq("all travel categories off", #none, 0)

-- A conversion outside the map is rejected, not clamped onto its edge; the
-- zone-normalized rows still index.
local outOfRange, outOfRangeStats = ns.TravelSpawns(function() return 1415, 1.5, -0.5 end,
    { dungeon = true, raid = true, boat = true })
eq("out-of-range conversion keeps zone rows", #outOfRange, 9)
eq("out-of-range conversion skips world rows", outOfRangeStats.skipped, 54)

local floatEdge = ns.TravelSpawns(function() return 1415, 1 + 1e-7, -1e-7 end,
    { dungeon = true, raid = false, boat = false })
eq("float-edge x is accepted and clamped", floatEdge[1].x, 100)
eq("float-edge y is accepted and clamped", floatEdge[1].y, 0)

-- IndexTravel wrapper: the client call takes a plain position table.
local function NewIndexHost()
    local host = { stat = {}, added = {} }
    function host:AddSpawn(mapID, x, y, cats, entry)
        self.added[#self.added + 1] = { mapID = mapID, x = x, y = y, cats = cats, entry = entry }
        return true
    end
    return host
end

local savedMap = C_Map
local savedCombat = InCombatLockdown
local savedFrame = WorldMapFrame
local savedPrint = ns.Print
ns.Print = function() end
InCombatLockdown = nil
WorldMapFrame = nil

local requestedContinents = {}
C_Map = { GetMapPosFromWorldPos = function(continentID)
    requestedContinents[continentID] = true
    return 1415, { x = 0.5, y = 0.5 }
end }
local host = NewIndexHost()
local added = ns.IndexTravel(host)
eq("IndexTravel adds all travel places", added, 63)
eq("IndexTravel counts no skips", host.stat.travelSkipped, 0)
eq("IndexTravel passes the zone map through", host.added[1].mapID, 1415)
check("IndexTravel uses world continent IDs", requestedContinents[0] and requestedContinents[1]
    and not requestedContinents[1414] and not requestedContinents[1415])
eq("IndexTravel keeps the world instance ID", host.added[1].entry.instanceID, 33)
check("IndexTravel stores a plain-table conversion", host.added[1].x == 50 and host.added[1].y == 50)

C_Map = { GetMapPosFromWorldPos = function()
    return 1415, { GetXY = function() return 0.25, 0.75 end }
end }
local vectorHost = NewIndexHost()
eq("IndexTravel accepts GetXY positions", ns.IndexTravel(vectorHost), 63)
check("GetXY coordinates are used", vectorHost.added[1].x == 25 and vectorHost.added[1].y == 75)

C_Map = { GetMapPosFromWorldPos = function() error("boom") end }
local failingHost = NewIndexHost()
eq("IndexTravel survives a failing conversion", ns.IndexTravel(failingHost), 9)
eq("IndexTravel counts failing rows", failingHost.stat.travelSkipped, 54)

C_Map = nil
local missingHost = NewIndexHost()
eq("IndexTravel without world lookup adds zone rows", ns.IndexTravel(missingHost), 9)
eq("IndexTravel without world lookup counts skips", missingHost.stat.travelSkipped, 54)

-- Dungeon pins: the entrance entry carries the instance ID, and opening it
-- is refused in combat or when the client has no map for the instance.
local entranceNode = { entries = { { kind = "npc", id = 1 },
    { kind = "entrance", id = 900000330, instanceID = 33 } } }
local foundEntrance = ns.FindEntrance(entranceNode)
eq("FindEntrance returns the entrance", foundEntrance and foundEntrance.instanceID, 33)
eq("FindEntrance ignores ordinary nodes", ns.FindEntrance({ entries = { { kind = "npc", id = 1 } } }), nil)

local openedMap
ns.instanceToArea = { [33] = 209 }
ns.areaToMap = { [209] = 310 }
C_Map = {
    GetWorldPosFromMapPos = function(mapID) return mapID == 310 and 33 or 0 end,
    OpenWorldMap = function(mapID) openedMap = mapID return true end,
}
eq("OpenDungeonMap opens the instance", ns:OpenDungeonMap({ instanceID = 33 }), true)
eq("OpenDungeonMap uses the UI map ID", openedMap, 310)

InCombatLockdown = function() return true end
eq("OpenDungeonMap refuses combat", ns:OpenDungeonMap({ instanceID = 33 }), false)
InCombatLockdown = nil

openedMap = nil
ns.areaToMap[209] = 1415
eq("OpenDungeonMap refuses a map from a different instance", ns:OpenDungeonMap({ instanceID = 33 }), false)
eq("OpenDungeonMap reports a missing map", ns:OpenDungeonMap({ instanceID = 2959 }), false)
eq("OpenDungeonMap leaves the map alone in both cases", openedMap, nil)

C_Map = savedMap
InCombatLockdown = savedCombat
WorldMapFrame = savedFrame
ns.Print = savedPrint

print(("%d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
