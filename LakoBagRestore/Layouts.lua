local _, ns = ...
local Layouts = {}
ns.Layouts = Layouts

local function find(db, id)
    for index, layout in ipairs(db.layouts or {}) do
        if layout.id == id then return layout, index end
    end
end
local function removeReagentSlots(snapshot)
    if not snapshot then return end
    local reagent = snapshot.configs and snapshot.configs[5]
    if reagent and snapshot.selectedSlots then
        local normalCapacity = 0
        for bag = 0, 4 do
            local config = snapshot.configs[bag]
            normalCapacity = normalCapacity + (config and config.size or 0)
        end
        if snapshot.fromBottom then
            snapshot.selectedSlots = math.max(0, snapshot.selectedSlots - reagent.size)
        else snapshot.selectedSlots = math.min(snapshot.selectedSlots, normalCapacity) end
    end
    if snapshot.configs then snapshot.configs[5] = nil end
    for index = #(snapshot.entries or {}), 1, -1 do
        local entry = snapshot.entries[index]
        if entry.bag == 5 or (entry.address and entry.address:match("^5:")) then
            table.remove(snapshot.entries, index)
        end
    end
end
function Layouts.Initialize(db)
    if not db.layouts then
        -- Migrate the original single save, including its backup and settings.
        db.layouts = {{id = 1, name = "Layout 1", snapshot = db.snapshot,
            previous = db.previous, saveSlotCount = db.saveSlotCount or 0,
            saveFromBottom = db.saveFromBottom or false}}
        db.activeLayoutID, db.nextLayoutID = 1, 2
        db.snapshot, db.previous, db.saveSlotCount, db.saveFromBottom = nil, nil, nil, nil
    end
    local nextID = db.nextLayoutID or 1
    for _, layout in ipairs(db.layouts) do nextID = math.max(nextID, layout.id + 1) end
    db.nextLayoutID = nextID
    if #db.layouts == 0 then
        db.layouts[1] = {id = nextID, name = "Layout 1", saveSlotCount = 0, saveFromBottom = false}
        db.nextLayoutID = nextID + 1
    end
    if not find(db, db.activeLayoutID) then db.activeLayoutID = db.layouts[1].id end
    if not db.reagentBagExcluded then
        for _, layout in ipairs(db.layouts) do
            removeReagentSlots(layout.snapshot)
            removeReagentSlots(layout.previous)
        end
        if db.deletedLayout then
            removeReagentSlots(db.deletedLayout.layout.snapshot)
            removeReagentSlots(db.deletedLayout.layout.previous)
        end
        db.reagentBagExcluded = true
    end
end
function Layouts.Active(db)
    Layouts.Initialize(db)
    return find(db, db.activeLayoutID)
end
function Layouts.DepositSnapshot(db)
    local active = Layouts.Active(db)
    if not active.includeOtherLayouts then return active.snapshot end
    local combined = {entries = {}}
    local byKey, gearGUIDs, found = {}, {}, false
    local activeKeeps = {}
    for _, entry in ipairs(active.snapshot and active.snapshot.entries or {}) do
        if entry.keep then activeKeeps[entry.key] = true end
    end
    -- Add the active layout first so its saved positions remain preferred.
    local included = {active}
    for _, layout in ipairs(db.layouts) do
        if layout.id ~= active.id then included[#included + 1] = layout end
    end
    for _, layout in ipairs(included) do
        if layout.snapshot then
            found = true
            local totals = {}
            for _, entry in ipairs(layout.snapshot.entries) do
                if entry.bag ~= 5 and not (entry.address and entry.address:match("^5:")) then
                    local combinedEntry = byKey[entry.key]
                    if not combinedEntry then
                        combinedEntry = ns.Core.Copy(entry)
                        combinedEntry.count = 0
                        combinedEntry.keep = activeKeeps[entry.key] or false
                        byKey[entry.key] = combinedEntry
                        combined.entries[#combined.entries + 1] = combinedEntry
                    end
                    totals[entry.key] = (totals[entry.key] or 0) + entry.count
                    if entry.maxStack == 1 and entry.guid then
                        gearGUIDs[entry.key] = gearGUIDs[entry.key] or {}
                        gearGUIDs[entry.key][entry.guid] = true
                    end
                end
            end
            -- Layouts can describe the same stack. Use the largest saved total
            -- per item variant, rather than summing overlapping layouts.
            for key, count in pairs(totals) do byKey[key].count = math.max(byKey[key].count, count) end
        end
    end
    -- Distinct, non-stackable equipment copies can belong to different layouts.
    -- Their stable GUIDs distinguish them from one shared copy saved repeatedly.
    for key, guids in pairs(gearGUIDs) do
        local count = 0
        for _ in pairs(guids) do count = count + 1 end
        byKey[key].count = math.max(byKey[key].count, count)
    end
    return found and combined or nil
end
function Layouts.Select(db, id)
    Layouts.Initialize(db)
    local layout = find(db, id)
    if not layout then return nil, "That layout is no longer available." end
    db.activeLayoutID = id
    return layout
end
local function validName(db, name, exceptID)
    name = tostring(name or ""):match("^%s*(.-)%s*$")
    if name == "" then return nil, "Enter a layout name." end
    if #name > 96 or name:find("[%c|]") then return nil, "Use a short name without control or | characters." end
    for _, layout in ipairs(db.layouts) do
        if layout.id ~= exceptID and layout.name:lower() == name:lower() then
            return nil, "A layout with that name already exists."
        end
    end
    return name
end
function Layouts.DefaultName(db)
    Layouts.Initialize(db)
    local index = #db.layouts + 1
    while not validName(db, "Layout " .. index) do index = index + 1 end
    return "Layout " .. index
end
function Layouts.Create(db, name)
    Layouts.Initialize(db)
    local normalized, err = validName(db, name)
    if not normalized then return nil, err end
    local layout = {id = db.nextLayoutID, name = normalized, saveSlotCount = 0, saveFromBottom = false}
    db.nextLayoutID = db.nextLayoutID + 1
    db.layouts[#db.layouts + 1] = layout
    db.activeLayoutID = layout.id
    return layout
end
function Layouts.Rename(db, id, name)
    Layouts.Initialize(db)
    local layout = find(db, id)
    if not layout then return nil, "That layout is no longer available." end
    local normalized, err = validName(db, name, id)
    if not normalized then return nil, err end
    layout.name = normalized
    return layout
end
function Layouts.Delete(db, id)
    Layouts.Initialize(db)
    local layout, index = find(db, id)
    if not layout then return nil, "That layout is no longer available." end
    db.deletedLayout = {layout = layout, index = index}
    table.remove(db.layouts, index)
    -- If the active layout was removed, select a neighbor. Keep IDs stable.
    if db.activeLayoutID == id then
        local neighbor = db.layouts[math.min(index, #db.layouts)]
        db.activeLayoutID = neighbor and neighbor.id or nil
    end
    Layouts.Initialize(db)
    return layout
end
function Layouts.Undelete(db)
    Layouts.Initialize(db)
    local deleted = db.deletedLayout
    if not deleted then return nil, "There is no deleted layout to recover." end
    if find(db, deleted.layout.id) then return nil, "That layout has already been recovered." end
    local name = deleted.layout.name
    if not validName(db, name) then
        name = Layouts.DefaultName(db)
        deleted.layout.name = name
    end
    table.insert(db.layouts, math.min(deleted.index, #db.layouts + 1), deleted.layout)
    db.activeLayoutID, db.deletedLayout = deleted.layout.id, nil
    return deleted.layout
end
