local addonName, ns = ...
local Core = ns.Core
ns.Band = bit.band
local containers = C_Container
local characterBank = Enum.BankType.Character
local events = CreateFrame("Frame")
local bankOpen, job, panel, initialized = false, nil, nil, false
local elapsed = 0
local status = "Arrange your bags, then click Save layout."
local statusDetails = {}

local function address(bag, slot) return Core.Address(bag, slot) end
local function location(bag, slot) return ItemLocation:CreateFromBagAndSlot(bag, slot) end
local function getInfo(link)
    local fn = C_Item and C_Item.GetItemInfo or GetItemInfo
    return fn(link)
end
local function familyOf(link)
    local fn = C_Item and C_Item.GetItemFamily or GetItemFamily
    return fn and fn(link) or 0
end
local function bagIDs()
    local result = {0, 1, 2, 3, 4}
    local reagent = Enum.BagIndex and Enum.BagIndex.ReagentBag
    if reagent and reagent > 4 and containers.GetContainerNumSlots(reagent) > 0 then
        result[#result + 1] = reagent
    end
    return result
end
local function usableBank()
    return bankOpen and C_Bank and C_Bank.CanUseBank(characterBank)
end
local function bankIDs()
    if not usableBank() then return {} end
    local result = C_Bank.FetchPurchasedBankTabIDs(characterBank) or {}
    table.sort(result)
    return result
end
local function readItem(bag, slot)
    local info = containers.GetContainerItemInfo(bag, slot)
    if not info then return nil end
    local link = info.hyperlink or containers.GetContainerItemLink(bag, slot)
    local key = Core.ItemKey(link)
    if not key then return nil, "Item details are still loading. Try again in a moment." end
    local _, _, _, _, _, _, _, stack = getInfo(link)
    if not stack then return nil, "Item details are still loading. Try again in a moment." end
    local loc = location(bag, slot)
    local guid = C_Item and C_Item.GetItemGUID and C_Item.GetItemGUID(loc)
    return {
        key = key, itemID = info.itemID, link = link, count = info.stackCount,
        locked = info.isLocked, maxStack = stack, family = familyOf(link) or 0,
        guid = guid, icon = info.iconFileID,
    }
end
local function readState(includeBank)
    local state, configs = {}, {}
    local function scan(bag, bank)
        local size = containers.GetContainerNumSlots(bag)
        local _, family = containers.GetContainerNumFreeSlots(bag)
        family = family or 0
        if not bank then configs[bag] = {size = size, family = family} end
        for slot = 1, size do
            local item, err = readItem(bag, slot)
            if err then return err end
            if item then
                if item.locked then return "An item is busy. Wait a moment and try again." end
                if not bank and includeBank then
                    item.bankAllowed = C_Bank.IsItemAllowedInBankType(characterBank, location(bag, slot))
                end
            end
            state[#state + 1] = {
                address = address(bag, slot), bag = bag, slot = slot,
                bank = bank, family = family, item = item,
            }
        end
    end
    for _, bag in ipairs(bagIDs()) do
        local err = scan(bag, false)
        if err then return nil, err end
    end
    if includeBank then
        local ids = bankIDs()
        if #ids == 0 then return nil, "Your personal bank is not available. Open it at a banker." end
        for _, bag in ipairs(ids) do
            local err = scan(bag, true)
            if err then return nil, err end
        end
    end
    return state, configs
end

local refresh
local function setStatus(message, details)
    status = message
    statusDetails = details or {}
    if panel then panel.status:SetText(message) end
end
local function stop(message)
    job = nil
    setStatus(message or "Stopped. You can run Restore again to continue.")
    if refresh then refresh() end
end
local function requireIdle()
    if job then setStatus("A transfer is running. Click Stop first."); return false end
    if InCombatLockdown() then setStatus("Wait until combat ends."); return false end
    if GetCursorInfo() then setStatus("Put down the item on your cursor first."); return false end
    return true
end
local function save()
    if not requireIdle() then return end
    local state, configs = readState(false)
    if not state then setStatus(configs); return end
    local old = LakoBagRestoreDB.snapshot
    local keep = {}
    if old then
        for _, entry in ipairs(old.entries) do if entry.keep then keep[entry.key] = true end end
    end
    local selected = Core.SelectSaveSlots(state, LakoBagRestoreDB.saveSlotCount, LakoBagRestoreDB.saveFromBottom)
    local snapshot = {version = 1, configs = configs, entries = {}, saved = date("%Y-%m-%d %H:%M"),
        selectedSlots = #selected, fromBottom = LakoBagRestoreDB.saveFromBottom and true or false}
    for _, slot in ipairs(selected) do
        if slot.item then
            local entry = Core.Copy(slot.item)
            entry.address, entry.bag, entry.slot = slot.address, slot.bag, slot.slot
            entry.keep = keep[entry.key] or entry.itemID == 6948 or false
            snapshot.entries[#snapshot.entries + 1] = entry
        end
    end
    if #snapshot.entries == 0 then setStatus("No items in the selected slots. Existing layout kept."); return end
    LakoBagRestoreDB.previous = old
    LakoBagRestoreDB.snapshot = snapshot
    setStatus("Saved " .. #snapshot.entries .. " stacks. Tick Keep for items needed while farming.")
    refresh()
end
local function undo()
    if not requireIdle() then return end
    if not LakoBagRestoreDB.previous then setStatus("There is no previous layout."); return end
    LakoBagRestoreDB.snapshot, LakoBagRestoreDB.previous = LakoBagRestoreDB.previous, LakoBagRestoreDB.snapshot
    setStatus("Previous saved layout selected.")
    refresh()
end
local function validateBags(snapshot, configs)
    for bag, config in pairs(snapshot.configs) do
        local current = configs[bag]
        if not current or current.size ~= config.size or current.family ~= config.family then
            return false
        end
    end
    for bag, config in pairs(configs) do
        local saved = snapshot.configs[bag]
        if config.size > 0 and not saved then return false end
    end
    return true
end
local function start(mode)
    if not requireIdle() then return end
    local snapshot = LakoBagRestoreDB.snapshot
    if not snapshot then setStatus("Save a layout first."); return end
    if not usableBank() then setStatus("Open your personal bank at a banker first."); return end
    local state, configs = readState(true)
    if not state then setStatus(configs); return end
    if mode == "restore" and not validateBags(snapshot, configs) then
        setStatus("Your bag sizes or types changed. Re-equip the original bags, or save a new layout.")
        return
    end
    local plan = mode == "bank" and Core.Deposit(snapshot, state) or Core.Restore(snapshot, state)
    if #plan.actions == 0 then
        setStatus(#plan.issues == 0 and "Everything is already in place."
            or "No moves possible. Hover here for details.", plan.issues)
        return
    end
    local slots = {}
    for _, slot in ipairs(state) do slots[slot.address] = slot end
    job = {mode = mode, plan = plan, index = 1, slots = slots, lastMove = GetTime(), pending = nil}
    setStatus((mode == "bank" and "Banking" or "Restoring") .. " 0/" .. #plan.actions .. " moves...")
    refresh()
end

local function finish()
    local completed = job
    job = nil
    local issues = completed.plan.issues
    local message
    if #issues > 0 then
        message = "Finished available moves; " .. #issues .. " issue(s). Hover here for details."
    elseif completed.mode == "bank" then
        message = "Saved items banked. Your layout is ready to restore after farming."
    else
        message = "Saved items and stack sizes restored to their original bag slots."
    end
    setStatus(message, issues)
    refresh()
end

local function actionItems(action)
    local a, b = job.slots[action.source], job.slots[action.target]
    local source, sourceError = readItem(a.bag, a.slot)
    local target, targetError = readItem(b.bag, b.slot)
    return source, target, sourceError or targetError
end
local function tick()
    if not job then return end
    if InCombatLockdown() then stop("Stopped because combat started. Run the transfer again after combat."); return end
    if not usableBank() then stop("Stopped because the bank closed."); return end
    local action = job.plan.actions[job.index]
    if not action then finish(); return end
    local now = GetTime()
    local source, target, err = actionItems(action)
    if job.pending then
        if not err and now - job.pending >= 0.25 and not (source and source.locked)
            and not (target and target.locked) and Core.SameItem(source, action.afterSource)
            and Core.SameItem(target, action.afterTarget) then
            job.index = job.index + 1
            job.pending, job.lastMove = nil, now
            setStatus((job.mode == "bank" and "Banking " or "Restoring ")
                .. (job.index - 1) .. "/" .. #job.plan.actions .. " moves...")
        elseif now - job.pending > 6 then
            stop("Transfer was not confirmed. Check your bags, then run it again.")
        end
        return
    end
    if GetCursorInfo() then stop("Stopped: an item is on your cursor. Put it down, then try again."); return end
    if err or (source and source.locked) or (target and target.locked) then
        if now - job.lastMove > 6 then stop(err or "An item stayed locked. Try again after it unlocks.") end
        return
    end
    if not Core.SameItem(source, action.beforeSource) or not Core.SameItem(target, action.beforeTarget) then
        stop("Your inventory changed during the transfer. Disable automatic sorting, then try again.")
        return
    end
    local a, b = job.slots[action.source], job.slots[action.target]
    job.pending = now
    -- This cursor transaction is synchronous: ownership never extends across a
    -- timer/event. ClearCursor returns an unplaced item; nothing is destroyed.
    local ok, failure = pcall(function()
        if action.amount < source.count then
            containers.SplitContainerItem(a.bag, a.slot, action.amount)
        else
            containers.PickupContainerItem(a.bag, a.slot)
        end
        if not GetCursorInfo() then error("The game did not pick up the item.") end
        containers.PickupContainerItem(b.bag, b.slot)
        if action.swap and GetCursorInfo() then containers.PickupContainerItem(a.bag, a.slot) end
        if GetCursorInfo() then
            ClearCursor()
            error("The game refused the destination slot.")
        end
    end)
    if not ok then
        -- Only this synchronous transaction could have put an item here.
        if GetCursorInfo() then ClearCursor() end
        stop("Transfer stopped: " .. tostring(failure))
    end
end

local function createPanel()
    local Style = ns.Style
    local f = CreateFrame("Frame", "LakoBagRestoreFrame", UIParent, "BackdropTemplate")
    panel = f
    f:SetSize(680, 538)
    f:SetPoint("CENTER", 0, 0)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint()
        LakoBagRestoreDB.position = {point, relativePoint, x, y}
    end)
    Style.Panel(f, true)
    -- EUI's title strip is 25px high; use the same vertical center for both.
    local title = Style.Font(f, "GameFontNormalLarge", "LakoBagRestore")
    title:SetPoint("LEFT", f, "TOPLEFT", 16, -12.5)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetSize(25, 25)
    close:SetPoint("RIGHT", f, "TOPRIGHT", -4, -12.5)
    Style.Close(close)

    local sidebar = CreateFrame("Frame", nil, f, "BackdropTemplate")
    sidebar:SetPoint("TOPLEFT", 12, -46)
    sidebar:SetPoint("BOTTOMLEFT", 12, 16)
    sidebar:SetWidth(150)
    Style.Panel(sidebar)
    -- Text belongs to its panel so the child's themed background cannot cover it.
    local actionLabel = Style.Font(sidebar, nil, "BAG LAYOUT", true)
    actionLabel:SetPoint("TOPLEFT", 12, -14)
    local function action(text, y, callback)
        local b = Style.Button(f, text, 126, 30, callback)
        b:SetPoint("TOPLEFT", 24, y)
        return b
    end
    f.save = action("Save layout", -84, save)
    f.bank = action("Put in Bank", -124, function() start("bank") end)
    f.restore = action("Restore Inventory", -164, function() start("restore") end)
    f.stop = action("Stop transfer", -204, function() stop("Stopped. Run the transfer again to continue.") end)
    local countLabel = Style.Font(sidebar, nil, "Slots to save")
    countLabel:SetPoint("TOPLEFT", 12, -213)
    f.slotCount = Style.Input(sidebar, 126, 30)
    f.slotCount:SetPoint("TOPLEFT", 12, -236)
    f.slotCount:SetNumeric(true)
    f.slotCount:SetMaxLetters(4)
    f.slotCount:SetNumber(LakoBagRestoreDB.saveSlotCount or 0)
    f.slotCount:SetScript("OnTextChanged", function(self, userInput)
        if not userInput or job then return end
        local count = tonumber(self:GetText())
        if count and count >= 0 then LakoBagRestoreDB.saveSlotCount = math.floor(count) end
    end)
    f.slotCount:SetScript("OnEditFocusLost", function(self)
        self:SetNumber(LakoBagRestoreDB.saveSlotCount or 0)
    end)
    f.slotCount:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    f.slotCount:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local countHint = Style.Font(sidebar, nil, "0 = all slots", true)
    countHint:SetPoint("TOPLEFT", 12, -274)
    f.fromBottom = Style.Checkbox(sidebar)
    f.fromBottom:SetPoint("TOPLEFT", 12, -303)
    f.fromBottom:SetScript("OnClick", function(self)
        if not job then LakoBagRestoreDB.saveFromBottom = self:GetChecked() and true or false end
    end)
    local bottomLabel = Style.Font(sidebar, nil, "Count from bottom")
    bottomLabel:SetPoint("LEFT", f.fromBottom, "RIGHT", 7, 0)
    bottomLabel:SetWidth(100)
    f.undo = Style.Button(f, "Previous layout", 126, 28, undo)
    f.undo:SetPoint("BOTTOMLEFT", 24, 28)

    local summaryBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
    summaryBox:SetPoint("TOPLEFT", 176, -46)
    summaryBox:SetPoint("TOPRIGHT", -14, -46)
    summaryBox:SetHeight(58)
    Style.Panel(summaryBox)
    f.summary = Style.Font(summaryBox, nil, nil)
    f.summary:SetPoint("TOPLEFT", 12, -13)
    f.summary:SetWidth(452)
    f.summary:SetHeight(32)
    local heading = Style.Font(f, nil, "KEEP        SAVED ITEM", true)
    heading:SetPoint("TOPLEFT", 186, -117)
    local quantity = Style.Font(f, nil, "QTY", true)
    quantity:SetPoint("TOPLEFT", 526, -117)
    local slot = Style.Font(f, nil, "BAG / SLOT", true)
    slot:SetPoint("TOPRIGHT", -38, -117)

    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 180, -139)
    scroll:SetPoint("BOTTOMRIGHT", -36, 84)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(454, 1)
    scroll:SetScrollChild(content)
    Style.Scroll(scroll.ScrollBar)
    f.content, f.rows = content, {}
    f.status = Style.Font(f, nil, status, true)
    f.status:SetPoint("BOTTOMLEFT", 188, 23)
    f.status:SetWidth(452)
    f.status:SetHeight(43)
    local feedback = CreateFrame("Frame", nil, f)
    feedback:SetAllPoints(f.status)
    feedback:EnableMouse(true)
    feedback:SetScript("OnEnter", function(self)
        if #statusDetails == 0 then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Transfer details")
        for _, detail in ipairs(statusDetails) do GameTooltip:AddLine(detail, 1, 0.85, 0.7, true) end
        GameTooltip:Show()
    end)
    feedback:SetScript("OnLeave", function() GameTooltip:Hide() end)
    table.insert(UISpecialFrames, "LakoBagRestoreFrame")
    local pos = LakoBagRestoreDB.position
    if pos then f:ClearAllPoints(); f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) end
    f:Hide()
end
refresh = function()
    if not panel then return end
    local snapshot = LakoBagRestoreDB.snapshot
    panel.save:SetEnabled(not job)
    panel.bank:SetEnabled(not job and snapshot ~= nil and usableBank())
    panel.restore:SetEnabled(not job and snapshot ~= nil and usableBank())
    panel.stop:SetEnabled(job ~= nil)
    panel.undo:SetEnabled(not job and LakoBagRestoreDB.previous ~= nil)
    panel.slotCount:EnableMouse(not job)
    if job then panel.slotCount:ClearFocus() end
    if not panel.slotCount:HasFocus() then panel.slotCount:SetNumber(LakoBagRestoreDB.saveSlotCount or 0) end
    panel.fromBottom:SetEnabled(not job)
    panel.fromBottom:SetChecked(LakoBagRestoreDB.saveFromBottom or false)
    panel.summary:SetText(snapshot and ("Saved " .. snapshot.saved .. "  |  " .. #snapshot.entries
        .. " stacks\n" .. (snapshot.selectedSlots and (snapshot.selectedSlots .. " slots from "
            .. (snapshot.fromBottom and "bottom" or "top") .. ". ") or "")
        .. "Checked Keep items stay in bags.") or "No layout saved yet.")
    for _, row in ipairs(panel.rows) do row:Hide() end
    if not snapshot then panel.content:SetHeight(1); return end
    panel.content:SetHeight(math.max(1, #snapshot.entries * 34))
    for index, entry in ipairs(snapshot.entries) do
        local row = panel.rows[index]
        if not row then
            row = CreateFrame("Frame", nil, panel.content)
            panel.rows[index] = row
            row:SetSize(454, 34)
            row:SetPoint("TOPLEFT", 0, -(index - 1) * 34)
            if index % 2 == 0 then
                local stripe = row:CreateTexture(nil, "BACKGROUND")
                stripe:SetAllPoints()
                stripe:SetColorTexture(1, 1, 1, 0.025)
            end
            row.keep = ns.Style.Checkbox(row)
            row.keep:SetPoint("LEFT", 10, 0)
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(26, 26)
            row.icon:SetPoint("LEFT", 40, 0)
            ns.Style.Icon(row.icon)
            row.label = ns.Style.Font(row)
            row.label:SetPoint("LEFT", 74, 0)
            row.label:SetWidth(262)
            row.quantity = ns.Style.Font(row)
            row.quantity:SetPoint("LEFT", 346, 0)
            row.quantity:SetWidth(30)
            row.quantity:SetJustifyH("CENTER")
            row.slotLabel = ns.Style.Font(row, nil, nil, true)
            row.slotLabel:SetPoint("RIGHT", -2, 0)
            row:EnableMouse(true)
            row:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(self.entry.link)
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)
            row.keep:SetScript("OnClick", function(self)
                if job then return end
                local checked = self:GetChecked() and true or false
                for _, other in ipairs(LakoBagRestoreDB.snapshot.entries) do
                    if other.key == self:GetParent().entry.key then other.keep = checked end
                end
                refresh()
            end)
        end
        row.entry = entry
        row.keep:SetChecked(entry.keep)
        row.keep:SetEnabled(not job)
        row.icon:SetTexture(entry.icon)
        row.label:SetText(entry.link)
        row.quantity:SetText(entry.count)
        row.slotLabel:SetText(entry.bag .. " / " .. entry.slot)
        row:Show()
    end
end
local function show()
    if not panel then createPanel() end
    refresh()
    panel:Show()
end
local function togglePanel()
    if panel and panel:IsShown() then panel:Hide() else show() end
end
local function initializeUI()
    ns.Style.Initialize()
    ns.BankButton.Initialize(togglePanel)
end
local function debugReport()
    -- Diagnostic output is opt-in only; normal addon actions never print.
    local function debugPrint(message)
        DEFAULT_CHAT_FRAME:AddMessage("|cffed655bLakoBagRestore:|r " .. message)
    end
    local version, build, _, interface = GetBuildInfo()
    debugPrint("v1.0.8; client " .. version .. " (" .. build .. "); interface " .. interface)
    debugPrint("Bank event=" .. tostring(bankOpen) .. "; usable=" .. tostring(usableBank()))
    local ids = bankIDs()
    debugPrint("Personal bank containers: " .. table.concat(ids, ", "))
    for _, bag in ipairs(ids) do debugPrint("Container " .. bag .. ": " .. containers.GetContainerNumSlots(bag) .. " slots") end
    debugPrint("Saved layout=" .. tostring(LakoBagRestoreDB.snapshot ~= nil) .. "; transfer=" .. tostring(job ~= nil))
end

SLASH_LAKOBAGRESTORE1, SLASH_LAKOBAGRESTORE2 = "/lb", "/lakobagrestore"
SlashCmdList.LAKOBAGRESTORE = function(text)
    if not initialized then return end
    local cmd = (text or ""):lower():match("^%s*(%S*)")
    if cmd == "save" then save()
    elseif cmd == "bank" then start("bank")
    elseif cmd == "restore" then start("restore")
    elseif cmd == "stop" then stop("Stopped. Run the transfer again to continue.")
    elseif cmd == "undo" then undo()
    elseif cmd == "debug" then debugReport()
    elseif cmd == "" then
        togglePanel()
    else setStatus("/lb: window | save | bank | restore | stop | undo | debug") end
end
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("BANKFRAME_OPENED")
events:RegisterEvent("BANKFRAME_CLOSED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name == addonName then
        LakoBagRestoreDB = LakoBagRestoreDB or {}
        initialized = true
        initializeUI()
    elseif initialized and (event == "PLAYER_LOGIN" or event == "ADDON_LOADED") then
        initializeUI()
    elseif event == "BANKFRAME_OPENED" and initialized then
        bankOpen = true
        -- The addon uses the bank interaction event, not BankFrame:IsShown();
        -- bag addons often hide Blizzard's bank while the banker is still open.
        -- Refresh banking controls without opening the window. Opening is an
        -- explicit action through the bank shortcut or /lb.
        refresh()
    elseif event == "BANKFRAME_CLOSED" then
        bankOpen = false
        if job then stop("Stopped because the bank closed.") end
        if panel then panel:Hide() end
    elseif event == "PLAYER_REGEN_DISABLED" and job then
        stop("Stopped because combat started. Run the transfer again after combat.")
    end
end)
events:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < 0.1 then return end
    elapsed = 0
    tick()
end)
