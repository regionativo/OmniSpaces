# OmniSpaces: this fork

OmniSpaces is a fork of [OmniWM](https://github.com/OmniNull/OmniWM) where each native macOS Space
(Desktop) is an OmniWM workspace, per display, and macOS owns switching.

For now it stays a branch (`native-spaces`) on top of upstream, merging upstream's improvements as
they come. Later it will either be offered upstream as a pull request, or become a fork of its own
that keeps what it uses and drops what it does not (see "Trimming features" below).

## What the fork adds

- **Native Spaces as workspaces.** OmniWM follows the active Desktop on each display; bar clicks,
  number hotkeys and next/previous switch through macOS. Windows dragged between Desktops in Mission
  Control join that Desktop's workspace. The bar hides while Mission Control is open. Full-screen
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
- **Hidden bar fixes** (kept as evidence for an upstream report, not as a feature in use): it needs
  Full Disk Access and says so, has a button under a bar that covers the menu bar, clicks apps whose
  item opens a popover, and no longer crashes when right-clicking under the bar.

## On hold

- **A native Spaces on/off setting.** It mattered only for upstreaming, as an option beside OmniWM's own
  workspaces. In this fork native Spaces is how it works. The `OmniSpacesNativeSpaces` user default
  still turns it off.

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

## Known issues

None open. The startup gap for windows on other Desktops was fixed by `OtherSpaceWindowLookup`.
