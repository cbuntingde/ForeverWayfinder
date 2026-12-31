-- Dependency lifecycle and schema tests with a minimal client event harness.
local ns, frames = {}, {}
local checks, failures = 0, 0
local function check(name, condition)
    checks = checks + 1
    if not condition then failures = failures + 1; print("FAIL " .. name) end
end
CreateFrame = function()
    local frame = { events = {} }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:SetScript(_, handler) self.handler = handler end
    frames[#frames + 1] = frame
    return frame
end
SlashCmdList = {}
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
local combat = true
InCombatLockdown = function() return combat end
GetTime = function() return 100 end
local function load(name) assert(loadfile(name))("ForeverWayfinder", ns) end
load("Classification.lua")
load("MapCompatibility.lua")
load("Core.lua")
load("ZoneMap.lua")
load("Pins.lua")
load("Data.lua")
local startup = frames[1]
local function event(name, arg)
    if startup.events[name] then startup.handler(startup, name, arg) end
end
local ui, minimap, browser = 0, 0, 0
ns.CreateUI = function() ui = ui + 1 end
ns.CreateMinimapButton = function() minimap = minimap + 1 end
ns.SetupBrowser = function() browser = browser + 1; error("mock layout constructor failure") end
local provider = { GetAllIds = function() return {} end, Get = function() end, GetRaw = function() end, GetAll = function() return {} end }
local attempts, registers = 0, 0
local lib
GetLibQuestieDB = function(version, consumer)
    attempts = attempts + 1
    assert(version == 4 and consumer == "ForeverWayfinder")
    return lib, "missing provider"
end
ForeverWayfinderDB = { hideMinimapButton = true }
event("ADDON_LOADED", "ForeverWayfinder")
check("missing dependency blocks readiness but initializes DB", ns.dbInitialized and not ns.initialized and ns.blocked and ns.db.schemaVersion == 2)
check("legacy flag migrated", ns.db.showMinimapButton == false and ns.db.hideMinimapButton == nil)
check("surfaces recover independently", ui == 1 and minimap == 1 and browser == 1 and ns.surfaceErrors.SetupBrowser)
check("unrelated addon does not trigger a retry", (function() event("ADDON_LOADED", "OtherAddon"); return attempts == 1 end)())
event("PLAYER_LOGIN")
check("login retries blocked dependencies", attempts == 2 and ns.loggedIn and ns.blocked and not ns.scanPending)
lib = { Npc = provider, Object = {}, Support = { Get = function() return {} end } }
event("ADDON_LOADED", "QuestieDB")
check("incomplete provider not published", attempts == 3 and ns.blocked and not ns.npcDB)
lib.Object = provider
HandyNotes = { RegisterPluginDB = function() registers = registers + 1; error("registration temporarily failed") end }
event("ADDON_LOADED", "HandyNotes")
check("invalid zones not published", ns.blocked and not ns.areaToMap and registers == 0)
lib.Support.Get = function(name)
    if name == "ZoneDB" then return { private = { areaIdToUiMapId = "return { [1] = 1415 }" } } end
    return {}
end
local ok = ns:StartScan()
check("registration failure blocks manual refresh", not ok and ns.blocked and not ns.registered and not ns.initialized and registers == 1)
HandyNotes.plugins = { ForeverWayfinder = {} }
check("pre-existing plugin is not overwritten", not ns:StartScan() and registers == 1 and ns.blocked:find("reload required", 1, true))
HandyNotes.plugins = {}
HandyNotes.RegisterPluginDB = function(_, name, handler, options)
    assert(name == "ForeverWayfinder" and type(handler) == "table" and type(options) == "table")
    registers = registers + 1
end
event("ADDON_LOADED", "HandyNotes")
check("late provider recovers and queues scan during combat", ns.initialized and ns.registered and not ns.blocked and ns.scanPending and ns.lastScan.state == "queued")
check("validated data published", ns.npcDB == provider and ns.areaToMap[1] == 1415)
check("broken optional surface not recreated", browser == 1 and ns.surfaceErrors.SetupBrowser)
check("listener released after successful init", not startup.events.ADDON_LOADED)
check("initialization is idempotent", ns:Init() and registers == 2)
check("registration is idempotent", ns:RegisterHandyNotes() and registers == 2)
ns.UpdateUIStatus = function() error("mock status failure") end
ns:Refresh()
check("refresh surface errors cannot escape into scanner", ns.surfaceErrors.UpdateUIStatus ~= nil)
ns.UpdateUIStatus = function() end
ns:Refresh()
check("transient refresh diagnostic clears on success", ns.surfaceErrors.UpdateUIStatus == nil)
-- Exercise a real scan after release of combat, including a failing presentation callback.
local ticker
C_Timer = { NewTicker = function(_, callback)
    ticker = callback
    return { Cancel = function() end }
end, After = function(_, callback) callback() end }
UnitFactionGroup = function() return "Alliance" end
combat = false
ns.UpdateUIStatus = function() error("mock scan status failure") end
event("PLAYER_REGEN_ENABLED")
check("queued recovery starts real scan after combat", ns.scan and not ns.scanPending and ticker)
for _ = 1, 10 do if ns.scan then ticker() end end
check("index reaches complete despite presentation callback failure", ns.ready and ns.lastScan.state == "complete")
ns.UpdateUIStatus = nil
combat = true
-- Exercise the non-event recovery path, too.
ns.initialized = false; ns.blocked = "mock retry"; ns.scanPending = false
check("manual Scan retries initialization", ns:StartScan() and ns.initialized and ns.scanPending and registers == 2)

ForeverWayfinderDB = { schemaVersion = 0, showMinimapButton = true, hideMinimapButton = true, browserPosition = {}, categories = { vendor = "bad" }, pinScale = 0/0 }
ns:InitDB()
check("explicit new flag wins legacy conflict", ns.db.showMinimapButton and not ns.db.hideMinimapButton)
check("malformed settings normalized", ns.db.categories.vendor == ns.defaultCategories.vendor and ns.db.pinScale == ns.defaults.pinScale and not ns.db.browserPosition)
ns.db.hideMinimapButton = true
ns:InitDB()
check("current schema does not replay migration", ns.db.showMinimapButton and not ns.db.hideMinimapButton and ns.db.schemaVersion == 2)
local future = { schemaVersion = 99, enabled = false, categories = { vendor = false, unknown = {} }, uiPosition = { point = "CENTER", x = 1, y = 2 }, unknown = {} }
ForeverWayfinderDB = future
ns:InitDB()
check("newer schema preserved with detached session settings", ns.futureDBVersion == 99 and ns.db ~= future and not ns.db.enabled and ns.db.categories ~= future.categories and ns.db.uiPosition ~= future.uiPosition)
ns.db.categories.vendor = true
ns.db.uiPosition.x = 50
ns:ResetSettings()
check("reset does not mutate newer persistent settings", future.schemaVersion == 99 and future.enabled == false and future.categories.vendor == false and future.uiPosition.x == 1 and future.unknown and ns.db.schemaVersion == 2)
ForeverWayfinderDB = "corrupt"
ns:InitDB()
check("corrupt root rebuilt", type(ForeverWayfinderDB) == "table" and ns.db == ForeverWayfinderDB and ns.db.schemaVersion == 2 and not ns.futureDBVersion)
ns:ResetSettings()
check("normal reset retains version", ns.db.schemaVersion == 2)
print(("%d lifecycle checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
