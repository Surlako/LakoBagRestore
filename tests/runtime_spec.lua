-- A small client simulator executes the shipping controller, including cursor
-- transactions, delayed item locks, errors, lifecycle events, and bank UI setup.
local checks = 0
local function check(value, label) assert(value, label); checks = checks + 1 end
local frames, chat, clock, cursor, origin, combat, open = {}, {}, 0, nil, nil, false, false
local sizes, slots, lockedUntil = {[0] = 8, [6] = 8, [7] = 4}, {}, {}
local operations, refuse, onPickup, currentCount = {}, false, nil, 0
local lockDelay = 0.4
local Frame = {}
Frame.__index = Frame
local noop = function() end
for _, method in ipairs({"SetSize", "SetWidth", "SetHeight", "SetFrameStrata", "SetClampedToScreen",
    "SetMovable", "EnableMouse", "RegisterForDrag", "SetBackdrop", "SetBackdropColor", "SetJustifyH",
    "SetTexture", "SetOwner", "SetHyperlink", "StartMoving", "StopMovingOrSizing", "ClearAllPoints",
    "SetBackdropBorderColor", "SetTextColor", "SetTexCoord", "SetColorTexture", "SetAllPoints",
    "SetCheckedTexture", "SetAtlas", "SetAutoFocus", "SetFontObject", "SetTextInsets",
    "SetNumeric", "SetMaxLetters", "SetJustifyV"}) do
    Frame[method] = noop
end
function Frame:SetPoint(...) self.point = {...} end
function Frame:SetSize(w, h) self.width, self.height = w, h end
function Frame:GetWidth() return self.width end
function Frame:GetHeight() return self.height end
function Frame:SetFrameLevel(level) self.frameLevel = level end
function Frame:GetFrameLevel() return self.frameLevel or 1 end
function Frame:SetFontString(label) self.fontString = label end
function Frame:GetFontString() return self.fontString end
function Frame:IsEnabled() return self.enabled ~= false end
function Frame:HookScript(event, handler)
    local original = self.scripts[event]
    self.scripts[event] = function(...)
        if original then original(...) end
        handler(...)
    end
end
function hooksecurefunc(object, method, handler)
    local original = object[method]
    object[method] = function(...)
        local result = {original(...)}
        handler(...)
        return unpack(result)
    end
end
function Frame:GetPoint() return "CENTER", UIParent, "CENTER", 0, 0 end
function Frame:SetText(text) self.text = text; if self.fontString then self.fontString:SetText(text) end end
function Frame:GetText() return self.text or "" end
function Frame:SetNumber(number)
    self.text = tostring(number)
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, false) end
end
function Frame:HasFocus() return self.focused or false end
function Frame:SetFocus() self.focused = true end
function Frame:HighlightText() end
function Frame:ClearFocus()
    if self.focused then
        self.focused = false
        if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
    end
end
function Frame:SetEnabled(value) self.enabled = value end
function Frame:SetChecked(value) self.checked = value end
function Frame:GetChecked() return self.checked end
function Frame:SetScript(event, handler) self.scripts[event] = handler end
function Frame:RegisterEvent(event) self.events[event] = true end
function Frame:UnregisterEvent(event) self.events[event] = nil end
function Frame:GetParent() return self.parent end
function Frame:Show() local old=self.shown; self.shown=true; if not old and self.scripts.OnShow then self.scripts.OnShow(self) end end
function Frame:Hide() local old=self.shown; self.shown=false; if old and self.scripts.OnHide then self.scripts.OnHide(self) end end
function Frame:IsShown() return self.shown end
function Frame:SetScrollChild(child) self.scrollChild = child end
function CreateFrame(kind, name, parent, template)
    local f = setmetatable({scripts = {}, events = {}, parent = parent}, Frame)
    frames[#frames + 1] = f
    if name then _G[name] = f end
    return f
end
function Frame:CreateFontString() return CreateFrame("FontString", nil, self) end
function Frame:CreateTexture() return CreateFrame("Texture", nil, self) end
UIParent = CreateFrame("Frame")
GameTooltip = CreateFrame("Tooltip")
DEFAULT_CHAT_FRAME = {AddMessage = function(_, text) chat[#chat + 1] = text end}
UISpecialFrames, SlashCmdList = {}, {}
Enum = {BankType = {Character = 0, Account = 1}, BagIndex = {ReagentBag = 5}}
bit = {band = ns.Band}
function GetTime() return clock end
function GetBuildInfo() return "1.60.1", "70959", "", 16001 end
function InCombatLockdown() return combat end
function date() return "2026-12-08 17:00" end
function GetCursorInfo() if cursor then return "item", cursor.id end end
local function addr(bag, slot) return bag .. ":" .. slot end
local function clone(item)
    if not item then return nil end
    return {id = item.id, n = item.n}
end
function ClearCursor()
    if cursor then
        check(not slots[origin], "cursor recovery needs source slot")
        slots[origin] = cursor
        cursor = nil
    end
end
ItemLocation = {CreateFromBagAndSlot = function(_, bag, slot) return {bag = bag, slot = slot} end}
C_Item = {
    GetItemInfo = function(link) return "Item", link, 1, 1, 1, "", "", 20 end,
    GetItemFamily = function() return 0 end,
    GetItemGUID = function(loc) local i = slots[addr(loc.bag, loc.slot)]; return i and ("Item-" .. i.id) end,
}
C_Bank = {
    CanUseBank = function(kind) return open and kind == 0 end,
    FetchPurchasedBankTabIDs = function(kind) check(kind == 0, "personal bank only"); return {7, 6} end,
    IsItemAllowedInBankType = function(kind, loc) return slots[addr(loc.bag, loc.slot)].id ~= 6948 end,
}
C_Container = {
    GetContainerNumSlots = function(bag) return sizes[bag] or 0 end,
    GetContainerNumFreeSlots = function(bag)
        local free = 0
        for i = 1, sizes[bag] or 0 do if not slots[addr(bag, i)] then free = free + 1 end end
        return free, 0
    end,
    GetContainerItemInfo = function(bag, slot)
        local key = addr(bag, slot)
        local i = slots[key]
        if not i then return nil end
        return {hyperlink = "|Hitem:" .. i.id .. "|h[Item " .. i.id .. "]|h", stackCount = i.n,
            itemID = i.id, iconFileID = 123, isLocked = (lockedUntil[key] or 0) > clock}
    end,
    SplitContainerItem = function(bag, slot, n)
        local key = addr(bag, slot)
        check(not cursor, "cursor must be empty before splitting")
        check(slots[key].n > n and n > 0, "valid split")
        cursor, origin = clone(slots[key]), key
        slots[key].n = slots[key].n - n
        cursor.n = n
        lockedUntil[key] = clock + lockDelay
        operations[#operations + 1] = "split"
    end,
    PickupContainerItem = function(bag, slot)
        check(not combat and open, "never transfer in combat or with bank closed")
        currentCount = currentCount + 1
        if onPickup then onPickup(bag, slot) end
        local key = addr(bag, slot)
        if cursor then
            if refuse then return end
            local destination = slots[key]
            if destination and destination.id == cursor.id then
                check(destination.n + cursor.n <= 20, "merge capacity")
                destination.n, cursor = destination.n + cursor.n, nil
            else slots[key], cursor = cursor, destination end
            lockedUntil[key] = clock + lockDelay
        else
            check((lockedUntil[key] or 0) <= clock, "never pick up a locked source")
            check(slots[key] ~= nil, "pickup an existing item")
            cursor, slots[key], origin = slots[key], nil, key
            lockedUntil[key] = clock + lockDelay
        end
        operations[#operations + 1] = "pickup"
    end,
}
local function event(event, ...)
    for _, f in ipairs(frames) do
        if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end
local function step(seconds, delta)
    delta = delta or 0.1
    for i = 1, math.ceil(seconds / delta) do
        clock = clock + delta
        for _, f in ipairs(frames) do
            if f.scripts.OnUpdate then f.scripts.OnUpdate(f, delta) end
        end
    end
end
local function command(text) SlashCmdList.LAKOBAGRESTORE(text) end
local function active() return ns.Layouts.Active(LakoBagRestoreDB) end
local function clear()
    lockDelay = 0.4
    slots, lockedUntil, operations, cursor, combat, refuse, onPickup = {}, {}, {}, nil, false, false, nil
    open = true
    LakoBagRestoreDB = {}
    event("BANKFRAME_CLOSED")
    event("BANKFRAME_OPENED")
end
loadController()
event("ADDON_LOADED", "LakoBagRestore")
clear()
check(not LakoBagRestoreFrame or not LakoBagRestoreFrame:IsShown(), "bank interaction does not open addon")
command("")
check(LakoBagRestoreFrame:IsShown(), "manual command opens addon")
command("")
event("BANKFRAME_OPENED")
check(not LakoBagRestoreFrame:IsShown(), "bank interaction leaves manually closed addon hidden")
slots["0:1"], slots["0:2"], slots["0:3"] = {id = 1, n = 7}, {id = 1, n = 8}, {id = 6948, n = 1}
command("save")
check(#active().snapshot.entries == 3, "snapshot occupied slots")
check(active().snapshot.entries[3].keep, "keep hearthstone by default")
command("bank")
step(10)
check(not slots["0:1"] and not slots["0:2"], "bank saved items")
check(slots["0:3"].id == 6948, "keep hearthstone")
slots["0:1"] = {id = 99, n = 4}
command("restore")
step(10)
check(slots["0:1"].id == 1 and slots["0:1"].n == 7, "restore first saved stack")
check(slots["0:2"].id == 1 and slots["0:2"].n == 8, "restore second saved stack")
check(slots["0:4"].id == 99 and slots["0:4"].n == 4, "keep farm loot in bags")
check(not cursor, "cursor empty after successful transaction")
local oldOperations = #operations
command("restore"); step(2)
check(#operations == oldOperations, "repeat restore makes no moves")

clear()
slots["0:1"] = {id = 1, n = 1}; command("save"); command("bank")
open = false; event("BANKFRAME_CLOSED"); step(2)
check(#operations == 0 and slots["0:1"], "bank closing cancels queued moves")

clear()
slots["0:1"] = {id = 1, n = 1}; command("save"); command("bank")
combat = true; event("PLAYER_REGEN_DISABLED"); step(2)
check(#operations == 0, "combat cancels queued moves")

clear()
slots["0:1"] = {id = 1, n = 1}; command("save"); command("bank")
slots["0:1"] = {id = 2, n = 1}; step(2)
check(#operations == 0 and slots["0:1"].id == 2, "external sorting stops before pickup")

clear()
slots["0:1"] = {id = 1, n = 1}; command("save"); command("bank")
cursor, origin = {id = 99, n = 1}, "0:8"; step(2)
check(#operations == 0 and cursor.id == 99, "never clear user-owned cursor")
ClearCursor()

clear()
slots["0:1"] = {id = 1, n = 1}; command("save"); command("bank")
refuse = true; step(2)
check(slots["0:1"].id == 1 and not cursor, "rejected destination returns held item")
check(#operations == 1, "rejection is not retried")

clear()
slots["0:8"] = {id = 1, n = 1}; command("save"); command("bank"); step(3)
sizes[0] = 7
command("restore"); step(3)
check(slots["0:7"] and slots["0:7"].id == 1, "restore adapts after equipping a smaller bag")
check(active().snapshot.entries[1].address == "0:8", "adaptive restore keeps original saved layout")
sizes[0] = 8

clear()
active().saveFromBottom, active().saveSlotCount = true, 2
slots["0:7"], slots["0:8"] = {id = 1, n = 7}, {id = 2, n = 8}
command("save"); command("bank"); step(3)
sizes[0], sizes[1] = 6, 6
sizes[5] = 4
slots["5:4"] = {id = 99, n = 1}
command("restore"); step(4)
check(slots["1:5"] and slots["1:5"].id == 1 and slots["1:5"].n == 7,
    "bottom restore follows current combined bag capacity")
check(slots["1:6"] and slots["1:6"].id == 2 and slots["1:6"].n == 8,
    "bottom restore preserves last stack after changed bag boundaries")
check(slots["5:4"].id == 99 and not cursor, "adaptive restore leaves reagent bag alone")
sizes[0], sizes[1], sizes[5] = 8, nil, nil

clear()
slots["0:1"] = {id = 1, n = 1}; command("save")
slots["0:1"] = {id = 2, n = 1}; command("save")
command("undo")
check(active().snapshot.entries[1].itemID == 1, "previous layout recovery")

clear()
slots["0:1"], slots["0:2"] = {id = 1, n = 1}, {id = 2, n = 1}
command("save"); command("bank"); step(0.1)
command("stop"); step(2)
check(slots["0:2"].id == 2, "Stop cancels remaining actions")

clear()
slots["0:1"], slots["0:2"] = {id = 1, n = 1}, {id = 2, n = 1}
command("save"); command("bank"); step(0.1)
-- Simulate a server that does not confirm the first transaction after pickup.
lockedUntil["6:1"] = clock + 100
step(8)
check(slots["0:2"].id == 2, "unconfirmed action prevents further moves")

check(#chat == 0, "routine actions and failures do not print to chat")
command("debug")
check(#chat > 0 and LakoBagRestoreFrame ~= nil, "window and debug report loaded")

-- Late-created banks, switching bag skins/layouts, and native button changes.
clear()
slots["0:1"], slots["0:3"], slots["0:8"] = {id = 1, n = 1}, {id = 3, n = 1}, {id = 8, n = 1}
command("")
local window = LakoBagRestoreFrame
window.slotCount.focused = true
window.slotCount:SetText("2")
window.slotCount.scripts.OnTextChanged(window.slotCount, true)
check(not active().snapshot, "editing limit does not overwrite existing save")
command("save")
check(#active().snapshot.entries == 1 and active().snapshot.entries[1].slot == 1,
    "top limit includes empty slot and excludes later items")
window.fromBottom:SetChecked(true)
window.fromBottom.scripts.OnClick(window.fromBottom)
command("save")
check(#active().snapshot.entries == 1 and active().snapshot.entries[1].slot == 8,
    "bottom checkbox selects last slots")
check(active().snapshot.selectedSlots == 2 and active().snapshot.fromBottom,
    "snapshot records selected range")
command("bank"); step(5)
check(slots["0:1"] and slots["0:3"] and not slots["0:8"], "bank only selected saved items")
command("restore"); step(5)
check(slots["0:8"] and slots["0:8"].id == 8, "restore selected bottom layout")
window.slotCount:SetText("0")
window.slotCount.scripts.OnTextChanged(window.slotCount, true)
command("save")
check(#active().snapshot.entries == 3, "zero input saves all slots")
command("undo")
check(active().snapshot.selectedSlots == 2 and active().snapshot.fromBottom,
    "previous layout preserves selection metadata")

-- Named layout controls operate on independent saves and never move items.
clear()
slots["0:1"], slots["0:8"] = {id = 111, n = 2}, {id = 222, n = 4}
if not window:IsShown() then command("") end
command("save")
local firstLayout = active()
window.rows[1].keep:SetChecked(true)
window.rows[1].keep.scripts.OnClick(window.rows[1].keep)
check(firstLayout.snapshot.entries[1].keep, "Keep belongs to first named layout")
window.newLayout.scripts.OnClick(window.newLayout)
local dialog = window.layoutDialog
check(dialog:IsShown() and dialog.mode == "new", "New layout opens naming dialog")
dialog.input:SetText("Farming")
dialog.confirm.scripts.OnClick(dialog.confirm)
local secondLayout = active()
check(#LakoBagRestoreDB.layouts == 2 and secondLayout.name == "Farming" and not secondLayout.snapshot,
    "create named layout without overwriting first save")
window.slotCount:SetText("1")
window.slotCount.scripts.OnTextChanged(window.slotCount, true)
window.fromBottom:SetChecked(true)
window.fromBottom.scripts.OnClick(window.fromBottom)
command("save")
check(#secondLayout.snapshot.entries == 1 and secondLayout.snapshot.entries[1].itemID == 222,
    "second layout uses own range")
check(not secondLayout.snapshot.entries[1].keep and firstLayout.snapshot.entries[1].keep,
    "Keep selections are isolated")
window.rename.scripts.OnClick(window.rename)
dialog.input:SetText("  ")
dialog.confirm.scripts.OnClick(dialog.confirm)
check(dialog:IsShown() and secondLayout.name == "Farming", "invalid rename keeps dialog and existing name")
dialog.input:SetText("Tank")
dialog.confirm.scripts.OnClick(dialog.confirm)
check(secondLayout.name == "Tank" and not dialog:IsShown(), "Rename updates selected layout")
window.layoutRows[1].scripts.OnClick(window.layoutRows[1])
check(active() == firstLayout and window.slotCount:GetText() == "0" and not window.fromBottom:GetChecked(),
    "select first layout restores range controls")
check(window.layoutRows[1].selection:IsShown() and not window.layoutRows[2].selection:IsShown(),
    "selected layout highlighted")
window.layoutRows[2].scripts.OnClick(window.layoutRows[2])
check(active() == secondLayout and window.slotCount:GetText() == "1" and window.fromBottom:GetChecked(),
    "select second layout restores own range controls")
slots["0:8"].n = 7
command("save")
check(secondLayout.previous.entries[1].count == 4 and firstLayout.previous == nil,
    "previous save is isolated per named layout")
command("undo")
check(secondLayout.snapshot.entries[1].count == 4 and #firstLayout.snapshot.entries == 2,
    "previous layout does not affect other named layouts")
window.delete.scripts.OnClick(window.delete)
check(dialog.mode == "delete" and #LakoBagRestoreDB.layouts == 2, "Delete waits for confirmation")
dialog.cancel.scripts.OnClick(dialog.cancel)
check(#LakoBagRestoreDB.layouts == 2, "cancel deletion preserves layouts")
window.delete.scripts.OnClick(window.delete)
dialog.confirm.scripts.OnClick(dialog.confirm)
check(#LakoBagRestoreDB.layouts == 1 and active() == firstLayout, "confirmed delete selects remaining layout")
command("undelete")
check(active() == secondLayout and secondLayout.snapshot.entries[1].count == 4,
    "deleted named layout is recoverable")
window.layoutRows[1].scripts.OnClick(window.layoutRows[1])
command("bank")
window.layoutRows[2].scripts.OnClick(window.layoutRows[2])
check(active() == firstLayout, "cannot switch layouts during transfer")
window.newLayout.scripts.OnClick(window.newLayout)
check(not dialog:IsShown(), "cannot edit layouts during transfer")
command("stop")
window.rename.scripts.OnClick(window.rename)
event("BANKFRAME_CLOSED")
check(not window:IsShown() and not dialog:IsShown(), "closing bank closes naming dialog too")
event("BANKFRAME_OPENED")
check(not window:IsShown(), "multiple layouts preserve manual window opening")
check(#operations == 0, "layout management never moves items")

-- Cold-cache bank contents must not block a transfer of already-saved items.
local originalGetInfo = C_Item.GetItemInfo
local originalContainerInfo = C_Container.GetContainerItemInfo
local requests = {}
C_Item.RequestLoadItemDataByID = function(id) requests[id] = true end
clear()
slots["0:1"] = {id = 111, n = 3}
command("save")
slots["6:1"] = {id = 999, n = 4}
C_Item.GetItemInfo = function(value)
    local id = tonumber(tostring(value):match("item:(%d+)")) or tonumber(value)
    if id == 999 or id == 111 then return nil end
    return originalGetInfo(value)
end
command("bank"); step(5)
check(not slots["0:1"] and slots["6:1"].id == 999 and slots["6:2"].id == 111,
    "uncached unrelated bank items do not block deposit; saved metadata fills cold cache")
command("restore"); step(5)
check(slots["0:1"] and slots["0:1"].n == 3, "restore can reuse saved stack metadata")
C_Item.GetItemInfo = originalGetInfo

clear()
slots["0:1"] = {id = 111, n = 2}
command("save")
local readyAt = clock + 1
C_Container.GetContainerItemInfo = function(bag, slot)
    local info = originalContainerInfo(bag, slot)
    if info and info.itemID == 111 and clock < readyAt then info.hyperlink = nil end
    return info
end
command("bank"); step(0.1)
check(#operations == 0 and not window.bank.enabled, "wait for required item identity with controls locked")
step(5)
check(not slots["0:1"] and requests[111], "required data is requested and transfer retries automatically")
C_Container.GetContainerItemInfo = originalContainerInfo

clear()
slots["0:1"] = {id = 111, n = 2}
command("save")
C_Container.GetContainerItemInfo = function(bag, slot)
    local info = originalContainerInfo(bag, slot)
    if info then info.hyperlink = nil end
    return info
end
command("bank"); step(14)
check(#operations == 0 and window.save.enabled, "unavailable cache times out without moving unidentified items")
command("bank")
event("BANKFRAME_CLOSED"); step(2)
check(#operations == 0 and not window:IsShown(), "closing bank cancels pending metadata retry")
C_Container.GetContainerItemInfo = originalContainerInfo

-- Modal backing stays opaque and blocks clicks on the inventory underneath.
open = true; event("BANKFRAME_OPENED")
if not window:IsShown() then command("") end
window.delete.scripts.OnClick(window.delete)
check(dialog.overlay:IsShown(), "confirmation dims and blocks the underlying window")
dialog.cancel.scripts.OnClick(dialog.cancel)
check(not dialog.overlay:IsShown(), "cancel removes modal overlay")

-- Fast confirmations move promptly; real server locks still gate each move.
clear()
lockDelay = 0
for i = 1, 6 do slots["0:" .. i] = {id = 100 + i, n = 1} end
command("save"); command("bank"); step(0.2, 0.01)
check(not slots["0:1"] and not slots["0:6"] and window.save.enabled,
    "six immediate confirmations bank within 0.2s without fixed per-item delay")
command("restore"); step(0.2, 0.01)
check(slots["0:1"].id == 101 and slots["0:6"].id == 106 and window.save.enabled,
    "six immediate confirmations restore within 0.2s")
clear()
slots["0:1"], slots["0:2"] = {id = 1, n = 1}, {id = 2, n = 1}
command("save"); command("bank"); step(0.2, 0.01)
check(slots["0:2"] and #operations == 2, "server lock delays the next move")
step(1, 0.01)
check(not slots["0:2"] and window.save.enabled, "transfer resumes immediately after locks clear")

clear()
sizes[5] = 4
slots["0:8"], slots["5:1"], slots["5:4"] = {id = 111, n = 2}, {id = 111, n = 5}, {id = 999, n = 3}
command("")
window.slotCount:SetText("2"); window.slotCount.scripts.OnTextChanged(window.slotCount, true)
window.fromBottom:SetChecked(true); window.fromBottom.scripts.OnClick(window.fromBottom)
command("save")
check(#active().snapshot.entries == 1 and active().snapshot.entries[1].bag == 0
    and active().snapshot.entries[1].slot == 8 and active().snapshot.selectedSlots == 2,
    "bottom slot limit always excludes reagent bag")
check(active().snapshot.configs[5] == nil, "reagent bag not part of saved bag configuration")
command("bank"); step(3)
check(not slots["0:8"] and slots["5:1"].n == 5 and slots["5:4"].n == 3,
    "banking leaves reagent bag untouched even for identical item types")
sizes[5] = 12
command("restore"); step(3)
check(slots["0:8"].n == 2 and slots["5:1"].n == 5,
    "changing reagent bag does not block ordinary inventory restore")
sizes[5] = nil

-- Include-other-layouts changes banking only; Keep comes from the selection.
clear()
slots["0:1"], slots["0:2"], slots["0:3"], slots["0:4"] =
    {id = 111, n = 2}, {id = 222, n = 3}, {id = 333, n = 1}, {id = 444, n = 7}
command("save")
local allItems = ns.Core.Copy(active().snapshot)
local selectedLayout = active()
selectedLayout.snapshot.entries = {ns.Core.Copy(allItems.entries[1]), ns.Core.Copy(allItems.entries[4])}
selectedLayout.snapshot.entries[1].keep = true
selectedLayout.snapshot.entries[2].count = 2
local otherLayout = ns.Layouts.Create(LakoBagRestoreDB, "Other")
otherLayout.snapshot = ns.Core.Copy(allItems)
otherLayout.snapshot.entries = {ns.Core.Copy(allItems.entries[2]), ns.Core.Copy(allItems.entries[4])}
otherLayout.snapshot.entries[1].keep = true
otherLayout.snapshot.entries[2].count = 5
ns.Layouts.Select(LakoBagRestoreDB, selectedLayout.id)
if window:IsShown() then command("") end
command("")
check(not window.includeOthers:GetChecked(), "include-other-layouts defaults off")
window.includeOthers:SetChecked(true)
window.includeOthers.scripts.OnClick(window.includeOthers)
check(selectedLayout.includeOtherLayouts, "checkbox preference saved on selected layout")
command("bank")
check(not window.includeOthers.enabled, "include checkbox disabled during transfer")
window.includeOthers:SetChecked(false)
window.includeOthers.scripts.OnClick(window.includeOthers)
check(selectedLayout.includeOtherLayouts, "pending transfer preference cannot change")
step(5)
check(slots["0:1"].n == 2 and not slots["0:2"], "selected Keep protects items; other layout Keep is ignored")
check(slots["0:4"].n == 2 and slots["0:3"].id == 333,
    "shared item count is not duplicated and unrelated items stay carried")
command("restore"); step(3)
check(not slots["0:2"] and slots["0:4"].n == 2, "Restore still uses only selected layout")
window.layoutRows[2].scripts.OnClick(window.layoutRows[2])
check(not window.includeOthers:GetChecked(), "other layout has independent checkbox setting")
window.layoutRows[1].scripts.OnClick(window.layoutRows[1])
check(window.includeOthers:GetChecked(), "switching back restores checkbox preference")
ns.Layouts.Create(LakoBagRestoreDB, "Empty")
if window:IsShown() then command("") end
command("")
window.includeOthers:SetChecked(true); window.includeOthers.scripts.OnClick(window.includeOthers)
check(window.bank.enabled and not window.restore.enabled,
    "empty selection can bank other saved layouts without enabling empty restore")

local sourceFrames, listeners, styled = {}, {}, {}
local function nativeBank()
    local bank = CreateFrame("Frame", nil, UIParent)
    bank.first, bank.last = CreateFrame("Button", nil, bank), CreateFrame("Button", nil, bank)
    bank.first:SetSize(27, 21); bank.last:SetSize(27, 21)
    bank.last:SetFrameLevel(700)
    bank.ButtonsManager = {active = {topLeft = {bank.first, bank.last}}}
    function bank.ButtonsManager:Arrange()
        self.active = {topLeft = {bank.first, bank.last}, topRight = {}}
    end
    return bank
end
local bank = nativeBank()
sourceFrames[1] = {regionType = "ButtonFrame", region = bank, tags = {"bank"}}
Baganator = {
    API = {Skins = {
        GetAllFrames = function() return sourceFrames end,
        RegisterListener = function(fn) listeners[#listeners + 1] = fn end,
    }},
    Skins = {AddFrame = function(kind, frame, tags)
        local details = {regionType = kind, region = frame, tags = tags}
        styled[#styled + 1] = details
        sourceFrames[#sourceFrames + 1] = details
        for _, fn in ipairs(listeners) do fn(details) end
    end},
}
event("ADDON_LOADED", "Baganator")
check(#styled == 1, "one native bank opener created")
local opener = styled[1].region
check(opener:GetParent() == bank, "opener belongs to bank window")
check(opener.point[2] == bank.last and opener.point[3] == "RIGHT", "opener after top-left buttons")
check(opener:GetWidth() == 27 and opener:GetHeight() == 21, "match native button dimensions")
check(opener:GetFrameLevel() == 700, "match native button frame level")
check(styled[1].regionType == "IconButton", "native Baganator skin used")
bank.ButtonsManager:Arrange(); bank.ButtonsManager:Arrange()
bank.scripts.OnShow(bank)
check(#bank.ButtonsManager.active.topLeft == 3, "repeated arrangement has no duplicate opener")
event("PLAYER_LOGIN"); event("ADDON_LOADED", "OtherAddon")
check(#listeners == 1 and #styled == 1, "integration registration is idempotent")
command("") -- close the currently-open addon window
if LakoBagRestoreFrame:IsShown() then command("") end
opener.scripts.OnClick(opener)
check(LakoBagRestoreFrame:IsShown(), "bank button opens addon")
opener.scripts.OnClick(opener)
check(not LakoBagRestoreFrame:IsShown(), "bank button toggles addon closed")
local second = nativeBank()
listeners[1]({regionType = "ButtonFrame", region = second, tags = {"bank"}})
check(#styled == 2, "new category/skin bank gets opener")
local backpack = nativeBank()
listeners[1]({regionType = "ButtonFrame", region = backpack, tags = {"backpack"}})
check(#styled == 3, "backpack gets the same layout opener")
local bagOpener = styled[3].region
check(bagOpener:GetParent() == backpack and bagOpener.point[2] == backpack.last,
    "bag opener follows top-left bag buttons")
listeners[1]({regionType = "ButtonFrame", region = backpack, tags = {"backpack"}})
backpack.ButtonsManager:Arrange(); backpack.ButtonsManager:Arrange()
check(#styled == 3 and #backpack.ButtonsManager.active.topLeft == 3, "bag opener not duplicated by refreshes")
open = false; event("BANKFRAME_CLOSED")
bagOpener.scripts.OnClick(bagOpener)
check(window:IsShown() and window.save.enabled and not window.bank.enabled and not window.restore.enabled,
    "bag opener works away from bank with banking actions disabled")
bagOpener.scripts.OnClick(bagOpener)
check(not window:IsShown(), "bag opener toggles window closed")
local categoryBackpack = nativeBank()
listeners[1]({regionType = "ButtonFrame", region = categoryBackpack, tags = {"backpack"}})
check(#styled == 4, "new bag view or skin also gets opener")
listeners[1]({regionType = "ButtonFrame", region = nativeBank(), tags = {"guild"}})
check(#styled == 4, "guild bank is not modified")
bank.last = bank.first
bank.ButtonsManager:Arrange()
check(opener.point[2] == bank.first, "follows changed native buttons")

-- EUI can arrive before or after lazy window creation; theme every own widget.
-- Synchronize only Baganator's ignored direction and current-character bag count.
local settingEvents = {}
Syndicator = {API = {GetCurrentCharacter = function() return "Player-Realm" end}}
BAGANATOR_CURRENT_PROFILE = "DEFAULT"
BAGANATOR_CONFIG = {
    Profiles = {
        DEFAULT = {sort_ignore_slots_at_end = false, sort_start_at_bottom = true},
        OTHER = {sort_ignore_slots_at_end = true, sort_start_at_bottom = false},
    },
    CharacterSpecific = {
        sort_ignore_slots_count_2 = {["Player-Realm"] = 0, ["Alt-Realm"] = 9},
        sort_ignore_bank_slots_count = {["Player-Realm"] = 17},
    },
}
Baganator.CallbackRegistry = {TriggerEvent = function(_, eventName, option)
    check(eventName == "SettingChanged", "use native setting refresh event without sorting")
    settingEvents[#settingEvents + 1] = option
end}
sizes[0], sizes[1], sizes[5] = 16, 16, 20
local lower = ns.Layouts.Create(LakoBagRestoreDB, "Bottom two")
lower.saveSlotCount, lower.saveFromBottom = 2, true
local upper = ns.Layouts.Create(LakoBagRestoreDB, "Top twenty")
upper.saveSlotCount, upper.saveFromBottom = 20, false
if window:IsShown() then command("") end
command("")
local function clickLayout(id)
    for _, row in ipairs(window.layoutRows) do
        if row.layoutID == id then row.scripts.OnClick(row); return end
    end
    error("Layout row not found")
end
clickLayout(lower.id)
check(BAGANATOR_CONFIG.Profiles.DEFAULT.sort_ignore_slots_at_end
    and BAGANATOR_CONFIG.CharacterSpecific.sort_ignore_slots_count_2["Player-Realm"] == 2,
    "select bottom layout sets From the bottom / 2")
clickLayout(upper.id)
check(not BAGANATOR_CONFIG.Profiles.DEFAULT.sort_ignore_slots_at_end
    and BAGANATOR_CONFIG.CharacterSpecific.sort_ignore_slots_count_2["Player-Realm"] == 20,
    "select top layout sets From the top / 20")
window.slotCount:SetText("7"); window.slotCount.scripts.OnTextChanged(window.slotCount, true)
window.fromBottom:SetChecked(true); window.fromBottom.scripts.OnClick(window.fromBottom)
check(BAGANATOR_CONFIG.Profiles.DEFAULT.sort_ignore_slots_at_end
    and BAGANATOR_CONFIG.CharacterSpecific.sort_ignore_slots_count_2["Player-Realm"] == 7,
    "editing count and direction syncs without reselecting")
local before = #settingEvents
ns.BankButton.SyncIgnoredSlots(active())
check(#settingEvents == before, "unchanged settings do not trigger duplicate refresh events")
window.slotCount:SetText("0"); window.slotCount.scripts.OnTextChanged(window.slotCount, true)
check(BAGANATOR_CONFIG.CharacterSpecific.sort_ignore_slots_count_2["Player-Realm"] == 32,
    "zero/all maps to ordinary bag capacity, excluding reagent bag")
check(BAGANATOR_CONFIG.CharacterSpecific.sort_ignore_bank_slots_count["Player-Realm"] == 17
    and BAGANATOR_CONFIG.CharacterSpecific.sort_ignore_slots_count_2["Alt-Realm"] == 9,
    "bank ignored count and other characters are preserved")
check(BAGANATOR_CONFIG.Profiles.DEFAULT.sort_start_at_bottom
    and BAGANATOR_CONFIG.Profiles.OTHER.sort_ignore_slots_at_end,
    "Arrange items and other profiles are preserved")
BAGANATOR_CURRENT_PROFILE = "OTHER"
clickLayout(upper.id)
upper.saveFromBottom = false
event("PLAYER_LOGIN")
check(not BAGANATOR_CONFIG.Profiles.OTHER.sort_ignore_slots_at_end,
    "startup sync targets the active Baganator profile")
local config = BAGANATOR_CONFIG
BAGANATOR_CONFIG = nil
check(not ns.BankButton.SyncIgnoredSlots(upper), "missing or uninitialized Baganator is harmless")
BAGANATOR_CONFIG = config
sizes[0], sizes[1], sizes[5] = 8, nil, nil

local themeCalls, registrations = {}, 0
local skin = {}
for _, kind in ipairs({"Shell", "Panel", "Font", "Button", "StateButtonLabel", "Checkbox", "SquareIcon", "CloseButton", "ScrollBar"}) do
    skin[kind] = function() themeCalls[kind] = (themeCalls[kind] or 0) + 1 end
end
EllesmereUI = {RegisterSkin = function(name, callback)
    check(name == "LakoBagRestore", "unique EUI registration")
    registrations = registrations + 1
    callback(skin)
end}
event("ADDON_LOADED", "EllesmereUI")
event("PLAYER_LOGIN")
check(registrations == 1, "EUI registered exactly once")
check(themeCalls.Shell == 1 and themeCalls.Panel > 0, "EUI shell and inset panels")
check(themeCalls.Button > 0 and themeCalls.Checkbox > 0, "EUI action buttons and Keep checks")
check(themeCalls.Font > 0 and themeCalls.CloseButton == 1, "EUI typography and close control")
return checks
