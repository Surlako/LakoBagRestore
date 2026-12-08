local addonName, ns = ...
local Core = ns.Core
ns.Band = bit.band
local containers = C_Container
local characterBank = Enum.BankType.Character
local events = CreateFrame("Frame")
local bankOpen, job, panel, initialized = false, nil, nil, false
local elapsed = 0
local status = "Arrange your bags, then click Save layout."

local function say(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cffed655bLakoBagRestore:|r " .. message)
end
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
local function setStatus(message)
    status = message
    if panel then panel.status:SetText(message) end
end
local function stop(message)
    job = nil
    setStatus(message or "Stopped. You can run Restore again to continue.")
    if message then say(message) end
    if refresh then refresh() end
end
local function requireIdle()
    if job then say("A transfer is running. Click Stop first."); return false end
    if InCombatLockdown() then say("Wait until combat ends."); return false end
    if GetCursorInfo() then say("Put down the item on your cursor first."); return false end
    return true
end
local function save()
    if not requireIdle() then return end
    local state, configs = readState(false)
    if not state then say(configs); return end
    local old = LakoBagRestoreDB.snapshot
    local keep = {}
    if old then
        for _, entry in ipairs(old.entries) do if entry.keep then keep[entry.key] = true end end
    end
    local snapshot = {version = 1, configs = configs, entries = {}, saved = date("%Y-%m-%d %H:%M")}
    for _, slot in ipairs(state) do
        if slot.item then
            local entry = Core.Copy(slot.item)
            entry.address, entry.bag, entry.slot = slot.address, slot.bag, slot.slot
            entry.keep = keep[entry.key] or entry.itemID == 6948 or false
            snapshot.entries[#snapshot.entries + 1] = entry
        end
    end
    if #snapshot.entries == 0 then say("Your bags are empty. No layout saved."); return end
    LakoBagRestoreDB.previous = old
    LakoBagRestoreDB.snapshot = snapshot
    setStatus("Saved " .. #snapshot.entries .. " stacks. Tick Keep for items needed while farming.")
    say("Layout saved. Keep means leave that item type in your bags when banking.")
    refresh()
end
local function undo()
    if not requireIdle() then return end
    if not LakoBagRestoreDB.previous then say("There is no previous layout."); return end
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
    if not snapshot then say("Save a layout first."); return end
    if not usableBank() then say("Open your personal bank at a banker first."); return end
    local state, configs = readState(true)
    if not state then say(configs); return end
    if mode == "restore" and not validateBags(snapshot, configs) then
        say("Your bag sizes or types changed. Re-equip the original bags, or save a new layout.")
        return
    end
    local plan = mode == "bank" and Core.Deposit(snapshot, state) or Core.Restore(snapshot, state)
    if #plan.actions == 0 then
        setStatus(#plan.issues == 0 and "Everything is already in place." or "No moves possible. See chat for details.")
        for _, issue in ipairs(plan.issues) do say(issue) end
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
        message = "Finished available moves; " .. #issues .. " issue(s). See chat."
    elseif completed.mode == "bank" then
        message = "Saved items banked. Your layout is ready to restore after farming."
    else
        message = "Saved items and stack sizes restored to their original bag slots."
    end
    setStatus(message)
    say(message)
    for index, issue in ipairs(issues) do
        if index <= 12 then say(issue) end
    end
    if #issues > 12 then say("More items need attention. Free bag space and run Restore again.") end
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

local function button(parent, text, x, width, click)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 26)
    b:SetPoint("TOPLEFT", x, -88)
    b:SetText(text)
    b:SetScript("OnClick", click)
    return b
end
local function createPanel()
    local f = CreateFrame("Frame", "LakoBagRestoreFrame", UIParent, "BackdropTemplate")
    panel = f
    f:SetSize(550, 574)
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
    f:SetBackdrop({bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 32,
        edgeSize = 16, insets = {left = 4, right = 4, top = 4, bottom = 4}})
    f:SetBackdropColor(0.06, 0.06, 0.08, 0.98)
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 18, -16)
    title:SetText("LakoBagRestore")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -3, -3)
    local help = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    help:SetPoint("TOPLEFT", 18, -43)
    help:SetWidth(510)
    help:SetJustifyH("LEFT")
    help:SetText("Save your arranged bags. Tick Keep for farming supplies.\nBank saved items, then Restore when you return to the banker.")
    f.save = button(f, "Save layout", 18, 123, save)
    f.bank = button(f, "Bank saved", 148, 123, function() start("bank") end)
    f.restore = button(f, "Restore", 278, 123, function() start("restore") end)
    f.stop = button(f, "Stop", 408, 123, function() stop("Stopped. Run the transfer again to continue.") end)
    f.summary = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.summary:SetPoint("TOPLEFT", 18, -125)
    f.summary:SetWidth(510)
    f.summary:SetJustifyH("LEFT")
    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 18, -153)
    scroll:SetPoint("BOTTOMRIGHT", -37, 105)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(490, 1)
    scroll:SetScrollChild(content)
    f.content, f.rows = content, {}
    f.status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.status:SetPoint("BOTTOMLEFT", 18, 49)
    f.status:SetWidth(510)
    f.status:SetHeight(44)
    f.status:SetJustifyH("LEFT")
    f.status:SetText(status)
    local undoButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    undoButton:SetSize(140, 23)
    undoButton:SetPoint("BOTTOMLEFT", 18, 16)
    undoButton:SetText("Previous layout")
    undoButton:SetScript("OnClick", undo)
    f.undo = undoButton
    local note = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    note:SetPoint("BOTTOMRIGHT", -18, 22)
    note:SetText("/lb  |  Personal bank only")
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
    panel.summary:SetText(snapshot and ("Saved " .. snapshot.saved .. "  |  " .. #snapshot.entries
        .. " stacks  |  Keep checked = stays in bags") or "No layout saved yet.")
    for _, row in ipairs(panel.rows) do row:Hide() end
    if not snapshot then panel.content:SetHeight(1); return end
    panel.content:SetHeight(math.max(1, #snapshot.entries * 34))
    for index, entry in ipairs(snapshot.entries) do
        local row = panel.rows[index]
        if not row then
            row = CreateFrame("Frame", nil, panel.content)
            panel.rows[index] = row
            row:SetSize(490, 34)
            row:SetPoint("TOPLEFT", 0, -(index - 1) * 34)
            row.keep = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
            row.keep:SetSize(26, 26)
            row.keep:SetPoint("LEFT", 0, 0)
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(26, 26)
            row.icon:SetPoint("LEFT", 32, 0)
            row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.label:SetPoint("LEFT", 66, 0)
            row.label:SetWidth(300)
            row.label:SetJustifyH("LEFT")
            row.slotLabel = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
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
        row.label:SetText(entry.count .. " x " .. entry.link)
        row.slotLabel:SetText("Bag " .. entry.bag .. " / " .. entry.slot)
        row:Show()
    end
end
local function show()
    if not panel then createPanel() end
    refresh()
    panel:Show()
end
local function debugReport()
    local version, build, _, interface = GetBuildInfo()
    say("v1.0.0; client " .. version .. " (" .. build .. "); interface " .. interface)
    say("Bank event=" .. tostring(bankOpen) .. "; usable=" .. tostring(usableBank()))
    local ids = bankIDs()
    say("Personal bank containers: " .. table.concat(ids, ", "))
    for _, bag in ipairs(ids) do say("Container " .. bag .. ": " .. containers.GetContainerNumSlots(bag) .. " slots") end
    say("Saved layout=" .. tostring(LakoBagRestoreDB.snapshot ~= nil) .. "; transfer=" .. tostring(job ~= nil))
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
        if panel and panel:IsShown() then panel:Hide() else show() end
    else say("/lb: window | save | bank | restore | stop | undo | debug") end
end
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("BANKFRAME_OPENED")
events:RegisterEvent("BANKFRAME_CLOSED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name == addonName then
        LakoBagRestoreDB = LakoBagRestoreDB or {}
        initialized = true
        events:UnregisterEvent("ADDON_LOADED")
    elseif event == "BANKFRAME_OPENED" and initialized then
        bankOpen = true
        -- The addon uses the bank interaction event, not BankFrame:IsShown();
        -- bag addons often hide Blizzard's bank while the banker is still open.
        show()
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
