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
return checks
