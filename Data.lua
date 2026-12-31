local ADDON, ns = ...

local floor = math.floor


-- Vendor stock icons. The first matching keyword wins, so profession-supply words sit above
-- the retail-type words ("Leatherworking Supplies" before "leather" armor).
local VENDOR_ICONS = {
    reagents = "Interface\\Minimap\\tracking\\reagents",
    poisons = "Interface\\Minimap\\tracking\\poisons",
    ammunition = "Interface\\Minimap\\tracking\\ammunition",
    food = "Interface\\Icons\\INV_Misc_Food_15",
    weapons = "Interface\\Icons\\INV_Sword_04",
    armor = "Interface\\Icons\\INV_Chest_Chain_04",
    bags = "Interface\\Icons\\INV_Misc_Bag_10",
    tabard = "Interface\\Icons\\INV_Shirt_GuildTabard_01",
    mount = "Interface\\Icons\\Ability_Mount_RidingHorse",
    alchemy = "Interface\\Icons\\trade_alchemy",
    blacksmithing = "Interface\\Icons\\trade_blacksmithing",
    enchanting = "Interface\\Icons\\trade_engraving",
    engineering = "Interface\\Icons\\trade_engineering",
    herbalism = "Interface\\Icons\\trade_herbalism",
    leatherworking = "Interface\\Icons\\trade_leatherworking",
    mining = "Interface\\Icons\\trade_mining",
    skinning = "Interface\\Icons\\inv_misc_pelt_wolf_01",
    tailoring = "Interface\\Icons\\trade_tailoring",
    cooking = "Interface\\Icons\\INV_Misc_Food_15",
    fishing = "Interface\\Icons\\trade_fishing",
    jewelcrafting = "Interface\\Icons\\inv_misc_gem_01",
    inscription = "Interface\\Icons\\inv_inscription_tradeskill01",
}

local VENDOR_ICON_KEYWORDS = {
    { "reagent", "reagents" },
    { "poison", "poisons" },
    { "ammunition", "ammunition" },
    { "arrow", "ammunition" },
    { "bullet", "ammunition" },
    { "alchemy", "alchemy" },
    { "blacksmith", "blacksmithing" },
    { "enchant", "enchanting" },
    { "engineering", "engineering" },
    { "herbalism", "herbalism" },
    { "leatherworking", "leatherworking" },
    { "mining", "mining" },
    { "skinning", "skinning" },
    { "tailoring", "tailoring" },
    { "cooking", "cooking" },
    { "fishing", "fishing" },
    { "fisher", "fishing" },
    { "jewel", "jewelcrafting" },
    { "inscription", "inscription" },
    { "potion", "alchemy" },
    { "food", "food" },
    { "drink", "food" },
    { "baker", "food" },
    { "butcher", "food" },
    { "bartender", "food" },
    { "barmaid", "food" },
    { "waitress", "food" },
    { "chef", "food" },
    { "cook", "food" },
    { "meat", "food" },
    { "fruit", "food" },
    { "fish", "food" },
    { "smokywood", "food" },
    { "brew", "food" },
    { "horse", "mount" },
    { "mount", "mount" },
    { "tabard", "tabard" },
    { "bag", "bags" },
    { "bow", "weapons" },
    { "gun", "weapons" },
    { "weapon", "weapons" },
    { "sword", "weapons" },
    { "axe", "weapons" },
    { "mace", "weapons" },
    { "dagger", "weapons" },
    { "blade", "weapons" },
    { "staff", "weapons" },
    { "polearm", "weapons" },
    { "fletch", "weapons" },
    { "armor", "armor" },
    { "armour", "armor" },
    { "armorer", "armor" },
    { "shield", "armor" },
    { "clothier", "armor" },
    { "cloth", "armor" },
    { "leather", "armor" },
    { "mail", "armor" },
    { "plate", "armor" },
    { "robe", "armor" },
}

local function Lower(value)
    return ns.ClassificationNormalizeText(value)
end

local function Find(text, needle)
    return text:find(needle, 1, true) ~= nil
end

local function VendorStockIcon(subName)
    local sub = Lower(subName)
    if sub == "" then return nil end
    for index = 1, #VENDOR_ICON_KEYWORDS do
        local rule = VENDOR_ICON_KEYWORDS[index]
        if Find(sub, rule[1]) then
            return VENDOR_ICONS[rule[2]]
        end
    end
    return nil
end

local function FlagBits()
    local lib = ns.questieDB
    local enum = lib and lib.Enum and lib.Enum.npcFlags or {}
    if type(enum) ~= "table" then enum = {} end
    local function ReadFlag(key, fallback)
        local value = enum[key]
        if type(value) ~= "number" or value <= 0 or value % 1 ~= 0 then
            return fallback
        end
        return value
    end
    return {
        VENDOR = ReadFlag("VENDOR", 4),
        FLIGHT_MASTER = ReadFlag("FLIGHT_MASTER", 8),
        TRAINER = ReadFlag("TRAINER", 16),
        SPIRIT_HEALER = ReadFlag("SPIRIT_HEALER", 32),
        INNKEEPER = ReadFlag("INNKEEPER", 128),
        BANKER = ReadFlag("BANKER", 256),
        TABARD_DESIGNER = ReadFlag("TABARD_DESIGNER", 1024),
        BATTLEMASTER = ReadFlag("BATTLEMASTER", 2048),
        AUCTIONEER = ReadFlag("AUCTIONEER", 4096),
        STABLEMASTER = ReadFlag("STABLEMASTER", 8192),
        REPAIR = ReadFlag("REPAIR", 16384),
        BARBER = ReadFlag("BARBER", 33554432),
        TRANSMOGRIFIER = ReadFlag("TRANSMOGRIFIER", 536870912),
    }
end

-- Composed NPC faction labels have priority. For missing labels and mailbox
-- objects, the published FactionTemplate EnemyGroup mask can identify hostile
-- player groups. Unknown data remains visible and is explicitly counted.
function ns:FactionAllowed(friendlyToFaction, factionID)
    local filter = self.db.factionFilter
    if self.scan then filter = self.scan.factionFilter end
    if not filter or not self.myFaction then return true end
    if friendlyToFaction == "A" then return self.myFaction == "Alliance" end
    if friendlyToFaction == "H" then return self.myFaction == "Horde" end
    if friendlyToFaction == "AH" or factionID == 0 then return true end
    local mask = self.factionTemplates and self.factionTemplates[factionID]
    if ns.ClassificationIsNonNegativeInteger(mask) then
        -- EnemyGroup flags: all players=1, Alliance=2, Horde=4.
        return ns.band(mask, self.myFaction == "Alliance" and 3 or 5) == 0
    end
    self.stat.unknownFaction = (self.stat.unknownFaction or 0) + 1
    return true
end

--------------------------------------------------------------------------------------------
-- Index construction
--------------------------------------------------------------------------------------------

function ns:ResetIndex()
    self.index = {}
    self.descCache = {}
    self.mapNameCache = {}
    self.rowCache = nil
    self.stat = {
        nodes = 0, mapCount = 0, npcs = 0, mailboxes = 0,
        invalidRecords = 0, invalidSpawns = 0, unavailablePositions = 0,
        suppressedSpawns = 0, unmappedAreas = 0, npcErrors = 0, objectErrors = 0,
        travelErrors = 0, travelSkipped = 0, travelAdded = 0, unknownFaction = 0,
        invalidSpawnReasons = {}, invalidSpawnSamples = {}, invalidRecordSamples = {},
        unavailablePositionSamples = {}, unmappedAreaSamples = {},
    }
    self.ready = false
end

function ns:RecordScanError(kind, id, message)
    local scan = self.scan
    if not scan then return end
    scan.errors = scan.errors or {}
    if #scan.errors < 5 then
        scan.errors[#scan.errors + 1] = { kind = kind, id = id, message = tostring(message) }
    end
    local key = kind == "npc" and "npcErrors" or kind == "travel" and "travelErrors" or "objectErrors"
    self.stat[key] = (self.stat[key] or 0) + 1
end

function ns:RecordInvalidSpawn(reason, entry, zoneID, spawn, mapID)
    local stat = self.stat
    stat.invalidSpawns = (stat.invalidSpawns or 0) + 1
    stat.invalidSpawnReasons = stat.invalidSpawnReasons or {}
    stat.invalidSpawnReasons[reason] = (stat.invalidSpawnReasons[reason] or 0) + 1
    stat.invalidSpawnSamples = stat.invalidSpawnSamples or {}
    if #stat.invalidSpawnSamples < 20 then
        stat.invalidSpawnSamples[#stat.invalidSpawnSamples + 1] = {
            reason = reason,
            name = type(entry) == "table" and entry.name or "Unknown",
            id = type(entry) == "table" and entry.id or "unknown",
            zoneID = zoneID or "unknown",
            mapID = mapID or "unknown",
            x = type(spawn) == "table" and tostring(spawn[1]) or "n/a",
            y = type(spawn) == "table" and tostring(spawn[2]) or "n/a",
        }
    end
end

function ns:RecordUnavailablePosition(entry, zoneID, spawn, mapID)
    local stat = self.stat
    stat.unavailablePositions = (stat.unavailablePositions or 0) + 1
    stat.unavailablePositionSamples = stat.unavailablePositionSamples or {}
    if #stat.unavailablePositionSamples < 20 then
        stat.unavailablePositionSamples[#stat.unavailablePositionSamples + 1] = {
            name = type(entry) == "table" and entry.name or "Unknown",
            id = type(entry) == "table" and entry.id or "unknown",
            zoneID = tostring(zoneID),
            mapID = mapID or "unknown",
        }
    end
end

function ns:RecordSuppressedSpawns(list)
    self.stat.suppressedSpawns = (self.stat.suppressedSpawns or 0) + (type(list) == "table" and #list or 0)
end

function ns:IsSuppressedArea(areaID)
    return self.suppressedAreas ~= nil and self.suppressedAreas[areaID] == true
end

function ns:RecordUnmappedArea(entry, areaID, list)
    local stat = self.stat
    stat.unmappedAreas = (stat.unmappedAreas or 0) + 1
    stat.unmappedAreaSamples = stat.unmappedAreaSamples or {}
    if #stat.unmappedAreaSamples < 20 then
        stat.unmappedAreaSamples[#stat.unmappedAreaSamples + 1] = {
            name = type(entry) == "table" and entry.name or "Unknown",
            id = type(entry) == "table" and entry.id or "unknown",
            areaID = tostring(areaID),
            spawnCount = type(list) == "table" and #list or 0,
        }
    end
end

local function IsUnavailablePosition(spawn)
    return type(spawn) == "table" and spawn[1] == -1 and spawn[2] == -1
end

function ns:AddSpawn(mapID, x, y, cats, entry)
    if not ns.ClassificationIsPositiveInteger(mapID)
        or not ns.ClassificationIsCoordinate(x) or not ns.ClassificationIsCoordinate(y)
        or type(cats) ~= "table" or type(entry) ~= "table" then
        local reason = "invalid-map-id"
        if not ns.ClassificationIsPositiveInteger(mapID) then
            reason = "invalid-map-id"
        elseif not ns.ClassificationIsCoordinate(x) then
            reason = "invalid-x-coordinate"
        elseif not ns.ClassificationIsCoordinate(y) then
            reason = "invalid-y-coordinate"
        elseif type(cats) ~= "table" then
            reason = "invalid-categories"
        else
            reason = "invalid-entry"
        end
        self:RecordInvalidSpawn(reason, entry, nil, { x, y }, mapID)
        return false
    end
    local nx, ny = x / 100, y / 100

    local xi = floor(nx * 10000 + 0.5)
    local yi = floor(ny * 10000 + 0.5)
    if xi > 9999 then xi = 9999 end
    if yi > 9999 then yi = 9999 end

    local coord = xi * 10000 + yi
    local map = self.index[mapID]
    if not map then
        map = {}
        self.index[mapID] = map
    end

    local node = map[coord]
    if not node then
        node = { x = xi / 10000, y = yi / 10000, cats = {}, entries = {} }
        map[coord] = node
        self.stat.nodes = self.stat.nodes + 1
    end
    for key in pairs(cats) do node.cats[key] = true end

    if cats.vendor and entry.vendorIcon and not node.vendorIcon then
        node.vendorIcon = entry.vendorIcon
    end

    -- NPC and object IDs are separate namespaces, so de-duplicate on kind plus ID.
    local entries = node.entries
    for index = 1, #entries do
        if entries[index].kind == entry.kind and entries[index].id == entry.id then return end
    end
    entry.categories = entry.categories or {}
    for key in pairs(cats) do entry.categories[key] = true end
    entries[#entries + 1] = entry
    return true
end

function ns:RecordInvalidRecord(kind, id, reason)
    local stat = self.stat
    stat.invalidRecords = (stat.invalidRecords or 0) + 1
    stat.invalidRecordSamples = stat.invalidRecordSamples or {}
    if #stat.invalidRecordSamples < 20 then
        stat.invalidRecordSamples[#stat.invalidRecordSamples + 1] = { kind = kind, id = id, reason = reason }
    end
end

function ns:IndexNpc(id, bits)
    if not ns.ClassificationIsPositiveInteger(id) then
        self:RecordInvalidRecord("npc", id, "invalid-id")
        return
    end
    local npcDB = self.npcDB
    local values = npcDB.GetAll(id, { "name", "subName", "friendlyToFaction", "npcFlags" })
    if type(values) ~= "table" then
        self:RecordInvalidRecord("npc", id, "missing-fields")
        return
    end

    local name = values[1]
    local subName = values[2]
    local friendly = values[3]
    local flags = values[4]
    if flags == nil then flags = 0 end
    if not ns.ClassificationIsFiniteNumber(flags) or flags < 0 or flags % 1 ~= 0 then
        self:RecordInvalidRecord("npc", id, "invalid-flags")
        return
    end
    if type(name) ~= "string" or name == "" then
        self:RecordInvalidRecord("npc", id, "missing-name")
        return
    end

    local classificationName = subName
    -- Prefer corrected English data. Raw is a localization fallback only.
    if self.nonEnglish and type(subName) == "string" and subName ~= "" then
        classificationName = npcDB.GetRaw(id, "subName") or subName
    end

    local cats = ns.ClassificationCategoriesForNpc(flags, classificationName, bits, ns.band)
    if next(cats) == nil then return end
    local factionID
    if friendly ~= "A" and friendly ~= "H" and friendly ~= "AH" then
        factionID = npcDB.Get(id, "factionID")
    end
    if not self:FactionAllowed(friendly, factionID) then return end

    local spawns = npcDB.Get(id, "spawns")
    if type(spawns) ~= "table" then return end

    self.stat.npcs = self.stat.npcs + 1
    local entry = {
        kind = "npc", name = name, sub = subName, id = id,
        searchName = Lower(name), searchSub = Lower(subName),
    }
    if cats.vendor then
        entry.vendorIcon = VendorStockIcon(classificationName)
    end

    for zoneID, list in pairs(spawns) do
        local mapID = self.areaToMap[zoneID]
        if ns.ClassificationIsPositiveInteger(mapID) and type(list) == "table" then
            for index = 1, #list do
                local spawn = list[index]
                if type(spawn) == "table" then
                    local x, y = spawn[1], spawn[2]
                    if IsUnavailablePosition(spawn) then
                        self:RecordUnavailablePosition(entry, zoneID, spawn, mapID)
                    elseif not ns.ClassificationIsCoordinate(x) then
                        self:RecordInvalidSpawn("invalid-x-coordinate", entry, zoneID, spawn, mapID)
                    elseif not ns.ClassificationIsCoordinate(y) then
                        self:RecordInvalidSpawn("invalid-y-coordinate", entry, zoneID, spawn, mapID)
                    else
                        self:AddSpawn(mapID, x, y, cats, entry)
                    end
                else
                    self:RecordInvalidSpawn("spawn-is-not-a-table", entry, zoneID, spawn, mapID)
                end
            end
        elseif self:IsSuppressedArea(zoneID) and type(list) == "table" then
            self:RecordSuppressedSpawns(list)
        else
            self:RecordUnmappedArea(entry, zoneID, list)
        end
    end
end

function ns:IndexObject(id)
    if not ns.ClassificationIsPositiveInteger(id) then
        self:RecordInvalidRecord("object", id, "invalid-id")
        return
    end
    local objectDB = self.objectDB
    local name = objectDB.Get(id, "name")
    local lower = Lower(name)
    if self.nonEnglish and not (Find(lower, "mailbox") or Find(lower, "mail box")) then
        lower = Lower(objectDB.GetRaw(id, "name"))
    end
    if not (Find(lower, "mailbox") or Find(lower, "mail box")) then return end
    if not self:FactionAllowed(nil, objectDB.Get(id, "factionID")) then return end

    local spawns = objectDB.Get(id, "spawns")
    if type(spawns) ~= "table" then return end

    if type(name) ~= "string" or name == "" then
        self:RecordInvalidRecord("object", id, "missing-name")
        return
    end
    self.stat.mailboxes = self.stat.mailboxes + 1

    local entry = { kind = "object", name = name, sub = "Mailbox", id = id, searchName = Lower(name), searchSub = "mailbox" }
    local cats = { mailbox = true }

    for zoneID, list in pairs(spawns) do
        local mapID = self.areaToMap[zoneID]
        if ns.ClassificationIsPositiveInteger(mapID) and type(list) == "table" then
            for index = 1, #list do
                local spawn = list[index]
                if type(spawn) == "table" then
                    local x, y = spawn[1], spawn[2]
                    if IsUnavailablePosition(spawn) then
                        self:RecordUnavailablePosition(entry, zoneID, spawn, mapID)
                    elseif not ns.ClassificationIsCoordinate(x) then
                        self:RecordInvalidSpawn("invalid-x-coordinate", entry, zoneID, spawn, mapID)
                    elseif not ns.ClassificationIsCoordinate(y) then
                        self:RecordInvalidSpawn("invalid-y-coordinate", entry, zoneID, spawn, mapID)
                    else
                        self:AddSpawn(mapID, x, y, cats, entry)
                    end
                else
                    self:RecordInvalidSpawn("spawn-is-not-a-table", entry, zoneID, spawn, mapID)
                end
            end
        elseif self:IsSuppressedArea(zoneID) and type(list) == "table" then
            self:RecordSuppressedSpawns(list)
        else
            self:RecordUnmappedArea(entry, zoneID, list)
        end
    end
end

--------------------------------------------------------------------------------------------
-- Scan driver
--------------------------------------------------------------------------------------------

-- Project performance limits, not Blizzard API quotas. QuestieDB reads local
-- data. The only atomic work is a provider ID enumeration or one record.
local SCAN_BUDGET = 0.002
local SCAN_MAX_STEPS = 200
local SCAN_INTERVAL = 0.05
local SCAN_RESTART_INTERVAL = 5
local STATUS_INTERVAL = 0.25
ns.scanLimits = { budget = SCAN_BUDGET, maxSteps = SCAN_MAX_STEPS,
    interval = SCAN_INTERVAL, restartInterval = SCAN_RESTART_INTERVAL }

local function Clock()
    if type(GetTimePreciseSec) == "function" then return GetTimePreciseSec() end
    if type(debugprofilestop) == "function" then return debugprofilestop() / 1000 end
    return GetTime()
end

local function InCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown()
end

function ns:StopScanTicker()
    if self.scanTicker then self.scanTicker:Cancel(); self.scanTicker = nil end
end

function ns:FailScan(reason)
    self:StopScanTicker()
    self.scan = nil
    self.ready = false
    self.lastScan = { state = "failed", reason = tostring(reason) }
    self:Print("Indexing failed: " .. tostring(reason))
    self:Refresh()
end

function ns:ScanStep()
    local scan = self.scan
    if not scan or scan.generation ~= self.scanGeneration or InCombat() then return end
    local sliceStarted = Clock()
    local deadline = sliceStarted + SCAN_BUDGET
    local processed = 0

    -- ID lists are read-only provider results; each indivisible enumeration
    -- gets its own callback so it never shares a frame with record decoding.
    if scan.phase == "enumerating-npcs" or scan.phase == "enumerating-objects" then
        local npc = scan.phase == "enumerating-npcs"
        local provider = npc and self.npcDB or self.objectDB
        local ok, ids = pcall(provider.GetAllIds)
        if not ok or type(ids) ~= "table" then
            self:FailScan("QuestieDB " .. (npc and "NPC" or "object") .. " ID enumeration failed.")
            return
        end
        scan.enumerationDuration = scan.enumerationDuration + math.max(0, Clock() - sliceStarted)
        if npc then
            scan.npcIds = ids
            scan.phase = "enumerating-objects"
        else
            scan.objIds = ids
            scan.phase = "npcs"
        end
    else
        -- Progress at least one unit even if the timer is unusually coarse.
        while processed < SCAN_MAX_STEPS and (processed == 0 or Clock() < deadline) do
            if scan.phase == "npcs" then
                local id = scan.npcIds[scan.npcPos]
                if scan.npcPos > #scan.npcIds then
                    scan.phase = "objects"
                else
                    local ok, err = pcall(self.IndexNpc, self, id, scan.bits)
                    if not ok then self:RecordScanError("npc", id, err) end
                    scan.npcPos = scan.npcPos + 1
                    processed = processed + 1
                end
            elseif scan.phase == "objects" then
                local id = scan.objIds[scan.objPos]
                if scan.objPos > #scan.objIds then
                    scan.phase = "travel"
                else
                    local ok, err = pcall(self.IndexObject, self, id)
                    if not ok then self:RecordScanError("object", id, err) end
                    scan.objPos = scan.objPos + 1
                    processed = processed + 1
                end
            elseif scan.phase == "travel" then
                if not scan.travelJob then
                    scan.travelJob = coroutine.create(function()
                        self:IndexTravel(coroutine.yield)
                    end)
                end
                local ok, err = coroutine.resume(scan.travelJob)
                processed = processed + 1
                if not ok then self:RecordScanError("travel", "travel", err) end
                if not ok or coroutine.status(scan.travelJob) == "dead" then scan.phase = "done" end
            else
                break
            end
        end
    end

    local sliceDuration = math.max(0, Clock() - sliceStarted)
    scan.maxSliceDuration = math.max(scan.maxSliceDuration or 0, sliceDuration)
    scan.maxSliceProcessed = math.max(scan.maxSliceProcessed or 0, processed)
    if sliceDuration > SCAN_BUDGET then scan.overBudgetSlices = scan.overBudgetSlices + 1 end
    scan.slices = scan.slices + 1

    if scan.phase == "done" then
        self:StopScanTicker()
        local count = 0
        for _ in pairs(self.index) do count = count + 1 end
        self.stat.mapCount = count
        self.scan = nil
        self.ready = true
        self.indexedFactionFilter = scan.factionFilter
        self.cancelledScan = nil
        self.lastScan = {
            state = "complete", duration = math.max(0, GetTime() - scan.startedAt),
            enumerationDuration = scan.enumerationDuration,
            maxSliceDuration = scan.maxSliceDuration or 0,
            maxSliceProcessed = scan.maxSliceProcessed or 0,
            overBudgetSlices = scan.overBudgetSlices, slices = scan.slices,
            errors = scan.errors or {},
        }
        self:Refresh()
        self:Print(("%d pins across %d maps (%.1fs; %d record errors, %d invalid spawns, %d travel places skipped)."):format(
            self.stat.nodes, self.stat.mapCount, self.lastScan.duration,
            self.stat.npcErrors + self.stat.objectErrors + self.stat.travelErrors,
            self.stat.invalidSpawns, self.stat.travelSkipped))
    elseif self.UpdateUIStatus and (not scan.lastStatus or GetTime() - scan.lastStatus >= STATUS_INTERVAL) then
        scan.lastStatus = GetTime()
        if self.RefreshSurface then self:RefreshSurface("UpdateUIStatus", self.UpdateUIStatus, self)
        else pcall(self.UpdateUIStatus, self) end
    end
end

function ns:StartScan()
    if not self.initialized or self.blocked then
        if not self:Init() then return false, "blocked" end
    end

    -- A combat request must not inspect faction again: retain the last known
    -- identity and read it fresh when the queued scan starts out of combat.
    local faction = self.myFaction
    if not InCombat() then
        local ok, value = pcall(UnitFactionGroup, "player")
        if ok and ns.ReadableType(value, "string") and (value == "Alliance" or value == "Horde") then
            faction = value
        end
    end
    local filter = self.db.factionFilter == true
    if self.scan and self.scan.factionFilter == filter and self.myFaction == faction then
        return true, "already-indexing"
    end
    if self.scan then
        self.cancelledScan = { state = "cancelled", duration = GetTime() - self.scan.startedAt }
        self:StopScanTicker()
        self.scan = nil
        self.scanGeneration = (self.scanGeneration or 0) + 1
        self.ready = false
    end

    -- Keep one pending request, always reading the latest settings when it runs.
    local now = GetTime()
    if self.ready and (self.indexedFactionFilter ~= filter or self.myFaction ~= faction) then
        self.ready = false
    end
    local wait = self.lastScanStarted and SCAN_RESTART_INTERVAL - (now - self.lastScanStarted) or 0
    if InCombat() or wait > 0 then
        self.scanPending = true
        if not self.ready then
            self.lastScan = { state = "queued", reason = InCombat() and "Waiting until combat ends." or "Scan cooldown." }
        end
        if not InCombat() and not self.scanRequestTimer then
            self.scanRequestTimer = true
            C_Timer.After(wait, function()
                self.scanRequestTimer = nil
                if self.scanPending then self:StartScan() end
            end)
        end
        self:Refresh()
        return true, "queued"
    end

    self.scanPending = false
    self.lastScanStarted = now
    self.scanGeneration = (self.scanGeneration or 0) + 1
    local generation = self.scanGeneration
    self:ResetIndex()
    self.myFaction = faction
    local locale = type(GetLocale) == "function" and GetLocale() or "enUS"
    self.nonEnglish = locale ~= "enUS" and locale ~= "enGB"
    self.scan = {
        generation = generation, npcIds = {}, objIds = {}, npcPos = 1, objPos = 1,
        phase = "enumerating-npcs", factionFilter = filter, bits = FlagBits(),
        startedAt = now, enumerationDuration = 0, errors = {}, overBudgetSlices = 0, slices = 0,
    }
    self.lastScan = { state = "indexing" }
    self:Refresh()
    self.scanTicker = C_Timer.NewTicker(SCAN_INTERVAL, function()
        if generation ~= self.scanGeneration or not self.scan then return end
        local ok, err = pcall(self.ScanStep, self)
        if not ok then self:FailScan(err) end
    end)
    return true, "started"
end
