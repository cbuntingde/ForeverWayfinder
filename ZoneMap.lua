local ADDON, ns = ...

local IsPositiveInteger = ns.ClassificationIsPositiveInteger
local IsNonNegativeInteger = ns.ClassificationIsNonNegativeInteger

-- Zone support publishes literal numeric maps. Parse that format instead of
-- executing dependency-supplied Lua (even an empty environment permits loops).
local function DecodeTable(source)
    if type(source) ~= "string" or source == "" then return nil, "missing mapping source" end
    if #source > 2 * 1024 * 1024 then return nil, "mapping exceeds 2 MiB" end
    source = source:gsub("%-%-[^\r\n]*", "")
    local body = source:match("^%s*return%s*(%b{})%s*$")
    if not body then return nil, "expected a literal return table" end
    body = body:sub(2, -2)
    local mapping, pos = {}, 1
    while not body:find("^%s*$", pos) do
        local first, last, key, value = body:find("^%s*%[(%-?%d+)%]%s*=%s*(%-?%d+)%s*", pos)
        if not first then return nil, "invalid numeric map entry" end
        mapping[tonumber(key)] = tonumber(value)
        pos = last + 1
        if not body:find("^%s*$", pos) then
            local separator = body:sub(pos, pos)
            if separator ~= "," and separator ~= ";" then return nil, "missing map entry separator" end
            pos = pos + 1
        end
    end
    return mapping
end

local function ValidateMapping(mapping, label)
    local valid, invalid = {}, 0
    for areaID, mapID in pairs(mapping) do
        -- QuestieDB maps deliberately hidden areas to map 0; that is a suppression marker,
        -- not a malformed entry.
        if IsPositiveInteger(areaID) and IsNonNegativeInteger(mapID) then
            valid[areaID] = mapID
        else
            invalid = invalid + 1
        end
    end
    if next(valid) == nil then
        return nil, ("%s contains no valid entries (%d invalid)."):format(label, invalid)
    end
    return valid, nil, invalid
end

function ns:BuildZoneMap()
    local support = self.questieDB and self.questieDB.Support
    local zoneData = support and support.Get and support.Get("ZoneDB")
    local private = zoneData and zoneData.private
    if type(private) ~= "table" then return false, "QuestieDB zone support data is unavailable." end

    local baseRaw, baseError = DecodeTable(private.areaIdToUiMapId, "QuestieDB.ZoneDB.areaIdToUiMapId")
    if not baseRaw then return false, "QuestieDB base map failed to decode: " .. tostring(baseError) end
    local base, baseErrorMessage = ValidateMapping(baseRaw, "QuestieDB base map")
    if not base then return false, baseErrorMessage end

    local override = {}
    if private.areaIdToUiMapIdOverride ~= nil and private.areaIdToUiMapIdOverride ~= "" then
        local overrideRaw, overrideError = DecodeTable(private.areaIdToUiMapIdOverride,
            "QuestieDB.ZoneDB.areaIdToUiMapIdOverride")
        if not overrideRaw then return false, "QuestieDB map override failed to decode: " .. tostring(overrideError) end
        if next(overrideRaw) ~= nil then
            local validated, validationError = ValidateMapping(overrideRaw, "QuestieDB map override")
            if not validated then return false, validationError end
            override = validated
        end
    end

    local areaToMap, suppressedAreas = {}, {}
    local function Apply(mapping)
        for areaID, mapID in pairs(mapping) do
            if mapID == 0 then
                areaToMap[areaID] = nil
                suppressedAreas[areaID] = true
            else
                areaToMap[areaID] = mapID
                suppressedAreas[areaID] = nil
            end
        end
    end
    Apply(base)
    Apply(override)
    self.areaToMap, self.suppressedAreas = areaToMap, suppressedAreas
    self.instanceToArea = type(zoneData.instanceIdToAreaId) == "table" and zoneData.instanceIdToAreaId or nil
    local factionData = support.Get("QuestieDB")
    self.factionTemplates = type(factionData) == "table" and factionData.factionTemplate or nil

    local baseEntries, overrideEntries = 0, 0
    for _ in pairs(base) do baseEntries = baseEntries + 1 end
    for _ in pairs(override) do overrideEntries = overrideEntries + 1 end
    return true, baseEntries + overrideEntries
end
