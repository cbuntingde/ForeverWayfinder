-- Deterministic scanner and dependency-format regression tests. No game client needed.
local ns = {}
local checks, failures = 0, 0
local function check(name, condition)
    checks = checks + 1
    if not condition then failures = failures + 1; print("FAIL " .. name) end
end
local function module(name) assert(loadfile(name))("ForeverWayfinder", ns) end
module("Classification.lua")
module("ZoneMap.lua")
module("Data.lua")
module("Travel.lua")
local function band(a,b)
    local result, place = 0, 1
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then result = result + place end
        a,b,place=math.floor(a/2),math.floor(b/2),place*2
    end
    return result
end
ns.band = band
local zones = { private = {
    areaIdToUiMapId = "return { [1] = 1415, -- comment\n [2] = 1453; [3] = 0 }",
    areaIdToUiMapIdOverride = "return { [2] = 1454, [4] = 1455, }",
} }
ns.questieDB = { Support = { Get = function(name)
    if name == "ZoneDB" then return zones end
    return { factionTemplate = { [10] = 12, [20] = 10 } }
end } }
check("literal zone mapping succeeds", ns:BuildZoneMap())
check("override wins", ns.areaToMap[2] == 1454)
check("suppression is preserved", ns.suppressedAreas[3] and not ns.areaToMap[3])
check("optional faction templates loaded", ns.factionTemplates[10] == 12)
local valid = zones.private.areaIdToUiMapId
zones.private.areaIdToUiMapId = "return (function() while true do end end)()"
check("nonliteral zone data rejected without execution", not ns:BuildZoneMap())
zones.private.areaIdToUiMapId = valid
check("map reload succeeds", ns:BuildZoneMap())

local now, precise, combat, faction = 0, 0, false, "Alliance"
GetTime = function() return now end -- deliberately frame-cached
GetTimePreciseSec = function() return precise end
UnitFactionGroup = function() return faction end
InCombatLockdown = function() return combat end
local active, starts, timers = nil, 0, {}
C_Timer = {
    NewTicker = function(interval, fn)
        starts = starts + 1
        local ticker = { fn = fn, interval = interval }
        function ticker:Cancel() if active == self then active = nil end end
        active = ticker
        return ticker
    end,
    After = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn } end,
}
local function tick()
    now = now + 0.05
    if active then active.fn() end
end
local ids = {}; for i=1,500 do ids[i]=i end
local reads, objectEnumerations, refreshes = 0, 0, 0
ns.npcDB = {
    GetAllIds = function() precise=precise+.004; return ids end,
    GetAll = function(id) reads=reads+1; precise=precise+.00075; return {"Vendor "..id,"Armor","AH",4} end,
    Get = function(id, key) if key == "spawns" then return { [1]={{id/10,10}} } end end,
    GetRaw = function() return nil end,
}
ns.objectDB = {
    GetAllIds = function() objectEnumerations=objectEnumerations+1; return { 1,2,3 } end,
    Get = function(id,key)
        if key == "name" then return "Mailbox" end
        if key == "spawns" then return { [1]={{20,id}} } end
        if key == "factionID" then return id == 1 and 10 or id == 2 and 20 or 0 end
    end,
    GetRaw = function() return nil end,
}
ns.initialized=true
ns.db={factionFilter=true,categories={mailbox=false}}
ns.Print=function() end
ns.Refresh=function() refreshes=refreshes+1 end
ns.UpdateUIStatus=function() end
local ok,what=ns:StartScan()
check("scan scheduled, not enumerated inline", ok and what=="started" and ns.scan.phase=="enumerating-npcs")
check("ticker interval is limited", active.interval==0.05)
local old=active
local _,repeatState=ns:StartScan()
check("duplicate active refresh coalesces", repeatState=="already-indexing" and starts==1 and active==old)
tick()
check("NPC enumeration isolated from records", reads==0 and ns.scan.phase=="enumerating-objects")
tick()
check("object enumeration isolated and independent of mailbox visibility", reads==0 and objectEnumerations==1 and ns.scan.phase=="npcs")
tick()
check("real deadline applies even with cached GetTime", reads==3 and ns.scan.maxSliceProcessed==3)
combat=true
local before=reads; tick(); tick()
check("scan does no record work in combat", reads==before)
combat=false
ns.db.factionFilter=false
local _,queued=ns:StartScan()
check("changed filter invalidates active generation", queued=="queued" and not active and ns.scanPending and not ns.ready)
old.fn()
check("cancelled ticker callback ignored", reads==before)
ns:StartScan()
check("repeated queued requests share one timer", #timers==1)
ns.db.factionFilter=true
now=now+5; timers[1].fn(); timers={}
check("queued scan uses latest filter", starts==2 and ns.scan.factionFilter==true)
for i=1,1000 do if not active then break end;tick() end
check("scan completes and cancels ticker", ns.ready and not active and not ns.scan)
check("all NPC IDs processed", ns.stat.npcs==500)
check("mailboxes filtered by faction", ns.stat.mailboxes==2)
check("completed scan records actual timing", ns.lastScan.maxSliceDuration>0 and ns.lastScan.overBudgetSlices>0)
check("record cap never exceeded", ns.lastScan.maxSliceProcessed<=ns.scanLimits.maxSteps)
check("travel is indexed and reports missing conversion", ns.stat.travelAdded==9 and ns.stat.travelSkipped==54)
now=now+5; combat=true
local _,waiting=ns:StartScan()
check("new scan request waits during combat", waiting=="queued" and ns.scanPending and not active)
combat=false; ns:StartScan();check("queued request resumes after combat", active~=nil and not ns.scanPending)
-- Without a high resolution clock the independent count cap still holds.
GetTimePreciseSec=nil; debugprofilestop=nil
local prior=reads;tick();tick();tick()
check("count ceiling enforced when only frame clock exists", reads-prior==ns.scanLimits.maxSteps)
ns.npcDB.GetAllIds=function() error("offline") end
-- Force a new configuration and let the pending timer run.
ns.db.factionFilter=false;now=now+5;ns:StartScan();tick()
check("enumeration errors cancel ticker and report failed scan", not active and not ns.ready and ns.lastScan.state=="failed")
print(("%d scanner checks, %d failures"):format(checks,failures))
os.exit(failures==0 and 0 or 1)
