-- Validate both client manifests and all listed runtime files (Lua 5.1).
local function read(path)
    local file = assert(io.open(path, "rb"), "Missing file: " .. path)
    local contents = file:read("*a")
    file:close()
    return contents:gsub("\r\n", "\n")
end
local base = read("ForeverWayfinder.toc")
assert(base == read("ForeverWayfinder_Camelot.toc"), "Base and Camelot TOCs differ")
local directives, files, seen = {}, {}, {}
for line in base:gmatch("[^\n]+") do
    local key, value = line:match("^##%s*([^:]+):%s*(.-)%s*$")
    if key then
        assert(not directives[key], "Duplicate TOC directive: " .. key)
        directives[key] = value
    elseif line:match("%.lua$") then
        assert(not seen[line], "Duplicate TOC module: " .. line)
        seen[line] = true
        files[#files + 1] = line
        assert(loadfile(line))
    end
end
assert(directives.Interface == "16001", "Wrong target interface")
assert(directives.AllowLoadGameType == "camelot", "Missing Camelot restriction")
assert(directives.SavedVariables == "ForeverWayfinderDB", "Unexpected saved variables")
assert(directives.Dependencies == "QuestieDB, HandyNotes", "Unexpected hard dependencies")
assert(directives.OptionalDeps == "TomTom, ShortestPathForever", "Unexpected optional dependencies")
assert(files[1] == "Core.lua" and files[2] == "Classification.lua" and files[3] == "MapCompatibility.lua",
    "Bootstrap and compatibility helpers must load first")
for _, path in ipairs({ "Core.lua", "Classification.lua", "MapCompatibility.lua", "Location.lua", "ZoneMap.lua",
    "Data.lua", "Travel.lua", "Waypoints.lua", "Search.lua", "Browser.lua", "MapDrag.lua", "Stitch.lua", "Pins.lua",
    "UI.lua", "Minimap.lua" }) do
    assert(seen[path], "Runtime module missing from TOC: " .. path)
end
print(("Both Camelot manifests match; %d runtime files compiled."):format(#files))
