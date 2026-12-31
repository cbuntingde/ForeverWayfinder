local ADDON, ns = ...

-- World-map location browser. The column lives inside WorldMapFrame, in the
-- same right-hand strip the quest log uses: the map frame reserves the width
-- and its scroll container ends before the column, so the map makes room
-- instead of being covered. A round icon in the map's top-left icon stack
-- toggles it.
local Browser = {}
ns.Browser = Browser
Browser.collapsed = {}

local Journal = ns.Journal

-- Cartographer's Column: the map sidebar uses native WorldMapFrame chrome so
-- it reads as part of the stock map rather than a separate dialog.
local GUTTER = 12
local PANEL_WIDTH = 356

-- Spacing scale on a 4 px base. Every gap in the column comes from this table
-- so the vertical rhythm survives a change in one block's height.
local SPACE_SM = 6

local HEADER_HEIGHT = 30
local STRIP_HEIGHT = 21
local FILTER_HEIGHT = 20
local SCOPE_HEIGHT = 24
local CHIP_HEIGHT = 20
local CHIP_GAP = 4
local GROUP_COLUMNS = 3
local FACET_COLUMNS = 3
local SORT_WIDTH = 112
local RESULTS_HEADER_HEIGHT = 28
local FOOTER_HEIGHT = 44

-- The quest log docks just under the frame's top border; the column uses the
-- same inset so it reads as part of the frame rather than a floating window.
local MAP_TOP_INSET = 25
-- The quest log docks at -3/-25 inside the frame; the column follows the same
-- inset and sits to the left of the quest log when it is shown.
local DOCK_RIGHT = 3
local DOCK_BOTTOM = 3
local SCREEN_BOTTOM_INSET = 8
local TITLE_CANVAS_SPACER_HEIGHT = 67

local CONTENT_LEFT = GUTTER
local CONTENT_RIGHT = PANEL_WIDTH - GUTTER
local CONTENT_WIDTH = CONTENT_RIGHT - CONTENT_LEFT

local SECTION_HEIGHT = 28
local ZONE_HEIGHT = 22
local LINE_HEIGHT = 34
local MAX_LINES = 420
local ICON_SIZE = 32

-- Reserve room beside the name for the distance.
local ROW_RIGHT = 58
local ROW_INDENT = 32
local LIST_WIDTH = CONTENT_WIDTH - 27
local ROW_TEXT_WIDTH = LIST_WIDTH - ROW_INDENT - ROW_RIGHT
local ROW_DETAIL_WIDTH = LIST_WIDTH - ROW_INDENT - 8

local function GetWorldMapID()
    if WorldMapFrame and type(WorldMapFrame.GetMapID) == "function" then
        local ok, mapID = pcall(WorldMapFrame.GetMapID, WorldMapFrame)
        if ok and ns.ClassificationIsPositiveInteger(mapID) then return mapID end
    end
    if C_Map and type(C_Map.GetBestMapForUnit) == "function" then
        local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
        if ok and ns.ClassificationIsPositiveInteger(mapID) then return mapID end
    end
    return nil
end
ns.GetWorldMapID = GetWorldMapID

-- HereBeDragons ships inside HandyNotes, a hard dependency, so yard distances
-- need no extra dependency. Targets on another instance/continent return nil.
local function GetHBD()
    if LibStub == nil then return nil end
    local ok, lib = pcall(LibStub, "HereBeDragons-2.0", true)
    if ok and type(lib) == "table" then return lib end
    return nil
end

local function GetPlayerZonePosition()
    local hbd = GetHBD()
    if hbd and type(hbd.GetPlayerZonePosition) == "function" then
        local ok, x, y, mapID = pcall(hbd.GetPlayerZonePosition, hbd)
        if ok and ns.ClassificationIsPositiveInteger(mapID) and ns.ClassificationIsFiniteNumber(x)
            and ns.ClassificationIsFiniteNumber(y) and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
            return mapID, x, y
        end
    end
    local info = ns.Location and ns.Location:Read()
    if info and info.mapID and info.x and info.y then
        return info.mapID, info.x / 100, info.y / 100
    end
end

local function DistanceTo(playerMap, playerX, playerY, mapID, x, y)
    if not playerMap or not mapID then return nil end
    local hbd = GetHBD()
    if not hbd or type(hbd.GetZoneDistance) ~= "function" then return nil end
    local ok, distance = pcall(hbd.GetZoneDistance, hbd, playerMap, playerX, playerY, mapID, x, y)
    if ok and ns.ClassificationIsFiniteNumber(distance) and distance >= 0 then return distance end
    return nil
end

local function CursorUI()
    local scale = UIParent:GetEffectiveScale()
    local x, y = GetCursorPosition()
    return x / scale, y / scale
end

-- The column copies the map frame's inner height so its bottom edge sits on
-- the frame's bottom edge. The frame is 534 tall while minimized and grows to
-- most of the screen when maximized, so this has to be recomputed each time
-- the display state changes.
local function DesiredHeight()
    local height = WorldMapFrame and WorldMapFrame.GetHeight and WorldMapFrame:GetHeight() or 0
    if not ns.ClassificationIsFiniteNumber(height) or height <= 0 then
        height = UIParent and UIParent.GetHeight and UIParent:GetHeight() or 0
    end
    if not ns.ClassificationIsFiniteNumber(height) or height <= 0 then height = 640 end
    local available = height - MAP_TOP_INSET - DOCK_BOTTOM
    -- A maximized map can extend past the screen with some UI scales or map skins.
    -- Keep the column footer reachable even when the native frame is clipped.
    if WorldMapFrame and UIParent then
        local top = WorldMapFrame:GetTop()
        local scale = WorldMapFrame:GetEffectiveScale()
        local screenBottom = UIParent:GetBottom()
        local screenScale = UIParent:GetEffectiveScale()
        if ns.ClassificationIsFiniteNumber(top) and ns.ClassificationIsFiniteNumber(scale) and scale > 0
            and ns.ClassificationIsFiniteNumber(screenBottom)
            and ns.ClassificationIsFiniteNumber(screenScale) and screenScale > 0 then
            local visible = top - screenBottom * screenScale / scale - MAP_TOP_INSET - SCREEN_BOTTOM_INSET
            available = math.min(available, visible)
        end
    end
    return math.max(320, available)
end

local function RaiseTo(region, parent, offset)
    local strata = parent and parent.GetFrameStrata and parent:GetFrameStrata()
    region:SetFrameStrata(type(strata) == "string" and strata or "MEDIUM")
    if parent and parent.GetFrameLevel then
        local ok, level = pcall(parent.GetFrameLevel, parent)
        if ok and ns.ClassificationIsFiniteNumber(level) then region:SetFrameLevel(level + offset) end
    end
end

--------------------------------------------------------------------------------------------
-- Column chrome
--------------------------------------------------------------------------------------------

local NAV_TILE = [[Interface\HelpFrame\CS_HelpTextures_Tile]]
local NAV_ART = [[Interface\HelpFrame\CS_HelpTextures]]

-- NavBarTemplate and NavButtonTemplate use separate strips of this texture.
local function NavTile(parent, layer, top, bottom)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetTexture(NAV_TILE, "REPEAT", "CLAMP")
    texture:SetHorizTile(true)
    texture:SetTexCoord(0, 1, top, bottom)
    texture:SetAllPoints()
    return texture
end

local function MapToolbarArt(header)
    NavTile(header, "BACKGROUND", 96 / 512, 130 / 512)
    NavTile(header, "ARTWORK", 132 / 512, 166 / 512)
end

-- Use the matching inner rails. Keep the right rail inside the docking
-- boundary so the WorldMapFrame's gold outer border remains visible.
local function AddPanelRail(panel, side, topInset)
    local rail = panel:CreateTexture(nil, "OVERLAY")
    rail:SetPoint("TOP" .. side, panel, "TOP" .. side, 0, -topInset)
    rail:SetPoint("BOTTOM" .. side, panel, "BOTTOM" .. side)
    local atlas = side == "LEFT" and "!UI-Frame-InnerLeftTile" or "!UI-Frame-InnerRightTile"
    if Journal.AtlasInfo(atlas) then
        rail:SetAtlas(atlas, true)
        rail:SetVertTile(true)
    else
        rail:SetColorTexture(0.35, 0.24, 0.13)
        rail:SetWidth(2)
    end
    return rail
end

--------------------------------------------------------------------------------------------
-- Panel construction
--------------------------------------------------------------------------------------------

-- The quest log, when shown, already owns the frame's rightmost strip. The
-- column takes the strip beside it, so both stay inside the frame and the map
-- viewport ends before either of them.
function Browser:GetQuestLogWidth(frame)
    frame = frame or WorldMapFrame
    local quest = frame and frame.QuestLog
    if not quest or type(quest.IsShown) ~= "function" or not quest:IsShown() then return 0 end
    local width = frame.questLogWidth
    if not ns.ClassificationIsFiniteNumber(width) then width = 333 end
    return width
end

function Browser:GetReserveWidth()
    local panel = self.panel
    if not panel or not panel:IsShown() then return 0 end
    return PANEL_WIDTH
end

function Browser:GetDockHeight()
    return DesiredHeight()
end

function Browser:IsMapMinimized(frame)
    frame = frame or WorldMapFrame
    if not frame then return false end
    if type(frame.IsMinimized) == "function" then
        local ok, value = pcall(frame.IsMinimized, frame)
        return ok and ns.ReadableType(value, "boolean") and value == true
    end
    if type(frame.IsMaximized) == "function" then
        local ok, value = pcall(frame.IsMaximized, frame)
        return ok and ns.ReadableType(value, "boolean") and value ~= true
    end
    return false
end

-- The minimized map plus the quest log already fill the frame's right strip.
-- There is no room for a second column there, so the column stays closed and
-- reserves nothing until the map is maximized or the quest log is closed.
function Browser:IsLayoutBlocked(frame)
    frame = frame or WorldMapFrame
    if not frame then return false end
    local quest = frame.QuestLog
    if not quest or type(quest.IsShown) ~= "function" or not quest:IsShown() then
        return false
    end
    return self:IsMapMinimized(frame)
end

-- A single guard for the map child layout lifecycle. Preserve the user's
-- requested preference immediately, but leave the visible map layout intact
-- until lockdown ends.
function Browser:DeferDock()
    if ns.MapCompatibility:InCombat() then
        self.dockPending = true
        return true
    end
    return false
end

function Browser:PlaceDefault()
    if self:DeferDock() then return end
    local panel = self.panel
    local frame = WorldMapFrame
    if not panel or not frame then return end
    local questWidth = self:GetQuestLogWidth(frame)
    panel:ClearAllPoints()
    panel:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -DOCK_RIGHT - questWidth, -MAP_TOP_INSET)
end

-- Blizzard's UpdateSpacerFrameAnchoring reserves the quest log's width by
-- moving TitleCanvasSpacerFrame left. Align the viewport with the column's
-- actual edge, then let Blizzard recalculate the canvas for the new bounds.
function Browser:RunLayout(flag, phase, action)
    if self[flag] then return true end
    self[flag] = true
    local ok, result = pcall(action)
    self[flag] = false
    if not ok then
        self.lastLayoutError = phase .. ": " .. tostring(result)
        self.dockPending = true
        self.appliedReserve, self.appliedMinimized = nil, nil
        return false
    end
    return result ~= false
end

function Browser:ApplySpacer(reserve)
    if self:DeferDock() then return end
    local frame = WorldMapFrame
    local spacer = frame and frame.TitleCanvasSpacerFrame
    return self:RunLayout("applyingSpacer", "spacer", function()
        if not spacer or type(spacer.SetPoint) ~= "function" then error("Map spacer unavailable") end
        if reserve == nil then reserve = self:GetReserveWidth() end
        local questWidth = self:GetQuestLogWidth(frame)
        local y = -TITLE_CANVAS_SPACER_HEIGHT
        local ok, point, _, _, _, pointY = pcall(spacer.GetPoint, spacer, 2)
        if ok and ns.ReadableType(point, "string") and (point == "BOTTOMRIGHT" or point == "TOPRIGHT") and ns.ClassificationIsFiniteNumber(pointY) then
            y = pointY
        end
        spacer:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -DOCK_RIGHT - questWidth - reserve, y)

        local scroll = frame.ScrollContainer
        if scroll and type(scroll.SetPoint) == "function" then
            if reserve > 0 then
                scroll:SetPoint("RIGHT", self.panel, "LEFT", 0, 0)
                self.dockedScroll = scroll
            elseif self.dockedScroll == scroll then
                scroll:SetPoint("RIGHT", spacer, "RIGHT", 0, 0)
                self.dockedScroll = nil
            end
        end
        if type(frame.OnFrameSizeChanged) == "function" then
            frame:OnFrameSizeChanged()
        end
    end)
end

-- Reserve the column's strip the way SetQuestLogPanelShown reserves the quest
-- log: minimized maps grow by the strip (so the map keeps its 702 px viewport);
-- a maximized map is already wide enough, so the strip is taken out of it.
-- The panel is hidden in a blocked layout, and its strip has to be released
-- in the same pass; the height still tracks the frame so it is correct when
-- the column returns.
function Browser:SyncDockVisibility()
    if self:DeferDock() then return end
    local panel = self.panel
    if not panel or not WorldMapFrame then return end
    if self:IsLayoutBlocked() then
        if panel:IsShown() then
            self:HideRowTooltip()
            panel.filter:ClearFocus()
            panel:Hide()
            self.blockedHidden = true
            self:UpdateIcon()
        end
        return
    end
    if self.blockedHidden then
        self.blockedHidden = false
        if WorldMapFrame:IsShown() and ns.db and ns.db.browserEnabled ~= false then
            self:AutoShow()
        end
    end
end

-- The panel copies the map frame's inner height, so a maximize, minimize, or
-- quest-log toggle has to re-run the band layout as well as the reservation.
function Browser:ReapplyDock()
    if self:DeferDock() then return end
    if ns.browser ~= self then return end
    if self.reapplyingDock or self.applyingReservation then return end
    return self:RunLayout("reapplyingDock", "dock", function()
        self:SyncDockVisibility()
        self:ApplyLayout()
        return self:ApplyReservation()
    end)
end

function Browser:ApplyReservation()
    local panel = self.panel
    local frame = WorldMapFrame
    if not panel or not frame then return end
    if self:DeferDock() then return end
    if self.applyingReservation then return true end
    return self:RunLayout("applyingReservation", "reservation", function()

        local reserve = self:GetReserveWidth()
        local questWidth = self:GetQuestLogWidth(frame)
        local minimized = self:IsMapMinimized(frame)

        if minimized and ns.ClassificationIsFiniteNumber(frame.minimizedWidth) then
            local extra = questWidth + reserve
            if reserve > 0 and UIParent then
                local screenWidth = UIParent:GetWidth()
                if ns.ClassificationIsFiniteNumber(screenWidth) and screenWidth >= frame.minimizedWidth then
                    extra = math.min(extra, screenWidth - frame.minimizedWidth)
                end
            end
            if type(SetUIPanelAttribute) == "function" then
                SetUIPanelAttribute(frame, "extraWidth", extra)
            end
            local target = frame.minimizedWidth + extra
            local width = type(frame.GetWidth) == "function" and frame:GetWidth() or target
            if not ns.ClassificationIsFiniteNumber(width) or math.abs(width - target) >= 0.5 then
                if type(frame.SetWidth) == "function" then frame:SetWidth(target) end
            end
            if type(UpdateUIPanelPositions) == "function" then UpdateUIPanelPositions(frame) end
        else
            -- Maximized: the sidebar lives inside the frame's existing footprint.
            if type(SetUIPanelAttribute) == "function" then
                SetUIPanelAttribute(frame, "extraWidth", 0)
            end
        end

        self:PlaceDefault()
        if self:ApplySpacer(reserve) == false then return false end

        if self.appliedReserve ~= reserve or self.appliedMinimized ~= minimized then
            self.appliedReserve = reserve
            self.appliedMinimized = minimized
            self:ScheduleStitchRefresh()
        end
        self.dockPending = false
        self.lastLayoutError = nil
    end)
end

-- The stitched overlay sizes itself from the map canvas, which changes when
-- the column's strip is reserved. Rebuild it once the layout has settled.
function Browser:ScheduleStitchRefresh()
    if not (ns.Stitch and ns.db and ns.db.stitchWorld) then return end
    if not (C_Timer and C_Timer.After) then return end
    if self.stitchRefreshPending then return end
    self.stitchRefreshPending = true
    C_Timer.After(0.15, function()
        self.stitchRefreshPending = false
        if ns.browser == self and ns.db and ns.db.stitchWorld and ns.Stitch then
            ns.Stitch:Invalidate()
            ns.Stitch:Refresh()
        end
    end)
end

local function GetMapLabel(mapID)
    if C_Map and type(C_Map.GetMapInfo) == "function" and mapID then
        local ok, info = pcall(C_Map.GetMapInfo, mapID)
        local name = ok and ns.ReadField(info, "name")
        if ns.ReadableType(name, "string") then return name end
    end
    return nil
end

-- Questie's Krowi_WorldMapButtons library owns the top-left icon stack shared with
-- Blizzard's map-pin button on this client. Registering through it is the only way
-- to guarantee the stack order, because it reflows every managed button whenever
-- the map changes. LibStub is a table with a __call metamethod, so test for
-- presence rather than type.
local function GetKrowiLib()
    if LibStub == nil then return nil end
    local ok, lib = pcall(LibStub, "Krowi_WorldMapButtons-1.4", true)
    if ok and type(lib) == "table" then return lib end
    return nil
end

local function FindStackLast()
    local lib = GetKrowiLib()
    if not lib or type(lib.Buttons) ~= "table" then return nil end
    local last
    for index = 1, #lib.Buttons do
        local button = lib.Buttons[index]
        if button then
            local shown = true
            if type(button.IsShown) == "function" then
                local shownOk, value = pcall(button.IsShown, button)
                shown = shownOk and value or true
            end
            if shown then last = button end
        end
    end
    return last
end

local function FindPinButton()
    local member = WorldMapFrame and WorldMapFrame.WorldMapTrackingPinButton
    if member then return member end
    local frames = WorldMapFrame and WorldMapFrame.overlayFrames
    if type(frames) ~= "table" or not WorldMapTrackingPinButtonMixin then return nil end
    for _, frame in pairs(frames) do
        if frame and frame.OnLoad == WorldMapTrackingPinButtonMixin.OnLoad then return frame end
    end
    return nil
end

function Browser:PlaceIcon()
    if self:DeferDock() then return end
    local icon = self.icon
    if not icon or icon.managed then return end
    local target = FindStackLast() or FindPinButton()
    icon.anchorTarget = target
    icon:ClearAllPoints()
    local shown = target and (type(target.IsShown) ~= "function" or target:IsShown())
    icon.anchorShown = shown
    if target and shown then
        icon:SetPoint("TOPLEFT", target, "BOTTOMLEFT", 0, 0)
        return
    end
    local canvas
    if WorldMapFrame and WorldMapFrame.GetCanvasContainer then
        local ok, result = pcall(WorldMapFrame.GetCanvasContainer, WorldMapFrame)
        if ok then canvas = result end
    end
    if canvas then
        -- A hidden pin does not reserve its slot, so start at the canvas corner.
        icon:SetPoint("TOPLEFT", canvas, "TOPLEFT", 3, shown and -36 or 0)
    else
        icon:SetPoint("TOPLEFT", WorldMapFrame, "TOPLEFT", 14, shown and -72 or -36)
    end
end

-- Blizzard's pin template and Questie's button are both 32 px frames: a 25 px
-- minimap medallion at (3, -4), a 20 px glyph at (7, -6) and a 54 px tracking
-- border. Copy that geometry exactly so the icons read as one stack.
function Browser:StyleIcon(icon)
    icon.background = icon:CreateTexture(nil, "BACKGROUND")
    icon.background:SetTexture(ns.MEDIA.minimapBg)
    icon.background:SetSize(25, 25)
    icon.background:SetPoint("TOPLEFT", 3, -4)

    icon.glyph = icon:CreateTexture(nil, "ARTWORK")
    icon.glyph:SetTexture(ns.MEDIA.addonIcon)
    icon.glyph:SetSize(20, 20)
    icon.glyph:SetPoint("TOPLEFT", 7, -6)

    icon.border = icon:CreateTexture(nil, "OVERLAY", nil, 1)
    icon.border:SetTexture(ns.MEDIA.trackingBorder)
    icon.border:SetSize(54, 54)
    icon.border:SetPoint("TOPLEFT")

    icon:SetHighlightTexture(ns.MEDIA.minimapHighlight)
    local highlight = type(icon.GetHighlightTexture) == "function" and icon:GetHighlightTexture()
    if highlight and type(highlight.SetBlendMode) == "function" then highlight:SetBlendMode("ADD") end
end

function Browser:SetupIconScripts(icon)
    local browser = self
    icon:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    icon:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            if GameTooltip then GameTooltip:Hide() end
            if ns.ToggleSearchUI then ns:ToggleSearchUI() end
            return
        end
        if ns.db and ns.db.browserEnabled ~= false then
            browser:Hide()
        else
            browser:Show()
        end
    end)
    icon:SetScript("OnEnter", function(self)
        if GameTooltip_SetDefaultAnchor then
            GameTooltip_SetDefaultAnchor(GameTooltip, self)
        elseif GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        end
        if not GameTooltip then return end
        GameTooltip:AddLine("Forever Wayfinder", 1.00, 0.82, 0.00)
        if ns.ready and type(ns.stat) == "table" then
            GameTooltip:AddLine(("%d pins across %d maps"):format(ns.stat.nodes or 0, ns.stat.mapCount or 0),
                0.70, 0.67, 0.60)
        elseif not ns.ready then
            GameTooltip:AddLine("Indexing NPC data...", 0.70, 0.67, 0.60)
        end
        GameTooltip:AddLine(" ")
        local action = ns.db and ns.db.browserEnabled ~= false and "Hide locations" or "Show locations"
        GameTooltip:AddDoubleLine("Left Click", action, 0.30, 0.70, 1.00, 1.00, 1.00, 1.00)
        GameTooltip:AddDoubleLine("Right Click", "Search NPCs", 0.30, 0.70, 1.00, 1.00, 1.00, 1.00)
        GameTooltip:Show()
    end)
    icon:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    icon:SetScript("OnShow", function() browser:PlaceIcon() end)
    -- Sibling addons can join the stack after login. A once-a-second identity
    -- check converges self-anchored icons even when no map-change event fires.
    icon:SetScript("OnUpdate", function(self, delta)
        if self.managed or ns.MapCompatibility:InCombat() then return end
        self.placementElapsed = (self.placementElapsed or 0) + (delta or 0)
        if self.placementElapsed < 1 then return end
        self.placementElapsed = 0
        local target = FindStackLast() or FindPinButton()
        local shown = target and (type(target.IsShown) ~= "function" or target:IsShown())
        if target ~= self.anchorTarget or shown ~= self.anchorShown then
            browser:PlaceIcon()
        end
    end)
end

function Browser:CreateIcon()
    local lib = GetKrowiLib()
    local icon
    -- Krowi's Add assigns the next slot, hooks map changes and reflows the stack.
    -- Its overlay table must exist so the Blizzard pin is captured before our
    -- button joins the stack; a pin-disabled game rule simply yields slot zero.
    if lib and lib.HasNoOverlay ~= true and type(lib.Add) == "function"
        and type(WorldMapFrame.overlayFrames) == "table" then
        local ok, created = pcall(lib.Add, lib, nil, "Button")
        if ok and created then
            icon = created
            icon.managed = true
            -- Krowi calls Refresh on every managed button after a map change.
            icon.Refresh = icon.Refresh or function() end
        end
    end
    if not icon then
        icon = CreateFrame("Button", "ForeverWayfinderBrowserIcon", WorldMapFrame)
        icon.managed = false
    end
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    RaiseTo(icon, WorldMapFrame, 15)
    self:StyleIcon(icon)
    self:SetupIconScripts(icon)
    self.icon = icon
    if icon.managed and type(lib.SetPoints) == "function" then
        pcall(lib.SetPoints)
    else
        self:PlaceIcon()
    end
    return icon
end

-- Font strings wrap by default, and a wrapped row spills into the row below
-- it. Trim the label to the room the row gives it so every line stays single
-- line and the right-hand column keeps its place.
local FitText = Journal.FitText

function Browser:CreateLine(index)
    local panel = self.panel
    local line = CreateFrame("Button", nil, panel.content)
    line:SetPoint("TOPLEFT", 0, 0)
    line:SetPoint("TOPRIGHT", 0, 0)
    line:SetHeight(LINE_HEIGHT)

    line.background = Journal.Solid(line, ns.Colors.pageHover)
    line.background:SetAllPoints()
    line.background:SetAlpha(0)

    line.badge = CreateFrame("Frame", nil, line)
    line.badge:SetSize(22, 22)
    line.badge:SetPoint("LEFT", 6, 0)
    line.icon = line.badge:CreateTexture(nil, "ARTWORK")
    line.icon:SetSize(20, 20)
    line.icon:SetPoint("CENTER")

    -- Keep the label and distance on the same baseline.
    line.title = Journal.Body(line, 13, "", ns.Colors.parchment, "LEFT")
    line.title:SetPoint("TOPLEFT", ROW_INDENT, -6)
    line.title:SetPoint("TOPRIGHT", -ROW_RIGHT, -6)
    if line.title.SetWordWrap then line.title:SetWordWrap(false) end

    line.distance = Journal.Body(line, 10, "", ns.Colors.brightGold, "RIGHT")
    line.distance:SetPoint("TOPRIGHT", -8, -7)
    if line.distance.SetWordWrap then line.distance:SetWordWrap(false) end
    line.distance:Hide()

    line.heading = Journal.Body(line, 12, "", ns.Colors.gold, "LEFT")
    line.heading:Hide()

    line.detail = Journal.Body(line, 11, "", { 0.72, 0.67, 0.56 }, "LEFT")
    line.detail:SetPoint("TOPLEFT", ROW_INDENT, -20)
    line.detail:SetPoint("TOPRIGHT", -8, -20)
    if line.detail.SetWordWrap then line.detail:SetWordWrap(false) end

    line.count = Journal.Body(line, 10, "", ns.Colors.goldLine, "RIGHT")
    line.count:SetPoint("RIGHT", -8, 0)
    line.count:Hide()

    line.marker = CreateFrame("Button", nil, line)
    line.marker:SetSize(16, SECTION_HEIGHT - 6)
    line.marker:SetPoint("LEFT", 6, 0)
    line.marker.mark = Journal.Body(line.marker, 12, "-", ns.Colors.gold, "CENTER")
    line.marker.mark:SetPoint("CENTER", 0, 1)
    line.marker:SetScript("OnEnter", function(self)
        self.mark:SetTextColor(ns.Colors.brightGold[1], ns.Colors.brightGold[2], ns.Colors.brightGold[3])
    end)
    line.marker:SetScript("OnLeave", function(self)
        self.mark:SetTextColor(ns.Colors.gold[1], ns.Colors.gold[2], ns.Colors.gold[3])
    end)
    line.marker:SetScript("OnClick", function()
        Browser.collapsed[line.sectionKey] = not Browser.collapsed[line.sectionKey]
        Browser:ScheduleRefresh(0)
    end)
    line.marker:Hide()

    line:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    line:SetScript("OnEnter", function(self)
        if self.kind == "row" then
            self.background:SetAlpha(0.47)
            Browser:ShowRowTooltip(self)
        end
    end)
    line:SetScript("OnLeave", function(self)
        if self.kind == "row" then
            self.background:SetAlpha(self.selected and 0.47 or 0)
        end
        Browser:HideRowTooltip(self)
    end)
    line:SetScript("OnClick", function(self, button)
        if self.kind == "section" then
            -- The band filters the list by its category; the marker beside it
            -- folds the section away.
            local key = self.sectionKey
            -- A category the user switched off in the settings is not in the
            -- index, so filtering by it would empty the list. The settings
            -- window can be open while the column is, so the band can outlive
            -- the category.
            if ns.db and ns.db.categories and ns.db.categories[key] == false then return end
            -- "(cond and nil or key)" never yields nil, so the toggle is
            -- written out: a second click on the active band clears it.
            if Browser:GetCategory() == key then
                ns.db.browserCategory = nil
            else
                ns.db.browserCategory = key
            end
            Browser:StyleFacets()
            Browser:ScheduleRefresh(0)
            return
        end
        local row = self.row
        if not ns.ready or not row or ns:GetNode(row.mapID, row.coord) ~= row.node then return end
        -- Clicking a row is a finished action: return the keyboard to the
        -- bindings instead of leaving it captured by the filter box.
        if Browser.panel and Browser.panel.filter then Browser.panel.filter:ClearFocus() end
        if button == "RightButton" then
            ns:FocusMap(row.mapID)
            return
        end
        local ok, reason = ns.Waypoints:Set(row.mapID, row.node.x, row.node.y, row.title)
        if not ok then ns:Print(reason) end
    end)

    panel.lines[index] = line
    return line
end

-- Hover card for list rows. The map pins already get HandyNotes tooltips; this
-- card is for our own list, where the row can also show the distance.
function Browser:ShowRowTooltip(line)
    local row = line.row
    if not row or not row.node or not GameTooltip then return end
    self.tooltipLine = line
    GameTooltip:SetOwner(line, "ANCHOR_LEFT")
    GameTooltip:AddLine(row.name or "Unknown NPC", 1.00, 0.82, 0.00)
    if type(row.sub) == "string" and row.sub ~= "" then
        GameTooltip:AddLine(row.sub, 0.85, 0.85, 0.85)
    end
    if line.sectionName then
        GameTooltip:AddLine(line.sectionName, 0.75, 0.75, 0.75)
    end
    GameTooltip:AddLine(("%s  ·  %.1f, %.1f"):format(
        tostring(row.zoneName), row.node.x * 100, row.node.y * 100), 0.75, 0.75, 0.75)
    local playerMap, playerX, playerY = GetPlayerZonePosition()
    local distance = ns.Location:FormatDistance(DistanceTo(playerMap, playerX, playerY,
        row.mapID, row.node.x, row.node.y))
    if distance then
        GameTooltip:AddLine("Distance: " .. distance, 0.75, 0.75, 0.75)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Left-click: navigate", 0.65, 0.65, 0.65)
    GameTooltip:AddLine("Right-click: open map", 0.65, 0.65, 0.65)
    GameTooltip:Show()
end

function Browser:HideRowTooltip(line)
    if line and self.tooltipLine ~= line then return end
    self.tooltipLine = nil
    if GameTooltip then GameTooltip:Hide() end
end

function Browser:GetMode()
    return ns.db.browserMode == "all" and "all" or "map"
end

local function StyleMapButton(button)
    button:SetNormalTexture(NavTile(button, "BACKGROUND", 32 / 512, 62 / 512))
    button:SetPushedTexture(NavTile(button, "BACKGROUND", 64 / 512, 94 / 512))

    -- Re-tint the native bevel selection/highlight art from dull red-brown
    -- to warm antique gold so active buttons match the WoW Forever map frame.
    local selected = button:CreateTexture(nil, "ARTWORK")
    selected:SetTexture(NAV_ART)
    selected:SetTexCoord(1 / 512, 129 / 512, 48 / 128, 82 / 128)
    selected:SetAllPoints()
    if selected.SetDesaturated then selected:SetDesaturated(true) end
    if selected.SetVertexColor then selected:SetVertexColor(1.00, 0.78, 0.24, 0.90) end
    selected:Hide()
    button.selectedArt = selected

    local selectedGlow = button:CreateTexture(nil, "ARTWORK", nil, 1)
    selectedGlow:SetColorTexture(0.95, 0.72, 0.20, 0.14)
    selectedGlow:SetPoint("TOPLEFT", 1, -1)
    selectedGlow:SetPoint("BOTTOMRIGHT", -1, 1)
    selectedGlow:Hide()
    button.selectedGlow = selectedGlow

    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetTexture(NAV_ART)
    highlight:SetTexCoord(1 / 512, 129 / 512, 84 / 128, 118 / 128)
    highlight:SetAllPoints()
    if highlight.SetDesaturated then highlight:SetDesaturated(true) end
    if highlight.SetVertexColor then highlight:SetVertexColor(1.00, 0.84, 0.35, 0.75) end
    button:SetHighlightTexture(highlight, "ADD")
end

local function SetMapButtonActive(button, active)
    button.selectedArt:SetShown(active)
    if button.selectedGlow then button.selectedGlow:SetShown(active) end
    if button.GetFontString then
        local fs = button:GetFontString()
        if fs and fs.SetTextColor then
            if active then
                fs:SetTextColor(1.00, 0.86, 0.28)
            else
                fs:SetTextColor(0.90, 0.85, 0.74)
            end
        end
    end
end

local function MapButton(parent, width, text)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, SCOPE_HEIGHT)
    button:SetNormalFontObject(GameFontNormalSmall)
    button:SetHighlightFontObject(GameFontHighlightSmall)
    button:SetDisabledFontObject(GameFontHighlightSmall)
    StyleMapButton(button)
    button:SetText(text)
    return button
end

function Browser:CreateScopeButton(text, mode, width)
    local button = MapButton(self.scopeBar, width, text)
    button:SetScript("OnClick", function()
        ns.db.browserMode = mode
        self.panel.scroll:SetVerticalScroll(0)
        self:UpdateScope()
        self:ScheduleRefresh(0)
    end)
    self.scopeButtons = self.scopeButtons or {}
    self.scopeButtons[mode] = button
    return button
end

function Browser:UpdateScope()
    for mode, button in pairs(self.scopeButtons or {}) do
        local selected = mode == self:GetMode()
        button:SetEnabled(not selected)
        SetMapButtonActive(button, selected)
    end
end

function Browser:StyleNearButton()
    local button = self.panel and self.panel.nearButton
    if not button then return end
    local nearest = ns.db.browserNearMe == true
    button:SetText(nearest and "Nearest first" or "Sort by name")
    SetMapButtonActive(button, nearest)
end

function Browser:GetGroup()
    local group = ns.db and ns.db.browserGroup
    if group and group ~= "all" then return group end
    return "all"
end

-- The second filter tier: a single category inside the selected group. It is
-- empty until the user picks one, and clicking the same category again
-- clears it.
function Browser:GetCategory()
    local key = ns.db and ns.db.browserCategory
    if type(key) ~= "string" or key == "" then return nil end
    -- A category the user switched off in the settings is no longer a filter.
    if ns.db.categories and ns.db.categories[key] == false then return nil end
    return key
end

-- Four-digit counts would overflow a chip, so large ones go to "1.2k".
local function ShortCount(count)
    if count >= 1000 then
        local text = ("%.1fk"):format(count / 1000)
        return (text:gsub("%.0k$", "k"))
    end
    return tostring(count)
end

-- Group and category choices share the client's beveled map button art with
-- warm antique-gold selection states matching the WoW Forever map frame.
local function FilterChoice(parent, key, title, isSelected)
    local button = CreateFrame("Button", nil, parent)
    StyleMapButton(button)
    button.key, button.title, button.fullLabel = key, title, title
    button.count = 0
    button.titleText = Journal.Body(button, 11, title, { 0.90, 0.85, 0.74 }, "LEFT")
    button.titleText:SetPoint("LEFT", 6, 0)
    button.countText = Journal.Body(button, 10, "0", { 0.68, 0.60, 0.44 }, "RIGHT")
    button.countText:SetPoint("RIGHT", -5, 0)
    function button:Restyle()
        local active = isSelected()
        self.selectedArt:SetShown(active)
        if self.selectedGlow then self.selectedGlow:SetShown(active) end
        if active then
            self.titleText:SetTextColor(1.00, 0.86, 0.28)
            self.countText:SetTextColor(0.96, 0.80, 0.34)
        else
            self.titleText:SetTextColor(0.90, 0.85, 0.74)
            self.countText:SetTextColor(0.68, 0.60, 0.44)
        end
    end
    return button
end

function Browser:CreateGroupChip(parent, key, title)
    local owner = self
    local button = FilterChoice(parent, key, title, function() return key == owner:GetGroup() end)
    button:SetScript("OnEnter", function()
        if key ~= owner:GetGroup() then
            button.titleText:SetTextColor(ns.Colors.gold[1], ns.Colors.gold[2], ns.Colors.gold[3])
        end
        if GameTooltip then
            GameTooltip:SetOwner(button, "ANCHOR_LEFT")
            GameTooltip:AddLine(title, 1.00, 0.82, 0.00)
            GameTooltip:AddLine(("%d location%s"):format(button.count or 0,
                (button.count or 0) == 1 and "" or "s"), 0.85, 0.85, 0.85)
            GameTooltip:Show()
        end
    end)
    button:SetScript("OnLeave", function()
        button:Restyle()
        if GameTooltip then GameTooltip:Hide() end
    end)
    button:SetScript("OnClick", function()
        ns.db.browserGroup = owner:GetGroup() == key and "all" or key
        -- A category only belongs to the group it was picked from.
        ns.db.browserCategory = nil
        owner.panel.scroll:SetVerticalScroll(0)
        owner:StyleGroups()
        owner:StyleFacets()
        owner:ScheduleRefresh(0)
    end)
    button:Restyle()
    return button
end

function Browser:StyleGroups()
    local buttons = self.groupButtons
    if not buttons then return end
    for _, button in pairs(buttons) do
        button.countText:SetText(ShortCount(button.count))
        button:Restyle()
    end
end

-- All groups share the same grid so results stay close to the filters.
function Browser:LayoutGroupChips(quickBar)
    local order = ns.groupOrder or { "all" }
    local chipWidth = (CONTENT_WIDTH - CHIP_GAP * (GROUP_COLUMNS - 1)) / GROUP_COLUMNS
    local buttons = {}

    for index, key in ipairs(order) do
        local info = ns.groupInfo[key] or {}
        local label = (info.chip or key):lower():gsub("^%l", string.upper)
        local button = self:CreateGroupChip(quickBar, key, label)
        local column = (index - 1) % GROUP_COLUMNS
        local row = math.floor((index - 1) / GROUP_COLUMNS)
        button:SetSize(chipWidth, CHIP_HEIGHT)
        button:SetPoint("TOPLEFT", column * (chipWidth + CHIP_GAP), -row * (CHIP_HEIGHT + CHIP_GAP))
        Journal.FitText(button.titleText, button.title, chipWidth - 34)
        buttons[key] = button
    end

    self.groupButtons = buttons
    local rows = math.ceil(#order / GROUP_COLUMNS)
    local height = rows * CHIP_HEIGHT + math.max(rows - 1, 0) * CHIP_GAP
    quickBar:SetSize(CONTENT_WIDTH, height)
end

-- Category chip: the second filter tier under the group chips. Only the
-- categories of the selected group are shown, so the tier never grows with the
-- size of the category list.
function Browser:CreateFacetChip(parent, category)
    local owner = self
    local key = category.key
    local short = ns.categoryShort and ns.categoryShort[key] or category.name
    local button = FilterChoice(parent, key, short, function() return key == owner:GetCategory() end)

    button:SetScript("OnEnter", function()
        if owner:GetCategory() == key then return end
        button.titleText:SetTextColor(ns.Colors.gold[1], ns.Colors.gold[2], ns.Colors.gold[3])
        if GameTooltip then
            GameTooltip:SetOwner(button, "ANCHOR_LEFT")
            GameTooltip:AddLine(category.name, 1.00, 0.82, 0.00)
            GameTooltip:AddLine(("%d location%s"):format(button.count or 0,
                (button.count or 0) == 1 and "" or "s"), 0.85, 0.85, 0.85)
            GameTooltip:AddLine("Show only these", 0.85, 0.85, 0.85)
            GameTooltip:Show()
        end
    end)
    button:SetScript("OnLeave", function()
        button:Restyle()
        if GameTooltip then GameTooltip:Hide() end
    end)
    button:SetScript("OnClick", function()
        -- A category the user switched off contributes nothing to the list,
        -- so the filter must not be written for it either.
        if ns.db and ns.db.categories and ns.db.categories[key] == false then return end
        local current = owner:GetCategory()
        -- "(cond and nil or key)" never yields nil, so the toggle is written
        -- out: a second click on the active chip clears the filter.
        if current == key then
            ns.db.browserCategory = nil
        else
            ns.db.browserCategory = key
        end
        owner.panel.scroll:SetVerticalScroll(0)
        owner:StyleFacets()
        owner:ScheduleRefresh(0)
    end)
    button:Restyle()
    button:Hide()
    return button
end

function Browser:StyleFacets()
    local buttons = self.facetButtons
    if not buttons then return end
    for _, button in pairs(buttons) do button:Restyle() end
end

-- Lay the category chips of the selected group out in a grid and move the
-- list below them. The tier is empty while the ALL group is selected, so the
-- list keeps its full height in the default view.
function Browser:UpdateFacets(sections, updateCounts)
    local buttons = self.facetButtons
    if not buttons then return end

    local group = self:GetGroup()
    -- A category the user switched off is not in the index, so it gets no
    -- chip either: the grid stays free of rows that cannot be selected.
    local categories = ns.db and ns.db.categories
    local visible, visibleSet = {}, {}
    for _, key in ipairs(ns.GetGroupKeys(group)) do
        if not (categories and categories[key] == false) then
            visible[#visible + 1] = key
            visibleSet[key] = true
        end
    end

    local counts = {}
    if updateCounts and type(sections) == "table" then
        for index = 1, #sections do
            local section = sections[index]
            counts[section.key] = section.total
        end
    end

    local chipWidth = (CONTENT_WIDTH - CHIP_GAP * (FACET_COLUMNS - 1)) / FACET_COLUMNS
    for index, key in ipairs(visible) do
        local button = buttons[key]
        if button then
            if updateCounts then
                button.count = counts[key] or 0
                button.countText:SetText(ShortCount(button.count))
            end
            local column = (index - 1) % FACET_COLUMNS
            local rowIndex = math.floor((index - 1) / FACET_COLUMNS)
            button:ClearAllPoints()
            button:SetSize(chipWidth, CHIP_HEIGHT)
            button:SetPoint("TOPLEFT", column * (chipWidth + CHIP_GAP),
                -rowIndex * (CHIP_HEIGHT + CHIP_GAP))
            -- The count keeps its room; a long name is trimmed instead of
            -- pushing the count out of the chip.
            Journal.FitText(button.titleText, button.fullLabel or "", chipWidth - 34)
            button:Show()
            button:Restyle()
        end
    end
    for key, button in pairs(buttons) do
        if not visibleSet[key] then button:Hide() end
    end

    local rows = math.ceil(#visible / FACET_COLUMNS)
    local height = rows > 0 and (rows * CHIP_HEIGHT + (rows - 1) * CHIP_GAP) or 0
    local panel = self.panel
    panel.facetBar:SetHeight(math.max(1, height))
    panel.facetBar:SetShown(height > 0)
    -- The category frame is hidden for All. Keep the list attached to the
    -- permanent group row and reserve only the space the categories occupy.
    local offset = SPACE_SM + (height > 0 and height + SPACE_SM or 0)
    panel.page:SetPoint("TOPLEFT", panel.quickBar, "BOTTOMLEFT", 0, -offset)
end

function Browser:UpdateGroups(sections, meta)
    local buttons = self.groupButtons
    if not buttons then return end
    -- The browse pass counts locations per group, so a place that sits in two
    -- categories of the same group is counted once.
    local counts = meta and meta.groupCounts or {}
    for key, button in pairs(buttons) do
        button.count = counts[key] or 0
    end
    self:StyleGroups()
    self:StyleNearButton()
end

local function BuildBrowserUI(self)
    if self.browser and self.browser.panel then return self.browser end
    if not WorldMapFrame or ns.MapCompatibility:InCombat() then return nil end

    local browser = Browser
    self.browser = browser
    browser.collapsed = browser.collapsed or {}

    -- The column is a map-frame child, like the quest log: it is part of the
    -- frame rather than a window floating over the screen.
    local panel = CreateFrame("Frame", "ForeverWayfinderBrowserFrame", WorldMapFrame,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    browser.panel = panel
    panel:SetSize(PANEL_WIDTH, DesiredHeight())
    panel:SetPoint("TOPRIGHT", WorldMapFrame, "TOPRIGHT", -DOCK_RIGHT, -MAP_TOP_INSET)
    RaiseTo(panel, WorldMapFrame, 10)
    panel:EnableMouse(true)
    local backing = panel:CreateTexture(nil, "BACKGROUND")
    backing:SetTexture([[Interface\FrameGeneral\UI-Background-Marble]], "REPEAT", "REPEAT")
    backing:SetHorizTile(true)
    backing:SetVertTile(true)
    backing:SetAllPoints()
    AddPanelRail(panel, "LEFT", HEADER_HEIGHT)
    panel.rightRail = AddPanelRail(panel, "RIGHT", 0)

    -- Vertical rhythm: every block below is placed from the one above it, so
    -- the column keeps its spacing when a block changes height.
    local filterY = -(HEADER_HEIGHT + STRIP_HEIGHT + SPACE_SM)
    local scopeY = filterY - FILTER_HEIGHT - SPACE_SM

    -- Header: the browsed scope on the left, the column controls on the right.
    local header = CreateFrame("Frame", nil, panel)
    header:SetPoint("TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", -3, 0)
    header:SetHeight(HEADER_HEIGHT)
    MapToolbarArt(header)
    local headerRule = Journal.Solid(header, { 0.65, 0.50, 0.25, 0.65 }, "OVERLAY")
    headerRule:SetPoint("BOTTOMLEFT", 0, 0)
    headerRule:SetPoint("BOTTOMRIGHT", 0, 0)
    headerRule:SetHeight(1)
    panel.header = header

    panel.scopeTitle = Journal.Body(header, 15, "", ns.Colors.brightGold, "LEFT")
    panel.scopeTitle:SetFontObject(GameFontNormal)
    panel.scopeTitle:SetTextColor(1.00, 0.82, 0.00)
    panel.scopeTitle:SetPoint("LEFT", GUTTER, 0)
    panel.scopeTitle:SetPoint("RIGHT", -88, 0)
    if panel.scopeTitle.SetWordWrap then panel.scopeTitle:SetWordWrap(false) end

    local close = CreateFrame("Button", nil, header, "UIPanelCloseButton")
    close:SetSize(28, 28)
    close:SetScript("OnClick", function() browser:Hide() end)
    browser.closeButton = close
    close:SetPoint("RIGHT", -2, 0)

    -- Use the same map toolbar control as the scope and sort buttons.
    local settings = MapButton(header, 52, "Settings")
    settings:SetHeight(22)
    settings:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine("Wayfinder settings", 1.00, 0.82, 0.00)
            GameTooltip:Show()
        end
    end)
    settings:SetScript("OnLeave", function(self)
        if GameTooltip then GameTooltip:Hide() end
    end)
    settings:SetScript("OnClick", function()
        if ns.OpenSettings then ns:OpenSettings() end
    end)
    settings:SetPoint("RIGHT", close, "LEFT", -2, 0)
    panel.settingsButton = settings

    -- Location strip: the player on the left, the cursor over the map art on
    -- the right.
    local strip = CreateFrame("Frame", nil, panel)
    strip:SetPoint("TOPLEFT", header, "BOTTOMLEFT")
    strip:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT")
    strip:SetHeight(STRIP_HEIGHT)
    local stripBg = Journal.Solid(strip, { 0.04, 0.03, 0.02, 0.40 }, "BACKGROUND")
    stripBg:SetAllPoints()
    local stripRule = Journal.Solid(strip, { 0.60, 0.46, 0.24, 0.35 }, "OVERLAY")
    stripRule:SetPoint("BOTTOMLEFT", 0, 0)
    stripRule:SetPoint("BOTTOMRIGHT", 0, 0)
    stripRule:SetHeight(1)
    panel.strip = strip

    local youTag = Journal.Body(strip, 10, "You", { 1.00, 0.82, 0.00 }, "LEFT")
    youTag:SetPoint("LEFT", GUTTER, 0)
    youTag:SetWidth(26)

    local locationLabel = Journal.Body(strip, 11, "", { 0.86, 0.81, 0.70 }, "LEFT")
    locationLabel:SetPoint("LEFT", GUTTER + 30, 0)
    locationLabel:SetPoint("RIGHT", -68, 0)
    locationLabel:SetHeight(12)
    if locationLabel.SetWordWrap then locationLabel:SetWordWrap(false) end
    panel.locationLabel = locationLabel

    -- Cursor position over the map art, right-aligned in the strip. It shares
    -- the "Panel coordinates" opt-out with the player coordinates.
    local cursorLabel = Journal.Body(strip, 10, "", ns.Colors.goldLine, "RIGHT")
    cursorLabel:SetPoint("RIGHT", -GUTTER, 0)
    if cursorLabel.SetWordWrap then cursorLabel:SetWordWrap(false) end
    cursorLabel:Hide()
    panel.cursorLabel = cursorLabel
    panel.cursorText = ""

    local filter = CreateFrame("EditBox", "ForeverWayfinderBrowserFilter", panel, "SearchBoxTemplate")
    filter:SetSize(CONTENT_WIDTH - 10, FILTER_HEIGHT)
    filter:SetPoint("TOPLEFT", CONTENT_LEFT + 5, filterY)
    filter:SetMaxLetters(80)
    if filter.Instructions then filter.Instructions:SetText("Find a location") end
    filter:HookScript("OnTextChanged", function()
        browser:SetSelection(nil)
        if panel.scroll then panel.scroll:SetVerticalScroll(0) end
        browser:ScheduleRefresh(0.15)
    end)
    filter:SetScript("OnEnterPressed", function(self)
        local line = browser.selectedLine
        if ns.ready and line and line.row and ns:GetNode(line.row.mapID, line.row.coord) == line.row.node then
            local ok, reason = ns.Waypoints:Set(line.row.mapID, line.row.node.x, line.row.node.y,
                line.row.title)
            if not ok then ns:Print(reason) end
        end
        self:ClearFocus()
    end)
    filter:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    -- The filter box is the only keyboard surface in the panel; it receives
    -- keys only while focused, so bindings such as M keep working.
    filter:SetScript("OnKeyDown", function(_, key)
        if key == "UP" then
            browser:MoveSelection(-1)
        elseif key == "DOWN" then
            browser:MoveSelection(1)
        end
    end)
    panel.filter = filter

    -- The scope switch applies to both search and filters.
    local scopeBar = CreateFrame("Frame", nil, panel)
    scopeBar:SetSize(CONTENT_WIDTH, SCOPE_HEIGHT)
    browser.scopeBar = scopeBar
    scopeBar:SetPoint("TOPLEFT", CONTENT_LEFT, scopeY)
    panel.scopeBar = scopeBar
    local segmentWidth = (CONTENT_WIDTH - CHIP_GAP) / 2
    local scopeMap = browser:CreateScopeButton("This map", "map", segmentWidth)
    scopeMap:SetPoint("TOPLEFT")
    local scopeAll = browser:CreateScopeButton("All zones", "all", segmentWidth)
    scopeAll:SetPoint("LEFT", scopeMap, "RIGHT", CHIP_GAP, 0)
    browser:UpdateScope()

    local quickBar = CreateFrame("Frame", nil, panel)
    quickBar:SetPoint("TOPLEFT", scopeBar, "BOTTOMLEFT", 0, -SPACE_SM)
    panel.quickBar = quickBar
    browser:LayoutGroupChips(quickBar)
    browser:StyleGroups()

    local facetBar = CreateFrame("Frame", nil, panel)
    facetBar:SetPoint("TOPLEFT", quickBar, "BOTTOMLEFT", 0, -SPACE_SM)
    facetBar:SetSize(CONTENT_WIDTH, 1)
    facetBar:Hide()
    panel.facetBar = facetBar
    browser.facetButtons = {}
    for _, category in ipairs(ns.categoryList or {}) do
        browser.facetButtons[category.key] = browser:CreateFacetChip(facetBar, category)
    end

    local page = CreateFrame("Frame", nil, panel)
    page:SetPoint("TOPLEFT", quickBar, "BOTTOMLEFT", 0, -SPACE_SM)
    page:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -GUTTER, FOOTER_HEIGHT)

    local inset = CreateFrame("Frame", nil, page, "InsetFrameTemplate")
    inset:SetPoint("TOPLEFT", 0, -RESULTS_HEADER_HEIGHT + 3)
    inset:SetPoint("BOTTOMRIGHT")

    local resultsLabel = Journal.Body(page, 12, "Locations", ns.Colors.gold, "LEFT")
    resultsLabel:SetFontObject(GameFontNormal)
    resultsLabel:SetPoint("TOPLEFT", 5, -7)

    local nearButton = MapButton(page, SORT_WIDTH, "")
    nearButton:SetPoint("TOPRIGHT", -6, 0)
    nearButton:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine("Sort by distance from you", 1.00, 0.82, 0.00)
            GameTooltip:AddLine("Rows are re-sorted inside each category. Distances cover your current continent.",
                0.85, 0.85, 0.85)
            GameTooltip:Show()
        end
    end)
    nearButton:SetScript("OnLeave", function(self)
        if GameTooltip then GameTooltip:Hide() end
    end)
    nearButton:SetScript("OnClick", function()
        ns.db.browserNearMe = not ns.db.browserNearMe
        panel.scroll:SetVerticalScroll(0)
        browser:StyleNearButton()
        browser:ScheduleRefresh(0)
    end)
    panel.nearButton = nearButton
    browser:StyleNearButton()

    local scroll = CreateFrame("ScrollFrame", "ForeverWayfinderBrowserScroll", page,
        "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", inset, "TOPLEFT", 5, -6)
    scroll:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -22, 6)
    if scroll.ScrollBar then
        scroll.ScrollBar:SetHideIfUnscrollable(true)
        local thumb = scroll.ScrollBar.ThumbTexture
        if thumb and thumb.SetVertexColor then
            thumb:SetVertexColor(0.86, 0.72, 0.42, 0.85)
        end
    end
    panel.content = CreateFrame("Frame", nil, scroll)
    panel.content:SetSize(LIST_WIDTH, 1)
    scroll:SetScrollChild(panel.content)
    panel.lines = {}
    panel.scroll = scroll
    panel.page = page

    local message = Journal.Body(page, 13, "", ns.Colors.parchment, "CENTER")
    message:SetPoint("TOPLEFT", inset, "TOPLEFT", 24, -25)
    message:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -24, -25)
    message:SetWordWrap(true)
    panel.message = message

    local footerBg = Journal.Solid(panel, { 0.04, 0.03, 0.02, 0.50 }, "BACKGROUND")
    footerBg:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 0, FOOTER_HEIGHT)
    footerBg:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -3, 0)
    local footerRule = Journal.Solid(panel, { 0.65, 0.50, 0.25, 0.65 })
    footerRule:SetPoint("BOTTOMLEFT", 0, FOOTER_HEIGHT)
    footerRule:SetPoint("BOTTOMRIGHT", -3, FOOTER_HEIGHT)
    footerRule:SetHeight(1)
    panel.footerRule = footerRule

    panel.status = Journal.Body(panel, 10, "", ns.Colors.goldLine, "LEFT")
    panel.status:SetPoint("BOTTOMLEFT", CONTENT_LEFT, 26)
    panel.status:SetWidth(CONTENT_WIDTH - 30)
    if panel.status.SetWordWrap then panel.status:SetWordWrap(false) end
    panel.status:SetHeight(12)

    -- Clears the category filter. It only exists while a filter is active, so
    -- the footer never carries a control that does nothing.
    local filterClear = CreateFrame("Button", nil, panel)
    filterClear:SetSize(18, 18)
    filterClear:SetPoint("BOTTOMRIGHT", -GUTTER, 23)
    filterClear.mark = Journal.Body(filterClear, 12, "×", ns.Colors.gold, "CENTER")
    filterClear.mark:SetPoint("CENTER", 0, 1)
    filterClear:SetScript("OnEnter", function(self)
        self.mark:SetTextColor(ns.Colors.brightGold[1], ns.Colors.brightGold[2], ns.Colors.brightGold[3])
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Clear the category filter", 1.00, 0.82, 0.00)
            GameTooltip:Show()
        end
    end)
    filterClear:SetScript("OnLeave", function(self)
        self.mark:SetTextColor(ns.Colors.gold[1], ns.Colors.gold[2], ns.Colors.gold[3])
        if GameTooltip then GameTooltip:Hide() end
    end)
    filterClear:SetScript("OnClick", function()
        ns.db.browserCategory = nil
        browser:StyleFacets()
        browser:ScheduleRefresh(0)
    end)
    filterClear:Hide()
    panel.filterClearButton = filterClear

    local navigation = Journal.Body(panel, 11, "", ns.Colors.muted, "LEFT")
    navigation:SetPoint("BOTTOMLEFT", CONTENT_LEFT, 9)
    navigation:SetWidth(CONTENT_WIDTH - 126)
    navigation:SetWordWrap(false)
    panel.navigation = navigation

    local clear = CreateFrame("Button", nil, panel)
    clear:SetSize(98, 18)
    clear:SetPoint("BOTTOMRIGHT", -GUTTER, 8)
    clear.label = Journal.Body(clear, 12, "Clear route", ns.Colors.gold, "RIGHT")
    clear.label:SetPoint("RIGHT", 0, 0)
    clear:SetScript("OnEnter", function(self)
        self.label:SetTextColor(ns.Colors.brightGold[1], ns.Colors.brightGold[2], ns.Colors.brightGold[3])
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Clear Wayfinder navigation", 1.00, 0.82, 0.00)
            GameTooltip:Show()
        end
    end)
    clear:SetScript("OnLeave", function(self)
        self.label:SetTextColor(ns.Colors.gold[1], ns.Colors.gold[2], ns.Colors.gold[3])
        if GameTooltip then GameTooltip:Hide() end
    end)
    clear:SetScript("OnClick", function()
        local ok, reason = ns.Waypoints:ClearLast()
        ns:Print(ok and "Navigation cleared." or reason)
    end)
    panel.clearButton = clear

    -- The panel must never enable keyboard input: a visible keyboard-enabled
    -- frame consumes every key, which leaves M and ESC unable to reach the
    -- world map's bindings. Arrow and Enter navigation live on the filter box.
    --
    -- Map changes do not consistently fire a hook on this client family; the 0.25 s
    -- poll only runs while the panel is visible and catches the gaps.
    local elapsed, locationElapsed = 0, 0
    panel:SetScript("OnUpdate", function(self, delta)
        if ns.MapCompatibility:InCombat() then return end
        locationElapsed = locationElapsed + delta
        if locationElapsed >= 1 then
            locationElapsed = 0
            browser:UpdateLocation()
            browser:UpdateNavigation()
        end
        elapsed = elapsed + delta
        if elapsed < 0.25 then return end
        elapsed = 0
        browser:UpdateCursor()
        if not self:IsShown() or ns.blocked or not ns.ready then return end
        if browser:GetMode() == "map" and GetWorldMapID() ~= self.mapID then
            browser:ScheduleRefresh(0)
        end
    end)

    panel:RegisterEvent("ZONE_CHANGED")
    panel:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    panel:RegisterEvent("PLAYER_ENTERING_WORLD")
    panel:SetScript("OnEvent", function()
        if not ns.MapCompatibility:InCombat() then browser:UpdateLocation() end
    end)

    if WorldMapFrame.HookScript then
        WorldMapFrame:HookScript("OnShow", function()
            if ns.browser == browser then browser:OnMapShown() end
        end)
        WorldMapFrame:HookScript("OnHide", function()
            if ns.browser == browser then browser:OnMapHidden() end
        end)
    end
    if type(hooksecurefunc) == "function" and type(WorldMapFrame.SetMapID) == "function" then
        pcall(hooksecurefunc, WorldMapFrame, "SetMapID", function()
            if ns.browser == browser then
                browser:PlaceIcon()
                browser:ScheduleRefresh(0)
            end
        end)
    end

    -- Self-anchored icons need to follow a stack that other addons extend after
    -- login; Krowi-managed icons are reflowed by the library itself.
    local krowi = GetKrowiLib()
    if krowi and type(krowi.SetPoints) == "function" and type(hooksecurefunc) == "function" then
        pcall(hooksecurefunc, krowi, "SetPoints", function()
            if ns.browser == browser then browser:PlaceIcon() end
        end)
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(1, function()
            if ns.browser == browser then browser:PlaceIcon() end
        end)
    end

    if type(hooksecurefunc) == "function" then
        -- Every Blizzard layout change runs through SetDisplayState; reapply
        -- the reserved strip afterwards so a quest-log toggle or a
        -- maximize/minimize cannot leave the map underneath the column.
        if type(WorldMapFrame.SetDisplayState) == "function" then
            pcall(hooksecurefunc, WorldMapFrame, "SetDisplayState", function()
                if ns.browser == browser then browser:ReapplyDock() end
            end)
        end
        if type(WorldMapFrame.UpdateSpacerFrameAnchoring) == "function" then
            pcall(hooksecurefunc, WorldMapFrame, "UpdateSpacerFrameAnchoring", function()
                if ns.browser == browser and not browser.applyingReservation then browser:ReapplyDock() end
            end)
        end
        if type(WorldMapFrame.UpdateMaximizedSize) == "function" then
            pcall(hooksecurefunc, WorldMapFrame, "UpdateMaximizedSize", function()
                if ns.browser == browser then
                    browser:ReapplyDock()
                    browser:ScheduleStitchRefresh()
                end
            end)
        end
    end
    if not browser.regenFrame then
        local regen = CreateFrame("Frame")
        regen:RegisterEvent("PLAYER_REGEN_ENABLED")
        regen:SetScript("OnEvent", function()
            if ns.browser == browser and browser.dockPending then
                if WorldMapFrame and WorldMapFrame:IsShown() then browser:OnMapShown()
                else browser:AutoShow() end
            end
        end)
        browser.regenFrame = regen
    end

    panel:Hide()
    if WorldMapFrame:IsShown() then
        browser:OnMapShown()
    elseif GetKrowiLib() and type(WorldMapFrame.overlayFrames) == "table" and not browser.icon then
        -- The map frame exists even while closed. Register now so Krowi assigns
        -- our slot after Blizzard's pin and reflows it on the first map change.
        browser:CreateIcon()
        browser.icon:Hide()
    end
    return browser
end

function ns:CreateBrowserUI()
    if self.browserConstructionError then return nil end
    local ok, browser = pcall(BuildBrowserUI, self)
    if ok then return browser end
    self.browserConstructionError = tostring(browser)
    -- A named frame or secure hook may already exist. Do not create duplicates.
    local partial = self.browser
    self.browser = nil
    if partial and partial.panel and not ns.MapCompatibility:InCombat() then
        pcall(partial.panel.Hide, partial.panel)
        if type(partial.panel.UnregisterAllEvents) == "function" then pcall(partial.panel.UnregisterAllEvents, partial.panel) end
        if type(partial.panel.SetScript) == "function" then
            pcall(partial.panel.SetScript, partial.panel, "OnUpdate", nil)
            pcall(partial.panel.SetScript, partial.panel, "OnEvent", nil)
        end
        if partial.icon and type(partial.icon.Hide) == "function" then pcall(partial.icon.Hide, partial.icon) end
    end
    if self.Print then self:Print("Location panel unavailable until reload: " .. self.browserConstructionError) end
    return nil
end

function ns:SetupBrowser()
    if self.browserConstructionError then return nil end
    if self.browser and self.browser.panel then return self.browser end
    if WorldMapFrame and not ns.MapCompatibility:InCombat() then
        local browser = self:CreateBrowserUI()
        if (browser or self.browserConstructionError) and self.browserWaiter then
            self.browserWaiter:UnregisterAllEvents()
            self.browserWaiter = nil
        end
        return browser
    end
    if not self.browserWaiter then
        local waiter = CreateFrame("Frame")
        waiter:RegisterEvent("ADDON_LOADED")
        waiter:RegisterEvent("PLAYER_LOGIN")
        waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
        waiter:SetScript("OnEvent", function(frame)
            if not WorldMapFrame or ns.MapCompatibility:InCombat() then return end
            if ns:CreateBrowserUI() or ns.browserConstructionError then
                frame:UnregisterAllEvents()
                ns.browserWaiter = nil
            end
        end)
        self.browserWaiter = waiter
    end
    return nil
end

--------------------------------------------------------------------------------------------
-- Visibility
--------------------------------------------------------------------------------------------

function Browser:UpdateIcon()
    if self:DeferDock() then return end
    -- The icon lives on the map frame. Create it lazily: WorldMapFrame's overlay
    -- frames and Questie's button library may not exist until the map is built.
    -- The icon exists only while the map is open, like the column.
    if not WorldMapFrame or not WorldMapFrame:IsShown() then return end
    local icon = self.icon or self:CreateIcon()
    icon:SetShown(true)
    if icon.glyph then
        local open = ns.db and ns.db.browserEnabled ~= false
        icon.glyph:SetVertexColor(open and 1 or 0.72, open and 1 or 0.72, open and 1 or 0.72)
    end
    if icon.managed then
        -- Showing or hiding a managed button collapses or frees its slot; let
        -- Krowi reflow the stack now that visibility is final.
        local lib = GetKrowiLib()
        if lib and type(lib.SetPoints) == "function" then pcall(lib.SetPoints) end
    end
    self:PlaceIcon()
end

-- The map's own OnHide takes the column with it. This does not touch the saved
-- position or the auto-show setting.
function Browser:OnMapHidden()
    if self:DeferDock() then return end
    if not self.panel then return end
    return self:RunLayout("mapHiding", "map hide", function()
        self:HideRowTooltip()
        self.panel.filter:ClearFocus()
        self.panel:Hide()
        return self:ApplyReservation()
    end)
end

function Browser:OnMapShown()
    if self:DeferDock() then return end
    if not self.panel then return end
    -- The column sits above the map but below tooltips; the map's level can be
    -- changed by other addons, so raise it again on every open.
    if not self:RunLayout("mapShowing", "map show", function()
        RaiseTo(self.panel, WorldMapFrame, 10)
        return self:AutoShow()
    end) then return false end
    -- The frame can still be settling into its maximized size on the frame
    -- after OnShow; take the final height once the layout pass is done.
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function()
            if ns.browser == self and self.panel and self.panel:IsShown() then
                self:ReapplyDock()
            end
        end)
    end
end

function Browser:UpdateLocation()
    local panel = self.panel
    if not panel or not panel.locationLabel or not panel:IsShown() then return end

    local info = ns.Location:Read()
    local showCoords = not (ns.db and ns.db.browserCoords == false)
    -- The strip carries its own "YOU" tag, so the location line is always the
    -- compact form.
    local text = ns.Location:Format(info, true, showCoords)
    if text ~= panel.locationText then
        panel.locationText = text
        panel.locationLabel:SetText(text)
    end

    -- Gold when the player stands on the map being browsed, muted otherwise.
    local sameMap = info.mapID and self:GetMode() == "map" and info.mapID == GetWorldMapID()
    local colorKey = sameMap and "gold" or "muted"
    if colorKey ~= panel.locationColor then
        panel.locationColor = colorKey
        local color = sameMap and ns.Colors.goldLine or ns.Colors.muted
        panel.locationLabel:SetTextColor(color[1], color[2], color[3])
    end
end

-- Cursor coordinates over the map canvas, Questie-style: the canvas rect is
-- the map art in UI units, so the cursor fraction is the map percentage.
function Browser:UpdateCursor()
    local panel = self.panel
    local label = panel and panel.cursorLabel
    if not label then return end

    local function clear()
        if panel.cursorText ~= "" then
            panel.cursorText = ""
            label:SetText("")
            label:Hide()
        end
    end

    local showCoords = not (ns.db and ns.db.browserCoords == false)
    if not showCoords or self:GetMode() ~= "map"
        or not WorldMapFrame or not WorldMapFrame:IsShown()
        or type(WorldMapFrame.GetCanvas) ~= "function" then
        return clear()
    end
    if type(panel.IsMouseOver) == "function" and panel:IsMouseOver() then return clear() end

    local ok, canvas = pcall(WorldMapFrame.GetCanvas, WorldMapFrame)
    if not ok or not canvas then return clear() end
    local rectOk, left, right, top, bottom = pcall(function()
        return canvas:GetLeft(), canvas:GetRight(), canvas:GetTop(), canvas:GetBottom()
    end)
    if not rectOk or not ns.ClassificationIsFiniteNumber(left)
        or not ns.ClassificationIsFiniteNumber(right)
        or not ns.ClassificationIsFiniteNumber(top)
        or not ns.ClassificationIsFiniteNumber(bottom) then
        return clear()
    end

    local scale
    if type(canvas.GetEffectiveScale) == "function" then
        local scaleOk, value = pcall(canvas.GetEffectiveScale, canvas)
        if scaleOk and ns.ClassificationIsFiniteNumber(value) and value > 0 then scale = value end
    end
    local cursorX, cursorY = GetCursorPosition()
    if not ns.ClassificationIsFiniteNumber(cursorX) or not ns.ClassificationIsFiniteNumber(cursorY) then return clear() end
    scale = scale or 1
    local x, y = ns.Location:MapCursorPosition(cursorX / scale, cursorY / scale,
        left, top, right - left, top - bottom)
    if not x then return clear() end

    local text = ("%.1f, %.1f"):format(x, y)
    if text ~= panel.cursorText then
        panel.cursorText = text
        label:SetText(text)
        label:Show()
    end
end

function Browser:ApplyLayout()
    if self:DeferDock() then return end
    local panel = self.panel
    if not panel then return end
    local height = self:GetDockHeight()
    panel:SetWidth(PANEL_WIDTH)
    panel:SetHeight(height)

end

-- The preference is the requested state, distinct from temporary map/layout visibility.
function Browser:Show()
    if ns.db then ns.db.browserEnabled = true end
    if self:IsLayoutBlocked() then
        ns:Print("Locations will open when you maximize the map or close the quest log.")
    end
    self:AutoShow()
    if ns.UpdateUI then ns:UpdateUI() end
end

function Browser:Hide()
    if ns.db then ns.db.browserEnabled = false end
    self:AutoShow()
    if ns.UpdateUI then ns:UpdateUI() end
end

function Browser:AutoShow()
    if self:DeferDock() then return end
    return self:RunLayout("autoShowing", "visibility", function()
        local wanted = ns.db and ns.db.browserEnabled ~= false
        local blocked = wanted and self:IsLayoutBlocked()
        self.blockedHidden = blocked and true or false
        if not wanted or blocked or not WorldMapFrame:IsShown() then
            self:HideRowTooltip()
            self.panel.filter:ClearFocus()
            self.panel:Hide()
        else
            self:UpdateScope()
            self:ApplyLayout()
            self.panel:Show()
            self:UpdateNavigation()
            self:ScheduleRefresh(0)
        end
        if self:ApplyReservation() == false then return false end
        self:UpdateIcon()
    end)
end

function Browser:UpdateNavigation()
    local panel = self.panel
    if not panel or not panel.navigation then return end
    local label = ns.Waypoints:GetStatus()
    if panel.navText ~= label then
        panel.navText = label
        Journal.FitText(panel.navigation, label, CONTENT_WIDTH - 126)
    end
    panel.clearButton:SetShown(ns.Waypoints:HasWaypoint())
end

function ns:ToggleBrowser()
    -- Existing preference may be changed in combat; the layout applies later.
    if self.browser and self.browser.panel and self.MapCompatibility:IsDisplayed()
        and self.db.browserEnabled ~= false then
        self.browser:Hide()
        return true
    end
    if self.MapCompatibility:InCombat() then
        self:Print("Cannot open the map during combat.")
        return false
    end
    local opened, reason = self.MapCompatibility:Open()
    if not opened then self:Print(reason); return false end
    local browser = self:SetupBrowser()
    if not browser or not browser.panel then
        self:Print(self.browserConstructionError and "The location panel failed to initialize; reload required." or "The location panel is not available yet; try again after the world map loads.")
        return false
    end
    browser:Show()
    return browser.panel:IsShown() == true
end

--------------------------------------------------------------------------------------------
-- Filter palette
--------------------------------------------------------------------------------------------

-- Focus the panel's filter box from /fw find. It should work from anywhere:
-- open the map when it is closed, then focus once the map frame has finished
-- showing.
function ns:FocusBrowserFilter(text)
    if self.MapCompatibility:InCombat() then
        self:Print("Cannot focus the location panel during combat.")
        return false
    end
    local opened, reason = self.MapCompatibility:Open()
    if not opened then self:Print(reason); return false end
    local browser = self:SetupBrowser()
    if not browser or not browser.panel then
        self:Print(self.browserConstructionError and "The location panel failed to initialize; reload required." or "The location panel is not available yet; try again after the world map loads.")
        return false
    end
    if not browser.panel:IsShown() then browser:Show() end
    if not browser.panel:IsShown() then return false end
    local filter = browser.panel.filter
    if not filter then return false end
    if self.MapCompatibility:IsGamepadUI() then
        self:Print("Select the location filter manually in gamepad mode.")
        return false
    end
    filter:SetText(ns.ReadableType(text, "string") and text or "")
    filter:SetFocus()
    if type(filter.HasFocus) == "function" and filter:HasFocus() ~= true then
        self:Print("Click the location filter to begin searching.")
        return false
    end
    if type(filter.HighlightText) == "function" then filter:HighlightText() end
    return true
end

--------------------------------------------------------------------------------------------
-- Rendering
--------------------------------------------------------------------------------------------

function Browser:ScheduleRefresh(delay)
    self.generation = (self.generation or 0) + 1
    local generation = self.generation
    local function run()
        if generation ~= self.generation then return end
        self:Render()
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(delay or 0, run)
    else
        run()
    end
end

function Browser:HideLines()
    for index = 1, #self.panel.lines do self.panel.lines[index]:Hide() end
end

--------------------------------------------------------------------------------------------
-- Keyboard navigation
--------------------------------------------------------------------------------------------

-- The list can be walked without the mouse: up and down move the selection,
-- Enter sets a waypoint on it and Escape closes the column.
function Browser:GetRowLines()
    local rows = {}
    local lines = self.panel and self.panel.lines or {}
    for index = 1, #lines do
        local line = lines[index]
        if line and line.kind == "row" and line:IsShown() then rows[#rows + 1] = line end
    end
    return rows
end

function Browser:SetSelection(line)
    local lines = self.panel and self.panel.lines or {}
    for index = 1, #lines do
        local other = lines[index]
        if other and other.selected then
            other.selected = false
            if other.kind == "row" then
                other.background:SetAlpha(0)
            end
        end
    end
    self.selectedLine = line
    if not line then return end
    line.selected = true
    if line.kind == "row" then
        line.background:SetAlpha(0.47)
    end
    self:ScrollLineIntoView(line)
end

function Browser:MoveSelection(direction)
    local rows = self:GetRowLines()
    if #rows == 0 then return end
    local current = 0
    for index, line in ipairs(rows) do
        if line.selected then current = index break end
    end
    local target
    if current == 0 then
        target = direction > 0 and rows[1] or rows[#rows]
    else
        target = rows[current + direction]
    end
    if not target then target = rows[current > 0 and current or 1] end
    self:SetSelection(target)
end

function Browser:ScrollLineIntoView(line)
    local scroll = self.panel and self.panel.scroll
    if not scroll or not line then return end
    local ok, top, bottom = pcall(function()
        return line:GetTop(), line:GetBottom()
    end)
    if not ok or not top or not bottom then return end
    local viewOk, viewTop, viewBottom = pcall(function()
        return scroll:GetTop(), scroll:GetBottom()
    end)
    if not viewOk or not viewTop or not viewBottom then return end
    local offset = 0
    if type(scroll.GetVerticalScroll) == "function" then
        offset = scroll:GetVerticalScroll() or 0
    end
    if top > viewTop then
        scroll:SetVerticalScroll(offset + (top - viewTop))
    elseif bottom < viewBottom then
        scroll:SetVerticalScroll(offset - (viewBottom - bottom))
    end
end

function Browser:Render()
    if self:DeferDock() then return end
    local panel = self.panel
    if not panel or not panel:IsShown() then return end

    -- Pooled lines can represent a different location after this render.
    self:SetSelection(nil)
    self:UpdateLocation()

    if ns.blocked then
        panel.message:SetText("Wayfinder is unavailable. " .. ns.blocked)
        panel.status:SetText("")
        panel.scopeTitle:SetText("")
        self:HideLines()
        panel.content:SetHeight(1)
        panel.mapID = nil
        return
    end
    if not ns.ready then
        panel.message:SetText(ns.lastScan and ns.lastScan.state == "failed" and
            "Indexing failed. See /fw status or retry." or "Indexing locations...")
        panel.status:SetText("")
        panel.scopeTitle:SetText("")
        self:HideLines()
        panel.content:SetHeight(1)
        panel.mapID = nil
        return
    end

    local mode = self:GetMode()
    panel.mode = mode

    local mapID
    if mode == "map" then
        mapID = GetWorldMapID()
        panel.mapID = mapID
        panel.scopeTitle:SetText(GetMapLabel(mapID) or "This map")
        if not mapID then
            panel.message:SetText("Choose an area on the world map.")
            panel.status:SetText("")
            self:HideLines()
            panel.content:SetHeight(1)
            return
        end
    else
        panel.mapID = nil
        panel.scopeTitle:SetText("All zones")
    end

    panel.message:SetText("")
    local query = panel.filter:GetText() or ""
    local nearMe = ns.db and ns.db.browserNearMe == true
    local distanceFor
    if nearMe then
        local playerMap, playerX, playerY = GetPlayerZonePosition()
        local distances = {}
        distanceFor = function(row)
            local distance = distances[row.node]
            if distance == nil then
                distance = DistanceTo(playerMap, playerX, playerY, row.mapID, row.node.x, row.node.y) or false
                distances[row.node] = distance
            end
            return distance or nil
        end
    end
    local scopeMaps
    if mode == "map" then
        scopeMaps = ns.GetMapsFor and ns:GetMapsFor(mapID, false) or { mapID }
    end
    local showZones = mode == "all" or (scopeMaps and #scopeMaps > 1)
    local sections, browseMeta = ns:BrowseEntries({
        maps = scopeMaps,
        query = query,
        categories = ns.db and ns.db.categories,
        distanceFor = distanceFor,
    })
    -- Group counts describe the map, not the text query, so they keep the
    -- unfiltered numbers while the user types.
    if query == "" then self:UpdateGroups(sections, browseMeta) end
    self:UpdateFacets(sections, query == "")
    local group = self:GetGroup()
    local category = self:GetCategory()

    -- A section shows when it belongs to the selected group and, when a
    -- category filter is active, when it is that category.
    local function InScope(section)
        if group ~= "all" and section.group ~= group then return false end
        if category and section.key ~= category then return false end
        return true
    end

    local items, truncated = {}, false
    local function Push(item)
        if #items >= MAX_LINES then truncated = true; return false end
        items[#items + 1] = item
        return true
    end
    local full = false
    for sectionIndex = 1, #sections do
        local section = sections[sectionIndex]
        if section.total > 0 and InScope(section) then
            if not Push({ kind = "section", section = section }) then full = true; break end
            if not self.collapsed[section.key] then
                -- Distance ordering can interleave zones, so every near-me
                -- row carries its zone instead of misleading section headings.
                local seenZones = {}
                for rowIndex = 1, #section.rows do
                    local row = section.rows[rowIndex]
                    if showZones and not nearMe and not seenZones[row.zoneName] then
                        seenZones[row.zoneName] = true
                        if not Push({ kind = "zone", section = section, zone = row.zoneName }) then
                            full = true
                            break
                        end
                    end
                    if not Push({ kind = "row", section = section, row = row }) then
                        full = true
                        break
                    end
                end
            end
            if full then break end
        end
    end

    local y = 0
    for index = 1, #items do
        local item = items[index]
        local line = panel.lines[index] or self:CreateLine(index)
        local section = item.section
        line.kind = item.kind
        line.row = item.row
        line.sectionKey = section.key
        line.sectionName = section.name
        line.icon:SetTexture(section.icon)
        line.icon:SetAlpha(1)
        line.background:SetAlpha(0)
        line.badge:Hide()
        line.count:Hide()
        line.detail:Hide()
        line.distance:Hide()
        line.title:Hide()
        line.heading:Hide()
        line.heading:SetAlpha(1)
        line.marker:Hide()
        line.selected = false
        line:SetPoint("TOPLEFT", 0, -y)
        line:SetPoint("TOPRIGHT", 0, -y)

        if item.kind == "section" then
            -- Ledger band: a leather plate with a gold edge, the group name
            -- and the live count. The band filters by its category; the
            -- marker beside it folds the section away.
            line:SetHeight(SECTION_HEIGHT)
            line.background:SetColorTexture(ns.Colors.leather[1], ns.Colors.leather[2],
                ns.Colors.leather[3], 0.65)
            if Journal.AtlasInfo("StoryHeader-BG") then
                line.background:SetAtlas("StoryHeader-BG")
                if line.background.SetVertexColor then
                    line.background:SetVertexColor(0.90, 0.72, 0.40, 0.90)
                end
            end
            line.background:SetAlpha(1)
            line.marker:Show()
            line.marker.mark:SetText(self.collapsed[section.key] and "+" or "-")
            line.heading:SetFontObject(GameFontNormal)
            line.heading:SetPoint("LEFT", 30, 1)
            line.heading:SetText(section.name)
            local active = self:GetCategory() == section.key
            line.heading:SetTextColor(1.00, 0.84, 0.24)
            if line.heading.SetAlpha then line.heading:SetAlpha(active and 1 or 0.90) end
            line.heading:Show()
            line.count:SetFormattedText("%d%s", section.total, section.capped and "+" or "")
            line.count:SetTextColor(0.84, 0.72, 0.46)
            line.count:Show()
            y = y + SECTION_HEIGHT
        elseif item.kind == "zone" then
            line:SetHeight(ZONE_HEIGHT)
            line.heading:SetFont(STANDARD_TEXT_FONT, 10, "")
            line.heading:SetPoint("LEFT", 16, 1)
            line.heading:SetText(item.zone)
            line.heading:SetTextColor(ns.Colors.goldLine[1], ns.Colors.goldLine[2], ns.Colors.goldLine[3])
            line.heading:Show()
            y = y + ZONE_HEIGHT
        else
            local row = item.row
            line:SetHeight(LINE_HEIGHT)
            line.background:SetColorTexture(ns.Colors.pageHover[1], ns.Colors.pageHover[2],
                ns.Colors.pageHover[3], 1)
            if Journal.AtlasInfo("questlog-quest-glow-yellow") then
                line.background:SetAtlas("questlog-quest-glow-yellow")
            end
            line.background:SetAlpha(0)
            line.badge:Show()
            FitText(line.title, row.name or "", ROW_TEXT_WIDTH)
            line.title:SetTextColor(ns.Colors.parchment[1], ns.Colors.parchment[2], ns.Colors.parchment[3])
            line.title:Show()
            local sub = type(row.sub) == "string" and row.sub or ""
            if nearMe and showZones then
                sub = row.zoneName .. (sub ~= "" and (" - " .. sub) or "")
            end
            FitText(line.detail, sub, ROW_DETAIL_WIDTH)
            line.detail:Show()
            local distance = nearMe and ns.Location:FormatDistance(row.distance)
            if distance then
                line.distance:SetText(distance)
                line.distance:Show()
            end
            y = y + LINE_HEIGHT
        end
        line:Show()
    end
    for index = #items + 1, #panel.lines do panel.lines[index]:Hide() end
    panel.content:SetHeight(math.max(y, 1))

    -- The tally counts the places on the map, so a location listed under two
    -- categories is only counted once.
    local total, capped = 0, false
    local counted = {}
    for index = 1, #sections do
        local section = sections[index]
        if section.total > 0 and InScope(section) then
            for node in pairs(section.nodes or {}) do
                if not counted[node] then
                    counted[node] = true
                    total = total + 1
                end
            end
            if section.capped then capped = true end
        end
    end

    if panel.filterClearButton then
        panel.filterClearButton:SetShown(category ~= nil)
    end

    if total == 0 then
        if query ~= "" then
            panel.message:SetText("No matching locations. Try a different search.")
        elseif category or group ~= "all" then
            panel.message:SetText("No locations match this filter.")
        elseif mode == "all" then
            panel.message:SetText("No locations in the enabled categories.")
        else
            panel.message:SetText("No indexed locations on this map.")
        end
        panel.status:SetText("")
        return
    end

    local parts = { ("%d location%s"):format(total, total == 1 and "" or "s") }
    if capped or truncated then parts[#parts + 1] = "Refine the search for more" end
    panel.status:SetText(table.concat(parts, " · "))
end

--------------------------------------------------------------------------------------------
-- Diagnostics
--------------------------------------------------------------------------------------------

local function GetRegionRect(region)
    if not region or type(region.GetLeft) ~= "function" then return nil end
    local ok, left, right, top, bottom = pcall(function()
        return region:GetLeft(), region:GetRight(), region:GetTop(), region:GetBottom()
    end)
    if not ok or not ns.ClassificationIsFiniteNumber(left) or not ns.ClassificationIsFiniteNumber(right)
        or not ns.ClassificationIsFiniteNumber(top) or not ns.ClassificationIsFiniteNumber(bottom) then return nil end
    return left, right, top, bottom
end

local function RegionLabel(region)
    if not region then return "<none>" end
    if region == WorldMapFrame then return "WorldMapFrame" end
    local name = type(region.GetName) == "function" and region:GetName()
    return ns.ReadableType(name, "string") and name or "<unnamed>"
end

local function OverlapSize(a, b)
    local aLeft, aRight, aTop, aBottom = GetRegionRect(a)
    local bLeft, bRight, bTop, bBottom = GetRegionRect(b)
    if not (aLeft and bLeft) then return nil end
    local width = math.min(aRight, bRight) - math.max(aLeft, bLeft)
    local height = math.min(aTop, bTop) - math.max(aBottom, bBottom)
    if width > 0.5 and height > 0.5 then return width, height end
    return 0, 0
end

-- Reports the real stack state: which library (if any) owns the icon, every
-- sibling's rect, and whether any two overlap. Run with /fw icon.
function Browser:DescribeIcon()
    local lines = {}
    local function Add(text) lines[#lines + 1] = tostring(text) end

    if not WorldMapFrame then
        Add("WorldMapFrame is not available on this client.")
        return lines
    end
    Add(("WorldMapFrame shown: %s"):format(WorldMapFrame:IsShown() and "yes" or "no"))
    local frames = WorldMapFrame.overlayFrames
    Add(("Overlay frames: %d"):format(type(frames) == "table" and #frames or 0))

    local lib = GetKrowiLib()
    if lib then
        Add(("Krowi_WorldMapButtons: present (Forever=%s, HasNoOverlay=%s, buttons=%d)"):format(
            tostring(lib.IsForever), tostring(lib.HasNoOverlay),
            type(lib.Buttons) == "table" and #lib.Buttons or 0))
        for index = 1, #(lib.Buttons or {}) do
            local button = lib.Buttons[index]
            local left, _, top = GetRegionRect(button)
            Add(("  [%d] %s shown=%s rect=%s"):format(index, RegionLabel(button),
                tostring(button:IsShown()),
                left and ("%.0f, %.0f"):format(left, top) or "unresolved"))
        end
    else
        Add("Krowi_WorldMapButtons: not loaded (Questie absent or still loading)")
    end

    local icon = self.icon
    if not icon then
        Add("Wayfinder icon: not created yet; open the world map once, then run /fw icon.")
        return lines
    end

    local point, relativeTo, relativePoint, x, y = icon:GetPoint(1)
    local strata = type(icon.GetFrameStrata) == "function" and icon:GetFrameStrata() or "?"
    Add(("Wayfinder icon: %s, shown=%s, strata=%s"):format(
        icon.managed and "Krowi-managed" or "self-anchored",
        tostring(icon:IsShown()), tostring(strata)))
    Add(("  anchor: %s -> %s %s offset %s, %s"):format(
        tostring(point), RegionLabel(relativeTo), tostring(relativePoint),
        tostring(x), tostring(y)))
    local left, right, top, bottom = GetRegionRect(icon)
    if left then
        Add(("  rect: %.0f..%.0f x %.0f..%.0f"):format(left, right, bottom, top))
    else
        Add("Overlap check: skipped (the map is not laid out; open it and retry).")
        return lines
    end

    local checked, overlaps = {}, 0
    local function Check(region, name)
        if not region or region == icon or checked[region] then return end
        checked[region] = true
        local width, height = OverlapSize(icon, region)
        if width and width > 0 then
            overlaps = overlaps + 1
            Add(("  OVERLAP with %s: %.0fx%.0f px"):format(name, width, height))
        end
    end
    Check(FindPinButton(), "Blizzard Map Pin")
    if lib and type(lib.Buttons) == "table" then
        for index = 1, #lib.Buttons do
            Check(lib.Buttons[index], "map button " .. index)
        end
    end
    Add(overlaps == 0 and "Overlap check: clear." or ("Overlap check: %d overlapping frame(s)."):format(overlaps))
    return lines
end
