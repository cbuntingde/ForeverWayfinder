local ADDON, ns = ...

-- One navigation entry point for map pins, the browser and search results.
-- External providers own route rendering/replanning; Wayfinder never simulates
-- walking or claims a straight line is a terrain-aware path.
local Waypoints = {}
ns.Waypoints = Waypoints
local OWNER = "ForeverWayfinder"

local function RouteAPI()
    local api = ShortestPathForever and ShortestPathForever.API
    -- Walking policy was introduced in API 2.6. Fail closed on unknown versions.
    if type(api) == "table" and api.version == 2 and type(api.minor) == "number"
        and api.minor >= 6 and type(api.NavigateRoute) == "function"
        and type(api.Cancel) == "function" and type(api.CurrentStop) == "function" then
        return api
    end
end

local function RealTomTomLoaded()
    if C_AddOns and type(C_AddOns.IsAddOnLoaded) == "function" then
        local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, "TomTom")
        return ok and loaded == true
    end
    return false
end

local function TomTomAvailable()
    -- Shortest Path can expose its own TomTom shim. Do not use it as an
    -- explicit TomTom-only fallback, which could start a non-walking journey.
    if ShortestPathForever and C_AddOns and not RealTomTomLoaded() then return false end
    return TomTom ~= nil and type(TomTom.AddWaypoint) == "function"
end

local function NotifyChanged()
    if ns.UpdateUI then ns:UpdateUI() end
    if ns.browser and ns.browser.UpdateNavigation then ns.browser:UpdateNavigation() end
end

function Waypoints:IsAvailable()
    return (not ns.db or ns.db.walkingRoutes ~= false) and RouteAPI() ~= nil or TomTomAvailable()
end

-- Find only Wayfinder's own handles, including ones restored by TomTom after reload.
function Waypoints:FindWaypoints()
    local found, seen = {}, {}
    if not TomTomAvailable() then return found end
    local store = TomTom and TomTom.waypoints
    if type(store) == "table" then
        for _, entries in pairs(store) do
            if type(entries) == "table" then
                for _, uid in pairs(entries) do
                    if type(uid) == "table" and uid.from == OWNER and not seen[uid] then
                        found[#found + 1] = uid
                        seen[uid] = true
                    end
                end
            end
        end
    end
    return found
end

function Waypoints:FindWaypoint()
    local found = self:FindWaypoints()
    for _, uid in ipairs(found) do
        if uid == self.lastWaypoint then return uid end
    end
    return found[1]
end

function Waypoints:GetRouteState()
    local api = RouteAPI()
    if not api then return nil end
    if type(api.JourneyState) == "function" then
        local ok, state = pcall(api.JourneyState)
        if ok and type(state) == "table" then
            if state.owner == OWNER and state.busy then return state end
            return nil
        end
    end
    local ok, stop = pcall(api.CurrentStop, OWNER)
    if ok and type(stop) == "number" then return { busy = true } end
end

function Waypoints:HasWaypoint()
    return self:GetRouteState() ~= nil or self:FindWaypoint() ~= nil
end

function Waypoints:GetStatus()
    local route = self:GetRouteState()
    if route then
        if route.failure then return "Walking route unavailable" end
        if route.blocked == "combat" then return "Route paused in combat" end
        if route.blocked == "corpse" then return "Route paused" end
        if route.pending or route.settling or route.preview then return "Planning walking route..." end
        return "Walking route active"
    elseif self:FindWaypoint() then
        return "Waypoint active (TomTom)"
    elseif (not ns.db or ns.db.walkingRoutes ~= false) and RouteAPI() then
        return "Walking routes ready"
    elseif TomTomAvailable() then
        return "TomTom waypoint ready"
    end
    return "Navigation addon unavailable"
end

local function RemoveTomTomWaypoints(self, except)
    local removed, failed = false, false
    for _, uid in ipairs(self:FindWaypoints()) do
        if uid ~= except then
            if not TomTom or type(TomTom.RemoveWaypoint) ~= "function" then
                failed = true
            else
                local ok, result = pcall(TomTom.RemoveWaypoint, TomTom, uid)
                if not ok or result == false then failed = true else removed = true end
            end
        end
    end
    if not failed then self.lastWaypoint = except end
    return removed, failed
end

-- Only replace existing navigation after the new destination was accepted.
function Waypoints:Set(mapID, x, y, title)
    if not ns.ClassificationIsPositiveInteger(mapID)
        or not ns.ClassificationIsFiniteNumber(x) or x < 0 or x > 1
        or not ns.ClassificationIsFiniteNumber(y) or y < 0 or y > 1 then
        return false, "This location has no valid map coordinates for navigation."
    end
    if type(InCombatLockdown) == "function" and InCombatLockdown() then
        return false, "Navigation cannot be changed during combat."
    end
    local api = (not ns.db or ns.db.walkingRoutes ~= false) and RouteAPI()
    if api then
        -- Capture old TomTom handles before NavigateRoute; some builds provide a
        -- TomTom compatibility shim that exposes the newly created route as a pin.
        local previous = self:FindWaypoints()
        local ok, accepted = pcall(api.NavigateRoute, OWNER, {
            { map = mapID, x = x, y = y, title = title },
        }, { policy = "walking" })
        if not ok or accepted ~= true then
            return false, "Walking route was refused. Check Shortest Path Forever's journey settings and try again."
        end
        -- The real TomTom is optional. Avoid RemoveWaypoint on a compatibility
        -- shim after starting a journey (it may cancel that journey). Only remove
        -- pre-existing handles when TomTom is an actually loaded addon.
        local realTomTom = RealTomTomLoaded()
        local cleanupFailed = false
        if realTomTom and #previous > 0 then
            for _, uid in ipairs(previous) do
                if TomTom and type(TomTom.RemoveWaypoint) == "function" then
                    local removed, result = pcall(TomTom.RemoveWaypoint, TomTom, uid)
                    if not removed or result == false then cleanupFailed = true end
                else cleanupFailed = true end
            end
        end
        self.lastWaypoint = nil
        NotifyChanged()
        if cleanupFailed then return false, "Walking route started, but an older Wayfinder waypoint could not be cleared." end
        return true
    end
    if not TomTomAvailable() then
        return false, "Install Shortest Path Forever for walking routes, or TomTom for waypoints."
    end
    local ok, uid = pcall(TomTom.AddWaypoint, TomTom, mapID, x, y, {
        title = title, crazy = true, from = OWNER,
    })
    if not ok or type(uid) ~= "table" then
        return false, "TomTom could not create a waypoint for this location."
    end
    if uid.from ~= OWNER then
        return false, "TomTom already has a waypoint at this location from another source."
    end
    -- If a real TomTom is selected after walking mode, stop our previous journey.
    local routeAPI = RouteAPI()
    local realTomTom = RealTomTomLoaded()
    local routeCleanupFailed = false
    if routeAPI and realTomTom and self:GetRouteState() then
        local cancelled, result = pcall(routeAPI.Cancel, OWNER)
        routeCleanupFailed = not cancelled or result ~= true
    end
    local _, pinCleanupFailed = RemoveTomTomWaypoints(self, uid)
    self.lastWaypoint = uid
    NotifyChanged()
    if routeCleanupFailed or pinCleanupFailed then
        return false, "Waypoint created, but previous Wayfinder navigation could not be fully cleared."
    end
    return true
end

function Waypoints:ClearLast()
    local api = RouteAPI()
    local route = self:GetRouteState()
    if not route and not self:FindWaypoint() then
        return false, "No Forever Wayfinder navigation is set."
    end
    if type(InCombatLockdown) == "function" and InCombatLockdown() then
        return false, "Navigation cannot be changed during combat."
    end
    local failed = false
    if route and api then
        local ok, cleared = pcall(api.Cancel, OWNER)
        failed = not ok or cleared ~= true
    end
    local pinFailed = false
    if not failed then
        local _, err = RemoveTomTomWaypoints(self)
        pinFailed = err
    end
    NotifyChanged()
    if failed or pinFailed then return false, "Could not clear all Wayfinder navigation. Try again." end
    return true
end
