LakoBagRestore 1.1.6
For World of Warcraft: Forever 1.60.1 (Interface 16001)

INSTALL
Extract the LakoBagRestore folder into your game's Interface/AddOns folder.
The resulting path must be Interface/AddOns/LakoBagRestore/LakoBagRestore.toc.
Fully restart WoW after installing a new addon, then enable LakoBagRestore
on the character selection screen.

YOUR FARMING WORKFLOW
Open the addon with /lb or the restore-arrow button beside Baganator's
top-left bag or bank buttons. Clicking either button toggles the addon window.
You can save and manage layouts anywhere. Depositing and restoring items
require an open bank.

1. Arrange your carried items exactly as you want them. Set Slots to save in
   the left sidebar, and optionally tick Count from bottom.
2. Type /lb and click Save layout.
3. Tick Keep beside anything you need while farming: hearthstone, food,
   potions, tools, etc. The normal Hearthstone is kept by default.
   Keep applies to all identical stacks of that item, including other saved
   stacks. Items with different enchants or suffixes are treated separately.
4. Open your personal bank at a banker, then click the restore-arrow button
   beside Baganator's top-left buttons to open the addon. It never opens
   automatically when you visit a banker. /lb also opens it manually.
5. Click Put in Bank. Saved item types are deposited, up to their saved
   quantities. Checked Keep items stay in your bags. Equipped gear stays worn.
6. Go farming, then sell/unload enough loot to make room for the returning items.
7. Return to the banker and click Restore Inventory. Saved items are returned to their
   physical bag slots with their saved stack sizes, as far as available.

Save layout is a deliberate action: it never automatically replaces your
saved layout after farming or sorting. Multiple named layouts are stored
separately for each character. Previous layout swaps the selected layout's
current save and its own backup; it does not move items.

NAMED LAYOUTS
The right sidebar lists your layouts. Click a name to select it; the selected
row is marked with a colored strip. Save layout updates that selection.
Put in Bank and Restore Inventory use the selected layout's saved items.

New layout (below the list) asks for a name and creates an empty layout.
Then click Save layout to capture the items you want to store in it. Rename
and Delete are above the list. Names must be unique. Delete asks for
confirmation, and /lb undelete recovers the last deleted layout.

Each layout keeps its own slot count, direction, Keep selections and previous
save. Switching layouts does not move items. Layout editing and switching are
disabled while a transfer runs. The list scrolls when you have many layouts.

INCLUDE OTHER LAYOUTS
The checkbox underneath Count from bottom is off by default. When checked,
Put in Bank also deposits items from every other saved layout, in addition
to the selected layout. Only the currently selected layout's Keep selections
protect items; Keep selections in the other layouts are ignored.

The checkbox preference is remembered separately for each layout and takes
effect on the next Put in Bank click. Shared saved stacks are not counted
multiple times. Distinct equipment copies are included when identifiable.
Unsaved/deleted layouts and previous-save backups are not included. The
reagent bag stays excluded. Restore Inventory still uses only the selected
layout, regardless of this checkbox.

Your old single save becomes Layout 1 automatically, preserving the saved
items, Keep choices, slot range and previous save. Updating does not replace
your existing layouts.

SAVING PART OF YOUR BAGS
Slots to save limits the physical carried slots considered by Save layout.
The default 0 means all slots. A positive number selects that many slots from
the top, or the bottom when Count from bottom is checked. Empty slots count
toward this limit. The reagent bag is always excluded, including from the
bottom count. The count runs across your combined ordinary carried bags; it is
not a separate limit for each equipped bag. Bank slots are never included.

Changing these controls applies to the next Save layout action. Existing
saved layouts stay intact until you save again. The saved summary shows the
range used for that layout. Only items in the selected slots are recorded;
if the selected slots are all empty, the previous saved layout is retained.
The original occupied positions and stack sizes are restored as before.

Use Baganator Single view with sorting off for physical bag-slot order.
Category grouping and visual empty-space placement do not change the physical
slot order used to select the range.

BAGANATOR IGNORED-SLOT SYNC
Selecting a layout updates Baganator's Ignored slots direction and this
character's Ignored bag slots count to match its saved range settings.
For example: 2 from bottom becomes From the bottom / 2; 20 from top becomes
From the top / 20. Editing the count or Count from bottom also syncs it.

Zero means all ordinary bag slots in this addon, so it sets Baganator's
ignored count to that capacity (reagent bag excluded). Counts above current
capacity are capped to the available ordinary slots. The active layout is
also applied at login/reload. This does not trigger a sort or change Arrange
items or the ignored BANK slot count. Missing Baganator is silently skipped.

BAGANATOR / ELLESMEREUI / OTHER BAG ADDONS
The addon uses the live container APIs and the bank interaction events.
It does not replace your bag window or require Baganator or Syndicator.
It still recognizes an open banker if another addon hides Blizzard's bank frame.

The bag and bank openers use Baganator's native icon-button template and skin.
They follow the top-left buttons in single and category views, including
when the skin changes.

The addon window uses flat panels, a compact action sidebar, and separate
Keep/item/quantity/slot columns. With EllesmereUI's skinning API, its fonts,
backgrounds, buttons and checks follow your EUI theme automatically.

For the same visible arrangement in Baganator, use Single view and switch
sorting off (Sort: Off / manual ordering). Keep the same bag display settings.
A category view arranges items independently of their physical slots, so a
physical slot restore cannot force its displayed category order. Do not click
Sort or move items while a transfer runs. Automatic sorting can change the
layout again; disable it for this workflow.

BEHAVIOR AND LIMITS
Routine actions never print to chat. Progress and feedback appear in the
window footer. Hover the footer for missing-item or transfer details.
Only an explicit /lb debug request prints diagnostic output to chat.

- Works only at an open personal bank; account and guild banks are excluded.
- Saves backpack and ordinary carried bag slots. The reagent bag is always
  excluded from saving, slot counting and item transfers. Existing saved
  reagent-bag entries are removed automatically, leaving other saved items
  intact. Equipment slots, bag equipment slots and the keyring are excluded.
- Missing items are reported in the window; other possible moves still run. Nothing
  is purchased, replaced with a different enchant, equipped, mailed or destroyed.
- Cannot-bank items stay in your bags and are reported in the window.
- Restore preserves new farming loot. It moves blocking loot into compatible
  empty carried slots. It never automatically banks that farming loot.
- Originally empty slots can hold new loot after restoring. The saved occupied
  slots, saved item variants and saved quantities are what Restore recreates.
- Banked copies of an identical item type can be used to replace consumed ones.
  It does not duplicate items. Identical item copies may be interchangeable;
  gear GUIDs are preferred when choosing between available identical donors.
- New loot of a saved item type may be used for Restore. Surplus quantities
  stay carried, so you need space for extra stacks when splitting them off.
- Put in Bank is an action on the items currently carried: each click can bank
  up to the saved quantities again. Use Restore after your farming session.
- Changing bags does not require saving a new layout. Restore maps the saved
  order across your current ordinary bags, counting from the saved top/bottom
  edge. It preserves gaps when possible, closing them as needed in smaller bags.
  Specialized bags use compatible slots; this may change the visible order.
  Items without room are reported and left where they are. Reagent bags remain
  excluded. The saved layout and the displayed saved bag/slot numbers are kept
  intact, so the original positions return when you re-equip the original bags.
- Full-bag cycles can be restored by swapping compatible whole stacks. Retrieving
  bank items into occupied slots, or separating excess stacks, may need free
  compatible bag slots. Free space and click Restore again if instructed.
- Transfers run sequentially and verify each move before continuing. Item locks
  are allowed to settle. Unexpected inventory changes or unconfirmed moves stop
  the transfer; the addon does not blindly retry a failed operation.
- Transfers no longer wait a fixed quarter-second per move. The next move
  starts immediately after a confirmed, unlocked result; actual throughput
  still depends on the game's response time. No moves are sent while idle.
- Uncached unrelated bank items do not block transfers. Saved stack metadata
  can be reused, and required missing item data is requested automatically.
  The transfer retries while data loads, for up to 12 seconds. Stop, bank
  closure and combat also cancel a pending data load.
- Layout dialogs use an opaque background and a dimmed overlay. Delete uses
  a compact confirmation; inventory text cannot show through the popup.
- Closing the bank, entering combat or clicking Stop cancels further moves.
  Already completed moves stay completed. Put down any held item before retrying.
  Closing just the addon window does not stop a running transfer.

COMMANDS
/lb                  Open/close the window
/lb save             Save the current bag layout
/lb bank             Bank saved item types, respecting Keep
/lb restore          Restore the saved slots and quantities
/lb stop             Stop further moves
/lb undo             Select the previous saved layout
/lb undelete         Recover the most recently deleted named layout
/lb debug            Print client version and accessible personal-bank IDs
/lakobagrestore      Long form; supports the same subcommands

VALIDATION
Lua 5.1 syntax checked. Tested with the shipping planner/controller in a mocked
client: 300 randomized bank/restore round trips, item conservation, full-bag
cycles, duplicate/merged stacks, partial bank capacity, specialized bags,
Keep rules, missing/enchanted items, delayed locks, failed destinations, user
cursor ownership, manual changes, changed bag sizes, combat and bank closure.
This build has not been run inside a live WoW Forever client. If the client
reports an error, provide the Lua error text plus the /lb debug output.

API reference checked against Blizzard's exported Forever UI declarations:
https://github.com/Gethe/wow-ui-source/tree/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated
and the Forever Camelot bank UI implementation. No external addon dependency.
