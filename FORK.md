# OmniSpaces: this fork

OmniSpaces is a fork of [OmniWM](https://github.com/OmniNull/OmniWM) where each native macOS Space
(Desktop) is an OmniWM workspace, per display, and macOS owns switching. It started as an upstream
proposal; it is turning into a fork of its own, which keeps what it uses and drops what it does not.

## What the fork adds

- **Native Spaces as workspaces.** OmniWM follows the active Desktop on each display; bar clicks,
  number hotkeys and next/previous switch through macOS. Windows dragged between Desktops in Mission
  Control join that Desktop's workspace. The bar hides while Mission Control is open. Full-screen
  apps show as a badge on the workspace they left.
- **Per-display bar widgets.** A `shell.luau` profile can give a display its own lanes
  (`displays = { { monitorName = "...", trailing = { ... } } }`), and Settings → Styles edits them
  through its Display picker.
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

- At launch, windows on other Desktops are missing from the bar until you visit each Desktop once:
  macOS only lists windows on the current Space through Accessibility.
- When OmniWM quits, the menu bar could stay auto-hidden on some Spaces. OmniWM now re-applies the
  setting on every Space when it hands the menu bar back; confirm after a few demo-mode cycles.
