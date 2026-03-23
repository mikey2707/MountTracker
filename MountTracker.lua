----------------------------------------------------------------------
-- MountTracker — Core Tracking Engine
-- Tracks mount distance, ride count, per-mount stats, and ride log.
----------------------------------------------------------------------

local ADDON_NAME = "MountTracker"
local MT = {}  -- addon namespace
_G.MountTracker = MT

----------------------------------------------------------------------
-- Constants
----------------------------------------------------------------------
local UPDATE_INTERVAL = 0.1          -- seconds between position polls
local MAX_LOG_ENTRIES  = 500         -- max ride log entries (FIFO)
local YARDS_PER_MAP_UNIT_FALLBACK = 1000  -- fallback if map size unknown

-- Druid Travel Form
local TRAVEL_FORM_SPELL_ID = 783
local TRAVEL_FORM_MOUNT_ID = -783    -- pseudo-mount ID (negative to avoid journal collision)
local TRAVEL_FORM_NAME = "Travel Form"

----------------------------------------------------------------------
-- State
----------------------------------------------------------------------
MT.wasMounted       = false
MT.wasInTravelForm  = false
MT.currentMountID   = nil
MT.currentMountName = nil
MT.rideStartTime    = nil
MT.rideDistance      = 0
MT.lastX            = nil
MT.lastY            = nil
MT.lastMapID        = nil
MT.isTracking       = false

-- Session stats (reset on login)
MT.session = {
    totalDistance = 0,
    totalRides   = 0,
    totalTime    = 0,
}

----------------------------------------------------------------------
-- Database defaults
----------------------------------------------------------------------
local DB_DEFAULTS = {
    mounts       = {},   -- [mountID] = { name, totalDistance, totalRides, totalTime, lastRidden }
    log          = {},   -- array of { mountName, mountID, distance, duration, timestamp }
    totalDistance = 0,
    totalRides   = 0,
    totalTime    = 0,
    minimapPos   = 195,  -- minimap button angle
    showMinimap  = true,
}

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------

--- Get the yards-per-map-unit scale for the current map.
local function GetMapScale(mapID)
    if not mapID then return YARDS_PER_MAP_UNIT_FALLBACK end

    local _, topLeft    = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(0, 0))
    local _, bottomRight = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(1, 1))

    if topLeft and bottomRight then
        local dx = topLeft.x - bottomRight.x
        local dy = topLeft.y - bottomRight.y
        return math.sqrt(dx * dx + dy * dy)
    end

    return YARDS_PER_MAP_UNIT_FALLBACK
end

--- Find the currently active mount from the journal.
local function GetActiveMount()
    local mountIDs = C_MountJournal.GetMountIDs()
    if not mountIDs then return nil, nil end

    for _, mountID in ipairs(mountIDs) do
        local name, spellID, icon, isActive, isUsable, sourceType,
              isFavorite, isFactionSpecific, faction, shouldHideOnChar,
              isCollected, mountIDOut = C_MountJournal.GetMountInfoByID(mountID)
        if isActive then
            return mountID, name
        end
    end
    return nil, nil
end

--- Check if the player is in Druid Travel Form.
local function IsInTravelForm()
    local formIndex = GetShapeshiftForm()
    if formIndex == 0 then return false end

    local _, _, _, spellID = GetShapeshiftFormInfo(formIndex)
    return spellID == TRAVEL_FORM_SPELL_ID
end

--- Format a distance number into a readable string.
function MT:FormatDistance(yards)
    if yards >= 1760 then
        return string.format("%.1f mi", yards / 1760)
    else
        return string.format("%.0f yd", yards)
    end
end

--- Format seconds into a readable duration string.
function MT:FormatDuration(seconds)
    seconds = math.floor(seconds)
    if seconds < 60 then
        return seconds .. "s"
    elseif seconds < 3600 then
        return string.format("%dm %ds", math.floor(seconds / 60), seconds % 60)
    else
        local h = math.floor(seconds / 3600)
        local m = math.floor((seconds % 3600) / 60)
        return string.format("%dh %dm", h, m)
    end
end

--- Format a timestamp for display.
function MT:FormatTimestamp(ts)
    return date("%m/%d %H:%M", ts)
end

----------------------------------------------------------------------
-- Mount / Dismount handlers
----------------------------------------------------------------------

function MT:StartTracking(mountID, mountName)
    self.currentMountID   = mountID
    self.currentMountName = mountName
    self.rideStartTime    = GetTime()
    self.rideDistance      = 0
    self.lastX            = nil
    self.lastY            = nil
    self.lastMapID        = nil
    self.isTracking       = true
end

function MT:StopTracking()
    if not self.isTracking then return end

    local duration  = GetTime() - (self.rideStartTime or GetTime())
    local distance  = self.rideDistance
    local mountID   = self.currentMountID or 0
    local mountName = self.currentMountName or "Unknown Mount"

    -- Update per-mount stats
    local db = MountTrackerDB
    local key = tostring(mountID)  -- use string key so negative IDs work in saved variables
    if not db.mounts[key] then
        db.mounts[key] = {
            name          = mountName,
            totalDistance  = 0,
            totalRides    = 0,
            totalTime     = 0,
            lastRidden    = 0,
        }
    end

    local m = db.mounts[key]
    m.name          = mountName
    m.totalDistance  = m.totalDistance + distance
    m.totalRides    = m.totalRides + 1
    m.totalTime     = m.totalTime + duration
    m.lastRidden    = time()

    -- Update global totals
    db.totalDistance = db.totalDistance + distance
    db.totalRides   = db.totalRides + 1
    db.totalTime    = db.totalTime + duration

    -- Update session totals
    self.session.totalDistance = self.session.totalDistance + distance
    self.session.totalRides   = self.session.totalRides + 1
    self.session.totalTime    = self.session.totalTime + duration

    -- Append to ride log
    table.insert(db.log, {
        mountName = mountName,
        mountID   = mountID,
        distance  = distance,
        duration  = duration,
        timestamp = time(),
    })

    -- Trim log to max entries (remove oldest)
    while #db.log > MAX_LOG_ENTRIES do
        table.remove(db.log, 1)
    end

    -- Reset state
    self.isTracking       = false
    self.currentMountID   = nil
    self.currentMountName = nil
    self.rideStartTime    = nil
    self.rideDistance      = 0
    self.lastX            = nil
    self.lastY            = nil
    self.lastMapID        = nil

    -- Fire a callback so UI can update
    if self.OnRideComplete then
        self:OnRideComplete()
    end
end

----------------------------------------------------------------------
-- Position tracking (OnUpdate)
----------------------------------------------------------------------

function MT:TrackPosition()
    if not self.isTracking then return end

    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID then return end

    local pos = C_Map.GetPlayerMapPosition(mapID, "player")
    if not pos then return end

    local x, y = pos:GetXY()
    if x == 0 and y == 0 then return end  -- invalid position

    if self.lastX and self.lastY and self.lastMapID == mapID then
        local dx = x - self.lastX
        local dy = y - self.lastY
        local mapDist = math.sqrt(dx * dx + dy * dy)

        -- Convert map-unit distance to yards
        local scale = GetMapScale(mapID)
        local yards = mapDist * scale

        -- Sanity check: ignore teleport-like jumps (> 500 yards in 0.1s)
        if yards < 500 then
            self.rideDistance = self.rideDistance + yards
        end
    end

    self.lastX     = x
    self.lastY     = y
    self.lastMapID = mapID
end

----------------------------------------------------------------------
-- Sorted mount leaderboard data
----------------------------------------------------------------------

function MT:GetMountLeaderboard()
    local list = {}
    for key, data in pairs(MountTrackerDB.mounts) do
        table.insert(list, {
            mountID       = tonumber(key) or 0,
            name          = data.name,
            totalDistance  = data.totalDistance,
            totalRides    = data.totalRides,
            totalTime     = data.totalTime,
            lastRidden    = data.lastRidden,
        })
    end
    table.sort(list, function(a, b) return a.totalDistance > b.totalDistance end)
    return list
end

----------------------------------------------------------------------
-- Get icon for a mount (handles journal mounts and Travel Form)
-- Wrapped in pcall so errors never break the UI.
----------------------------------------------------------------------

function MT:GetMountIcon(mountID)
    -- Travel Form: hardcoded icon path as ultimate fallback
    if mountID == TRAVEL_FORM_MOUNT_ID then
        -- Try modern API first, then legacy, then hardcoded path
        if C_Spell and C_Spell.GetSpellTexture then
            local ok, tex = pcall(C_Spell.GetSpellTexture, TRAVEL_FORM_SPELL_ID)
            if ok and tex then return tex end
        end
        if GetSpellTexture then
            local ok, tex = pcall(GetSpellTexture, TRAVEL_FORM_SPELL_ID)
            if ok and tex then return tex end
        end
        return "Interface\\Icons\\Ability_Druid_TravelForm"
    end

    -- Regular journal mount
    if mountID and mountID > 0 then
        local ok, _, _, icon = pcall(C_MountJournal.GetMountInfoByID, mountID)
        if ok and icon then return icon end
    end

    -- Fallback
    return "Interface\\Icons\\Ability_Mount_RidingHorse"
end

----------------------------------------------------------------------
-- Random Mount
----------------------------------------------------------------------

--- Build and return a list of all collected, usable mounts.
function MT:GetUsableMounts()
    local mounts = {}
    local mountIDs = C_MountJournal.GetMountIDs()
    if not mountIDs then return mounts end

    for _, mountID in ipairs(mountIDs) do
        local name, spellID, icon, isActive, isUsable, sourceType,
              isFavorite, isFactionSpecific, faction, shouldHideOnChar,
              isCollected = C_MountJournal.GetMountInfoByID(mountID)

        if isCollected and isUsable and not shouldHideOnChar then
            table.insert(mounts, {
                id      = mountID,
                name    = name,
                spellID = spellID,
                icon    = icon,
            })
        end
    end

    return mounts
end

--- Pick a random mount and summon it.
function MT:SummonRandomMount()
    if InCombatLockdown() then
        print("|cff00ccff[MountTracker]|r Can't mount during combat!")
        return
    end

    if IsMounted() then
        Dismount()
        return
    end

    local mounts = self:GetUsableMounts()
    if #mounts == 0 then
        print("|cff00ccff[MountTracker]|r No usable mounts found!")
        return
    end

    local chosen = mounts[math.random(#mounts)]
    C_MountJournal.SummonByID(chosen.id)
    print("|cff00ccff[MountTracker]|r Summoning |cffffd100" .. chosen.name .. "|r!")
end

-- Keep old name for backwards compatibility with existing macros
MT.SummonRandomFlying = MT.SummonRandomMount

--- Create a WoW macro for the random mount button.
function MT:CreateRandomMountMacro()
    local macroName = "RandomMount"
    local macroBody = "/run MountTracker:SummonRandomMount()"
    local macroIcon = "INV_Misc_QirajiCrystal_05"

    -- Check if macro already exists
    local existingIndex = GetMacroIndexByName(macroName)
    if existingIndex and existingIndex > 0 then
        EditMacro(existingIndex, macroName, macroIcon, macroBody)
        print("|cff00ccff[MountTracker]|r Macro |cffffd100'" .. macroName .. "'|r updated!")
    else
        local numGlobal, numPerChar = GetNumMacros()
        if numGlobal >= MAX_ACCOUNT_MACROS then
            print("|cff00ccff[MountTracker]|r |cffff4444Error:|r You've hit the global macro limit (" .. MAX_ACCOUNT_MACROS .. "). Delete a macro first.")
            return
        end
        CreateMacro(macroName, macroIcon, macroBody)
        print("|cff00ccff[MountTracker]|r Macro |cffffd100'" .. macroName .. "'|r created!")
    end

    print("|cff00ccff[MountTracker]|r Open your Macro window (|cffffd100/macro|r), find '" .. macroName .. "', and drag it to your action bar!")
end

----------------------------------------------------------------------
-- Slash commands
----------------------------------------------------------------------

local function HandleSlashCommand(msg)
    msg = strtrim(msg):lower()

    if msg == "reset" then
        StaticPopup_Show("MOUNTTRACKER_CONFIRM_RESET")
    elseif msg == "log" then
        local log = MountTrackerDB.log
        local count = math.min(#log, 10)
        if count == 0 then
            print("|cff00ccff[MountTracker]|r No rides logged yet.")
            return
        end
        print("|cff00ccff[MountTracker]|r Last " .. count .. " rides:")
        for i = #log, #log - count + 1, -1 do
            local entry = log[i]
            print(string.format("  |cffffd100%s|r — %s — %s — %s",
                MT:FormatTimestamp(entry.timestamp),
                entry.mountName,
                MT:FormatDistance(entry.distance),
                MT:FormatDuration(entry.duration)
            ))
        end
    elseif msg == "random" then
        MT:SummonRandomMount()
    elseif msg == "macro" then
        MT:CreateRandomMountMacro()
    elseif msg == "help" then
        print("|cff00ccff[MountTracker]|r Commands:")
        print("  |cffffd100/mntrack|r — Toggle stats window")
        print("  |cffffd100/mntrack log|r — Print last 10 rides")
        print("  |cffffd100/mntrack random|r — Summon a random mount")
        print("  |cffffd100/mntrack macro|r — Create an action bar macro for random mount")
        print("  |cffffd100/mntrack reset|r — Reset all tracking data")
    else
        -- Toggle UI
        if MT.ToggleUI then
            MT:ToggleUI()
        end
    end
end

SLASH_MOUNTTRACKER1 = "/mntrack"
SLASH_MOUNTTRACKER2 = "/mounttracker"
SlashCmdList["MOUNTTRACKER"] = HandleSlashCommand

----------------------------------------------------------------------
-- Reset confirmation popup
----------------------------------------------------------------------

StaticPopupDialogs["MOUNTTRACKER_CONFIRM_RESET"] = {
    text = "Are you sure you want to reset ALL MountTracker data? This cannot be undone.",
    button1 = "Yes, Reset",
    button2 = "Cancel",
    OnAccept = function()
        for k, v in pairs(DB_DEFAULTS) do
            if type(v) == "table" then
                MountTrackerDB[k] = CopyTable(v)
            else
                MountTrackerDB[k] = v
            end
        end
        MT.session.totalDistance = 0
        MT.session.totalRides   = 0
        MT.session.totalTime    = 0
        print("|cff00ccff[MountTracker]|r All data has been reset.")
        if MT.OnRideComplete then
            MT:OnRideComplete()
        end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

----------------------------------------------------------------------
-- Event frame
----------------------------------------------------------------------

local frame = CreateFrame("Frame", "MountTrackerEventFrame", UIParent)

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("UNIT_AURA")
frame:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
frame:RegisterEvent("PLAYER_LOGOUT")

frame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        local addonName = ...
        if addonName == ADDON_NAME then
            -- Initialize database
            if not MountTrackerDB then
                MountTrackerDB = CopyTable(DB_DEFAULTS)
            else
                -- Backfill any missing keys from defaults
                for k, v in pairs(DB_DEFAULTS) do
                    if MountTrackerDB[k] == nil then
                        if type(v) == "table" then
                            MountTrackerDB[k] = CopyTable(v)
                        else
                            MountTrackerDB[k] = v
                        end
                    end
                end
            end

            print("|cff00ccff[MountTracker]|r Loaded! Type |cffffd100/mntrack|r to open.")
            self:UnregisterEvent("ADDON_LOADED")
        end

    elseif event == "UNIT_AURA" then
        local unit = ...
        if unit ~= "player" then return end

        -- Skip if we're tracking via druid Travel Form
        if MT.wasInTravelForm then return end

        local mounted = IsMounted()
        if mounted and not MT.wasMounted then
            -- Just mounted — small delay to let the mount buff settle
            C_Timer.After(0.3, function()
                if IsMounted() and not MT.isTracking then
                    local mountID, mountName = GetActiveMount()
                    if not mountID then
                        mountID   = 0
                        mountName = "Unknown Mount"
                    end
                    MT.wasMounted = true
                    MT:StartTracking(mountID, mountName)
                end
            end)
        elseif not mounted and MT.wasMounted then
            -- Just dismounted
            MT.wasMounted = false
            MT:StopTracking()
        end

    elseif event == "UPDATE_SHAPESHIFT_FORM" then
        local inForm = IsInTravelForm()

        if inForm and not MT.wasInTravelForm then
            -- Just entered Travel Form
            MT.wasInTravelForm = true
            MT:StartTracking(TRAVEL_FORM_MOUNT_ID, TRAVEL_FORM_NAME)
        elseif not inForm and MT.wasInTravelForm then
            -- Just left Travel Form
            MT.wasInTravelForm = false
            MT:StopTracking()
        end

    elseif event == "PLAYER_LOGOUT" then
        -- Finalize any in-progress ride
        if MT.isTracking then
            MT:StopTracking()
        end
    end
end)

-- OnUpdate for distance tracking
local elapsed_acc = 0
frame:SetScript("OnUpdate", function(self, elapsed)
    if not MT.isTracking then return end

    elapsed_acc = elapsed_acc + elapsed
    if elapsed_acc >= UPDATE_INTERVAL then
        elapsed_acc = 0
        MT:TrackPosition()
    end
end)
