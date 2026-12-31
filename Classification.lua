local ADDON, ns = ...

-- Pure classification and validation helpers; no WoW UI/API dependencies.

local CLASS_TRAINER_WORDS = {
    "death knight", "warrior", "paladin", "hunter", "rogue", "priest",
    "shaman", "mage", "warlock", "druid", "monk",
}
local PROFESSION_WORDS = {
    "alchemy", "alchemist", "blacksmithing", "blacksmith", "enchanting", "enchanter",
    "engineering", "engineer", "herbalism", "herbalist", "leatherworking", "leatherworker",
    "mining", "miner", "skinning", "skinner", "tailoring", "tailor", "cooking", "cook",
    "fishing", "fisherman", "fisher", "first aid", "riding", "jewelcrafting", "jeweler",
    "inscription", "scribe", "archaeology", "archaeologist", "engraving", "phaseweave", "camping",
    "smith", "leather", "armorer", "butcher", "physician", "surgeon", "medic", "pilot",
}
-- Hunter pet families. Titles like "Bear Trainer" name a pet trainer, but a plain substring
-- match would also hit words such as "combat", so matching uses letter boundaries.
local PET_FAMILY_WORDS = {
    "bat", "bear", "bird of prey", "boar", "carrion bird", "cat", "crab", "crocolisk",
    "devilsaur", "dog", "dragonhawk", "fox", "gorilla", "hyena", "monkey", "moth",
    "nether ray", "raptor", "ravager", "rhino", "scorpid", "serpent", "silithid",
    "spider", "sporebat", "tallstrider", "turtle", "warp stalker", "wasp",
    "wind serpent", "wolf", "worm",
}
local function Contains(text, needle)
    return text:find(needle, 1, true) ~= nil
end
local function ContainsWord(text, word)
    return text:find("%f[%a]" .. word .. "%f[%A]") ~= nil
end
local function IsPetFamilyTrainer(sub)
    if not Contains(sub, "trainer") or Contains(sub, "riding") then return false end
    for i = 1, #PET_FAMILY_WORDS do
        if ContainsWord(sub, PET_FAMILY_WORDS[i]) then return true end
    end
    return false
end
-- Do not compare, format, index or calculate with opaque client values.
-- Both predicates are capability-detected; no attempt is made to unwrap a secret.
function ns.IsReadable(value)
    if type(issecretvalue) == "function" then
        local ok, secret = pcall(issecretvalue, value)
        if not ok or secret ~= false then return false end
    end
    if type(canaccessvalue) == "function" then
        local ok, allowed = pcall(canaccessvalue, value)
        if not ok or allowed ~= true then return false end
    end
    return true
end

function ns.ReadableType(value, expected)
    return ns.IsReadable(value) and type(value) == expected
end

function ns.ReadField(object, key)
    if not ns.IsReadable(object) then return nil end
    local kind = type(object)
    if kind ~= "table" and kind ~= "userdata" then return nil end
    local ok, value = pcall(function() return object[key] end)
    if ok and ns.IsReadable(value) then return value end
end

function ns.ClassificationNormalizeText(value)
    if not ns.ReadableType(value, "string") then return "" end
    local text = value:lower():gsub("[%c]", " "):gsub("%s+", " ")
    return text:gsub("^%s+", ""):gsub("%s+$", "")
end
function ns.ClassificationIsFiniteNumber(value)
    return ns.ReadableType(value, "number") and value == value and value ~= math.huge and value ~= -math.huge
end
function ns.ClassificationIsPositiveInteger(value)
    return ns.ClassificationIsFiniteNumber(value) and value > 0 and value % 1 == 0
end
function ns.ClassificationIsNonNegativeInteger(value)
    return ns.ClassificationIsFiniteNumber(value) and value >= 0 and value % 1 == 0
end
function ns.ClassificationIsCoordinate(value)
    return ns.ClassificationIsFiniteNumber(value) and value >= 0 and value <= 100
end
function ns.ClassificationTrainerCategory(subName)
    local sub = ns.ClassificationNormalizeText(subName)
    if sub == "" then return "otherTrainer" end
    if Contains(sub, "portal") then return "portal" end
    if Contains(sub, "battle pet") or Contains(sub, "pet trainer") then return "pet" end
    if IsPetFamilyTrainer(sub) then return "pet" end
    if Contains(sub, "weapon master") then return "weapon" end
    for i = 1, #CLASS_TRAINER_WORDS do
        if ContainsWord(sub, CLASS_TRAINER_WORDS[i]) then return "classTrainer" end
    end
    for i = 1, #PROFESSION_WORDS do
        if ContainsWord(sub, PROFESSION_WORDS[i]) then return "profession" end
    end
    return "otherTrainer"
end
function ns.ClassificationCategoriesForNpc(flags, subName, bits, band)
    if not ns.ClassificationIsFiniteNumber(flags) or type(bits) ~= "table" or type(band) ~= "function" then
        return {}
    end
    local cats = {}
    local function has(flag)
        return type(flag) == "number" and flag > 0 and band(flags, flag) ~= 0
    end
    if has(bits.VENDOR) then cats.vendor = true end
    if has(bits.REPAIR) then cats.repair = true end
    if has(bits.INNKEEPER) then cats.innkeeper = true end
    if has(bits.AUCTIONEER) then cats.auctioneer = true end
    if has(bits.BANKER) then cats.banker = true end
    if has(bits.FLIGHT_MASTER) then cats.flight = true end
    if has(bits.STABLEMASTER) then cats.stable = true end
    if has(bits.SPIRIT_HEALER) then cats.spirit = true end
    if has(bits.BATTLEMASTER) then cats.battlemaster = true end
    if has(bits.BARBER) then cats.barber = true end
    if has(bits.TRANSMOGRIFIER) then cats.transmog = true end
    if has(bits.TABARD_DESIGNER) then cats.tabard = true end
    -- Some genuine trainers (e.g. warlock Demon Trainers) ship without the TRAINER
    -- flag; an explicit "trainer" title is the only reliable signal for those.
    if has(bits.TRAINER) or Contains(ns.ClassificationNormalizeText(subName), "trainer") then
        cats[ns.ClassificationTrainerCategory(subName)] = true
    end
    return cats
end
