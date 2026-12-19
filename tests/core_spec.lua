local Core = ns.Core
local tests = 0
local function check(value, label) assert(value, label); tests = tests + 1 end
local function item(id, count, opts)
    local v = {key = "item:" .. id, itemID = id, count = count or 1, maxStack = 20,
        family = 0, bankAllowed = true, link = "[Item " .. id .. "]"}
    for k, x in pairs(opts or {}) do v[k] = x end
    return v
end
local function state(bags, bank, family)
    local s = {}
    for index = 1, bags do
        s[#s + 1] = {address = "0:" .. index, bag = 0, slot = index, family = family or 0, bank = false}
    end
    for index = 1, bank do
        s[#s + 1] = {address = "6:" .. index, bag = 6, slot = index, family = 0, bank = true}
    end
    return s
end
local function snapshot(s)
    local result = {entries = {}}
    for _, slot in ipairs(s) do
        if not slot.bank and slot.item then
            local e = Core.Copy(slot.item)
            e.address = slot.address
            result.entries[#result.entries + 1] = e
        end
    end
    return result
end
local function totals(s)
    local t = {}
    for _, slot in ipairs(s) do
        if slot.item then t[slot.item.key] = (t[slot.item.key] or 0) + slot.item.count end
    end
    return t
end
local function conserved(before, after)
    local a, b = totals(before), totals(after)
    for key, n in pairs(a) do check(b[key] == n, "lost/created item " .. key) end
    for key, n in pairs(b) do check(a[key] == n, "created item " .. key) end
end
local function exact(saved, after)
    local by = {}
    for _, slot in ipairs(after) do by[slot.address] = slot.item end
    for _, e in ipairs(saved.entries) do check(Core.SameItem(e, by[e.address]), "layout mismatch " .. e.address) end
end
local function validateActions(original, plan)
    local virtual, by = Core.Copy(original), {}
    for _, slot in ipairs(virtual) do by[slot.address] = slot end
    for _, a in ipairs(plan.actions) do
        local source, target = by[a.source], by[a.target]
        check(Core.SameItem(source.item, a.beforeSource), "bad source precondition")
        check(Core.SameItem(target.item, a.beforeTarget), "bad target precondition")
        check(Core.Fits(target, source.item), "incompatible destination")
        if a.swap then
            check(a.amount == source.item.count and target.item.key ~= source.item.key, "unsafe swap")
            check(Core.Fits(source, target.item), "incompatible reverse swap")
            source.item, target.item = target.item, source.item
        else
            check(not target.item or target.item.key == source.item.key, "unsafe merge")
            local incoming = Core.Copy(source.item)
            if a.amount == source.item.count then source.item = nil
            else source.item.count = source.item.count - a.amount end
            if target.item then target.item.count = target.item.count + a.amount
            else target.item = incoming; target.item.count = a.amount end
        end
        check(Core.SameItem(source.item, a.afterSource), "bad source postcondition")
        check(Core.SameItem(target.item, a.afterTarget), "bad target postcondition")
    end
    conserved(original, virtual)
    return virtual
end

check(Core.ItemKey("|cff00ff00|Hitem:123:4:::::::60:102|h[Test]|h|r")
    == Core.ItemKey("|Hitem:123:4:0:0:0:0:0:0:61:103|h[Other language]|h"), "normalize display fields")
check(Core.ItemKey("item:123:4") ~= Core.ItemKey("item:123:5"), "preserve enchantments")
check(Core.ItemKey("item:123::::::6") ~= Core.ItemKey("item:123::::::7"), "preserve suffixes")
check(Core.ItemKey("not an item") == nil, "reject unreadable items")

do -- Slot limits count empty physical slots and span bag boundaries.
    local s = state(6, 2)
    s[1].item, s[3].item, s[6].item = item(1), item(3), item(6)
    s[4].bag, s[4].address = 1, "1:1"
    s[5].bag, s[5].address = 1, "1:2"
    s[6].bag, s[6].address = 1, "1:3"
    local top = Core.SelectSaveSlots(s, 2, false)
    check(#top == 2 and top[1] == s[1] and top[2] == s[2], "empty slots count toward top limit")
    local bottom = Core.SelectSaveSlots(s, 4, true)
    check(#bottom == 4 and bottom[1] == s[3] and bottom[4] == s[6], "bottom selection spans bags")
    check(#Core.SelectSaveSlots(s, 0, true) == 6, "zero saves all carried slots")
    check(#Core.SelectSaveSlots(s, 100, false) == 6, "oversized limit clamps to capacity")
    check(#Core.SelectSaveSlots(s, nil, false) == 6, "existing settings default to all")
    local reagent = {address = "5:1", bag = 5, slot = 1, bank = false, family = 0, item = item(99)}
    table.insert(s, 7, reagent)
    check(#Core.SelectSaveSlots(s, 0, false) == 6, "reagent slots excluded from save-all")
    local tail = Core.SelectSaveSlots(s, 2, true)
    check(tail[1] == s[5] and tail[2] == s[6], "reagent slots excluded before bottom counting")
    local duplicate = state(3, 2)
    duplicate[1].item, duplicate[3].item = item(1, 5), item(1, 5)
    local saved = snapshot({duplicate[3]})
    local p = Core.Deposit(saved, duplicate)
    local after = validateActions(duplicate, p)
    check(after[1].item.count == 5 and not after[3].item, "bank saved bottom stack before identical top stack")
end

do -- Bank only saved quantities, leave new loot and keep supplies alone.
    local s = state(6, 8)
    s[1].item, s[2].item, s[3].item = item(1, 5), item(2, 1), item(3, 10)
    local saved = snapshot(s)
    saved.entries[2].keep = true
    s[1].item.count = 13
    s[4].item = item(99, 2)
    local p = Core.Deposit(saved, s)
    local after = validateActions(s, p)
    check(after[1].item.count == 8, "deposit respects saved quantity")
    check(after[2].item.itemID == 2, "keep supplies")
    check(after[4].item.itemID == 99, "keep new loot")
    check(#p.issues == 0, "deposit unexpectedly blocked")
    local r = Core.Restore(saved, after)
    exact(saved, validateActions(after, r))
    check(#r.issues == 0, "restore unexpectedly blocked")
end
do -- Full bag permutation requires safe occupied-slot swaps.
    local s = state(3, 0)
    for i = 1, 3 do s[i].item = item(i, 1, {maxStack = 1}) end
    local saved = snapshot(s)
    s[1].item, s[2].item, s[3].item = s[2].item, s[3].item, s[1].item
    local p = Core.Restore(saved, s)
    exact(saved, validateActions(s, p))
    check(#p.issues == 0, "full bag cycle")
end
do -- Saved duplicate stacks were merged in the bank.
    local s = state(5, 2)
    s[1].item, s[2].item, s[3].item = item(1, 7), item(1, 8), item(2, 1)
    local saved = snapshot(s)
    s[1].item, s[2].item, s[3].item = nil, nil, nil
    s[6].item, s[7].item = item(1, 15), item(2, 1)
    local p = Core.Restore(saved, s)
    exact(saved, validateActions(s, p))
    check(#p.issues == 0, "merged bank stack splitting")
end
do -- Full bags plus bank donors must not silently bank farming loot.
    local s = state(1, 1)
    s[1].item = item(1)
    local saved = snapshot(s)
    s[1].item, s[2].item = item(99), item(1)
    local p = Core.Restore(saved, s)
    check(#p.actions == 0 and #p.issues == 1, "report bag-space blockage")
    check(p.state[1].item.itemID == 99, "do not bank farming loot")
end
do -- Missing and prohibited items; never substitute different enchantments.
    local s = state(4, 1)
    s[1].item, s[2].item = item(1, 1, {bankAllowed = false}), item(2, 1, {key = "item:2:100"})
    local saved = snapshot(s)
    local d = Core.Deposit(saved, s)
    check(#d.issues == 1 and d.state[1].item.itemID == 1, "unbankable item left alone")
    s[2].item = nil
    s[5].item = item(2, 1, {key = "item:2:200"})
    local p = Core.Restore(saved, s)
    check(#p.actions == 0 and #p.issues == 1, "do not substitute an enchanted item")
end
do -- Specialized bags may accept only the corresponding item families.
    local s = state(2, 1)
    s[1].family = 2
    s[1].item = item(1, 3, {family = 2})
    local saved = snapshot(s)
    s[1].item, s[2].item, s[3].item = item(2, 1, {family = 2}), nil, item(1, 3, {family = 2})
    local p = Core.Restore(saved, s)
    exact(saved, validateActions(s, p))
    check(p.state[2].item.itemID == 2, "evacuate to compatible slot")
end
do -- Keep applies to identical stacks everywhere in the saved layout.
    local s = state(3, 2)
    s[1].item, s[2].item = item(1, 2), item(1, 3)
    local saved = snapshot(s); saved.entries[1].keep = true
    check(#Core.Deposit(saved, s).actions == 0, "same-type keep rule")
end
do -- Existing bank stacks are filled first; a full bank reports partial work.
    local s = state(2, 1)
    s[1].item, s[3].item = item(1, 5), item(1, 18)
    local saved = snapshot(s)
    local p = Core.Deposit(saved, s)
    local after = validateActions(s, p)
    check(after[3].item.count == 20 and after[1].item.count == 3, "partial bank fill")
    check(#p.issues == 1, "full bank issue")
end
do -- Changed capacities map logical positions without rewriting the saved save.
    local function inventory(capacities)
        local result = {}
        for bag = 0, 4 do
            for slot = 1, capacities[bag] or 0 do
                result[#result + 1] = {address = Core.Address(bag, slot), bag = bag,
                    slot = slot, family = 0, bank = false}
            end
        end
        return result
    end
    local function configured(s, capacities, bottom)
        local saved = snapshot(s)
        saved.configs, saved.fromBottom = {}, bottom
        for bag = 0, 4 do saved.configs[bag] = {size = capacities[bag] or 0, family = 0} end
        return saved
    end
    for _, bottom in ipairs({false, true}) do
        local capacities = {[0] = 4, [1] = 4}
        local old = inventory(capacities)
        old[2].item, old[5].item, old[8].item = item(1), item(2), item(3)
        local saved = configured(old, capacities, bottom)
        local current = inventory({[0] = 3, [1] = 7})
        local mapped, issues = Core.AdaptSnapshot(saved, current)
        local offset = bottom and 2 or 0
        check(mapped.entries[1].address == current[2 + offset].address, "map distance from selected edge")
        check(mapped.entries[2].address == current[5 + offset].address, "map across new bag boundary")
        check(mapped.entries[3].address == current[8 + offset].address and #issues == 0, "preserve saved gaps")
        check(saved.entries[2].address == "1:1" and saved.configs[0].size == 4, "saved layout is immutable")
        for i = 1, 3 do
            current[#current + 1] = {address = "6:" .. i, bag = 6, slot = i, bank = true,
                family = 0, item = item(i)}
        end
        local p = Core.Restore(saved, current)
        local after = validateActions(current, p)
        exact(mapped, after)
        check(#p.issues == 0 and p.adapted, "changed-capacity restore succeeds")
        check(#Core.Restore(saved, after).actions == 0, "adaptive restore is idempotent")
    end
    local old = inventory({[0] = 8})
    old[5].item, old[8].item = item(1), item(2)
    local saved = configured(old, {[0] = 8})
    local mapped = Core.AdaptSnapshot(saved, inventory({[0] = 5}))
    check(mapped.entries[1].address == "0:4" and mapped.entries[2].address == "0:5", "shrink gaps to fit in order")

    old = inventory({[0] = 8})
    old[5].item, old[7].item, old[8].item = item(1), item(2), item(3)
    for _, bottom in ipairs({false, true}) do
        saved = configured(old, {[0] = 8}, bottom)
        local issues
        mapped, issues = Core.AdaptSnapshot(saved, inventory({[0] = 2}))
        check(#mapped.entries == 2 and #issues == 1, "too-small bags report partial layout")
        check(mapped.entries[1].itemID == (bottom and 2 or 1)
            and mapped.entries[2].itemID == (bottom and 3 or 2), "capacity shortage prioritizes selected edge")
        check(mapped.entries[1].slot == 1 and mapped.entries[2].slot == 2, "capacity shortage preserves order")
    end
    saved = configured(old, {[0] = 8})
    local current = inventory({[0] = 1, [1] = 1, [2] = 1})
    current[2].family, current[3].family = 2, 4
    saved.entries[1].family, saved.entries[2].family, saved.entries[3].family = 2, 0, 4
    mapped = Core.AdaptSnapshot(saved, current)
    check(#mapped.entries == 3, "specialized-bag remapping finds compatible slots for all items")
    check(mapped.entries[1].address == "1:1" and mapped.entries[2].address == "0:1"
        and mapped.entries[3].address == "2:1", "relocate reserved stacks when compatibility requires it")
    current = inventory({[0] = 1})
    current[1].family = 8
    current[2] = {address = "5:1", bag = 5, slot = 1, bank = false, family = 0}
    local issues
    mapped, issues = Core.AdaptSnapshot(saved, current)
    check(#mapped.entries == 0 and #issues == 3, "incompatible and reagent slots are never targets")

    math.randomseed(60192)
    for iteration = 1, 100 do
        local bottom = iteration % 2 == 0
        old = inventory({[0] = 6, [1] = 6})
        local count = math.random(1, 6)
        for i = 1, count do old[i * 2].item = item(i, math.random(1, 20)) end
        saved = configured(old, {[0] = 6, [1] = 6}, bottom)
        local capacity = math.random(count, 20)
        current = inventory({[0] = capacity})
        for i = 1, count do
            current[#current + 1] = {address = "6:" .. i, bag = 6, slot = i,
                bank = true, family = 0, item = Core.Copy(saved.entries[i])}
        end
        mapped = Core.AdaptSnapshot(saved, current)
        local p = Core.Restore(saved, current)
        exact(mapped, validateActions(current, p))
        check(#p.issues == 0 and #mapped.entries == count, "random changed-bag restore")
        local last = 0
        for _, entry in ipairs(mapped.entries) do
            check(entry.slot > last and entry.slot <= capacity, "random mapped order and bounds")
            last = entry.slot
        end
    end
end

do -- Randomized round trips with merged stacks, random bank order and farm loot.
    math.randomseed(89273)
    for iteration = 1, 300 do
        local s = state(24, 30)
        for i = 1, math.random(1, 10) do s[i].item = item(math.random(1, 6), math.random(1, 20)) end
        local saved = snapshot(s)
        local d = Core.Deposit(saved, s)
        local banked = validateActions(s, d)
        check(#d.issues == 0, "random deposit")
        -- Add unrelated farming loot in original target positions.
        for i = 1, math.random(0, 5) do banked[i].item = item(99, math.random(1, 20)) end
        for i = 25, 53 do
            local j = math.random(25, 54)
            banked[i].item, banked[j].item = banked[j].item, banked[i].item
        end
        local r = Core.Restore(saved, banked)
        local restored = validateActions(banked, r)
        exact(saved, restored)
        check(#r.issues == 0, "random restore")
        check(#Core.Restore(saved, restored).actions == 0, "restore idempotence")
    end
end
return tests
