# Changelog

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
