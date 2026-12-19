# LakoBagRestore

Save your **WoW Forever** inventory layout, bank items to free space for farming,
and restore saved items to their original bag slots and stack sizes.

## Install and update with WowUp

1. Select **WoW Forever** in WowUp.
2. Open **Get Addons → Install from URL**.
3. Paste **https://github.com/Surlako/LakoBagRestore** and install.

WowUp tracks the repository's published releases. Enable **Auto Update** in
WowUp if you want it to install new releases automatically. Source edits become
an update when a new version is released, rather than on every unversioned commit.

For a manual install, download the `LakoBagRestore-vX.Y.Z-forever.zip` asset from
[Releases](https://github.com/Surlako/LakoBagRestore/releases/latest). Extract its
`LakoBagRestore` folder into `Interface/AddOns` and restart WoW.

## Use

Open the window with the **restore-arrow icon beside Baganator's top-left bag
or bank buttons**, or type `/lb`. Both shortcuts inherit Baganator's current skin
and stay aligned when its view or skin changes. You can save and manage layouts
away from a banker; depositing and restoring items require an open bank.
Opening the bank does not automatically open the addon window.

1. Arrange your bags and open `/lb`. Set **Slots to save** (0 = all slots),
   optionally check **Count from bottom**, then click **Save layout**.
2. Tick **Keep** beside supplies you need while farming. The Hearthstone is kept
   by default. Keep applies to all identical stacks.
3. At a banker, click **Put in Bank**.
4. After farming, free enough bag space, return to a banker, and click **Restore Inventory**.

Works on physical carried slots and the personal bank. Missing or unbankable
items are reported in the window footer (hover for details). New farming loot stays carried and may be moved aside into
empty bag slots. Combat, closing the bank, or Stop cancels further transfers.

Changing bags does not invalidate your layouts. Restore maps their saved order
across your current ordinary bags, preserving distance from the saved top/bottom
edge and gaps where possible. Smaller bags close gaps as needed; items without
room are reported and left where they are. Specialized bags use compatible slots,
which may change item order. The original save stays intact, including the saved
bag/slot numbers shown in the list. Reagent bags remain excluded.

**Baganator:** use **Single view** with sorting off and keep the same display
settings. Category views have their own visual order. Other bag addons can work
alongside this addon because it uses the game's container APIs.

Named layouts are stored separately per character. The list on the right selects
which layout **Save layout**, **Put in Bank** and **Restore Inventory** operate on.
Each layout has its own saved inventory, Keep selections, slot count/direction and
previous save. **Previous layout** recovers an overwritten save for the selection.

**Include other layouts**, below Count from bottom, makes **Put in Bank** include
the other saved layouts too. Only the selected layout's **Keep** choices protect
items; other layouts' Keep choices are ignored. The setting is off by default
and remembered per layout. Shared items are not double-counted, the reagent bag
stays excluded, and **Restore Inventory** still uses only the selected layout.

Use **New layout** below the list to create a named slot, then **Save layout** to
capture your bags. **Rename** and **Delete** sit above the list. Delete asks for
confirmation; `/lb undelete` recovers the most recently deleted layout. Existing
single-layout saves migrate to **Layout 1** automatically, including their backup
and range settings. `/lb debug` prints useful troubleshooting details.

The slot count spans the combined ordinary carried bags and includes empty
slots. The reagent bag is always excluded, including when counting from the
bottom. It is also left untouched by bank/restore transfers.
Changing the count or direction takes effect the next time you save; existing
layouts are preserved until then. Range selection follows physical slot order
(use Single view with sorting off), independently of visual category grouping.

When you select a layout, Baganator's **Ignored slots** direction and
**Ignored bag slots** count follow that layout. Editing the count/direction
also syncs them. For example, 2 from bottom sets **From the bottom / 2**;
20 from top sets **From the top / 20**. Zero/all maps to ordinary bag capacity,
excluding the reagent bag. This does not trigger sorting or change Arrange
items or the ignored bank-slot count.

Transfers advance as soon as each move is confirmed and unlocked, without a
fixed per-item delay. Existing saved reagent-bag entries are removed on upgrade;
the other saved items and layout names are retained.

The window uses a compact sidebar and a list with Keep, item, quantity and
bag/slot columns. When EllesmereUI's skinning API is available, the window and
controls follow your EUI theme; otherwise they use a flat dark style.

See [the full guide](LakoBagRestore/README.txt) for stack behavior, bag changes,
space requirements, commands and limitations.

## Development and releases

Addon source is in `LakoBagRestore/`; tests and packaging files stay outside
the installable ZIP. No external addons are required.

```sh
python -m pip install lupa==2.8
python tests/run_tests.py
python scripts/package.py
```

To publish an update, change the addon and bump `## Version` in
`LakoBagRestore/LakoBagRestore.toc` (for example to `1.0.1`), then commit to
`main`. GitHub Actions checks the addon, packages it, and publishes a tagged
release with a `-forever.zip` asset for WowUp. The workflow can also be run
manually from Actions. Existing releases are never overwritten.

Validation covers Lua 5.1 syntax, 300 randomized bank/restore round trips,
item conservation, full bags, merged stacks, missing items, specialized bags,
cursor transactions, item locks, interrupted transfers and UI initialization.
**This initial build still needs testing inside a live WoW Forever client.**

MIT licensed; see [LICENSE](LICENSE).
