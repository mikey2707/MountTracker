----------------------------------------------------------------------
-- MountTracker — UI Layer
-- Minimap button, main stats window, mount leaderboard, ride log.
----------------------------------------------------------------------

local MT = _G.MountTracker
local ADDON_NAME = "MountTracker"

----------------------------------------------------------------------
-- Color palette
----------------------------------------------------------------------
local COLORS = {
    bg          = { 0.08, 0.08, 0.12, 0.92 },
    bgDark      = { 0.05, 0.05, 0.08, 0.95 },
    border      = { 0.30, 0.30, 0.40, 0.80 },
    accent      = { 0.00, 0.80, 1.00, 1.00 },  -- cyan
    accentDark  = { 0.00, 0.50, 0.70, 1.00 },
    gold        = { 1.00, 0.84, 0.00, 1.00 },
    silver      = { 0.75, 0.75, 0.80, 1.00 },
    bronze      = { 0.80, 0.50, 0.20, 1.00 },
    text        = { 0.90, 0.90, 0.95, 1.00 },
    textDim     = { 0.55, 0.55, 0.65, 1.00 },
    textBright  = { 1.00, 1.00, 1.00, 1.00 },
    positive    = { 0.30, 1.00, 0.50, 1.00 },
    rowHover    = { 0.15, 0.15, 0.22, 0.60 },
    rowAlt      = { 0.10, 0.10, 0.15, 0.40 },
    tabActive   = { 0.00, 0.80, 1.00, 0.15 },
    tabInactive = { 0.10, 0.10, 0.14, 0.80 },
    separator   = { 0.25, 0.25, 0.35, 0.60 },
}

----------------------------------------------------------------------
-- Utility: create a backdrop
----------------------------------------------------------------------
local function CreateBackdrop(f, r, g, b, a, edgeR, edgeG, edgeB, edgeA)
    f:SetBackdrop({
        bgFile   = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile     = true, tileSize = 16, edgeSize = 16,
        insets   = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(r or 0.08, g or 0.08, b or 0.12, a or 0.92)
    f:SetBackdropBorderColor(edgeR or 0.30, edgeG or 0.30, edgeB or 0.40, edgeA or 0.80)
end

----------------------------------------------------------------------
-- Minimap Button
----------------------------------------------------------------------

local function CreateMinimapButton()
    local btn = CreateFrame("Button", "MountTrackerMinimapButton", Minimap)
    btn:SetSize(32, 32)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local icon = btn:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture("Interface\\Icons\\Ability_Mount_RidingHorse")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 0)
    btn.icon = icon

    local overlay = btn:CreateTexture(nil, "OVERLAY")
    overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    overlay:SetSize(54, 54)
    overlay:SetPoint("TOPLEFT", 0, 0)

    local function UpdatePosition()
        local angle = math.rad(MountTrackerDB.minimapPos or 195)
        local x = math.cos(angle) * 80
        local y = math.sin(angle) * 80
        btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
    end

    local isDragging = false
    btn:RegisterForDrag("LeftButton")
    btn:SetScript("OnDragStart", function(self) isDragging = true end)
    btn:SetScript("OnDragStop", function(self) isDragging = false end)
    btn:SetScript("OnUpdate", function(self)
        if not isDragging then return end
        local mx, my = Minimap:GetCenter()
        local cx, cy = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        cx, cy = cx / scale, cy / scale
        local angle = math.atan2(cy - my, cx - mx)
        MountTrackerDB.minimapPos = math.deg(angle)
        self:ClearAllPoints()
        self:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * 80, math.sin(angle) * 80)
    end)

    btn:SetScript("OnClick", function() MT:ToggleUI() end)

    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff00ccffMountTracker|r", 1, 1, 1)
        GameTooltip:AddLine("Click to toggle stats window", 0.7, 0.7, 0.7)
        if MountTrackerDB then
            GameTooltip:AddLine(" ")
            GameTooltip:AddDoubleLine("Total Distance:", MT:FormatDistance(MountTrackerDB.totalDistance), 0.7, 0.7, 0.7, 1, 1, 1)
            GameTooltip:AddDoubleLine("Total Rides:", tostring(MountTrackerDB.totalRides), 0.7, 0.7, 0.7, 1, 1, 1)
            GameTooltip:AddDoubleLine("Session Distance:", MT:FormatDistance(MT.session.totalDistance), 0.7, 0.7, 0.7, 0.3, 1, 0.5)
        end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    btn:RegisterEvent("ADDON_LOADED")
    btn:SetScript("OnEvent", function(self, event, addon)
        if addon == ADDON_NAME then
            UpdatePosition()
            self:UnregisterEvent("ADDON_LOADED")
        end
    end)
    if MountTrackerDB then UpdatePosition() end

    return btn
end

----------------------------------------------------------------------
-- Stat card helper
----------------------------------------------------------------------
local function CreateStatCard(parent, width, height)
    local card = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    card:SetSize(width, height)
    CreateBackdrop(card, unpack(COLORS.bgDark))

    card.label = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    card.label:SetPoint("TOP", 0, -6)
    card.label:SetTextColor(unpack(COLORS.textDim))

    card.value = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    card.value:SetPoint("CENTER", 0, -4)
    card.value:SetTextColor(unpack(COLORS.accent))

    function card:SetData(labelText, valueText, color)
        self.label:SetText(labelText)
        self.value:SetText(valueText)
        if color then self.value:SetTextColor(unpack(color)) end
    end

    return card
end

----------------------------------------------------------------------
-- Main Window
----------------------------------------------------------------------

local mainFrame

local function CreateMainFrame()
    local f = CreateFrame("Frame", "MountTrackerMainFrame", UIParent, "BackdropTemplate")
    f:SetSize(440, 560)
    f:SetPoint("CENTER")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:SetFrameStrata("HIGH")
    f:SetFrameLevel(100)
    CreateBackdrop(f, unpack(COLORS.bg))

    -- Title bar
    local titleBar = CreateFrame("Frame", nil, f)
    titleBar:SetHeight(36)
    titleBar:SetPoint("TOPLEFT", 0, 0)
    titleBar:SetPoint("TOPRIGHT", 0, 0)
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    titleBar:SetScript("OnDragStart", function() f:StartMoving() end)
    titleBar:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)

    local title = titleBar:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("LEFT", 12, 0)
    title:SetText("|cff00ccffMount|rTracker")

    -- Close button
    local closeBtn = CreateFrame("Button", nil, titleBar, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    -- Reset button
    local resetBtn = CreateFrame("Button", nil, titleBar, "BackdropTemplate")
    resetBtn:SetSize(60, 20)
    resetBtn:SetPoint("RIGHT", closeBtn, "LEFT", -4, 0)
    CreateBackdrop(resetBtn, 0.60, 0.15, 0.15, 0.70, 0.80, 0.20, 0.20, 0.60)
    local resetText = resetBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    resetText:SetPoint("CENTER")
    resetText:SetText("Reset")
    resetText:SetTextColor(1, 0.8, 0.8, 1)
    resetBtn:SetScript("OnEnter", function(self)
        self:SetBackdropColor(0.80, 0.20, 0.20, 0.90)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Reset all tracking data", 1, 1, 1)
        GameTooltip:AddLine("Distance, rides, log — everything.", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    resetBtn:SetScript("OnLeave", function(self)
        self:SetBackdropColor(0.60, 0.15, 0.15, 0.70)
        GameTooltip:Hide()
    end)
    resetBtn:SetScript("OnClick", function()
        StaticPopup_Show("MOUNTTRACKER_CONFIRM_RESET")
    end)

    -- Separator under title
    local sep = f:CreateTexture(nil, "ARTWORK")
    sep:SetHeight(1)
    sep:SetPoint("TOPLEFT", 8, -36)
    sep:SetPoint("TOPRIGHT", -8, -36)
    sep:SetColorTexture(unpack(COLORS.separator))

    -- ===== Summary stats cards =====
    local cardWidth, cardHeight = 128, 52
    local cardY = -46

    local distCard = CreateStatCard(f, cardWidth, cardHeight)
    distCard:SetPoint("TOPLEFT", 12, cardY)

    local ridesCard = CreateStatCard(f, cardWidth, cardHeight)
    ridesCard:SetPoint("TOP", 0, cardY)

    local timeCard = CreateStatCard(f, cardWidth, cardHeight)
    timeCard:SetPoint("TOPRIGHT", -12, cardY)

    -- Session row
    local sessionLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sessionLabel:SetPoint("TOPLEFT", 14, cardY - cardHeight - 6)
    sessionLabel:SetTextColor(unpack(COLORS.textDim))
    sessionLabel:SetText("Session:")

    local sessionValue = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sessionValue:SetPoint("LEFT", sessionLabel, "RIGHT", 6, 0)
    sessionValue:SetTextColor(unpack(COLORS.positive))

    -- ===== Tab buttons =====
    local tabY = cardY - cardHeight - 26
    local activeTab = "leaderboard"

    local leaderboardBtn = CreateFrame("Button", nil, f, "BackdropTemplate")
    leaderboardBtn:SetSize(200, 26)
    leaderboardBtn:SetPoint("TOPLEFT", 12, tabY)
    CreateBackdrop(leaderboardBtn, unpack(COLORS.tabActive))
    local lbText = leaderboardBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    lbText:SetPoint("CENTER")
    lbText:SetText("Mount Leaderboard")
    leaderboardBtn.text = lbText

    local logBtn = CreateFrame("Button", nil, f, "BackdropTemplate")
    logBtn:SetSize(200, 26)
    logBtn:SetPoint("TOPRIGHT", -12, tabY)
    CreateBackdrop(logBtn, unpack(COLORS.tabInactive))
    local lgText = logBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    lgText:SetPoint("CENTER")
    lgText:SetText("Ride Log")
    logBtn.text = lgText

    -- ===== Scroll areas =====
    local scrollY = tabY - 30

    local lbScroll = CreateFrame("ScrollFrame", "MountTrackerLBScroll", f, "UIPanelScrollFrameTemplate")
    lbScroll:SetPoint("TOPLEFT", 12, scrollY)
    lbScroll:SetPoint("BOTTOMRIGHT", -32, 12)
    local lbContent = CreateFrame("Frame", "MountTrackerLBContent", lbScroll)
    lbContent:SetSize(396, 1)
    lbScroll:SetScrollChild(lbContent)

    local logScroll = CreateFrame("ScrollFrame", "MountTrackerLogScroll", f, "UIPanelScrollFrameTemplate")
    logScroll:SetPoint("TOPLEFT", 12, scrollY)
    logScroll:SetPoint("BOTTOMRIGHT", -32, 12)
    local logContent = CreateFrame("Frame", "MountTrackerLogContent", logScroll)
    logContent:SetSize(396, 1)
    logScroll:SetScrollChild(logContent)
    logScroll:Hide()

    -- ===== Tab switching =====
    local function SetTab(tab)
        activeTab = tab
        if tab == "leaderboard" then
            lbScroll:Show()
            logScroll:Hide()
            CreateBackdrop(leaderboardBtn, unpack(COLORS.tabActive))
            CreateBackdrop(logBtn, unpack(COLORS.tabInactive))
            lbText:SetTextColor(unpack(COLORS.accent))
            lgText:SetTextColor(unpack(COLORS.textDim))
        else
            lbScroll:Hide()
            logScroll:Show()
            CreateBackdrop(logBtn, unpack(COLORS.tabActive))
            CreateBackdrop(leaderboardBtn, unpack(COLORS.tabInactive))
            lgText:SetTextColor(unpack(COLORS.accent))
            lbText:SetTextColor(unpack(COLORS.textDim))
        end
    end

    leaderboardBtn:SetScript("OnClick", function() SetTab("leaderboard") end)
    logBtn:SetScript("OnClick", function() SetTab("log") end)

    -- ===== Leaderboard =====
    local lbRows = {}

    local function PopulateLeaderboard()
        for _, row in ipairs(lbRows) do
            row:Hide()
        end

        local leaderboard = MT:GetMountLeaderboard()
        local rowHeight = 30

        lbContent:SetHeight(math.max(#leaderboard * rowHeight, 1))

        for i, entry in ipairs(leaderboard) do
            local row = lbRows[i]
            if not row then
                row = CreateFrame("Frame", nil, lbContent, "BackdropTemplate")
                row:SetHeight(rowHeight)
                row:EnableMouse(true)

                row.rank = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                row.rank:SetPoint("LEFT", 8, 0)
                row.rank:SetWidth(24)
                row.rank:SetJustifyH("CENTER")

                row.icon = row:CreateTexture(nil, "ARTWORK")
                row.icon:SetSize(22, 22)
                row.icon:SetPoint("LEFT", 36, 0)

                row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                row.name:SetPoint("LEFT", 64, 0)
                row.name:SetWidth(150)
                row.name:SetJustifyH("LEFT")
                row.name:SetWordWrap(false)

                row.dist = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                row.dist:SetPoint("RIGHT", -80, 0)
                row.dist:SetJustifyH("RIGHT")

                row.rides = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                row.rides:SetPoint("RIGHT", -8, 0)
                row.rides:SetJustifyH("RIGHT")

                row:SetScript("OnEnter", function(self)
                    self:SetBackdropColor(unpack(COLORS.rowHover))
                end)
                row:SetScript("OnLeave", function(self)
                    local idx = self.index or 1
                    if idx % 2 == 0 then
                        self:SetBackdropColor(unpack(COLORS.rowAlt))
                    else
                        self:SetBackdropColor(0, 0, 0, 0)
                    end
                end)

                lbRows[i] = row
            end

            row:SetPoint("TOPLEFT", 0, -((i - 1) * rowHeight))
            row:SetPoint("TOPRIGHT", 0, -((i - 1) * rowHeight))
            row.index = i

            -- Rank with medal colors
            local rankColor = COLORS.text
            if i == 1 then rankColor = COLORS.gold
            elseif i == 2 then rankColor = COLORS.silver
            elseif i == 3 then rankColor = COLORS.bronze
            end
            row.rank:SetText("#" .. i)
            row.rank:SetTextColor(unpack(rankColor))

            -- Mount icon (uses centralized helper)
            local iconTexture = MT:GetMountIcon(entry.mountID)
            row.icon:SetTexture(iconTexture or "Interface\\Icons\\INV_Misc_QuestionMark")

            -- Name
            row.name:SetText(entry.name)
            row.name:SetTextColor(unpack(COLORS.text))

            -- Distance
            row.dist:SetText(MT:FormatDistance(entry.totalDistance))
            row.dist:SetTextColor(unpack(COLORS.accent))

            -- Ride count
            row.rides:SetText(entry.totalRides .. " rides")
            row.rides:SetTextColor(unpack(COLORS.textDim))

            -- Alternating row bg
            CreateBackdrop(row, 0, 0, 0, 0, 0, 0, 0, 0)
            if i % 2 == 0 then
                row:SetBackdropColor(unpack(COLORS.rowAlt))
            end

            row:Show()
        end

        if #leaderboard == 0 then
            if not lbContent.emptyText then
                lbContent.emptyText = lbContent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                lbContent.emptyText:SetPoint("CENTER", 0, 0)
                lbContent.emptyText:SetTextColor(unpack(COLORS.textDim))
                lbContent.emptyText:SetText("No mounts tracked yet.\nMount up and ride around!")
            end
            lbContent:SetHeight(100)
            lbContent.emptyText:Show()
        elseif lbContent.emptyText then
            lbContent.emptyText:Hide()
        end
    end

    -- ===== Ride Log =====
    local logRows = {}

    local function PopulateLog()
        for _, row in ipairs(logRows) do
            row:Hide()
        end

        local log = MountTrackerDB.log
        local rowHeight = 28
        local count = #log

        logContent:SetHeight(math.max(count * rowHeight, 1))

        -- Show newest first
        for displayIdx = 1, count do
            local logIdx = count - displayIdx + 1
            local entry = log[logIdx]

            local row = logRows[displayIdx]
            if not row then
                row = CreateFrame("Frame", nil, logContent, "BackdropTemplate")
                row:SetHeight(rowHeight)
                row:EnableMouse(true)

                row.time = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                row.time:SetPoint("LEFT", 8, 0)
                row.time:SetWidth(70)
                row.time:SetJustifyH("LEFT")

                row.mount = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                row.mount:SetPoint("LEFT", 82, 0)
                row.mount:SetWidth(140)
                row.mount:SetJustifyH("LEFT")
                row.mount:SetWordWrap(false)

                row.dist = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                row.dist:SetPoint("RIGHT", -80, 0)
                row.dist:SetJustifyH("RIGHT")

                row.dur = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                row.dur:SetPoint("RIGHT", -8, 0)
                row.dur:SetJustifyH("RIGHT")

                row:SetScript("OnEnter", function(self)
                    self:SetBackdropColor(unpack(COLORS.rowHover))
                end)
                row:SetScript("OnLeave", function(self)
                    local idx = self.index or 1
                    if idx % 2 == 0 then
                        self:SetBackdropColor(unpack(COLORS.rowAlt))
                    else
                        self:SetBackdropColor(0, 0, 0, 0)
                    end
                end)

                logRows[displayIdx] = row
            end

            row:SetPoint("TOPLEFT", 0, -((displayIdx - 1) * rowHeight))
            row:SetPoint("TOPRIGHT", 0, -((displayIdx - 1) * rowHeight))
            row.index = displayIdx

            row.time:SetText(MT:FormatTimestamp(entry.timestamp))
            row.time:SetTextColor(unpack(COLORS.textDim))

            row.mount:SetText(entry.mountName)
            row.mount:SetTextColor(unpack(COLORS.text))

            row.dist:SetText(MT:FormatDistance(entry.distance))
            row.dist:SetTextColor(unpack(COLORS.accent))

            row.dur:SetText(MT:FormatDuration(entry.duration))
            row.dur:SetTextColor(unpack(COLORS.textDim))

            CreateBackdrop(row, 0, 0, 0, 0, 0, 0, 0, 0)
            if displayIdx % 2 == 0 then
                row:SetBackdropColor(unpack(COLORS.rowAlt))
            end

            row:Show()
        end

        if count == 0 then
            if not logContent.emptyText then
                logContent.emptyText = logContent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                logContent.emptyText:SetPoint("CENTER", 0, 0)
                logContent.emptyText:SetTextColor(unpack(COLORS.textDim))
                logContent.emptyText:SetText("No rides logged yet.\nMount up and take a ride!")
            end
            logContent:SetHeight(100)
            logContent.emptyText:Show()
        elseif logContent.emptyText then
            logContent.emptyText:Hide()
        end
    end

    -- ===== Refresh all data =====
    local function RefreshUI()
        if not MountTrackerDB then return end
        local db = MountTrackerDB

        distCard:SetData("Total Distance", MT:FormatDistance(db.totalDistance), COLORS.accent)
        ridesCard:SetData("Total Rides", tostring(db.totalRides), COLORS.gold)
        timeCard:SetData("Total Time", MT:FormatDuration(db.totalTime), COLORS.positive)

        sessionValue:SetText(string.format("%s  •  %d rides  •  %s",
            MT:FormatDistance(MT.session.totalDistance),
            MT.session.totalRides,
            MT:FormatDuration(MT.session.totalTime)
        ))

        local ok, err = pcall(PopulateLeaderboard)
        if not ok then print("|cff00ccff[MountTracker]|r Leaderboard error: " .. tostring(err)) end

        local ok2, err2 = pcall(PopulateLog)
        if not ok2 then print("|cff00ccff[MountTracker]|r Log error: " .. tostring(err2)) end
    end

    f:SetScript("OnShow", function()
        RefreshUI()
    end)

    -- Live update while visible and tracking
    local refreshAcc = 0
    f:SetScript("OnUpdate", function(self, elapsed)
        if not self:IsShown() then return end
        refreshAcc = refreshAcc + elapsed
        if refreshAcc >= 1.0 then
            refreshAcc = 0
            if MT.isTracking then
                local db = MountTrackerDB
                local liveSessionDist = MT.session.totalDistance + MT.rideDistance
                local liveSessionTime = MT.session.totalTime + (GetTime() - (MT.rideStartTime or GetTime()))

                sessionValue:SetText(string.format("%s  •  %d rides  •  %s",
                    MT:FormatDistance(liveSessionDist),
                    MT.session.totalRides,
                    MT:FormatDuration(liveSessionTime)
                ))

                distCard:SetData("Total Distance",
                    MT:FormatDistance(db.totalDistance + MT.rideDistance), COLORS.accent)
                timeCard:SetData("Total Time",
                    MT:FormatDuration(db.totalTime + (GetTime() - (MT.rideStartTime or GetTime()))), COLORS.positive)
            end
        end
    end)

    f.RefreshUI = RefreshUI
    SetTab("leaderboard")
    f:Hide()

    return f
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

function MT:ToggleUI()
    if not mainFrame then
        mainFrame = CreateMainFrame()
    end
    if mainFrame:IsShown() then
        mainFrame:Hide()
    else
        mainFrame:Show()
    end
end

function MT:OnRideComplete()
    if mainFrame and mainFrame:IsShown() then
        mainFrame.RefreshUI()
    end
end

----------------------------------------------------------------------
-- Create minimap button on load
----------------------------------------------------------------------
local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        CreateMinimapButton()
        self:UnregisterEvent("PLAYER_LOGIN")
    end
end)
