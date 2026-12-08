local Store = ns.Layouts
local checks = 0
local function check(value, label) assert(value, label); checks = checks + 1 end
local old = {entries = {{key = "item:1", count = 2, keep = true}}}
local backup = {entries = {{key = "item:2", count = 1}}}
local db = {snapshot = old, previous = backup, saveSlotCount = 48, saveFromBottom = true}
Store.Initialize(db)
local one = Store.Active(db)
check(one.name == "Layout 1" and one.snapshot == old and one.previous == backup, "migrate save and backup without data loss")
check(one.saveSlotCount == 48 and one.saveFromBottom and one.snapshot.entries[1].keep, "migrate range and Keep settings")
Store.Initialize(db)
check(#db.layouts == 1 and Store.Active(db) == one, "migration is idempotent")
local two = assert(Store.Create(db, "  Farming  "))
check(two.name == "Farming" and Store.Active(db) == two, "create and select trimmed name")
check(two.snapshot == nil and two.saveSlotCount == 0 and not two.saveFromBottom, "new layouts start independently")
two.snapshot = {entries = {{key = "item:3", count = 10}}}
two.saveSlotCount, two.saveFromBottom = 12, false
assert(Store.Select(db, one.id))
check(Store.Active(db).snapshot == old and Store.Active(db).saveSlotCount == 48, "switch restores own save and range")
assert(Store.Rename(db, two.id, "Consumables"))
check(two.name == "Consumables" and two.snapshot.entries[1].key == "item:3", "rename preserves saved items")
check(not Store.Create(db, "consumables"), "prevent duplicate names")
check(not Store.Rename(db, one.id, "   "), "prevent blank names")
check(not Store.Create(db, "|cff00ff00hidden"), "prevent color-control names")
check(not Store.Select(db, 9999) and Store.Active(db) == one, "invalid selection leaves active layout intact")
local newID = db.nextLayoutID
assert(Store.Delete(db, two.id))
check(#db.layouts == 1 and Store.Active(db) == one, "delete another layout does not change current save")
local recovered = assert(Store.Undelete(db))
check(recovered == two and recovered.snapshot.entries[1].count == 10, "recover deleted layout and content")
check(not Store.Undelete(db), "undelete cannot insert duplicates")
assert(Store.Delete(db, two.id))
local third = assert(Store.Create(db, "Third"))
check(third.id >= newID and third.id ~= two.id, "IDs are not reused after deletion")
assert(Store.Delete(db, one.id)); assert(Store.Delete(db, third.id))
check(#db.layouts == 1 and not Store.Active(db).snapshot, "deleting last layout leaves a safe empty selection")
check(Store.Undelete(db).snapshot == nil, "recover last deleted empty layout")
local regular = {bag = 0, address = "0:8", itemID = 111, count = 2}
local reagent = {bag = 5, address = "5:1", itemID = 999, count = 4}
local function legacySnapshot(bottom)
    return {entries = {ns.Core.Copy(regular), ns.Core.Copy(reagent)},
        configs = {[0] = {size = 8, family = 0}, [5] = {size = 4, family = 0}},
        selectedSlots = 6, fromBottom = bottom}
end
local legacy = {snapshot = legacySnapshot(true), previous = legacySnapshot(false), saveSlotCount = 6}
Store.Initialize(legacy)
local migrated = Store.Active(legacy)
check(#migrated.snapshot.entries == 1 and migrated.snapshot.entries[1].itemID == 111,
    "remove reagent entries from existing save without touching ordinary items")
check(migrated.snapshot.configs[5] == nil and migrated.snapshot.selectedSlots == 2,
    "remove reagent capacity from saved bottom range")
check(#migrated.previous.entries == 1 and migrated.saveSlotCount == 6,
    "clean backup while retaining configured slot limit")
Store.Initialize(legacy)
check(migrated.snapshot.selectedSlots == 2, "reagent migration happens once")
local banking = {}
local main = Store.Active(banking)
main.snapshot = {entries = {
    {key = "item:1", count = 4, keep = true},
    {key = "item:2", count = 3}, {key = "item:2", count = 2},
}}
local extra = assert(Store.Create(banking, "Other"))
extra.snapshot = {entries = {
    {key = "item:1", count = 20}, {key = "item:2", count = 4},
    {key = "item:3:100", count = 2, keep = true},
    {key = "item:3:200", count = 1},
    {key = "item:99", count = 5, bag = 5, address = "5:1"},
}}
Store.Create(banking, "Unsaved")
Store.Select(banking, main.id)
check(Store.DepositSnapshot(banking) == main.snapshot, "other layouts disabled by default")
main.includeOtherLayouts = true
local combined = Store.DepositSnapshot(banking)
local byKey = {}
for _, entry in ipairs(combined.entries) do byKey[entry.key] = entry end
check(#combined.entries == 4 and not byKey["item:99"], "include saved layouts only and exclude reagent entries")
check(byKey["item:1"].count == 20 and byKey["item:2"].count == 5, "shared items use maximum total per layout")
check(byKey["item:1"].keep and not byKey["item:3:100"].keep, "only current layout Keep choices protect items")
check(byKey["item:3:100"] and byKey["item:3:200"], "distinct enchants stay separate")
check(main.snapshot.entries[1].count == 4 and extra.snapshot.entries[3].keep, "combined plan does not mutate real saves")
Store.Select(banking, extra.id)
check(Store.DepositSnapshot(banking) == extra.snapshot and main.includeOtherLayouts, "checkbox preference belongs to each layout")
extra.includeOtherLayouts = true
local switched = Store.DepositSnapshot(banking)
local switchedByKey = {}
for _, entry in ipairs(switched.entries) do switchedByKey[entry.key] = entry end
check(not switchedByKey["item:1"].keep and switchedByKey["item:3:100"].keep, "Keep protection follows selected layout")
local gear = {}
local gearOne = Store.Active(gear)
gearOne.includeOtherLayouts = true
gearOne.snapshot = {entries = {{key = "item:77", count = 1, maxStack = 1, guid = "Gear-A"}}}
local gearTwo = Store.Create(gear, "Second copy")
gearTwo.snapshot = {entries = {{key = "item:77", count = 1, maxStack = 1, guid = "Gear-B"}}}
local gearShared = Store.Create(gear, "Same copy")
gearShared.snapshot = ns.Core.Copy(gearOne.snapshot)
Store.Select(gear, gearOne.id)
check(Store.DepositSnapshot(gear).entries[1].count == 2, "distinct gear copies counted once each across layouts")
return checks
