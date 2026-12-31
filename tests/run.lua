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
loadModule("MapCompatibility.lua")("ForeverWayfinder", ns)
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

-- Mock access predicates model rejected values, not native Secret Values.
local restricted = {}
issecretvalue = function(value) return value == restricted or value == 12345 or value == "hidden" end
eq("restricted numeric value rejected", ns.ClassificationIsFiniteNumber(12345), false)
eq("restricted string rejected", ns.ClassificationNormalizeText("hidden"), "")
C_Map = {
    GetBestMapForUnit = function() return 1415 end,
    GetPlayerMapPosition = function() return { x = restricted, y = 0.5 } end,
    GetMapInfo = function() return { name = "hidden" } end,
}
GetZoneText = function() return "hidden" end
GetSubZoneText = function() return restricted end
local opaque = ns.Location:Read()
eq("restricted position unavailable", opaque.x, nil)
eq("restricted zone unavailable", opaque.zoneName, nil)
eq("restricted subzone unavailable", opaque.subZone, nil)
eq("restricted distance unavailable", ns.Location:FormatDistance(12345), nil)
C_Map.GetPlayerMapPosition = function()
    return { x = 0.5, y = 0.5, GetXY = function() return restricted, restricted end }
end
eq("restricted vector accessor does not fall back to fields", ns.Location:Read().x, nil)
C_Map.GetPlayerMapPosition = function() return setmetatable({}, { __index = function() error("opaque") end }) end
eq("inaccessible vector field is unavailable", ns.Location:Read().x, nil)
canaccessvalue = function(value) return value ~= 29 end
eq("inaccessible numeric value rejected", ns.ClassificationIsFiniteNumber(29), false)
canaccessvalue = function() error("predicate failed") end
eq("failed predicate fails closed", ns.ClassificationIsFiniteNumber(42), false)
issecretvalue, canaccessvalue = nil, nil
C_Map = nil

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
local secureCalls = 0
securecallfunction = function(fn, ...)
    secureCalls = secureCalls + 1
    return fn(...)
end
WorldMapFrame = {
    IsShown = function() return openedMap ~= nil end,
    GetMapID = function() return openedMap end,
}
ns.instanceToArea = { [33] = 209 }
ns.areaToMap = { [209] = 310 }
C_Map = {
    GetWorldPosFromMapPos = function(mapID) return mapID == 310 and 33 or 0 end,
    OpenWorldMap = function(mapID) openedMap = mapID return true end,
}
eq("OpenDungeonMap opens the instance", ns:OpenDungeonMap({ instanceID = 33 }), true)
eq("OpenDungeonMap uses the UI map ID", openedMap, 310)
eq("native opener uses secure-call capability", secureCalls, 1)
local opener = C_Map.OpenWorldMap
openedMap = nil
C_Map.OpenWorldMap = function() return nil end
eq("successful call without display is failure", ns.MapCompatibility:Open(310), false)
C_Map.OpenWorldMap = function() openedMap = 311 end
eq("wrong map is not success", ns.MapCompatibility:Open(310), false)
C_Map.OpenWorldMap = function() error("restricted") end
eq("native restriction produces failure", ns.MapCompatibility:Open(310), false)
C_Map.OpenWorldMap = opener
local dispatch = securecallfunction
securecallfunction = nil
eq("missing secure opener is a manual fallback", ns.MapCompatibility:Open(310), false)
eq("already displayed map needs no opener", ns.MapCompatibility:Open(311), true)
securecallfunction = dispatch
Enum = { InputDeviceInterfaceType = { Gamepad = 2 } }
C_InputInterfaceStyle = { GetCurrentStyle = function() return 2 end }
eq("gamepad opening requires manual interaction", ns.MapCompatibility:Open(310), false)
eq("already displayed gamepad map can be used", ns.MapCompatibility:Open(311), true)
Enum, C_InputInterfaceStyle = nil, nil
openedMap = 310

InCombatLockdown = function() return true end
eq("OpenDungeonMap refuses combat", ns:OpenDungeonMap({ instanceID = 33 }), false)
InCombatLockdown = nil

openedMap = nil
ns.areaToMap[209] = 1415
eq("OpenDungeonMap refuses a map from a different instance", ns:OpenDungeonMap({ instanceID = 33 }), false)
eq("OpenDungeonMap reports a missing map", ns:OpenDungeonMap({ instanceID = 2959 }), false)
eq("OpenDungeonMap leaves the map alone in both cases", openedMap, nil)

securecallfunction = nil
C_Map = savedMap
InCombatLockdown = savedCombat
WorldMapFrame = savedFrame
ns.Print = savedPrint

-- Navigation: only the documented provider contract and Wayfinder ownership.
loadModule("Waypoints.lua")("ForeverWayfinder", ns)
ns.db = { walkingRoutes = true }
local navigation = ns.Waypoints
local owner = "ForeverWayfinder"
local route, submitted, refuse, cancelRefuse, adds
local api = {
    version = 2, minor = 18,
    NavigateRoute = function(source, stops, options)
        submitted = { source = source, stops = stops, options = options }
        if refuse then return false end
        route = { owner = source, busy = true, pending = true }
        return true
    end,
    CurrentStop = function(source) return route and route.owner == source and 1 or nil end,
    JourneyState = function() return route end,
    Cancel = function(source)
        if cancelRefuse or not route or route.owner ~= source then return false end
        route = nil
        return true
    end,
}
ShortestPathForever = { API = api }
C_AddOns = { IsAddOnLoaded = function(name) return name == "TomTom" end }
local foreign = { 1415, 0.1, 0.1, from = "AnotherAddon" }
TomTom = {
    waypoints = { [1415] = { foreign } },
    AddWaypoint = function(self, mapID, x, y, opts)
        adds = (adds or 0) + 1
        local uid = { mapID, x, y, from = opts.from, title = opts.title }
        local map = self.waypoints[mapID] or {}
        self.waypoints[mapID] = map
        map[#map + 1] = uid
        return uid
    end,
    RemoveWaypoint = function(self, uid)
        for key, candidate in pairs(self.waypoints[uid[1]]) do
            if candidate == uid then self.waypoints[uid[1]][key] = nil end
        end
    end,
}
eq("route provider detected", navigation:IsAvailable(), true)
eq("invalid coordinate refused", navigation:Set(1415, -1, 0.5), false)
eq("invalid coordinate never submitted", submitted, nil)
eq("walk navigation accepted", navigation:Set(1415, 0.2, 0.3, "Banker"), true)
eq("route owned by Wayfinder", submitted.source, owner)
eq("walking only policy", submitted.options.policy, "walking")
eq("destination map", submitted.stops[1].map, 1415)
eq("destination title", submitted.stops[1].title, "Banker")
eq("destination normalized x", submitted.stops[1].x, 0.2)
eq("does not also add a TomTom waypoint", adds, nil)
eq("planning status", navigation:GetStatus(), "Planning walking route...")
route.pending = false
route.failure = "unreachable"
eq("route failure status", navigation:GetStatus(), "Walking route unavailable")
route.failure = nil
refuse = true
eq("provider refusal does not fall back silently", navigation:Set(1415, 0.3, 0.4), false)
eq("previous journey remains owned", navigation:HasWaypoint(), true)
eq("no TomTom on provider refusal", adds, nil)
refuse = false
cancelRefuse = true
eq("route clear refusal reported", navigation:ClearLast(), false)
eq("refused clear preserves ownership", navigation:HasWaypoint(), true)
cancelRefuse = false
eq("clear owned route", navigation:ClearLast(), true)
eq("route cleared", navigation:HasWaypoint(), false)
route = { owner = "OtherAddon", busy = true }
eq("foreign journey not treated as ours", navigation:HasWaypoint(), false)
eq("foreign journey not cancelled", navigation:ClearLast(), false)
eq("foreign journey preserved", route.owner, "OtherAddon")
api.minor = 5
eq("old router falls back to real TomTom", navigation:Set(1415, 0.7, 0.6, "Vendor"), true)
eq("TomTom used once", adds, 1)
api.minor = 18
ns.db.walkingRoutes = false
eq("disabled walking preference uses TomTom", navigation:Set(1415, 0.8, 0.6, "Vendor 2"), true)
eq("only latest owned TomTom waypoint remains", #navigation:FindWaypoints(), 1)
eq("TomTom clear succeeds", navigation:ClearLast(), true)
eq("foreign TomTom pin preserved", TomTom.waypoints[1415][1], foreign)
eq("foreign journey still preserved", route.owner, "OtherAddon")
eq("create fallback before switching providers", navigation:Set(1415, 0.9, 0.6, "Vendor 3"), true)
ns.db.walkingRoutes = true
eq("routing replaces owned fallback", navigation:Set(1415, 0.6, 0.6, "Trainer"), true)
eq("owned TomTom fallback removed on successful route", #navigation:FindWaypoints(), 0)
eq("foreign TomTom pin untouched by provider switch", TomTom.waypoints[1415][1], foreign)
eq("new walking route can be cleared", navigation:ClearLast(), true)
ns.db.walkingRoutes = false
C_AddOns.IsAddOnLoaded = function() return false end
eq("compatibility shim not used as TomTom-only provider", navigation:IsAvailable(), false)
ns.db.walkingRoutes = true
InCombatLockdown = function() return true end
eq("combat navigation refused", navigation:Set(1415, 0.1, 0.2), false)
InCombatLockdown = nil
ShortestPathForever, TomTom, C_AddOns = nil, nil, nil
eq("missing providers do not error", navigation:IsAvailable(), false)
eq("missing providers cannot set waypoint", navigation:Set(1415, 0.1, 0.2), false)

print(("%d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
