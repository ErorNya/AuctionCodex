-- Saved variables only become available at ADDON_LOADED. At this point no window has
-- been attached yet. Keep one set of engine listeners, controller events and skin hooks.
local F = ForeverFlip
local UI = F.UI
local windows = {}
local listeners = {}
for event, list in pairs(F.Engine.listeners) do
    listeners[event] = #list
end

function F.classicWindow(create)
    windows[#windows + 1] = create
end

function UI.common.askReload()
    local L = F.Locale.text
    if not (StaticPopupDialogs and StaticPopup_Show and ReloadUI) then
        F.Engine.notify(L("Applies after /reload"))
        return
    end
    StaticPopupDialogs.FOREVERFLIP_INTERFACE = {
        text = L("Interface saved for all Forever Flip windows. Reload now to apply it?"),
        button1 = L("Reload now"),
        button2 = L("Later"),
        OnAccept = function()
            ReloadUI()
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
    StaticPopup_Show("FOREVERFLIP_INTERFACE")
end

-- Save the choice immediately, but never interrupt a trade or scan by silently reloading.
function F.interfaceOptions(parent, button)
    local function sync()
        local classic = F.db.settings.classicUI == true
        UI.modernButton:SetEnabled(classic)
        UI.classicButton:SetEnabled(not classic)
        if UI.theme then
            UI.theme.variant(UI.modernButton, classic and "cell" or "cell-on", true)
            UI.theme.variant(UI.classicButton, classic and "cell-on" or "cell", true)
        end
    end
    local function selectStyle(classic)
        F.db.settings.classicUI = classic or nil
        sync()
        if classic == (UI.classic == true) then
            return
        end
        UI.common.askReload()
    end
    UI.modernButton = button(parent, "Modern", 90, function()
        selectStyle(false)
    end)
    UI.classicButton = button(parent, "Classic 3.5", 105, function()
        selectStyle(true)
    end)
    UI.modernButton:SetPoint("RIGHT", UI.classicButton, "LEFT", -4, 0)
    sync()
    return sync
end

function F.selectInterface()
    F.selectInterface, F.classicWindow = nil, nil
    if F.db.settings.classicUI ~= true then
        return
    end
    for event, count in pairs(listeners) do
        local list = F.Engine.listeners[event]
        for i = count, 1, -1 do
            table.remove(list, i)
        end
    end
    -- Keep the controller, skin hooks and item tooltip layout. Classic supplies
    -- its own colours, section contents and separators on the shared renderer.
    local keep = {
        pad = true,
        padWindow = true,
        padList = true,
        padBox = true,
        skin = true,
        tipRecorder = true,
        tipTextWidth = true,
        tipBlock = true,
        tipSkew = true,
        learnTipSkew = true,
        TIP_SKEW_MAX = true,
        TIP_WIDTH_MAX = true,
        -- Both interfaces buy from the same selected rule and quote.
        startMaterialRun = true,
        materialRunStep = true,
        materialRunCurrent = true,
        stopMaterialRun = true,
        craftStartRun = true,
        -- The material confirmation window is created by UIShopping and is
        -- shared by Modern and Classic. Keep its entry point when Classic
        -- trims the Modern-only UI functions.
        showMaterialPopup = true,
        refreshMaterialPopup = true,
        closeControl = true,
        -- Keep the shared item action so Classic detail panes can open the
        -- same shopping rule without sending the player through another tab.
        shopLink = true,
        openShopping = true,
        selectShopping = true,
        revealShoppingRow = true,
        buyShopping = true,
        createShoppingActions = true,
        refreshShoppingActions = true,
        purchaseSummary = true,
        quoteText = true,
        averageCost = true,
        saleLine = true,
        TIP_PAIR_GAP = true,
        -- The same code serves both windows: these read only shared state and helpers.
        common = true,
        slotName = true, -- the cheapest and dearest hours, as the Modern window names them
        applyPreset = true,
        buyState = true,
        selectDeal = true,
        allShows = true,
        allRoute = true,
        dealsForView = true,
        dealExpected = true,
        dealTotals = true,
        dealSure = true,
        dealSureText = true,
        sureText = true,
        qualityReason = true,
        noReliable = true,
        dailyCell = true,
        siteDemandNote = true,
        estimateLimits = true,
        sureLimitsText = true,
        shopWaitText = true,
        expectedLine = true,
        refreshRun = true,
        FALLBACK_TEXT = true,
        SELL_GAP = true,
        SELL_BOX_GAP = true,
        SELL_MIN_SPACE = true,
        STRATEGY_NOTE = true,
        statusTargets = true,
        hasStatusTargets = true,
        checkStatuses = true,
        checkBatch = true,
        captureOrder = true,
        batchRows = true,
        choiceLines = true,
        referenceRows = true,
        neverAuctioned = true,
        craftTooltip = true,
        cancelCapture = true,
        highlightBrowse = true,
        markRows = true,
        markOf = true,
        hideMarks = true,
        simpleScreen = true,
        tooltips = true,
        aimDisenchant = true,
        bidCheckResult = true,
        buyDeal = true,
        captureKey = true,
        checkBid = true,
        checkLines = true,
        checkSell = true,
        compactMoney = true,
        disenchantLow = true,
        duration = true,
        exitWhy = true,
        fitText = true,
        hoverOnly = true,
        keyName = true,
        BUTTON_HEIGHT = true,
        fitButton = true,
        keepLabelInside = true,
        labelWidth = true,
        loadSafety = true,
        mail = true,
        minimapWanted = true,
        noDisenchantText = true,
        onCapturedKey = true,
        openOptions = true,
        optionChecked = true,
        order = true,
        perDayText = true,
        placeTab = true,
        popup = true,
        quoteWhy = true,
        rateSource = true,
        refreshKeys = true,
        rivalLine = true,
        routeLabel = true,
        routeLines = true,
        saleEvidenceLine = true,
        sampleLine = true,
        sellCheckResult = true,
        sellStock = true,
        setBinding = true,
        sniperSummary = true,
        tabFirst = true,
        tabSlot = true,
        textWidth = true,
        tipPair = true,
        updateDisenchantButton = true,
        verdictReason = true,
        warningLines = true,
        confirmAdvisorDelete = true,
        advisorRightClick = true,
    }
    for k in pairs(UI) do
        if not keep[k] then
            UI[k] = nil
        end
    end
    UI.classic = true
    function UI.tipShow(tip)
        tip:Show()
    end
    for _, create in ipairs(windows) do
        create()
    end
end
