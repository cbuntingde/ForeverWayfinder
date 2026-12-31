-- Headless smoke test for the window code. Stubs the WoW frame API and runs
-- CreateUI / CreateSearchUI / ShowCopyableReport plus the settings interactions.
-- Run from the addon directory:
--   lua5.1 tests/ui-smoke.lua           (atlases, templates and button art present)
--   lua5.1 tests/ui-smoke.lua noatlas   (legacy textures and templates only)
--   lua5.1 tests/ui-smoke.lua bare      (no atlases, templates or button art)

local mode = arg and arg[1] or "full"
local ATLASES = mode == "full"
local TEMPLATES = mode ~= "bare"
local BUTTON_ART = mode ~= "bare"

local failures, checks = 0, 0
local function check(name, ok, detail)
    checks = checks + 1
    if not ok then
        failures = failures + 1
        print(("FAIL %s%s"):format(name, detail and (" - " .. tostring(detail)) or ""))
    end
end

local function loadModule(path)
    local chunk, err = loadfile(path)
    assert(chunk, err)
    return chunk
end

--------------------------------------------------------------------------------
-- Frame API stubs
--------------------------------------------------------------------------------

local textureGetters = {
    GetNormalTexture = true, GetPushedTexture = true, GetDisabledTexture = true,
    GetHighlightTexture = true, GetCheckedTexture = true, GetDisabledCheckedTexture = true,
}

local function newTexture()
    local tex = { _kind = "texture", _height = 8 }
    tex.SetTexture = function(self, path)
        if path and path:find("DialogBox%-Button") and not BUTTON_ART then return false end
        self._path = path
        return true
    end
    tex.SetAtlas = function(self, name) self._atlas = name return true end
    tex.SetShown = function(self, shown) self._shown = shown end
    tex.Hide = function(self) self._shown = false end
    tex.GetHeight = function(self) return self._height end
    tex.GetTexture = function(self) return self._path end
    tex.SetPoint = function(self, point, a, b, c, d)
        local points = rawget(self, "_points")
        if not points then points = {} rawset(self, "_points", points) end
        if type(a) == "number" then
            points[point] = { relativePoint = point, x = a, y = b }
        else
            points[point] = { relativePoint = b, x = c, y = d }
        end
    end
    tex.ClearAllPoints = function(self) rawset(self, "_points", {}) end
    return setmetatable(tex, { __index = function(_, key)
        return function() end
    end })
end

local function newFont()
    local font = { _kind = "font" }
    font.SetFont = function(self, path)
        if path and path:lower():find("morpheus") and mode == "bare" then return nil end
        self._path = path
        return true
    end
    font.GetFont = function(self) return self._path end
    return setmetatable(font, { __index = function() return function() end end })
end

-- Child regions are tables or nil in the real API, never callables.
local childProperties = {
    ScrollBar = true, ThumbTexture = true, ScrollUpButton = true, ScrollDownButton = true,
    overlayFrames = true, WorldMapTrackingPinButton = true,
    scopeBar = true, filterCaption = true, nearButton = true, filter = true, quickBar = true,
    cursorLabel = true, page = true, footerRule = true, status = true, clearButton = true,
    placeholder = true, collapseButton = true, locationLabel = true, content = true,
    lines = true, scroll = true,
    bands = true, scopeTitle = true, spine = true, spineLabel = true, header = true, strip = true,
}

local function newFrame(kind)
    local obj = { _kind = kind, _shown = kind == "fontstring", _text = "", _checked = false,
        _value = 0, _scripts = {}, _hooks = {} }
    obj.CreateTexture = function(self)
        local texture = newTexture()
        self._textures = rawget(self, "_textures") or {}
        table.insert(self._textures, texture)
        return texture
    end
    obj.CreateFontString = function() return newFrame("fontstring") end
    obj.SetScript = function(self, event, fn) self._scripts[event] = fn end
    obj.GetScript = function(self, event) return self._scripts[event] end
    obj.HookScript = function(self, event, fn)
        self._hooks[event] = self._hooks[event] or {}
        table.insert(self._hooks[event], fn)
    end
    obj.Show = function(self) self._shown = true end
    obj.Hide = function(self) self._shown = false end
    obj.SetShown = function(self, shown) self._shown = shown end
    obj.IsShown = function(self) return self._shown end
    obj.IsVisible = function(self) return self._shown end
    obj.Instructions = kind == "EditBox" and newFont() or nil
    obj.GetText = function(self) return self._text end
    obj.SetText = function(self, text) self._text = text end
    obj.SetFormattedText = function(self, format, ...) self._text = string.format(format, ...) end
    obj.GetChecked = function(self) return self._checked end
    obj.SetChecked = function(self, checked) self._checked = checked and true or false end
    obj.GetValue = function(self) return self._value end
    obj.SetValue = function(self, value)
        self._value = value
        if self._scripts.OnValueChanged then self._scripts.OnValueChanged(self, value) end
    end
    obj.HasFocus = function(self) return rawget(self, "_focused") == true end
    obj.SetFocus = function(self) self._focused = true end
    obj.ClearFocus = function(self) self._focused = false end
    obj.GetFrameLevel = function() return 1 end
    obj.GetPoint = function() return nil end
    -- Anchors are recorded so a test can check that a region really spans its
    -- parent; a colour texture without a right-hand anchor has no width.
    obj.SetPoint = function(self, point, a, b, c, d)
        local points = rawget(self, "_points")
        if not points then points = {} rawset(self, "_points", points) end
        if type(a) == "number" then
            points[point] = { relativePoint = point, x = a, y = b }
        else
            points[point] = { relativeTo = a, relativePoint = b, x = c, y = d }
        end
    end
    obj.ClearAllPoints = function(self) rawset(self, "_points", {}) end
    obj.GetStringWidth = function() return 60 end
    obj.GetStringHeight = function() return 12 end
    obj.GetWidth = function() return 100 end
    obj.SetHeight = function(self, height) rawset(self, "_height", height) end
    obj.GetHeight = function(self) return rawget(self, "_height") or 20 end
    obj.SetNormalTexture = function(self, value)
        self._normal = type(value) == "table" and value or newTexture()
    end
    obj.SetThumbTexture = function(self, value)
        self._thumb = type(value) == "table" and value or newTexture()
    end
    obj.GetThumbTexture = function(self) return self._thumb end
    for getter in pairs(textureGetters) do
        obj[getter] = function(self)
            if getter == "GetNormalTexture" then
                if self._normal then return self._normal end
                if self._templateArt then return newTexture() end
                return nil
            end
            if self._templateArt or self._normal then return newTexture() end
            return nil
        end
    end
    return setmetatable(obj, { __index = function(_, key)
        if childProperties[key] then return nil end
        return function() end
    end })
end

function CreateFrame(kind, name, parent, template)
    local frame = newFrame(kind)
    frame._parent = parent
    frame._template = template
    if TEMPLATES and (template == "SettingsCheckboxTemplate" or template == "UIPanelCloseButton") then
        frame._templateArt = true
    end
    return frame
end

function CreateFont() return newFont() end

UIParent = newFrame("frame")
UIParent.GetHeight = function() return 1000 end
UIParent.GetWidth = function() return 1440 end
Enum = { UIMapType = { World = 1, Continent = 2, Zone = 3, City = 4 } }
InCombatLockdown = function() return false end

-- Secure hooks are how the addon appends to Blizzard's map methods. The stub
-- wraps the table entry so a test can drive the original and the hook.
function hooksecurefunc(target, key, hook)
    local original = target[key]
    target[key] = function(...)
        local result = original(...)
        hook(...)
        return result
    end
    return true
end

-- The world map scroll container's methods are what MapDrag hooks. These
-- stubs keep the press bookkeeping Blizzard's controller does.
MapCanvasScrollControllerMixin = {}
local function scrollDown(scroll, button)
    local info = scroll.mouseButtonInfo[button]
    if info then
        info.down = true
        info.lastX, info.lastY = scroll:GetCursorPosition()
        info.startX, info.startY = info.lastX, info.lastY
    end
end
local function scrollUp(scroll, button)
    local info = scroll.mouseButtonInfo[button]
    if info then info.down = false end
end
function MapCanvasScrollControllerMixin:OnMouseDown(button) scrollDown(self, button) end
function MapCanvasScrollControllerMixin:OnUpdate() end
function MapCanvasScrollControllerMixin:OnMouseUp(button) scrollUp(self, button) end
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
ChatFontNormal = newFont()
BackdropTemplateMixin = {}
UISpecialFrames = {}
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
C_Texture = { GetAtlasInfo = function(name)
    if ATLASES then return { width = 64, height = 8 } end
    return nil
end }
tickers = {}
C_Timer = {
    After = function(_, fn) fn() end,
    NewTicker = function(interval, fn)
        table.insert(tickers, fn)
        return {}
    end,
}
SlashCmdList = {}

-- TomTom stub: enough of the waypoint store for the addon's waypoint calls.
TomTom = {
    waypoints = {},
    AddWaypoint = function(self, mapID, x, y, opts)
        local uid = { mapID, x, y, title = opts and opts.title, from = opts and opts.from }
        self.waypoints[mapID] = self.waypoints[mapID] or {}
        self.waypoints[mapID][tostring(mapID) .. ":" .. tostring(x) .. ":" .. tostring(y)] = uid
        return uid
    end,
    RemoveWaypoint = function(self, uid)
        local mapID = uid and uid[1]
        if mapID and self.waypoints[mapID] then
            for key, other in pairs(self.waypoints[mapID]) do
                if other == uid then self.waypoints[mapID][key] = nil end
            end
        end
    end,
}

--------------------------------------------------------------------------------
-- Load the addon and exercise the windows
--------------------------------------------------------------------------------

local ns = {}
loadModule("Classification.lua")("ForeverWayfinder", ns)
loadModule("MapCompatibility.lua")("ForeverWayfinder", ns)
loadModule("Location.lua")("ForeverWayfinder", ns)
loadModule("Core.lua")("ForeverWayfinder", ns)
loadModule("Waypoints.lua")("ForeverWayfinder", ns)
loadModule("Search.lua")("ForeverWayfinder", ns)
loadModule("UI.lua")("ForeverWayfinder", ns)

ns.StartScan = function() end

local ok, err = pcall(function()
    ns:InitDB()

    -- Saved-variable upgrades: a facet saved under a group it no longer
    -- belongs to must not leave the list filtered to nothing, and a position
    -- saved by the old floating column no longer has any meaning.
    ns.db.browserGroup = "services"
    ns.db.browserCategory = "flight"
    ns.db.browserPosition = {
        point = "TOPRIGHT", relativePoint = "TOPRIGHT", x = -14, y = -112, relative = "frame",
    }
    ns:InitDB()
    check("saved category outside its group is cleared", ns.db.browserCategory == nil,
        tostring(ns.db.browserCategory))
    check("saved group is preserved", ns.db.browserGroup == "services")
    check("free-floating column position is dropped", ns.db.browserPosition == nil)
    ns.db.browserGroup = "all"
    ns:InitDB()

    local frame = ns:CreateUI()
    check("settings created", frame ~= nil)
    check("settings hidden initially", frame:IsShown() == false)
    check("category rows built", frame.categoryRows and frame.categoryRows.vendor ~= nil)
    check("toggle rows built", frame.toggleRows and frame.toggleRows.enabled ~= nil)
    check("slider built", frame.scaleSlider ~= nil)
    check("display rows built", frame.minimapButtonRow ~= nil and frame.browserRow ~= nil
        and frame.coordsRow ~= nil and frame.nearMeRow ~= nil and frame.stitchRow ~= nil)
    check("waypoint row built", frame.waypointRow ~= nil)
    check("waypoint row starts empty", frame.waypointRow.state._text == "NONE",
        frame.waypointRow.state._text)
    check("settings page scrolls", frame.scroll ~= nil and frame.content:GetHeight() > 0,
        frame.content:GetHeight())

    ns:ToggleUI()
    check("settings toggled shown", frame:IsShown() == true)
    ns:UpdateUI()
    ns:UpdateUIStatus()

    -- Click a category row and a display toggle through their real handlers.
    local vendorRow = frame.categoryRows.vendor
    local before = ns.db.categories.vendor
    vendorRow:GetScript("OnClick")(vendorRow)
    check("category click flips db", ns.db.categories.vendor == (not before))
    vendorRow:GetScript("OnClick")(vendorRow)
    check("category click restores", ns.db.categories.vendor == before)

    local enabledRow = frame.toggleRows.enabled
    enabledRow:GetScript("OnClick")(enabledRow)
    check("toggle click flips db", ns.db.enabled == false)
    enabledRow:GetScript("OnClick")(enabledRow)

    -- Slider drag path: value change then refresh on mouse up.
    frame.scaleSlider:SetValue(1.25)
    check("slider writes db", ns.db.pinScale == 1.25)
    frame.scaleSlider:GetScript("OnMouseUp")()

    -- Hover handlers must exist and run without error.
    vendorRow:GetScript("OnEnter")(vendorRow)
    vendorRow:GetScript("OnLeave")(vendorRow)

    local search = ns:CreateSearchUI()
    check("search created", search ~= nil)
    ns:ToggleSearchUI()
    check("search toggled shown", search:IsShown() == true)
    check("search focuses query", search.queryInput:HasFocus())
    search.RefreshResults()

    ns.ready = true
    ns.index = {}
    ns.stat = { nodes = 0, mapCount = 0, npcs = 0, mailboxes = 0 }
    search.queryInput._text = "guard"
    search.RefreshResults()
    check("empty index search returns no rows", #search.resultRows == 0)

    -- Waypoint round trip: the row shows the waypoint and clears it again.
    local waypointOk = ns.Waypoints:Set(1415, 0.5, 0.5, "Test Waypoint")
    check("waypoint set succeeds", waypointOk == true)
    ns:UpdateUI()
    check("waypoint row shows the waypoint", frame.waypointRow.state._text:find("SET") ~= nil,
        frame.waypointRow.state._text)
    local cleared = ns.Waypoints:ClearLast()
    check("waypoint clears", cleared == true)
    ns:UpdateUI()
    check("waypoint row empties again", frame.waypointRow.state._text == "NONE",
        frame.waypointRow.state._text)

    ns:ShowCopyableReport("Smoke report", { "line one", "line two" })
    check("report shown", ns.copyReportFrame:IsShown() == true)
    ns:ShowCopyableReport("Smoke report again", { "reuse" })

    -- Map sidebar: build it against a stub map frame, then render real rows.
    WorldMapFrame = newFrame("frame")
    WorldMapFrame.GetMapID = function() return 1415 end
    WorldMapFrame._layoutHeight = 800
    WorldMapFrame.GetHeight = function(self) return self._layoutHeight end
    WorldMapFrame._maximized = true
    WorldMapFrame._minimized = false
    WorldMapFrame._width = 1000
    WorldMapFrame.minimizedWidth = 702
    WorldMapFrame.questLogWidth = 333
    WorldMapFrame.GetWidth = function(self) return self._width end
    WorldMapFrame.SetWidth = function(self, width) self._width = width end
    WorldMapFrame.IsMaximized = function(self) return self._maximized end
    WorldMapFrame.IsMinimized = function(self) return self._minimized end
    WorldMapFrame.Maximize = function(self)
        self._maximized = true
        self._minimized = false
    end
    WorldMapFrame.TitleCanvasSpacerFrame = newFrame("frame")
    WorldMapFrame.QuestLog = false
    WorldMapFrame.UpdateSpacerFrameAnchoring = function() end
    WorldMapFrame.SetDisplayState = function() end
    WorldMapFrame.UpdateMaximizedSize = function() end
    WorldMapFrame.GetEffectiveScale = function() return 1 end
    WorldMapFrame.OnCanvasPanChanged = function() end
    local dragCursorX, dragCursorY = 500, 500
    local mapScroll = newFrame("scrollframe")
    mapScroll.mouseButtonInfo = { RightButton = { down = false } }
    mapScroll.targetScrollX, mapScroll.targetScrollY = 0.5, 0.5
    mapScroll.currentScrollX, mapScroll.currentScrollY = 0.5, 0.5
    mapScroll.scrollXExtentsMin, mapScroll.scrollXExtentsMax = 0, 1
    mapScroll.scrollYExtentsMin, mapScroll.scrollYExtentsMax = 0, 1
    mapScroll.GetCursorPosition = function() return dragCursorX, dragCursorY end
    mapScroll.NormalizeHorizontalSize = function(_, size) return size / 1000 end
    mapScroll.NormalizeVerticalSize = function(_, size) return size / 1000 end
    mapScroll.GetCanvasScale = function() return 2 end
    mapScroll.CanPan = function() return true end
    mapScroll.SetNormalizedHorizontalScroll = function(self, value) self._scrollX = value end
    mapScroll.SetNormalizedVerticalScroll = function(self, value) self._scrollY = value end
    mapScroll.GetMap = function() return WorldMapFrame end
    WorldMapFrame.ScrollContainer = mapScroll
    mapScroll:SetPoint("RIGHT", WorldMapFrame.TitleCanvasSpacerFrame, "RIGHT", 0, 0)
    local viewportAtResize
    WorldMapFrame.OnFrameSizeChanged = function()
        viewportAtResize = rawget(mapScroll, "_points").RIGHT.relativeTo
    end
    C_Map = {
        GetMapInfo = function() return { name = "Elwynn Forest" } end,
        GetBestMapForUnit = function() return 1415 end,
    }
    ns.mapNameCache = {}
    ns.Waypoints = { Set = function() return true end, ClearLast = function() return true end,
        HasWaypoint = function() return false end, GetStatus = function() return "Navigation ready" end }
    loadModule("Browser.lua")("ForeverWayfinder", ns)
    loadModule("MapDrag.lua")("ForeverWayfinder", ns)

    local browser = ns:CreateBrowserUI()
    check("sidebar built", browser ~= nil and browser.panel ~= nil)
    local sidebar = browser.panel
    local sidebarPoints = rawget(sidebar, "_points")
    check("column is parented to the map frame", sidebar._parent == WorldMapFrame)
    check("column docks inside the map's right strip", sidebarPoints ~= nil
        and sidebarPoints.TOPRIGHT ~= nil and sidebarPoints.TOPRIGHT.relativeTo == WorldMapFrame
        and sidebarPoints.TOPRIGHT.x == -3 and sidebarPoints.TOPRIGHT.y == -25,
        sidebarPoints and sidebarPoints.TOPRIGHT and tostring(sidebarPoints.TOPRIGHT.x))
    check("sidebar controls built", sidebar.scopeBar ~= nil and sidebar.filter ~= nil
        and sidebar.nearButton ~= nil and sidebar.page ~= nil)
    check("sidebar scope title built", sidebar.scopeTitle ~= nil)
    check("uses the client search field and scroll frame", sidebar.filter._template == "SearchBoxTemplate"
        and sidebar.scroll._template == "ScrollFrameTemplate")
    local railPoints = rawget(sidebar.rightRail, "_points")
    local scrollPoints = rawget(sidebar.scroll, "_points")
    check("right rail spans the inside edge of the column", railPoints.TOPRIGHT.relativePoint == "TOPRIGHT"
        and railPoints.BOTTOMRIGHT.relativePoint == "BOTTOMRIGHT")
    check("scrollbar has clearance inside the list border", scrollPoints.BOTTOMRIGHT.x == -22)
    check("coordinates sit directly beneath the map toolbar",
        rawget(sidebar.strip, "_points").TOPLEFT.relativeTo == sidebar.header)
    local chips = browser.groupButtons
    check("six group chips", chips.all ~= nil and chips.services ~= nil
        and chips.travel ~= nil and chips.trainers ~= nil and chips.professions ~= nil
        and chips.other ~= nil)

    local function ShownLines()
        local count = 0
        for index = 1, #sidebar.lines do
            if sidebar.lines[index]:IsShown() then count = count + 1 end
        end
        return count
    end
    local function Node(x, y, name, sub, cats)
        return { x = x, y = y, cats = cats, entries = { { id = 1, name = name, sub = sub, categories = cats } } }
    end
    ns.index = {
        [1415] = {
            [0.1] = Node(0.1, 0.2, "Smith Blunt", "Armorer", { vendor = true, repair = true }),
            [0.5] = Node(0.5, 0.5, "Katie Hunter", "Flight Master", { flight = true }),
            [0.7] = Node(0.7, 0.8, "Erma Wildbrew", "Innkeeper", { innkeeper = true }),
        },
        [1426] = {
            [0.3] = Node(0.3, 0.4, "Winston Wolfe", "Banker", { banker = true }),
        },
    }

    WorldMapFrame._shown = true
    browser:Show()
    local spacerPoints = rawget(WorldMapFrame.TitleCanvasSpacerFrame, "_points")
    check("maximized map keeps its width for the dock", WorldMapFrame._width == 1000,
        WorldMapFrame._width)
    check("map viewport ends before the column", spacerPoints ~= nil
        and spacerPoints.BOTTOMRIGHT ~= nil
        and spacerPoints.BOTTOMRIGHT.relativeTo == WorldMapFrame
        and spacerPoints.BOTTOMRIGHT.x == -359 and spacerPoints.BOTTOMRIGHT.y == -67,
        spacerPoints and spacerPoints.BOTTOMRIGHT and tostring(spacerPoints.BOTTOMRIGHT.x))
    check("column matches the maximized map height", sidebar:GetHeight() == 772, sidebar:GetHeight())
    WorldMapFrame.GetTop = function() return 900 end
    WorldMapFrame.GetEffectiveScale = function() return 0.8 end
    UIParent.GetBottom = function() return 100 end
    UIParent.GetEffectiveScale = function() return 1 end
    check("sidebar footer stays above the screen edge", browser:GetDockHeight() == 742)
    WorldMapFrame.GetTop = function() end
    UIParent.GetBottom = function() end

    -- Right-dragging the canvas pans it. The delta math mirrors Blizzard's
    -- left-drag path, so 50 px left and 20 px down at canvas scale 2 move the
    -- normalized scroll by .025 and .01.
    local function Near(a, b) return type(a) == "number" and math.abs(a - b) < 1e-6 end
    mapScroll.targetScrollX, mapScroll.targetScrollY = 0.5, 0.5
    dragCursorX, dragCursorY = 500, 500
    check("experimental right drag is off by default", ns.db.rightDrag == false)
    MapCanvasScrollControllerMixin.OnMouseDown(mapScroll, "RightButton")
    dragCursorX, dragCursorY = 450, 520
    MapCanvasScrollControllerMixin.OnUpdate(mapScroll, 0.016)
    check("disabled right drag leaves native scroll untouched", mapScroll.targetScrollX == 0.5)
    MapCanvasScrollControllerMixin.OnMouseUp(mapScroll, "RightButton")
    ns.db.rightDrag = true
    dragCursorX, dragCursorY = 500, 500
    MapCanvasScrollControllerMixin.OnMouseDown(mapScroll, "RightButton")
    dragCursorX, dragCursorY = 450, 520
    MapCanvasScrollControllerMixin.OnUpdate(mapScroll, 0.016)
    check("right drag pans the map", Near(mapScroll.targetScrollX, 0.525)
        and Near(mapScroll.targetScrollY, 0.51), mapScroll.targetScrollX .. ", " .. mapScroll.targetScrollY)
    MapCanvasScrollControllerMixin.OnMouseUp(mapScroll, "RightButton")
    check("right drag releases without a click", mapScroll.mouseButtonInfo.RightButton.down == false)

    local clickX = mapScroll.targetScrollX
    dragCursorX, dragCursorY = 500, 500
    MapCanvasScrollControllerMixin.OnMouseDown(mapScroll, "RightButton")
    dragCursorX, dragCursorY = 498, 499
    MapCanvasScrollControllerMixin.OnUpdate(mapScroll, 0.016)
    MapCanvasScrollControllerMixin.OnMouseUp(mapScroll, "RightButton")
    check("right click inside the slop does not pan", mapScroll.targetScrollX == clickX)
    dragCursorX, dragCursorY = 500, 500
    MapCanvasScrollControllerMixin.OnMouseDown(mapScroll, "RightButton")
    InCombatLockdown = function() return true end
    dragCursorX, dragCursorY = 450, 520
    MapCanvasScrollControllerMixin.OnUpdate(mapScroll, 0.016)
    check("combat interrupts private right drag", mapScroll.targetScrollX == clickX
        and mapScroll.mouseButtonInfo.RightButton.startX == 500)
    InCombatLockdown = function() return false end
    MapCanvasScrollControllerMixin.OnUpdate(mapScroll, 0.016)
    check("interrupted drag does not resume after combat", mapScroll.targetScrollX == clickX)
    MapCanvasScrollControllerMixin.OnMouseUp(mapScroll, "RightButton")
    ns.db.rightDrag = false
    browser:Render()
    check("map mode lists rows", ShownLines() == 8, ShownLines())
    check("map mode names the map", sidebar.scopeTitle._text == "Elwynn Forest", sidebar.scopeTitle._text)

    local selected = browser:GetRowLines()[1]
    browser:SetSelection(selected)
    local savedSet, waypointTitle = ns.Waypoints.Set, nil
    ns.Waypoints.Set = function(_, _, _, _, title)
        waypointTitle = title
        return true
    end
    sidebar.filter:GetScript("OnEnterPressed")(sidebar.filter)
    check("keyboard waypoint uses the location title", type(waypointTitle) == "string"
        and waypointTitle == selected.row.title)
    browser:Render()
    waypointTitle = nil
    sidebar.filter:GetScript("OnEnterPressed")(sidebar.filter)
    check("refresh invalidates the pooled selection", waypointTitle == nil)
    ns.Waypoints.Set = savedSet

    -- Ranking must happen before the result cap, not after clipping by name.
    ns.index[1415][0.2] = Node(0.2, 0.3, "Aardvark Vendor", "Supplies", { vendor=true })
    ns.rowCache = nil
    local nearSections = ns:BrowseEntries({ maps={1415}, limit=1,
        distanceFor=function(row) return row.name == "Smith Blunt" and 1 or 100 end })
    local vendorSection
    for _, section in ipairs(nearSections) do if section.key == "vendor" then vendorSection=section end end
    check("distance ranking is applied before the cap", vendorSection and vendorSection.rows[1].name == "Smith Blunt")
    ns.index[1415][0.2] = nil
    ns.rowCache = nil
    local disabled = { vendor=true, repair=false }
    local disabledMatches = ns:SearchEntries("", "repair", "", 100, disabled)
    check("search cannot match a disabled category through another enabled one", #disabledMatches == 0)
    local disabledSections = ns:BrowseEntries({ query="repair", categories=disabled })
    local count=0; for _,section in ipairs(disabledSections) do count=count+#section.rows end
    check("browser cannot match a disabled category through another enabled one", count==0)
    local cappedResults, cappedReason = ns:SearchEntries("", "", "1415", 1, ns.db.categories)
    check("search reports real truncation", #cappedResults==1 and cappedReason=="capped")

    -- The chip counts describe locations, not list rows: the smith is listed
    -- under two categories but stands in one place.
    check("all chip counts locations", chips.all.count == 3, chips.all.count)
    check("group chip counts a location once", chips.services.count == 2, chips.services.count)
    check("travel chip counts the flight master", chips.travel.count == 1, chips.travel.count)

    check("sort control lives above the results", sidebar.nearButton._parent == sidebar.page
        and sidebar.nearButton._text == "Sort by name")
    check("group choices fit two visible rows", rawget(chips.trainers, "_points").TOPLEFT.y == -24)
    for _, line in ipairs(browser:GetRowLines()) do
        check("location row leaves coordinates to the tooltip", rawget(line, "coords") == nil)
    end

    browser.scopeButtons.all:GetScript("OnClick")()
    check("scope click switches mode", ns.db.browserMode == "all")
    browser:Render()
    check("all-zones mode adds zone headings", ShownLines() == 15, ShownLines())
    check("all-zones title", sidebar.scopeTitle._text == "All zones", sidebar.scopeTitle._text)
    check("all-zones chip counts locations", chips.all.count == 4, chips.all.count)
    check("all-zones group chip counts locations", chips.services.count == 3, chips.services.count)
    check("all-zones travel chip counts the flight master", chips.travel.count == 1, chips.travel.count)

    chips.services:GetScript("OnClick")()
    check("chip click selects group", ns.db.browserGroup == "services")
    browser:Render()
    chips.services:GetScript("OnClick")()
    check("chip click again returns to all", ns.db.browserGroup == "all")

    chips.professions:GetScript("OnClick")()
    check("profession chip selects its group", ns.db.browserGroup == "professions")
    browser:Render()
    chips.professions:GetScript("OnClick")()
    check("profession chip returns to all", ns.db.browserGroup == "all")
    browser:Render()

    sidebar.nearButton:GetScript("OnClick")()
    check("near-me toggles", ns.db.browserNearMe == true)
    browser:Render()
    sidebar.nearButton:GetScript("OnClick")()

    sidebar.filter._text = "katie"
    browser:Render()
    check("filter narrows rows", ShownLines() == 3, ShownLines())
    sidebar.filter._text = "zzzz"
    browser:Render()
    check("empty filter reports no match", sidebar.message._text:find("No matching locations") ~= nil)
    sidebar.filter._text = ""
    browser:Render()

    -- The facet tier carries only the categories of the selected group, so the
    -- default view keeps the full list height.
    browser.scopeButtons.map:GetScript("OnClick")()
    browser:Render()
    check("facet chips built", browser.facetButtons ~= nil and browser.facetButtons.vendor ~= nil)
    check("all group hides the facet tier", sidebar.facetBar:IsShown() == false)
    check("group buttons live in the sidebar below the scope controls",
        sidebar.quickBar._parent == sidebar and chips.all._parent == sidebar.quickBar
        and rawget(sidebar.quickBar, "_points").TOPLEFT.relativeTo == sidebar.scopeBar
        and chips.all.selectedArt._shown)
    local function CheckAllLayout(expectedLines)
        local top = rawget(sidebar.page, "_points").TOPLEFT
        check("All results anchor to the permanent group row",
            top.relativeTo == sidebar.quickBar and top.relativePoint == "BOTTOMLEFT"
            and top.y < 0 and ShownLines() == expectedLines)
    end
    CheckAllLayout(8)
    check("toolbar resolves the exact Blizzard texture path at runtime",
        sidebar.header._textures[1]:GetTexture() == [[Interface\HelpFrame\CS_HelpTextures_Tile]])

    check("group button has the map button face and selection art",
        chips.all:GetNormalTexture():GetTexture() == [[Interface\HelpFrame\CS_HelpTextures_Tile]]
        and chips.all.selectedArt:GetTexture() == [[Interface\HelpFrame\CS_HelpTextures]])

    chips.services:GetScript("OnClick")()
    browser:Render()
    check("services group shows its facet chips", browser.facetButtons.vendor:IsShown() == true)
    check("services group hides trainer chips", browser.facetButtons.pet:IsShown() == false)
    check("results clear the entire visible category tier",
        rawget(sidebar.page, "_points").TOPLEFT.y < -sidebar.facetBar:GetHeight())
    check("selected group has a visible state", chips.services.selectedArt._shown and not chips.all.selectedArt._shown)
    check("facet tier becomes visible", sidebar.facetBar:IsShown() == true)

    chips.travel:GetScript("OnClick")()
    browser:Render()
    check("travel group shows the flight facet", browser.facetButtons.flight:IsShown() == true)
    check("travel group hides vendor facets", browser.facetButtons.vendor:IsShown() == false)
    chips.services:GetScript("OnClick")()
    browser:Render()

    browser.facetButtons.vendor:GetScript("OnClick")()
    check("selected category remains visible and highlighted", browser.facetButtons.vendor:IsShown()
        and browser.facetButtons.vendor.selectedArt._shown)
    check("facet chip sets the category filter", ns.db.browserCategory == "vendor",
        tostring(ns.db.browserCategory))
    browser:Render()
    check("facet chip narrows the list", ShownLines() == 2, ShownLines())
    browser.facetButtons.vendor:GetScript("OnClick")()
    check("facet chip clears the category filter", ns.db.browserCategory == nil)
    browser:Render()
    check("cleared facet restores the list", ShownLines() == 6, ShownLines())
    chips.services:GetScript("OnClick")()
    check("chip click returns to all", ns.db.browserGroup == "all")
    browser:Render()

    chips.services:GetScript("OnClick")()
    browser:Render()
    browser.facetButtons.vendor:GetScript("OnClick")()
    browser:Render()
    chips.all:GetScript("OnClick")()
    browser:Render()
    check("clicking All clears both filters", ns.db.browserGroup == "all" and ns.db.browserCategory == nil)
    CheckAllLayout(8)
    browser.scopeButtons.all:GetScript("OnClick")()
    browser:Render()
    CheckAllLayout(15)
    browser.scopeButtons.map:GetScript("OnClick")()
    browser:Render()

    -- A category the user switched off is not in the index, so its chip must
    -- not write a filter either.
    ns.db.categories.vendor = false
    chips.services:GetScript("OnClick")()
    browser:Render()
    check("disabled category has no facet chip", browser.facetButtons.vendor:IsShown() == false)
    browser.facetButtons.vendor:GetScript("OnClick")()
    check("disabled category writes no filter", ns.db.browserCategory == nil,
        tostring(ns.db.browserCategory))
    ns.db.categories.vendor = true
    chips.services:GetScript("OnClick")()
    check("chip click returns to all", ns.db.browserGroup == "all")
    browser:Render()

    -- A section band filters the list by its category.
    local function FirstSection()
        for index = 1, #sidebar.lines do
            local line = sidebar.lines[index]
            if line:IsShown() and line.kind == "section" then return line end
        end
        return nil
    end
    local sectionLine = FirstSection()
    check("section band built", sectionLine ~= nil)
    sectionLine:GetScript("OnClick")(sectionLine, "LeftButton")
    check("section band sets the category filter", ns.db.browserCategory == "vendor",
        tostring(ns.db.browserCategory))
    browser:Render()
    check("section band narrows the list", ShownLines() == 2, ShownLines())
    sectionLine:GetScript("OnClick")(sectionLine, "LeftButton")
    check("section band clears the category filter", ns.db.browserCategory == nil)
    browser:Render()

    -- The settings window can be open while the column is, so a band can
    -- outlive the category it belongs to.
    local vendorSection = FirstSection()
    ns.db.categories.vendor = false
    vendorSection:GetScript("OnClick")(vendorSection, "LeftButton")
    check("disabled section band writes no filter", ns.db.browserCategory == nil,
        tostring(ns.db.browserCategory))
    ns.db.categories.vendor = true
    browser:Render()

    -- The marker beside a band folds the section away instead of filtering it.
    local markerLine = FirstSection()
    local sectionKey = markerLine.sectionKey
    markerLine.marker:GetScript("OnClick")()
    check("marker folds the section", browser.collapsed[sectionKey] == true)
    browser:Render()
    check("folded section hides its rows", ShownLines() == 7, ShownLines())
    markerLine.marker:GetScript("OnClick")()
    browser:Render()
    check("marker unfolds the section", browser.collapsed[sectionKey] == false)
    check("unfolded section lists its rows", ShownLines() == 8, ShownLines())

    -- The search box matches a category name, the same way the column filter does.
    local categoryResults = ns:SearchEntries("innkeeper", "", "", 10, ns.db.categories)
    check("search matches a category name", #categoryResults == 1, #categoryResults)
    local filteredResults = ns:SearchEntries("", "innkeeper", "", 10, ns.db.categories)
    check("search filters by category", #filteredResults == 1, #filteredResults)

    local row
    for index = 1, #sidebar.lines do
        local line = sidebar.lines[index]
        if line:IsShown() and line.kind == "row" then
            row = line
            break
        end
    end
    check("row line built", row ~= nil)
    row:GetScript("OnEnter")(row)
    row:GetScript("OnLeave")(row)
    check("row hover handlers run", true)

    check("no collapse rail control", sidebar.collapseButton == nil)
    check("rail mode retired", ns.db.browserCollapsed == nil)

    sidebar.clearButton:GetScript("OnClick")()
    browser.closeButton:GetScript("OnClick")()
    check("explicit close persists visibility", ns.db.browserEnabled == false)
    ns:InitDB()
    check("closed preference survives saved-variable initialization", ns.db.browserEnabled == false)
    browser:OnMapHidden()
    browser:OnMapShown()
    check("closed panel remains hidden when the map returns", not sidebar:IsShown())
    browser.icon:GetScript("OnClick")(browser.icon, "LeftButton")
    check("map icon explicitly restores persistent visibility", ns.db.browserEnabled == true and sidebar:IsShown())

    -- The column lives inside the map frame; it follows the map's open/close
    -- and reserves its strip in every map layout.
    local function FireMapHook(event)
        local hooks = rawget(WorldMapFrame, "_hooks")[event]
        for index = 1, #(hooks or {}) do hooks[index](WorldMapFrame) end
    end

    WorldMapFrame._shown = true
    FireMapHook("OnShow")
    check("map open shows the column", sidebar:IsShown() == true)
    check("map open shows the icon", browser.icon ~= nil and browser.icon:IsShown() == true)
    check("no map-state polling ticker", #tickers == 0, #tickers)

    FireMapHook("OnHide")
    check("map close hides the column", sidebar:IsShown() == false)
    check("map close keeps the auto-show flag", ns.db.browserEnabled == true)

    FireMapHook("OnShow")
    check("map reopen restores the column", sidebar:IsShown() == true)

    ns.db.browserEnabled = false
    browser:Hide()
    FireMapHook("OnShow")
    check("disabled column stays hidden on map open", sidebar:IsShown() == false)
    browser.icon:GetScript("OnClick")(browser.icon, "LeftButton")
    check("enabled column returns with the map", sidebar:IsShown() == true)

    -- Minimized layouts grow by the reserved strip, like SetQuestLogPanelShown
    -- does for the quest log, so the map keeps its 702 px viewport.
    WorldMapFrame._maximized = false
    WorldMapFrame._minimized = true
    WorldMapFrame._width = 702
    WorldMapFrame._layoutHeight = 534
    browser:Show()
    check("minimized map grows by the column strip", WorldMapFrame._width == 1058,
        WorldMapFrame._width)
    check("column matches the minimized map height", sidebar:GetHeight() == 506, sidebar:GetHeight())
    spacerPoints = rawget(WorldMapFrame.TitleCanvasSpacerFrame, "_points")
    local right = rawget(mapScroll, "_points").RIGHT
    check("minimized viewport ends at the column edge", right.relativeTo == sidebar
        and right.relativePoint == "LEFT" and right.x == 0)
    check("canvas recalculates after the viewport is narrowed", viewportAtResize == sidebar)
    check("minimized spacer reserves the column", spacerPoints ~= nil
        and spacerPoints.BOTTOMRIGHT ~= nil and spacerPoints.BOTTOMRIGHT.x == -359,
        spacerPoints and spacerPoints.BOTTOMRIGHT and tostring(spacerPoints.BOTTOMRIGHT.x))

    -- Simulate native frame failure after layout has begun.
    local spacer = WorldMapFrame.TitleCanvasSpacerFrame
    local originalSetPoint = spacer.SetPoint
    spacer.SetPoint = function() error("mock native anchor failure") end
    check("layout failure is contained", browser:ReapplyDock() == false)
    check("layout guards released after failure", not browser.applyingSpacer and not browser.applyingReservation and not browser.reapplyingDock)
    check("failure invalidates geometry and remains retryable", browser.dockPending and not browser.appliedReserve and browser.lastLayoutError:find("mock native anchor failure", 1, true))
    spacer.SetPoint = originalSetPoint
    check("layout recovers on subsequent pass", browser:ReapplyDock() == true and not browser.dockPending and not browser.lastLayoutError and browser.appliedReserve > 0)
    local originalLayout = browser.ApplyLayout
    browser.ApplyLayout = function() error("mock layout failure") end
    check("visibility layout failure releases guard", browser:AutoShow() == false and not browser.autoShowing and browser.dockPending)
    browser.ApplyLayout = originalLayout
    check("visibility retry clears error", browser:AutoShow() == true and not browser.dockPending and not browser.lastLayoutError)

    local originalScreenWidth = UIParent.GetWidth
    UIParent.GetWidth = function() return 960 end
    browser:ReapplyDock()
    check("minimized map and column fit a narrower UI", WorldMapFrame._width == 960)
    check("narrow viewport still ends at the column",
        rawget(mapScroll, "_points").RIGHT.relativeTo == sidebar)
    UIParent.GetWidth = originalScreenWidth

    -- A minimized map with the quest log has no room for the column: it is
    -- closed and Blizzard's own 702 + 333 layout is left untouched.
    WorldMapFrame.QuestLog = newFrame("frame")
    WorldMapFrame.QuestLog._shown = true
    browser:ReapplyDock()
    check("minimized map with quest log hides the column", sidebar:IsShown() == false)
    check("minimized map with quest log keeps Blizzard's width", WorldMapFrame._width == 1035,
        WorldMapFrame._width)
    spacerPoints = rawget(WorldMapFrame.TitleCanvasSpacerFrame, "_points")
    check("hidden column restores Blizzard's viewport anchor",
        rawget(mapScroll, "_points").RIGHT.relativeTo == WorldMapFrame.TitleCanvasSpacerFrame)
    check("quest-log layout reserves only the quest log", spacerPoints ~= nil
        and spacerPoints.BOTTOMRIGHT ~= nil and spacerPoints.BOTTOMRIGHT.x == -336,
        spacerPoints and spacerPoints.BOTTOMRIGHT and tostring(spacerPoints.BOTTOMRIGHT.x))
    browser:Show()
    check("opening in the quest-log layout is deferred", not sidebar:IsShown() and ns.db.browserEnabled == true)
    browser.icon:GetScript("OnClick")(browser.icon, "LeftButton")
    check("blocked icon can cancel the requested open", not sidebar:IsShown() and ns.db.browserEnabled == false)
    browser.icon:GetScript("OnClick")(browser.icon, "LeftButton")
    check("blocked icon can request open on layout recovery", ns.db.browserEnabled == true)

    -- A maximized map has room for the column beside the quest log.
    WorldMapFrame._maximized = true
    WorldMapFrame._minimized = false
    WorldMapFrame._layoutHeight = 800
    WorldMapFrame._width = 1000
    browser:ReapplyDock()
    check("maximized map beside the quest log shows the column", sidebar:IsShown() == true)
    check("maximized map keeps its width", WorldMapFrame._width == 1000, WorldMapFrame._width)
    spacerPoints = rawget(WorldMapFrame.TitleCanvasSpacerFrame, "_points")
    check("maximized viewport stops before the column and quest log",
        rawget(mapScroll, "_points").RIGHT.relativeTo == sidebar and viewportAtResize == sidebar)
    check("spacer reserves both strips", spacerPoints ~= nil
        and spacerPoints.BOTTOMRIGHT ~= nil and spacerPoints.BOTTOMRIGHT.x == -692,
        spacerPoints and spacerPoints.BOTTOMRIGHT and tostring(spacerPoints.BOTTOMRIGHT.x))
    sidebarPoints = rawget(sidebar, "_points")
    check("column sits beside the quest log", sidebarPoints ~= nil
        and sidebarPoints.TOPRIGHT ~= nil and sidebarPoints.TOPRIGHT.x == -336,
        sidebarPoints and sidebarPoints.TOPRIGHT and tostring(sidebarPoints.TOPRIGHT.x))
    check("maximized column beside the quest log is full height", sidebar:GetHeight() == 772,
        sidebar:GetHeight())

    WorldMapFrame.QuestLog._shown = false
    browser:ReapplyDock()
    spacerPoints = rawget(WorldMapFrame.TitleCanvasSpacerFrame, "_points")
    check("closing the quest log returns its strip", spacerPoints ~= nil
        and spacerPoints.BOTTOMRIGHT ~= nil and spacerPoints.BOTTOMRIGHT.x == -359,
        spacerPoints and spacerPoints.BOTTOMRIGHT and tostring(spacerPoints.BOTTOMRIGHT.x))
    browser:Hide()
    check("closing the column recalculates the restored viewport",
        viewportAtResize == WorldMapFrame.TitleCanvasSpacerFrame)
    check("closing the column releases its strip", WorldMapFrame._width == 1000,
        WorldMapFrame._width)
    browser:Show()
    check("maximizing restores the full column height", sidebar:GetHeight() == 772,
        sidebar:GetHeight())

    -- Closing in combat updates the preference immediately. Docking is secure
    -- layout work and is retried when lockdown ends, without overlaying the map.
    browser:Hide()
    InCombatLockdown = function() return true end
    browser:Show()
    check("combat open is deferred without covering the map", not sidebar:IsShown() and browser.dockPending)
    check("deferred combat open preserves user preference", ns.db.browserEnabled == true)
    InCombatLockdown = function() return false end
    browser.regenFrame:GetScript("OnEvent")()
    check("combat exit restores requested panel", sidebar:IsShown() and not browser.dockPending)
    InCombatLockdown = function() return true end
    browser:Hide()
    check("combat close defers visibility and remembers preference", sidebar:IsShown() and not ns.db.browserEnabled and browser.dockPending)
    local reserved = rawget(WorldMapFrame.TitleCanvasSpacerFrame, "_points").BOTTOMRIGHT.x
    browser:ReapplyDock()
    check("combat close leaves native viewport intact", rawget(WorldMapFrame.TitleCanvasSpacerFrame, "_points").BOTTOMRIGHT.x == reserved)
    InCombatLockdown = function() return false end
    browser.regenFrame:GetScript("OnEvent")()
    check("combat exit does not reopen explicitly closed panel", not sidebar:IsShown())

    -- /fw browse opens the map but does not rearrange it.
    browser:Hide()
    WorldMapFrame._maximized = false
    ns:ToggleBrowser()
    check("/fw browse leaves the map layout alone", WorldMapFrame._maximized == false)
    check("/fw browse shows the column", sidebar:IsShown() == true)
    check("/fw find focuses displayed filter", ns:FocusBrowserFilter("guard") == true
        and sidebar.filter:HasFocus() and sidebar.filter:GetText() == "guard")
    sidebar.filter:SetText("")
    sidebar.filter:ClearFocus()
    WorldMapFrame._shown = false
    securecallfunction = function(fn, ...) return fn(...) end
    C_Map.OpenWorldMap = function() return nil end
    check("find reports failure when map refuses to open", ns:FocusBrowserFilter("guard") == false)
    check("browse reports failure when map refuses to open", ns:ToggleBrowser() == false)
    C_Map.OpenWorldMap = function() WorldMapFrame._shown = true end
    check("find opens through native dispatcher and focuses", ns:FocusBrowserFilter("guard") == true
        and sidebar.filter:HasFocus())
    sidebar.filter:SetText("")
    sidebar.filter:ClearFocus()
    securecallfunction = nil

    -- Stitched map art (Phase D): opt-in zone art on a continent canvas.
    local canvas = newFrame("frame")
    canvas.GetWidth = function() return 1000 end
    canvas.GetHeight = function() return 500 end
    canvas.GetFrameLevel = function() return 2 end
    WorldMapFrame.GetCanvas = function() return canvas end
    WorldMapFrame.GetMapID = function() return 1415 end
    C_Map.GetMapInfo = function(mapID)
        if mapID == 1415 then
            return { name = "Elwynn Forest", mapType = Enum.UIMapType.Continent }
        end
        return { mapID = mapID, mapType = Enum.UIMapType.Zone }
    end
    C_Map.GetMapChildrenInfo = function() return { { mapID = 1420 }, { mapID = 1421 } } end
    C_Map.GetMapRectOnMap = function(zoneID)
        if zoneID == 1420 then return 0, 0.5, 0, 0.5 end
        return 0.5, 1, 0.5, 1
    end
    C_Map.GetMapArtLayers = function()
        return { { layerWidth = 100, layerHeight = 100, tileWidth = 50, tileHeight = 50 } }
    end
    C_Map.GetMapArtLayerTextures = function()
        return { "tile-a", "tile-b", "tile-c", "tile-d" }
    end
    loadModule("Stitch.lua")("ForeverWayfinder", ns)
    check("stitch builds zone textures", ns.Stitch:SetEnabled(true) == true
        and #ns.Stitch:GetTextures() == 8, #ns.Stitch:GetTextures())
    check("stitch records its host map", ns.Stitch:GetBuiltFor() == 1415)
    local firstTile = ns.Stitch:GetTextures()[1]
    local firstTilePoint = firstTile and rawget(firstTile, "_points")
    check("stitch places the first tile at the top left", firstTilePoint ~= nil
        and firstTilePoint.TOPLEFT ~= nil and firstTilePoint.TOPLEFT.x == 0
        and firstTilePoint.TOPLEFT.y == 0)
    ns.Stitch:SetEnabled(false)
    check("stitch clears its textures", #ns.Stitch:GetTextures() == 0)
    check("stitch toggle is stored", ns.db.stitchWorld == false)

    -- Combat defers the build instead of touching the map.
    InCombatLockdown = function() return true end
    ns.Stitch:SetEnabled(true)
    check("stitch defers in combat", #ns.Stitch:GetTextures() == 0)
    InCombatLockdown = function() return false end
    ns.Stitch:SetEnabled(false)

    ns.Stitch:SetEnabled(true)
    InCombatLockdown = function() return true end
    ns.Stitch:SetEnabled(false)
    check("disabling stitched art in combat defers texture changes", #ns.Stitch:GetTextures() == 8)
    InCombatLockdown = function() return false end
    ns.Stitch:Refresh()
    check("deferred stitched art disable clears textures", #ns.Stitch:GetTextures() == 0)

    ns:ResetSettings()
    check("reset restores pin scale", ns.db.pinScale == 1.0)
    check("reset restores categories", ns.db.categories.vendor == true)

    -- Minimap button: the drag has to end even when the mouse is released
    -- outside the button, because that release never arrives as OnMouseUp.
    Minimap = newFrame("frame")
    Minimap.GetParent = function() return UIParent end
    Minimap.GetWidth = function() return 140 end
    Minimap.GetFrameLevel = function() return 3 end
    Minimap.GetCenter = function() return 100, 50 end
    UIParent.GetEffectiveScale = function() return 1 end
    local cursorX, cursorY = 500, 300
    function GetCursorPosition() return cursorX, cursorY end
    local mouseDown = true
    function IsMouseButtonDown() return mouseDown end
    loadModule("Minimap.lua")("ForeverWayfinder", ns)
    ns:CreateMinimapButton()
    local mmButton = ns.minimapButton
    check("minimap button created", mmButton ~= nil)
    check("minimap button shown by default", mmButton:IsShown() == true)

    ns.db.showMinimapButton = false
    ns:UpdateMinimapButton()
    check("minimap button hides on request", mmButton:IsShown() == false)
    ns.db.showMinimapButton = true
    ns:UpdateMinimapButton()

    local angleBefore = ns.db.minimapAngle
    mmButton:GetScript("OnMouseDown")(mmButton, "LeftButton")
    check("drag starts", mmButton.dragging == true)
    cursorX, cursorY = 540, 340
    mmButton:GetScript("OnUpdate")(mmButton)
    check("drag marks the move", mmButton.dragMoved == true)
    check("drag sets the angle", ns.db.minimapAngle ~= angleBefore,
        tostring(ns.db.minimapAngle))
    local angleAfterDrag = ns.db.minimapAngle
    mouseDown = false
    mmButton:GetScript("OnUpdate")(mmButton)
    check("release outside ends the drag", mmButton.dragging == false)
    check("release outside clears the move flag", mmButton.dragMoved == false)
    check("release outside keeps the angle", ns.db.minimapAngle == angleAfterDrag)

    -- Native HandyNotes map updates must not run in combat, including a timer
    -- queued before combat starts.
    local pinUpdates, callback = 0, nil
    HandyNotes = { UpdatePluginMap = function() pinUpdates = pinUpdates + 1 end }
    local oldAfter = C_Timer.After
    C_Timer.After = function(delay, fn)
        if delay == 0.1 then callback = fn else fn() end
    end
    ns:Refresh()
    check("pin refresh queues native update", callback ~= nil and pinUpdates == 0)
    InCombatLockdown = function() return true end
    callback()
    check("pending pin callback defers in combat", pinUpdates == 0 and ns.mapRefreshDeferred)
    ns:FlushMapRefresh()
    check("combat cannot flush native map refresh", pinUpdates == 0)
    InCombatLockdown = function() return false end
    ns:FlushMapRefresh()
    callback()
    check("deferred pin refresh runs once after combat", pinUpdates == 1 and not ns.mapRefreshDeferred)
    C_Timer.After = oldAfter
    HandyNotes = nil

    -- The old inverted flag is moved to the positive name on load.
    local savedDb = ForeverWayfinderDB
    ForeverWayfinderDB = { hideMinimapButton = true }
    ns:InitDB()
    check("old minimap flag migrates", ns.db.showMinimapButton == false
        and ns.db.hideMinimapButton == nil, tostring(ns.db.showMinimapButton))
    ForeverWayfinderDB = savedDb
    ns.db = savedDb

    ns:UpdateUIStatus()
    ns:ToggleUI()
    check("settings toggled hidden", frame:IsShown() == false)
    -- A failed named-frame construction must not be retried blindly.
    ns.browser = nil
    local oldCreateFrame = CreateFrame
    local constructionAttempts = 0
    CreateFrame = function(...)
        constructionAttempts = constructionAttempts + 1
        error("mock browser construction failure")
    end
    check("failed browser construction is contained", ns:CreateBrowserUI() == nil and ns.browserConstructionError and ns.browser == nil)
    check("failed construction is not retried until reload", ns:SetupBrowser() == nil and constructionAttempts == 1)
    CreateFrame = oldCreateFrame
end)
check("no runtime errors", ok, err)

print(("%s mode: %d checks, %d failures"):format(mode, checks, failures))
os.exit(failures == 0 and 0 or 1)