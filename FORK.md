# OmniSpaces: this fork

OmniSpaces is a fork of [OmniWM](https://github.com/OmniNull/OmniWM) where each native macOS Space
(Desktop) is an OmniWM workspace, per display, and macOS owns switching.

It is a fork of its own and will not be offered upstream: OmniWM's author has said native Spaces are
not a direction for that project. It lives on the `native-spaces` branch, still merges upstream's
improvements as they come, and may one day drop what it does not use (see "A possible path" below).

## What the fork adds

- **Every Desktop is a workspace.** Each Desktop gets a workspace of its own, named by the Desktop's
  number, counted across displays as macOS does. Add, reorder, remove or drag Desktops between
  displays in Mission Control and the workspaces follow: a workspace belongs to its Desktop for
  good, so reordering only changes numbers. A window that lands on another display takes that
  display's column width, unless its width was set by hand. Full-screen Spaces have no workspace. The workspace list
  in the settings (names, displays, layouts) is not used; only macOS can add a Desktop. App rules that assign a workspace mean the Desktop with that number at the time; to
  tie an app to a Desktop, use the Dock's Options → Assign To.
- **macOS switches.** OmniWM follows the active Desktop on each display; bar clicks, number hotkeys
  and next/previous switch through macOS. Windows dragged between Desktops in Mission Control join
  that Desktop's workspace. Switching presses macOS's own "Switch to Desktop N" shortcuts, so each
  Desktop in use needs its shortcut turned on in System Settings → Keyboard → Keyboard Shortcuts →
  Mission Control; a notice says which one is missing. The bar hides while Mission Control is open.
  Full-screen apps show as a badge on the workspace they left.
  Back-and-forth and workspace slots go through macOS too. Next and previous press ctrl-arrows; with
  Wrap Around on, at a display's last or first Space they press the shortcut of the Desktop at the
  other end. OmniWM's own workspace swipe is inactive.
- **Windows move only between Desktops that are showing.** macOS 27 lets no app move a window to
  another Desktop, so move commands, bar drops, summons and undo work between the Desktops showing on
  two displays, and otherwise do nothing but show a notice. Drag the window in Mission Control instead.
  The bar's menus offer only the moves that work. An app rule that assigns a workspace applies only
  while that Desktop is showing.
- **A layout belongs to its Desktop.** Changing a Desktop's layout saves it by the Space's UUID (user
  default `OmniSpacesDesktopLayouts`), so it stays when Desktops are reordered and works for any
  number of them. Other Desktops use Default Layout; layouts in the settings' workspace list are not
  used.
- **Settings show Desktops.** The Workspaces page is the Desktops page: the Desktops macOS has now,
  with display, layout and whether "Switch to Desktop N" is on. It also has a switch for the wheel
  direction, and Menu Bar has one for the menu bar peek. What macOS has taken over is hidden in
  Settings, its search, the Command Palette and the bar's menus, not deleted: Overview, the Hidden
  Bar, workspace swipes and slides, the border fade after a slide, names, and moving a workspace to
  another display. The rules are in `UI/DesktopSettings.swift`. The display setup guide skips its
  workspace step.
- **Mission Control instead of Overview.** Overview never opens. Its saved settings are left alone.
- **Scratchpads stay on their Desktop.** OmniWM can't move a window to another Desktop, so a shown
  scratchpad no longer follows a workspace switch (bringing it to the front only made macOS switch
  back to its Desktop). A shown scratchpad window moved to another Desktop by hand stays a
  scratchpad there.
- **Menu bar peek.** On a display whose bar covers the menu bar, hold Option and push the pointer
  to the top edge: the bar steps aside and the macOS menu bar shows there. The edge alone does
  nothing. Option can be let go once it is open; it closes when the pointer leaves the menu bar
  with no menu open. A switch in Settings → Menu Bar turns it off.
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
  A switch in Settings → Desktops turns that wheel the other way.
  "Move All Windows to Workspace" is left out of the bar's workspace menu and refused over IPC:
  macOS 27 lets no app move windows between Desktops, so it would only change OmniWM's records.
- **Pause.** A control in the menu bar menu, a switch in Settings → General and an assignable
  shortcut, "Pause or Resume OmniSpaces". It stops everything OmniSpaces does without quitting:
  windows come back on screen on every Desktop, and the macOS menu bar goes back to the user's own
  setting. The icon stays in the menu bar even if it is hidden otherwise, with a short menu to
  resume. The next and previous Desktop shortcuts can keep working (off by default). Launching
  OmniSpaces never starts paused. The code is `Core/Spaces/PauseMode.swift`.
- **Trackpad gestures for on and off.** What System Settings has is read just before OmniSpaces
  turns on, and comes back when it is paused or quit. What it has while OmniSpaces is on is kept
  too, and comes back on resume or launch. The Dock restarts only if the two differ. The code is
  `Core/Spaces/TrackpadGestures.swift`.
- **No OmniWM update offers.** The app does not check for OmniWM releases, and "Check for Updates..."
  is gone from the menu and Settings: installing one would replace OmniSpaces with OmniWM. The
  automatic check in Settings now covers community styles only.
- **The name, icon and version.** The app installs as `OmniSpaces.app`. Its icon, menu bar symbol
  and startup logo are its own, drawn by `Scripts/generate-omnispaces-icon.py`. Menus, window
  titles, buttons and startup messages say OmniSpaces, and the menu shows its own version, such as
  `0.9.7-spaces.1`, or `0.9.7-spaces.1+4` four commits later. Help texts and messages say OmniSpaces
  too, and say Desktop instead of "workspace", so the Workspace Bar is the Desktop Bar. Searching
  for the old names still works. `omniwmctl`, script errors, settings keys and the texts of hidden
  features still say workspace. `omniwmctl`, diagnostics reports,
  the hidden updater's texts, and version requirements of styles and packages keep OmniWM's name.
  Styles and scripts still see OmniWM's version number.
- **The app ID.** `make dev-install` gives the app the ID `com.regionativo.omnispaces`. Its
  settings are in `~/.config/omnispaces` and its saved state in `~/.local/state/omnispaces`, apart
  from OmniWM's. The installer moves both once from their former name, `omniwm-dev`, and copies the
  preferences saved under the former ID, `com.barut.OmniWM.dev`, once. External Claims stays off,
  because tools such as Agent Screen recognize only OmniWM's IDs.

## Taking a new OmniWM release

`Scripts/omnispaces_update.py` merges the newest OmniWM release on a branch in its own worktree,
lists the files both projects changed, then builds, tests and checks the style there. After a clash
or a failure, fix it in that worktree and run the same command again. Try the result, then
`Scripts/omnispaces_update.py finish` moves `native-spaces` to it and tags it, for example
`v0.9.8-spaces.1`. It never pushes. Canary builds are ignored, and `README.md` always stays ours.

It also keeps our wording (`Scripts/omnispaces_wording.py`). Clashes that exist only because we
reworded a text are settled. New texts that say OmniWM are renamed to OmniSpaces in a commit of
their own, with the tests that quote them. Texts that may be identifiers or are about OmniWM itself,
and new ones that say workspace, are listed for a person to decide.

## Publishing a version

`Scripts/omnispaces_release.py` builds the download. The app is signed with our own certificate and
not notarized; people install it from our Homebrew tap, `regionativo/homebrew-tap`.

1. Once: `Scripts/omnispaces_release.py certificate BACKUP.p12` makes the certificate, valid for 20
   years. macOS ties permissions to it, so keep the backup: with another certificate, everyone has
   to grant Accessibility again.
2. Tag the commit, such as `v0.9.7-spaces.5`, and push the tag.
3. `Scripts/omnispaces_release.py build` makes the zip and the Homebrew recipe in `dist/`. To try the
   optimized build first: `make dev-install OMNIWM_DEV_CONFIGURATION=release`.
4. `Scripts/omnispaces_release.py publish --notes FILE` puts them on GitHub and in the tap.

The command is linked as `omnispacesctl`, because Homebrew refuses to install over OmniWM's
`omniwmctl`.

## A possible path: trimming features

Nothing has been removed, and nothing is planned. One day the fork may drop features it does not use
or maintain, such as the Dwindle layout or the hidden bar. If it does:

1. **Agree on the cut list first.** Survey each candidate: what it touches, and how tangled it is with
   what stays. The hidden bar, for one, reaches into the bar, status items and permissions.
2. **One feature per commit,** with its settings, UI, tests and docs, so a cut can be undone on its own
   and each change can be reviewed.
3. **Keep `upstream` as a remote** (`OmniNull/OmniWM`) and take its fixes now and then, macOS changes
   above all. Every cut makes those merges harder, so cut what is not used, not what is unfamiliar.
4. **Build and run the whole test suite after each cut**, then use the result for a day before the
   next one.

The fork's own fixes to the hidden bar (a button, items that open a popover, a right-click crash) are
not in use. They were reverted in db0b0eece, which names the original commits.

## Known issues

None open.
