# OmniSpaces: this fork

OmniSpaces is a fork of [OmniWM](https://github.com/OmniNull/OmniWM) where each native macOS Space
(Desktop) is an OmniWM workspace, per display, and macOS owns switching.

It is a fork of its own and will not be offered upstream: OmniWM's author has said native Spaces are
not a direction for that project. It lives on the `native-spaces` branch, still merges upstream's
improvements as they come, and may drop what it does not use (see "Trimming features" below).

## What the fork adds

- **Native Spaces as workspaces.** OmniWM follows the active Desktop on each display; bar clicks,
  number hotkeys and next/previous switch through macOS. Windows dragged between Desktops in Mission
  Control join that Desktop's workspace. Switching presses macOS's own "Switch to Desktop N"
  shortcuts, so each Desktop in use needs its shortcut turned on in System Settings → Keyboard →
  Keyboard Shortcuts → Mission Control. Desktops are numbered across all displays, and a notice says
  which shortcut is missing. Name workspaces in Desktop order, so that hotkey N goes to Desktop N.
  The bar hides while Mission Control is open. Full-screen
  apps show as a badge on the workspace they left.
- **Scratchpads stay on their Desktop.** OmniWM can't move a window to another Desktop, so a shown
  scratchpad no longer follows a workspace switch (bringing it to the front only made macOS switch
  back to its Desktop). A shown scratchpad window moved to another Desktop by hand stays a
  scratchpad there.
- **Menu bar peek.** On a display whose bar covers the menu bar, hold Option and push the pointer
  to the top edge: the bar steps aside and the macOS menu bar shows there. The edge alone does
  nothing. Option can be let go once it is open; it closes when the pointer leaves the menu bar
  with no menu open. The `OmniSpacesMenuBarPeek` user default turns it off.
- **Per-display bar widgets.** A `shell.luau` profile can give a display its own lanes
  (`displays = { { monitorName = "...", trailing = { ... } } }`), and Settings → Styles edits them
  through its Display picker.
- **Visible containers per display, by hotkey.** `visibleContainers.more` and
  `visibleContainers.fewer` step the focused display's Visible Containers count between 1 and 5.
  They write that display's override, as Settings → Monitors does, so the count is saved. Upstream's
  `setVisibleContainers.N` only changes the global count, which a display override hides.
- **Windows on other Desktops at launch.** Accessibility lists only windows on the current Spaces,
  so `OtherSpaceWindowLookup` asks the window server which windows sit on hidden Desktops and finds
  their elements through a remote token (element ids 0–999, as AltTab does; about 30ms per app,
  then cached). They are admitted into their Desktop's workspace and are not parked off-screen.
- **Upstream features adjusted for Desktops** (since 0.9.7). Mouse-wheel switching over the menu
  bar icon, the OmniShell logo or the workspace strip goes through macOS like every other switch.
  The `OmniSpacesReverseWheelSwitch` user default turns that wheel the other way.
  "Move All Windows to Workspace" is left out of the bar's workspace menu and refused over IPC:
  macOS 27 lets no app move windows between Desktops, so it would only change OmniWM's records.

## On hold

- **A native Spaces on/off setting.** In this fork native Spaces is how it works. The
  `OmniSpacesNativeSpaces` user default still turns it off.

## Trimming features: the approach

The fork may drop features it will not use or maintain. Candidates: the Dwindle layout, the hidden
bar, and possibly others (overview, island, quake terminal, launcher, clipboard, app theming,
community styles). Nothing is removed yet. When it happens:

1. **Agree on the cut list first.** Survey each candidate: what it touches, and how tangled it is with
   what stays. The hidden bar, for one, reaches into the bar, status items and permissions.
2. **One feature per commit,** with its settings, UI, tests and docs, so a cut can be undone on its own
   and each change can be reviewed.
3. **Keep `upstream` as a remote** (`OmniNull/OmniWM`) and take its fixes now and then, macOS changes
   above all. Every cut makes those merges harder, so cut what is not used, not what is unfamiliar.
4. **Build and run the whole test suite after each cut**, then use the result for a day before the
   next one.

The fork's own fixes to the hidden bar (a button, items that open a popover, a right-click crash) are
not in use. They were reverted in 15c2cc750, which names the original commits.

## Known issues

- Renumbering workspaces in the settings while OmniWM runs can list windows under the wrong workspace
  until the next app switch, when it checks each window's Desktop again.
