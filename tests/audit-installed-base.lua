-- Optional companion to audit-installed-base.py. Base data only, not native WoW.
local ns = {}
local function module(name) assert(loadfile(name))("ForeverWayfinder", ns) end
module("Classification.lua")
module("ZoneMap.lua")
module("Data.lua")
module("Travel.lua")
local rows = dofile(assert(arg[1], "base fixture required"))
local modules = {}
QuestieLoader = { ImportModule = function(_, name)
    if not modules[name] then modules[name] = { private = {} } end
    return modules[name]
end }
dofile("../QuestieDB/support/Forever/Zones/areaIdToUiMapId.lua")
dofile("../QuestieDB/support/Forever/FactionTemplates/factionTemplateClassic.lua")
local function provider(ids, data)
    local function get(id,key) return data[id] and data[id][key] end
    return { GetAllIds = function() return ids end, Get = get, GetRaw = get,
        GetAll = function(id, keys)
            local out = {}
            for index,key in ipairs(keys) do out[index] = get(id,key) end
            return out
        end }
end
ns.questieDB = { Support = { Get = function(name) return modules[name] end } }
ns.npcDB = provider(rows.npcIds, rows.npcs)
ns.objectDB = provider(rows.objIds, rows.objects)
ns.band = function(a,b)
    local result, place = 0, 1
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then result = result + place end
        a,b,place = math.floor(a/2),math.floor(b/2),place*2
    end
    return result
end
ns.db = { factionFilter = true, categories = {} }
ns.initialized = true
ns.Print = function(_,msg) print(msg) end
ns.Refresh = function() end
local ok,msg = ns:BuildZoneMap()
assert(ok,msg)
print("Parsed mapping entries: " .. msg)
local now,ticker,faction = 0,nil,"Alliance"
GetTime = function() return now end
GetTimePreciseSec = os.clock
UnitFactionGroup = function() return faction end
C_Timer = { After = function() error("unexpected queued scan") end,
    NewTicker = function(_,fn) ticker=fn; return { Cancel=function() ticker=nil end } end }
for _,f in ipairs({"Alliance","Horde","All"}) do
    faction = f
    ns.db.factionFilter = f ~= "All"
    now = now + 10
    assert(ns:StartScan())
    for i=1,2000 do if not ticker then break end; now=now+.05; ticker() end
    assert(ns.ready, ns.lastScan.reason)
    print(("%s: %d nodes, %d maps, %d NPC records, %d mailboxes; %d invalid records, %d invalid spawns, %d unavailable, %d unmapped, %d unknown faction; %d scan errors; %d slices, max %d units / %.2f ms"):format(
        f, ns.stat.nodes, ns.stat.mapCount, ns.stat.npcs, ns.stat.mailboxes,
        ns.stat.invalidRecords, ns.stat.invalidSpawns, ns.stat.unavailablePositions,
        ns.stat.unmappedAreas, ns.stat.unknownFaction, ns.stat.npcErrors + ns.stat.objectErrors + ns.stat.travelErrors,
        ns.lastScan.slices, ns.lastScan.maxSliceProcessed, ns.lastScan.maxSliceDuration * 1000))
    if f == "All" then
        for _, item in ipairs(ns.stat.invalidRecordSamples) do print("Invalid base record:", item.kind, item.id, item.reason) end
    end
    assert(ns.stat.npcErrors == 0 and ns.stat.objectErrors == 0 and ns.stat.travelErrors == 0, "base scan record errors")
end

