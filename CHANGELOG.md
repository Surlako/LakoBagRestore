# Changelog

## 1.1.6

- Restore now adapts to changed bag sizes and types without requiring a new save.
- Maps saved order and gaps across current ordinary bags, anchored to the saved
  top/bottom edge. Closes gaps when smaller bags require it.
- Finds compatible positions for specialized bags and restores what fits if
  capacity is insufficient, reporting remaining items in the window footer.
- Preserves the original layout for switching back to the original bags;
  reagent bags remain excluded.

## 1.1.5

- Added the same restore-arrow opener beside Baganator's top-left bag buttons,
  following single/category views and skin changes.
- Opens saved layouts away from a banker. Banking and restoring still require
  an open bank.

## 1.1.4

- Selecting a layout syncs Baganator's ignored-slot direction and this
  character's ignored bag-slot count. Count/direction edits also sync instantly.
- Zero/all maps to ordinary bag capacity, excluding the reagent bag.
- Refreshes Baganator's options through its native SettingChanged events,
  without triggering a sort or altering Arrange items or ignored bank count.

## 1.1.3

- Added Include other layouts below Count from bottom. When checked, Put in
  Bank includes items from the selected layout and the other saved layouts.
- Only the selected layout's Keep choices protect items; other Keep choices
  are ignored. The checkbox defaults off and is remembered per layout.
- Avoids double-counting shared saved items. Restore remains limited to the
  selected layout, and reagent bags remain excluded.

## 1.1.2

- Removed the fixed quarter-second confirmation delay, polls active transfers
  more frequently, and sends the next move as soon as the prior result is
  confirmed and unlocked. Keeps one move in flight at a time.
- Excludes the reagent bag from all saves, top/bottom slot counts and transfers.
- Removes reagent-bag entries/configurations from existing saves and backups
  while preserving normal-bag entries and named layouts.

## 1.1.1

- Fixed banking being blocked by uncached, unrelated bank items. Uses the
  location-based stack-size API and saved item metadata when appropriate.
- Requests missing required item data and retries automatically, with a
  timeout and normal Stop/bank-close/combat cancellation.
- Made layout dialogs opaque, added a dimmed click-blocking overlay, and
  tightened delete-confirmation spacing.

## 1.1.0

- Added a scrollable saved-layout list on the right, with Rename and Delete
  above it and New layout below it.
- Each named layout stores its own inventory, Keep choices, range settings
  and previous save. Save, bank and restore operate on the selected layout.
- Migrates the original single layout and backup to Layout 1 automatically.
- Deletion asks for confirmation; `/lb undelete` recovers the last deletion.
- Prevents layout switching or editing during an active transfer.

## 1.0.8

- Vertically centered the title and close button within the dark header bar.

## 1.0.7

- Removed the PERSONAL BANK label from the window title bar.

## 1.0.6

- Replaced the sidebar instructions with a **Slots to save** field and
  **Count from bottom** checkbox, spaced between the upper actions and
  Previous layout button.
- Selects the first or last N physical carried slots, counting empty slots
  across bags. Zero keeps saving all slots. Changes apply on Save layout.
- Banking prefers the saved positions before identical items elsewhere.
- Preserves existing layouts and remembers range settings per character.

## 1.0.5

- Removed routine chat messages for saving layouts, banking, restoring,
  interrupted transfers and errors. Feedback stays in the window footer.
- Hover the footer for transfer details. Chat diagnostics only appear when
  explicitly requested with `/lb debug`.

## 1.0.4

- Opening the bank no longer automatically opens the addon window. Use the
  Baganator bank shortcut (or `/lb`) to open it manually.

## 1.0.3

- Renamed the banking button to **Put in Bank** and the restore button to
  **Restore Inventory**.
- Includes the sidebar and summary readability fixes from 1.0.2.

## 1.0.2

- Fixed sidebar instructions and saved-layout summary drawing underneath their
  themed panel backgrounds.
- Increased contrast for supporting text and headings.

## 1.0.1

- Added a restore-arrow shortcut beside Baganator's top-left bank buttons.
  The shortcut uses Baganator's native button skin and follows bank view,
  skin and button-layout changes.
- Restyled the window with flat dark panels, sidebar actions and separate
  Keep, item, quantity and bag/slot columns.
- Added optional EllesmereUI skin integration for the window and controls.
- Preserved saved layouts, Keep choices and transfer behavior.

## 1.0.0

- Initial saved bag-layout, bank and restore workflow for WoW Forever.
- Added installable GitHub releases and automated packaging for WowUp.
