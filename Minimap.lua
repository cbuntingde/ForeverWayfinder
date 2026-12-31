local ADDON, ns = ...

local Atan2 = math.atan2 or function(y, x)
    if x > 0 then return math.atan(y / x) end
    if x < 0 then return math.atan(y / x) + (y >= 0 and math.pi or -math.pi) end
    if y ~= 0 then return y > 0 and math.pi / 2 or -math.pi / 2 end
    return 0
end

-- The minimap's offsets are expressed in the coordinate space of its parent,
-- so the raw cursor position is converted into that space before the two are
-- compared. GetCursorPosition is not affected by the UI scale, the frame
-- offsets are.
local function CursorPosition()
    local map = Minimap or UIParent
    local scale = map and map.GetEffectiveScale and map:GetEffectiveScale() or 1
    if not ns.ClassificationIsFiniteNumber(scale) or scale <= 0 then return nil, nil end
    local x, y = GetCursorPosition()
    if not ns.ClassificationIsFiniteNumber(x) or not ns.ClassificationIsFiniteNumber(y) then return nil, nil end
    return x / scale, y / scale
end

function ns:UpdateMinimapButtonPosition()
    local button = self.minimapButton
    if not button then return end

    if self.MapCompatibility:InCombat() then self.mapRefreshDeferred = true; return end
    local angle = math.rad(self.db.minimapAngle or 220)
    local width = Minimap:GetWidth()
    local radius = (ns.ClassificationIsFiniteNumber(width) and width > 0 and width or 140) * 0.55 + 4

    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

function ns:UpdateMinimapButton()
    local button = self.minimapButton
    if not button then return end

    if self.MapCompatibility:InCombat() then self.mapRefreshDeferred = true; return end
    button:SetShown(self.db.showMinimapButton ~= false)
    button.icon:SetDesaturated(not self.db.enabled or not self.db.showMinimap)
    self:UpdateMinimapButtonPosition()
end

function ns:CreateMinimapButton()
    if self.minimapButton or not Minimap then return end

    local button = CreateFrame("Button", "ForeverWayfinderMinimapButton", Minimap)
    button:SetSize(32, 32)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    button:SetClampedToScreen(true)
    -- Buttons do not receive every click type by default. Drag starts on mouse-down, so
    -- register both edges explicitly; OnMouseUp then decides between click and drag.
    button:RegisterForClicks("AnyDown", "AnyUp")

    button.background = button:CreateTexture(nil, "BACKGROUND")
    button.background:SetTexture(ns.MEDIA.minimapBg)
    button.background:SetAllPoints()

    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetTexture(ns.MEDIA.addonIcon)
    button.icon:SetSize(20, 20)
    button.icon:SetPoint("CENTER")
    button.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)

    button:SetHighlightTexture(ns.MEDIA.minimapHighlight)

    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Forever Wayfinder", 1.00, 0.82, 0.00)
        if ns.blocked then
            GameTooltip:AddLine("Unavailable: " .. ns.blocked, 1, 0.45, 0.45, true)
        elseif ns.ready then
            GameTooltip:AddLine(("%d pins across %d maps"):format(ns.stat.nodes, ns.stat.mapCount), 0.70, 0.67, 0.60)
        else
            GameTooltip:AddLine("Indexing NPC data...", 0.70, 0.67, 0.60)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Left-click: settings", 0.86, 0.83, 0.74)
        GameTooltip:AddLine(
            "Right-click: minimap pins " .. (ns.db.showMinimap and "|cff66cc66on|r" or "|cffff6666off|r"),
            0.86, 0.83, 0.74)
        GameTooltip:AddLine("Drag: move around the minimap", 0.55, 0.55, 0.50)
        if not ns.db.enabled then
            GameTooltip:AddLine("All pins are currently disabled.", 0.85, 0.35, 0.30)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    button:SetScript("OnMouseDown", function(self, mouseButton)
        if mouseButton ~= "LeftButton" then return end
        if ns.MapCompatibility:InCombat() then
            self.dragging, self.dragMoved = false, false
            return
        end
        self.dragStartX, self.dragStartY = CursorPosition()
        self.dragging = self.dragStartX ~= nil
        self.dragMoved = false
    end)

    button:SetScript("OnUpdate", function(self)
        if not self.dragging then return end
        if ns.MapCompatibility:InCombat() then self.dragging = false; self.dragMoved = true; return end
        -- The button does not own the mouse during the drag, so a release
        -- outside it is delivered elsewhere and OnMouseUp never runs. The
        -- real button state is the only reliable end-of-drag signal.
        if type(IsMouseButtonDown) == "function" and not IsMouseButtonDown("LeftButton") then
            self.dragging = false
            self.dragMoved = false
            return
        end

        local cursorX, cursorY = CursorPosition()
        local minimapX, minimapY = Minimap:GetCenter()
        if not ns.ClassificationIsFiniteNumber(cursorX) or not ns.ClassificationIsFiniteNumber(cursorY)
            or not ns.ClassificationIsFiniteNumber(minimapX) or not ns.ClassificationIsFiniteNumber(minimapY) then return end

        local deltaX, deltaY = cursorX - minimapX, cursorY - minimapY
        if not self.dragMoved then
            local movedX = cursorX - (self.dragStartX or cursorX)
            local movedY = cursorY - (self.dragStartY or cursorY)
            if math.abs(movedX) + math.abs(movedY) > 4 then
                self.dragMoved = true
            end
        end

        if self.dragMoved then
            ns.db.minimapAngle = math.deg(Atan2(deltaY, deltaX))
            ns:UpdateMinimapButtonPosition()
        end
    end)

    button:SetScript("OnMouseUp", function(self, mouseButton)
        if mouseButton == "RightButton" then
            ns.db.showMinimap = not ns.db.showMinimap
            ns:Refresh()
            ns:UpdateUI()
            GameTooltip:Hide()
            ns:Print("Minimap pins " .. (ns.db.showMinimap and "enabled." or "disabled."))
            return
        end

        if mouseButton ~= "LeftButton" then return end
        local moved = self.dragMoved
        self.dragging = false
        self.dragMoved = false
        if not moved then
            ns:ToggleUI()
        end
    end)

    self.minimapButton = button
    self:UpdateMinimapButton()
end
