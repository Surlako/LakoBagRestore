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
    -- Reagent storage is outside this addon's saved/managed inventory.
    return {0, 1, 2, 3, 4}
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
local requestedItems = {}
local function requestItem(id)
    if not id or not (C_Item and C_Item.RequestLoadItemDataByID) then return end
    local now = GetTime()
    if not requestedItems[id] or now - requestedItems[id] >= 1 then
        requestedItems[id] = now
        C_Item.RequestLoadItemDataByID(id)
    end
end
local function readItem(bag, slot, hints)
    local info = containers.GetContainerItemInfo(bag, slot)
    if not info then return nil end
    local link = info.hyperlink or (containers.GetContainerItemLink and containers.GetContainerItemLink(bag, slot))
    local key = Core.ItemKey(link)
    local loc = location(bag, slot)
    local stack = C_Item and C_Item.GetItemMaxStackSize and C_Item.GetItemMaxStackSize(loc)
    if not stack or stack < 1 then
        local _, _, _, _, _, _, _, cachedStack = getInfo(link or info.itemID)
        stack = cachedStack
    end
    local hint = key and hints and hints[key]
    if (not stack or stack < 1) and hint then stack = hint.maxStack end
    local unloaded = not key or not stack or stack < 1
    if unloaded then requestItem(info.itemID) end
    local guid = C_Item and C_Item.GetItemGUID and C_Item.GetItemGUID(loc)
    return {
        -- Unknown, unrelated items remain occupied slots; never pretend they're
        -- empty or guess their enchant/suffix identity from the itemID.
        key = key or ("unloaded:" .. bag .. ":" .. slot .. ":" .. tostring(info.itemID)),
        itemID = info.itemID, link = link or ("[Item " .. tostring(info.itemID) .. "]"), count = info.stackCount,
        locked = info.isLocked, maxStack = math.max(stack or info.stackCount, info.stackCount),
        family = hint and hint.family or (link and familyOf(link)) or 0,
        guid = guid, icon = info.iconFileID, unloaded = unloaded,
    }
end
local function readState(includeBank, hints, neededIDs)
    local state, configs = {}, {}
    local cachePending = false
    local function scan(bag, bank)
        local size = containers.GetContainerNumSlots(bag)
        local _, family = containers.GetContainerNumFreeSlots(bag)
        family = family or 0
        if not bank then configs[bag] = {size = size, family = family} end
        for slot = 1, size do
            local item, err = readItem(bag, slot, hints)
            if err then return err end
            if item then
                if item.unloaded and neededIDs and neededIDs[item.itemID] then cachePending = true end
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
    if cachePending then return nil, "Loading item data...", true end
    return state, configs
end

local refresh, refreshLayoutList, openLayoutDialog
local function currentLayout() return ns.Layouts.Active(LakoBagRestoreDB) end
local function syncBaganator()
    if not job then ns.BankButton.SyncIgnoredSlots(currentLayout()) end
end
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
    local old = currentLayout().snapshot
    local keep = {}
    if old then
        for _, entry in ipairs(old.entries) do if entry.keep then keep[entry.key] = true end end
    end
    local selected = Core.SelectSaveSlots(state, currentLayout().saveSlotCount, currentLayout().saveFromBottom)
    local snapshot = {version = 1, configs = configs, entries = {}, saved = date("%Y-%m-%d %H:%M"),
        selectedSlots = #selected, slotLimit = currentLayout().saveSlotCount or 0,
        fromBottom = currentLayout().saveFromBottom and true or false}
    for _, slot in ipairs(selected) do
        if slot.item then
            if slot.item.unloaded then setStatus("Loading selected item details. Try Save layout again in a moment."); return end
            local entry = Core.Copy(slot.item)
            entry.address, entry.bag, entry.slot = slot.address, slot.bag, slot.slot
            entry.keep = keep[entry.key] or entry.itemID == 6948 or false
            snapshot.entries[#snapshot.entries + 1] = entry
        end
    end
    if #snapshot.entries == 0 then setStatus("No items in the selected slots. Existing layout kept."); return end
    currentLayout().previous = old
    currentLayout().snapshot = snapshot
    syncBaganator()
    setStatus("Saved " .. #snapshot.entries .. " stacks. Tick Keep for items needed while farming.")
    refresh()
end
local function undo()
    if not requireIdle() then return end
    if not currentLayout().previous then setStatus("There is no previous layout."); return end
    currentLayout().snapshot, currentLayout().previous = currentLayout().previous, currentLayout().snapshot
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
local function start(mode, loadingSince)
    if not requireIdle() then return end
    local snapshot
    if mode == "bank" then snapshot = ns.Layouts.DepositSnapshot(LakoBagRestoreDB)
    else snapshot = currentLayout().snapshot end
    if not snapshot then setStatus("Save a layout first."); return end
    if not usableBank() then setStatus("Open your personal bank at a banker first."); return end
    local hints, neededIDs = {}, {}
    for _, entry in ipairs(snapshot.entries) do
        hints[entry.key] = entry
        if entry.itemID then neededIDs[entry.itemID] = true end
    end
    local state, configs, waiting = readState(true, hints, neededIDs)
    if not state then
        if waiting then
            job = {loading = true, mode = mode, loadingSince = loadingSince or GetTime(), retryAt = GetTime() + 0.25}
            setStatus("Loading item data... The transfer will start automatically.")
            refresh()
        else setStatus(configs) end
        return
    end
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
    if job.loading then
        if GetTime() - job.loadingSince > 12 then
            stop("Some item details could not be loaded. Open your bags and try the transfer again.")
        elseif GetTime() >= job.retryAt then
            local mode, since = job.mode, job.loadingSince
            job = nil
            start(mode, since)
            if not job then refresh() end
        end
        return
    end
    local action = job.plan.actions[job.index]
    if not action then finish(); return end
    local now = GetTime()
    local source, target, err = actionItems(action)
    if job.pending then
        if not err and not (source and source.locked)
            and not (target and target.locked) and Core.SameItem(source, action.afterSource)
            and Core.SameItem(target, action.afterTarget) then
            job.index = job.index + 1
            job.pending, job.lastMove = nil, now
            setStatus((job.mode == "bank" and "Banking " or "Restoring ")
                .. (job.index - 1) .. "/" .. #job.plan.actions .. " moves...")
            -- Send the next move as soon as the previous result is confirmed.
            -- The next result is still checked on a later update, never in a burst.
            return tick()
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

local function selectLayout(id)
    if job then setStatus("Stop the transfer before switching layouts."); return end
    if panel then panel.slotCount:ClearFocus() end
    local layout, err = ns.Layouts.Select(LakoBagRestoreDB, id)
    if not layout then setStatus(err); return end
    syncBaganator()
    setStatus("Selected " .. layout.name .. ".")
    refresh()
end

openLayoutDialog = function(mode)
    if job then setStatus("Stop the transfer before editing layouts."); return end
    panel.slotCount:ClearFocus()
    local Style = ns.Style
    local dialog = panel.layoutDialog
    if not dialog then
        dialog = CreateFrame("Frame", "LakoBagRestoreLayoutDialog", panel, "BackdropTemplate")
        panel.layoutDialog = dialog
        dialog:SetSize(380, 202)
        dialog:SetPoint("CENTER")
        dialog:SetFrameStrata("FULLSCREEN_DIALOG")
        dialog:SetFrameLevel(panel:GetFrameLevel() + 30)
        dialog:EnableMouse(true)
        Style.Dialog(dialog)
        local overlay = CreateFrame("Frame", nil, panel)
        overlay:SetAllPoints(panel)
        overlay:SetFrameStrata("FULLSCREEN_DIALOG")
        overlay:SetFrameLevel(panel:GetFrameLevel() + 20)
        overlay:EnableMouse(true)
        local shade = overlay:CreateTexture(nil, "BACKGROUND")
        shade:SetAllPoints()
        shade:SetColorTexture(0, 0, 0, 0.55)
        overlay:Hide()
        dialog.overlay = overlay
        dialog.title = Style.Font(dialog, "GameFontNormalLarge")
        dialog.title:SetPoint("LEFT", dialog, "TOPLEFT", 16, -17)
        dialog.input = Style.Input(dialog, 348, 30)
        dialog.input:SetPoint("TOPLEFT", 16, -54)
        dialog.input:SetMaxLetters(32)
        dialog.message = Style.Font(dialog, nil, nil, true)
        dialog.message:SetPoint("TOPLEFT", 16, -94)
        dialog.message:SetSize(348, 48)
        dialog.message:SetJustifyV("TOP")
        local function accept()
            if job then dialog.message:SetText("Stop the transfer first."); return end
            local layout, err
            if dialog.mode == "new" then
                layout, err = ns.Layouts.Create(LakoBagRestoreDB, dialog.input:GetText())
            elseif dialog.mode == "rename" then
                layout, err = ns.Layouts.Rename(LakoBagRestoreDB, dialog.layoutID, dialog.input:GetText())
            else
                layout, err = ns.Layouts.Delete(LakoBagRestoreDB, dialog.layoutID)
            end
            if not layout then dialog.message:SetText(err); return end
            local kind = dialog.mode
            if kind ~= "rename" then syncBaganator() end
            dialog.input:ClearFocus()
            dialog:Hide()
            if kind == "new" then
                setStatus("Created " .. layout.name .. ". Click Save layout to capture your bags.")
            elseif kind == "rename" then setStatus("Renamed layout to " .. layout.name .. ".")
            else setStatus("Deleted " .. layout.name .. ". Use /lb undelete to recover it.") end
            refresh()
        end
        dialog.confirm = Style.Button(dialog, "Create", 100, 28, accept)
        dialog.confirm:SetPoint("BOTTOMRIGHT", -128, 16)
        dialog.cancel = Style.Button(dialog, "Cancel", 100, 28, function()
            dialog.input:ClearFocus()
            dialog:Hide()
        end)
        dialog.cancel:SetPoint("BOTTOMRIGHT", -16, 16)
        dialog.input:SetScript("OnEnterPressed", accept)
        dialog.input:SetScript("OnEscapePressed", function(self) self:ClearFocus(); dialog:Hide() end)
        dialog:SetScript("OnShow", function(self) self.overlay:Show() end)
        dialog:SetScript("OnHide", function(self) self.input:ClearFocus(); self.overlay:Hide() end)
        table.insert(UISpecialFrames, "LakoBagRestoreLayoutDialog")
        dialog:Hide()
    end
    local layout = currentLayout()
    dialog.mode, dialog.layoutID = mode, layout.id
    dialog.title:SetText(mode == "new" and "New layout" or mode == "rename" and "Rename layout" or "Delete layout")
    dialog.confirm:SetText(mode == "new" and "Create" or mode == "rename" and "Rename" or "Delete")
    if mode == "delete" then
        dialog:SetHeight(156)
        dialog.message:ClearAllPoints()
        dialog.message:SetPoint("TOPLEFT", 16, -54)
        dialog.message:SetHeight(42)
        dialog.input:ClearFocus()
        dialog.input:Hide()
        dialog.message:SetText("Delete \"" .. layout.name .. "\"?\nYour other layouts will be kept.")
    else
        dialog:SetHeight(202)
        dialog.message:ClearAllPoints()
        dialog.message:SetPoint("TOPLEFT", 16, -94)
        dialog.message:SetHeight(48)
        dialog.input:Show()
        dialog.input:SetText(mode == "new" and ns.Layouts.DefaultName(LakoBagRestoreDB) or layout.name)
        dialog.message:SetText(mode == "new" and "Create a layout, then click Save layout to capture your bags."
            or "Enter a unique layout name.")
    end
    dialog:Show()
    if mode ~= "delete" then dialog.input:SetFocus(); dialog.input:HighlightText() end
end

refreshLayoutList = function()
    local active = currentLayout()
    panel.rename:SetEnabled(not job)
    panel.delete:SetEnabled(not job)
    panel.newLayout:SetEnabled(not job)
    for _, row in ipairs(panel.layoutRows) do row:Hide() end
    panel.layoutContent:SetHeight(math.max(1, #LakoBagRestoreDB.layouts * 34))
    for index, layout in ipairs(LakoBagRestoreDB.layouts) do
        local row = panel.layoutRows[index]
        if not row then
            row = ns.Style.Button(panel.layoutContent, "", 166, 30, function(self)
                selectLayout(self.layoutID)
            end)
            panel.layoutRows[index] = row
            row:SetPoint("TOPLEFT", 0, -(index - 1) * 34)
            local label = row:GetFontString()
            label:ClearAllPoints()
            label:SetPoint("LEFT", 10, 0)
            label:SetWidth(146)
            label:SetJustifyH("LEFT")
            row.selection = CreateFrame("Frame", nil, row)
            row.selection:SetPoint("TOPLEFT", 1, -1)
            row.selection:SetPoint("BOTTOMLEFT", 1, 1)
            row.selection:SetWidth(3)
            local accent = row.selection:CreateTexture(nil, "ARTWORK")
            accent:SetAllPoints()
            accent:SetColorTexture(0.35, 0.75, 0.83, 1)
            row:HookScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(self.layoutName)
                GameTooltip:AddLine(self.hasSnapshot and "Click to select this saved layout." or "Not saved yet. Select it, then click Save layout.", 1, 1, 1, true)
                GameTooltip:Show()
            end)
            row:HookScript("OnLeave", function() GameTooltip:Hide() end)
        end
        row.layoutID, row.layoutName, row.hasSnapshot = layout.id, layout.name, layout.snapshot ~= nil
        row:SetText(layout.name)
        row:SetEnabled(not job)
        if layout.id == active.id then row.selection:Show() else row.selection:Hide() end
        row:Show()
    end
end

local function createPanel()
    local Style = ns.Style
    local f = CreateFrame("Frame", "LakoBagRestoreFrame", UIParent, "BackdropTemplate")
    panel = f
    f:SetSize(900, 538)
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
    f.slotCount:SetNumber(currentLayout().saveSlotCount or 0)
    f.slotCount:SetScript("OnTextChanged", function(self, userInput)
        if not userInput or job then return end
        local count = tonumber(self:GetText())
        if count and count >= 0 then
            currentLayout().saveSlotCount = math.floor(count)
            syncBaganator()
        end
    end)
    f.slotCount:SetScript("OnEditFocusLost", function(self)
        self:SetNumber(currentLayout().saveSlotCount or 0)
    end)
    f.slotCount:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    f.slotCount:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local countHint = Style.Font(sidebar, nil, "0 = all slots", true)
    countHint:SetPoint("TOPLEFT", 12, -274)
    f.fromBottom = Style.Checkbox(sidebar)
    f.fromBottom:SetPoint("TOPLEFT", 12, -303)
    f.fromBottom:SetScript("OnClick", function(self)
        if not job then
            currentLayout().saveFromBottom = self:GetChecked() and true or false
            syncBaganator()
        end
    end)
    local bottomLabel = Style.Font(sidebar, nil, "Count from bottom")
    bottomLabel:SetPoint("LEFT", f.fromBottom, "RIGHT", 7, 0)
    bottomLabel:SetWidth(100)
    f.includeOthers = Style.Checkbox(sidebar)
    f.includeOthers:SetPoint("TOPLEFT", 12, -347)
    f.includeOthers:SetScript("OnClick", function(self)
        if job then return end
        currentLayout().includeOtherLayouts = self:GetChecked() and true or false
        refresh()
    end)
    f.includeOthers:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Include other layouts")
        GameTooltip:AddLine("Also bank items from your other saved layouts. Only the selected layout's Keep choices are respected.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.includeOthers:HookScript("OnLeave", function() GameTooltip:Hide() end)
    local includeLabel = Style.Font(sidebar, nil, "Include other\nlayouts")
    includeLabel:SetPoint("LEFT", f.includeOthers, "RIGHT", 7, 0)
    includeLabel:SetWidth(100)
    f.undo = Style.Button(f, "Previous layout", 126, 28, undo)
    f.undo:SetPoint("BOTTOMLEFT", 24, 28)

    local summaryBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
    summaryBox:SetPoint("TOPLEFT", 176, -46)
    summaryBox:SetPoint("TOPRIGHT", f, "TOPLEFT", 666, -46)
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
    slot:SetPoint("TOPRIGHT", f, "TOPLEFT", 642, -117)

    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 180, -139)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMLEFT", 644, 84)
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
    local layoutSidebar = CreateFrame("Frame", nil, f, "BackdropTemplate")
    layoutSidebar:SetPoint("TOPLEFT", 680, -46)
    layoutSidebar:SetPoint("BOTTOMRIGHT", -14, 16)
    Style.Panel(layoutSidebar)
    local layoutsTitle = Style.Font(layoutSidebar, nil, "SAVED LAYOUTS", true)
    layoutsTitle:SetPoint("TOPLEFT", 12, -14)
    f.rename = Style.Button(layoutSidebar, "Rename", 87, 28, function() openLayoutDialog("rename") end)
    f.rename:SetPoint("TOPLEFT", 12, -38)
    f.delete = Style.Button(layoutSidebar, "Delete", 87, 28, function() openLayoutDialog("delete") end)
    f.delete:SetPoint("TOPLEFT", 107, -38)
    f.newLayout = Style.Button(layoutSidebar, "New layout", 182, 28, function() openLayoutDialog("new") end)
    f.newLayout:SetPoint("BOTTOMLEFT", 12, 12)
    local layoutScroll = CreateFrame("ScrollFrame", nil, layoutSidebar, "UIPanelScrollFrameTemplate")
    layoutScroll:SetPoint("TOPLEFT", 12, -82)
    layoutScroll:SetPoint("BOTTOMRIGHT", -28, 54)
    local layoutContent = CreateFrame("Frame", nil, layoutScroll)
    layoutContent:SetSize(166, 1)
    layoutScroll:SetScrollChild(layoutContent)
    Style.Scroll(layoutScroll.ScrollBar)
    f.layoutContent, f.layoutRows = layoutContent, {}
    f:SetScript("OnHide", function(self)
        if self.layoutDialog then self.layoutDialog:Hide() end
    end)
    table.insert(UISpecialFrames, "LakoBagRestoreFrame")
    local pos = LakoBagRestoreDB.position
    if pos then f:ClearAllPoints(); f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) end
    f:Hide()
end
refresh = function()
    if not panel then return end
    local snapshot = currentLayout().snapshot
    refreshLayoutList()
    panel.save:SetEnabled(not job)
    panel.bank:SetEnabled(not job and ns.Layouts.DepositSnapshot(LakoBagRestoreDB) ~= nil and usableBank())
    panel.restore:SetEnabled(not job and snapshot ~= nil and usableBank())
    panel.stop:SetEnabled(job ~= nil)
    panel.undo:SetEnabled(not job and currentLayout().previous ~= nil)
    panel.slotCount:EnableMouse(not job)
    if job then panel.slotCount:ClearFocus() end
    if not panel.slotCount:HasFocus() then panel.slotCount:SetNumber(currentLayout().saveSlotCount or 0) end
    panel.fromBottom:SetEnabled(not job)
    panel.fromBottom:SetChecked(currentLayout().saveFromBottom or false)
    panel.includeOthers:SetEnabled(not job)
    panel.includeOthers:SetChecked(currentLayout().includeOtherLayouts or false)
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
                for _, other in ipairs(currentLayout().snapshot.entries) do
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
    debugPrint("v1.1.4; client " .. version .. " (" .. build .. "); interface " .. interface)
    debugPrint("Bank event=" .. tostring(bankOpen) .. "; usable=" .. tostring(usableBank()))
    local ids = bankIDs()
    debugPrint("Personal bank containers: " .. table.concat(ids, ", "))
    for _, bag in ipairs(ids) do debugPrint("Container " .. bag .. ": " .. containers.GetContainerNumSlots(bag) .. " slots") end
    debugPrint("Saved layout=" .. tostring(currentLayout().snapshot ~= nil) .. "; transfer=" .. tostring(job ~= nil))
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
    elseif cmd == "undelete" then
        if job then setStatus("Stop the transfer before recovering a layout."); return end
        local layout, err = ns.Layouts.Undelete(LakoBagRestoreDB)
        if layout then syncBaganator() end
        setStatus(layout and ("Recovered " .. layout.name .. ".") or err)
        refresh()
    elseif cmd == "debug" then debugReport()
    elseif cmd == "" then
        togglePanel()
    else setStatus("/lb: window | save | bank | restore | stop | undo | undelete | debug") end
end
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("BANKFRAME_OPENED")
events:RegisterEvent("BANKFRAME_CLOSED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name == addonName then
        LakoBagRestoreDB = LakoBagRestoreDB or {}
        ns.Layouts.Initialize(LakoBagRestoreDB)
        initialized = true
        initializeUI()
        syncBaganator()
    elseif initialized and (event == "PLAYER_LOGIN" or event == "ADDON_LOADED") then
        initializeUI()
        if event == "PLAYER_LOGIN" or name == "Baganator" or name == "Syndicator" then syncBaganator() end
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
    if not job then elapsed = 0; return end
    elapsed = elapsed + delta
    if elapsed < 0.02 then return end
    elapsed = 0
    tick()
end)
