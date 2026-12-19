local _, ns = ...
local Core = {}
ns.Core = Core

local function copy(t)
    if type(t) ~= "table" then return t end
    local result = {}
    for k, v in pairs(t) do result[k] = copy(v) end
    return result
end
Core.Copy = copy

function Core.Address(bag, slot) return bag .. ":" .. slot end

-- Count physical slots (including empty ones) across the carried bags.
-- Keep the returned slots in their original order even when selecting the tail.
function Core.SelectSaveSlots(state, count, fromBottom)
    local carried = {}
    for _, slot in ipairs(state) do
        if not slot.bank and slot.bag >= 0 and slot.bag <= 4 then carried[#carried + 1] = slot end
    end
    count = math.max(0, math.floor(tonumber(count) or 0))
    if count == 0 or count >= #carried then return carried end
    local selected = {}
    local first = fromBottom and (#carried - count + 1) or 1
    for index = first, first + count - 1 do selected[#selected + 1] = carried[index] end
    return selected
end

-- Item names and character level in hyperlinks are presentation data. Preserve
-- enchantments, suffixes, gems and bonus IDs; never match equipment by itemID alone.
function Core.ItemKey(link)
    if not link then return nil end
    local payload = link:match("|H(item:[^|]+)|h") or link:match("^(item:.*)$")
    if not payload then return nil end
    local fields = {}
    for field in (payload:sub(6) .. ":"):gmatch("(.-):") do
        fields[#fields + 1] = field == "" and "0" or field
    end
    fields[9], fields[10] = "0", "0" -- link level and specialization
    while #fields > 1 and fields[#fields] == "0" do fields[#fields] = nil end
    return "item:" .. table.concat(fields, ":")
end

function Core.SameItem(a, b)
    return (not a and not b) or (a and b and a.key == b.key and a.count == b.count) or false
end

local function fits(slot, item)
    if not slot or not item then return false end
    if slot.family == 0 then return true end
    return ns.Band(slot.family, item.family or 0) ~= 0
end
Core.Fits = fits

-- State contains physical slots, in bag order, then personal-bank order.
-- Planning only changes this private copy. Every live action has before/after
-- fingerprints, so concurrent sorting or manual moves stop the executor.
local function planner(state)
    local p = { state = copy(state), actions = {}, issues = {} }
    function p:issue(message) self.issues[#self.issues + 1] = message end
    function p:move(source, target, amount, swap)
        local a, b = source.item, target.item
        assert(a and source ~= target and amount > 0 and amount <= a.count)
        assert(fits(target, a))
        if swap then
            assert(b and a.key ~= b.key and amount == a.count and fits(source, b))
        else
            assert(not b or b.key == a.key)
            assert(amount + (b and b.count or 0) <= a.maxStack)
        end
        local action = {
            source = source.address, target = target.address, amount = amount, swap = swap,
            beforeSource = copy(a), beforeTarget = copy(b),
        }
        if swap then
            source.item, target.item = b, a
        else
            if b then b.count = b.count + amount
            else target.item = copy(a); target.item.count = amount end
            if amount == a.count then source.item = nil else a.count = a.count - amount end
        end
        action.afterSource, action.afterTarget = copy(source.item), copy(target.item)
        self.actions[#self.actions + 1] = action
    end
    return p
end

function Core.Deposit(snapshot, state)
    local p = planner(state)
    local remaining, labels = {}, {}
    -- Keep is an item-type rule: identical stacks cannot accidentally bank the
    -- selected copy. Different enchants/suffixes remain distinct.
    local keep = {}
    for _, entry in ipairs(snapshot.entries) do
        if entry.keep then keep[entry.key] = true end
    end
    for _, entry in ipairs(snapshot.entries) do
        if not keep[entry.key] then
            remaining[entry.key] = (remaining[entry.key] or 0) + entry.count
            labels[entry.key] = entry.link
        end
    end
    -- Prefer saved positions before identical items elsewhere in the bags.
    -- This matters when only the top or bottom part of the bags was saved.
    local sources, byAddress, queued = {}, {}, {}
    for _, slot in ipairs(p.state) do byAddress[slot.address] = slot end
    for _, entry in ipairs(snapshot.entries) do
        local slot = byAddress[entry.address]
        if slot and not slot.bank and slot.item and slot.item.key == entry.key and not queued[slot] then
            sources[#sources + 1], queued[slot] = slot, true
        end
    end
    for _, slot in ipairs(p.state) do
        if not slot.bank and not queued[slot] then sources[#sources + 1] = slot end
    end
    for _, source in ipairs(sources) do
        local item = source.item
        local needed = item and remaining[item.key] or 0
        if not source.bank and needed > 0 then
            if not item.bankAllowed then
                p:issue("Cannot bank " .. item.link .. "; left in bags.")
                remaining[item.key] = 0
            else
                local amount = math.min(needed, item.count)
                -- Fill existing stacks before using an empty bank slot.
                for pass = 1, 2 do
                    for _, target in ipairs(p.state) do
                        if amount > 0 and target.bank and fits(target, item) then
                            local b = target.item
                            local eligible = (pass == 1 and b and b.key == item.key)
                                or (pass == 2 and not b)
                            if eligible then
                                local n = math.min(amount, item.maxStack - (b and b.count or 0))
                                if n > 0 then
                                    p:move(source, target, n)
                                    remaining[item.key] = remaining[item.key] - n
                                    amount = amount - n
                                end
                            end
                        end
                    end
                end
                if amount > 0 then p:issue("Not enough compatible bank space for " .. item.link .. ".") end
            end
        end
    end
    return p
end

-- Treat changed bags as one continuous inventory. Preserve distance from the
-- saved top/bottom edge, including gaps, without rewriting the saved layout.
function Core.AdaptSnapshot(snapshot, state)
    if not snapshot.configs then return snapshot, {}, false end
    local carried, configs, oldCapacity = {}, {}, 0
    for _, slot in ipairs(state) do
        if not slot.bank and slot.bag >= 0 and slot.bag <= 4 then
            carried[#carried + 1] = slot
            configs[slot.bag] = {size = slot.slot, family = slot.family}
        end
    end
    local changed = false
    for bag = 0, 4 do
        local old, current = snapshot.configs[bag] or {}, configs[bag] or {}
        oldCapacity = oldCapacity + (old.size or 0)
        if (old.size or 0) ~= (current.size or 0)
            or (old.family or 0) ~= (current.family or 0) then changed = true end
    end
    if not changed then return snapshot, {}, false end
    local entries, preferred, candidates, assigned, owner = snapshot.entries, {}, {}, {}, {}
    local capacity = #carried
    for i, entry in ipairs(entries) do
        local bag, slot = entry.bag, entry.slot
        if bag == nil or slot == nil then
            bag, slot = entry.address:match("^(%-?%d+):(%d+)$")
            bag, slot = tonumber(bag), tonumber(slot)
        end
        local ordinal = slot or i
        for id = 0, (bag or 0) - 1 do
            ordinal = ordinal + (snapshot.configs[id] and snapshot.configs[id].size or 0)
        end
        local desired = snapshot.fromBottom and (capacity - oldCapacity + ordinal) or ordinal
        -- When shrinking, close only the gaps needed to fit the saved stacks.
        if #entries <= capacity then
            desired = math.max(i, math.min(desired, capacity - #entries + i))
        else
            desired = snapshot.fromBottom and (capacity - #entries + i) or i
        end
        preferred[i] = math.max(1, math.min(desired, capacity))
        candidates[i] = {}
        for index, target in ipairs(carried) do
            if fits(target, entry) then candidates[i][#candidates[i] + 1] = index end
        end
        table.sort(candidates[i], function(a, b)
            local da, db = math.abs(a - preferred[i]), math.abs(b - preferred[i])
            return da < db or (da == db and a < b)
        end)
    end
    local order = {}
    for i = 1, #entries do order[i] = snapshot.fromBottom and (#entries - i + 1) or i end
    -- Reserve natural positions first. Specialized bags may need a different
    -- compatible position; augmenting paths avoid stranding an item merely
    -- because another saved stack claimed its only compatible slot.
    for _, i in ipairs(order) do
        local index = preferred[i]
        if carried[index] and not owner[index] and fits(carried[index], entries[i]) then
            assigned[i], owner[index] = index, i
        end
    end
    local function place(i, seen)
        for pass = 1, 2 do
            for _, index in ipairs(candidates[i]) do
                if not seen[index] and ((pass == 1 and not owner[index]) or pass == 2) then
                    seen[index] = true
                    if not owner[index] or place(owner[index], seen) then
                        assigned[i], owner[index] = index, i
                        return true
                    end
                end
            end
        end
        return false
    end
    for _, i in ipairs(order) do if not assigned[i] then place(i, {}) end end
    local adapted, issues = copy(snapshot), {}
    adapted.entries, adapted.configs = {}, configs
    for i, entry in ipairs(entries) do
        local target = carried[assigned[i]]
        if target then
            local mapped = copy(entry)
            mapped.address, mapped.bag, mapped.slot = target.address, target.bag, target.slot
            adapted.entries[#adapted.entries + 1] = mapped
        else issues[#issues + 1] = "Not enough compatible bag slots for " .. entry.link .. "; left where it is." end
    end
    return adapted, issues, true
end

function Core.Restore(snapshot, state)
    local issues, adapted
    snapshot, issues, adapted = Core.AdaptSnapshot(snapshot, state)
    local p = planner(state)
    p.issues, p.adapted = issues, adapted
    local byAddress, wants, done = {}, {}, {}
    for _, slot in ipairs(p.state) do byAddress[slot.address] = slot end
    for _, entry in ipairs(snapshot.entries) do wants[entry.address] = entry end

    local function emptyFor(item, except)
        -- New farming loot stays in carried bags. Never evacuate it into the bank.
        for _, slot in ipairs(p.state) do
            if not slot.bank and slot ~= except and not slot.item and not done[slot.address]
                and fits(slot, item) then return slot end
        end
    end
    local function donorFor(entry, target)
        local best, bestAmount
        -- Prefer carried items; the personal bank is scanned second.
        for pass = 1, 2 do
            for _, slot in ipairs(p.state) do
                local item = slot.item
                if slot ~= target and item and item.key == entry.key
                    and slot.bank == (pass == 2) and not done[slot.address] then
                    local wanted = wants[slot.address]
                    local reserved = wanted and wanted.key == item.key and wanted.count or 0
                    local available = item.count - reserved
                    if available > 0 and (not best or (entry.guid and item.guid == entry.guid)) then
                        best, bestAmount = slot, available
                    end
                end
            end
            if best then return best, bestAmount end
        end
    end

    for _, entry in ipairs(snapshot.entries) do
        local target = byAddress[entry.address]
        local blocked = false
        if not target or target.bank then
            p:issue("Original slot is unavailable for " .. entry.link .. ".")
            blocked = true
        elseif not fits(target, entry) then
            p:issue("Original bag cannot hold " .. entry.link .. ".")
            blocked = true
        end
        if not blocked then
            local here = target.item
            if here and here.key ~= entry.key then
                local donor, available = donorFor(entry, target)
                if donor then
                    local empty = emptyFor(here, target)
                    if empty then p:move(target, empty, here.count)
                    -- Whole-stack swaps resolve cycles even with completely full bags.
                    elseif not donor.bank and available == donor.item.count
                        and fits(donor, here) and donor.item.count <= entry.count then
                        p:move(donor, target, donor.item.count, true)
                    else
                        p:issue("Free a compatible bag slot to make room for " .. entry.link .. ".")
                        blocked = true
                    end
                else
                    p:issue("Missing " .. entry.link .. "; original slot left unchanged.")
                    blocked = true
                end
            end
        end
        if not blocked then
            local here = target.item
            if here and here.count > entry.count then
                local excess = here.count - entry.count
                -- First put surplus directly into another saved stack that needs it.
                for _, other in ipairs(snapshot.entries) do
                    local dest = byAddress[other.address]
                    if excess > 0 and dest ~= target and other.key == entry.key and dest
                        and (not dest.item or dest.item.key == entry.key) and fits(dest, here) then
                        local n = math.min(excess, other.count - (dest.item and dest.item.count or 0))
                        if n > 0 then p:move(target, dest, n); excess = excess - n end
                    end
                end
                if excess > 0 then
                    local empty = emptyFor(here, target)
                    if empty then p:move(target, empty, excess)
                    else p:issue("Free a compatible bag slot for extra " .. entry.link .. "."); blocked = true end
                end
            end
            if not blocked then
                while (target.item and target.item.count or 0) < entry.count do
                    local donor, available = donorFor(entry, target)
                    if not donor then
                        p:issue("Missing " .. (entry.count - (target.item and target.item.count or 0))
                            .. " x " .. entry.link .. ".")
                        break
                    end
                    local n = math.min(available, entry.count - (target.item and target.item.count or 0))
                    p:move(donor, target, n)
                end
                -- Protect even a partially restored stack from later donors.
                done[entry.address] = true
            end
        end
    end
    return p
end
