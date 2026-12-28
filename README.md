<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/omnispaces/header-dark.png">
  <img src=".github/omnispaces/header-light.png" alt="OmniSpaces. Every Desktop is a workspace. An independent fork of OmniWM, based on 0.9.7." width="100%">
</picture>

<p>
<picture><source media="(prefers-color-scheme: dark)" srcset=".github/omnispaces/badge-macos-dark.png"><img src=".github/omnispaces/badge-macos-light.png" alt="macOS 27 or later" height="30"></picture>
<picture><source media="(prefers-color-scheme: dark)" srcset=".github/omnispaces/badge-silicon-dark.png"><img src=".github/omnispaces/badge-silicon-light.png" alt="Apple Silicon only" height="30"></picture>
<picture><source media="(prefers-color-scheme: dark)" srcset=".github/omnispaces/badge-claude-dark.png"><img src=".github/omnispaces/badge-claude-light.png" alt="Claude assisted" height="30"></picture>
</p>

OmniSpaces is a tiling window manager for macOS where **every native Desktop is a workspace**. Add, reorder and switch Desktops in Mission Control as you always have, and the tiling follows.

It is an independent fork of [OmniWM](https://github.com/OmniNull/OmniWM), which does the tiling, the bar and nearly everything else. It is not made or supported by OmniWM's author.

> [!WARNING]
> **This is a work in progress, and your mileage may vary.** Things can change or break at any time, so use it at your own discretion. It follows OmniWM's releases today, but there may come a point where it stops and goes its own way. Credit to OmniWM will always stay.

## 01 · What it does

<picture>
  <source media="(prefers-reduced-motion: reduce) and (prefers-color-scheme: dark)" srcset=".github/omnispaces/desktops-dark.png">
  <source media="(prefers-reduced-motion: reduce)" srcset=".github/omnispaces/desktops-light.png">
  <source media="(prefers-color-scheme: dark)" srcset=".github/omnispaces/demo-dark.gif">
  <img src=".github/omnispaces/demo-light.gif" alt="Desktops with their numbered workspaces under them. A Desktop is added and gets a number, a window is dragged to it, the Desktops are reordered and only their numbers change, the current workspace moves to Desktop 4, and an app goes full screen without taking a number." width="100%">
</picture>

| In macOS | In OmniSpaces |
| --- | --- |
| Add a Desktop | It gets a workspace, numbered by its place |
| Reorder Desktops | Only the numbers change; windows and layouts stay |
| Delete a Desktop | Its windows join the Desktop macOS moves them to |
| Drag a window to another Desktop | It joins that workspace |
| Drag a Desktop to another display | Its workspace goes with it |
| Make an app full screen | No workspace; it shows as a badge on the one it left |

### Additional features

- **Each display has its own bar.** Choose which widgets go left, center and right on each display, in Settings → Styles or in `shell.luau`: everything on the big screen, just a battery and a clock on the small one. A side you don't set follows your other displays.
- **Each display has its own column count, on a hotkey.** Show one column more or fewer on the display you're using, and it stays that way.
- **Windows fit the display they land on.** One that filled a small screen doesn't fill an ultrawide when you move it there.
- **The macOS menu bar is still within reach.** When the bar covers it, hold Option and push the pointer to the top edge.
- **Pause it without quitting.** One click in its menu turns OmniSpaces off, for a presentation or a shared screen: your windows, menu bar and trackpad gestures go back to how you had them. Another click resumes it.
- **Windows on every Desktop are found at launch**, not only those on the Desktop you're looking at.

[FORK.md](FORK.md) has the full list and the details.

## 02 · Why

My job means turning OmniWM off in certain situations. Each time, I had to create new Desktops and move apps around again, so I started building helpers that ran whenever it started or stopped. This fork is the sturdier version of that: macOS owns the Desktops, so they are there with or without a window manager.

## 03 · Limits

- **macOS does the switching.** Each Desktop needs its own "Switch to Desktop N" shortcut turned on. A notice tells you when one is missing.
- **No sending a window to another Desktop from the keyboard.** I found no reliable way to do it on macOS 27.3. Drag it in Mission Control.
- **Numbers, not names.** Workspaces have no names, and rules that assign an app to a workspace follow the number. To tie an app to a Desktop, use Options → Assign To in the Dock.
- **New, with few users.** So far it has mostly been used by one person: me.

## 04 · Install it

You need an Apple Silicon Mac with macOS 27 and [Homebrew](https://brew.sh).

```sh
brew install --cask regionativo/homebrew-tap/omnispaces
```

`brew upgrade` brings later versions. The command-line tool is `omnispacesctl`, the same as OmniWM's `omniwmctl` under its own name.

> [!NOTE]
> **OmniSpaces is not notarized by Apple.** That takes a paid developer account, which this project doesn't have. The Homebrew recipe removes the mark that would make macOS refuse to open the app, as [AeroSpace](https://github.com/nikitabobko/AeroSpace) does. If you would rather not trust that, build it yourself, below.

Then:

1. Grant **Accessibility** and **Input Monitoring** when asked.
2. In **System Settings → Keyboard → Keyboard Shortcuts → Mission Control**, turn on "Switch to Desktop" for each Desktop you use.

For everything that works as it does in OmniWM, see [its documentation](https://omniwm.app/guides/quick-start/).

## 05 · Build it

You need an Apple Silicon Mac with macOS 27, Xcode 27, [swiftly](https://www.swift.org/install/macos/) and [Lix](https://lix.systems/install/) (or another Nix with flakes).

```sh
git clone https://github.com/regionativo/OmniSpaces
cd OmniSpaces
swiftly install
make setup
make run
```

The app installs as `~/Applications/OmniSpaces.app`, with its own settings and permissions, beside OmniWM if you have it. Only one of the two runs at a time, and `make use-release` switches back. The first steps are the same as above.

## 06 · Bugs

Report them [here](https://github.com/regionativo/OmniSpaces/issues), not to OmniWM. If you can make the same thing happen in OmniWM itself, it belongs there.

## 07 · Credits

OmniSpaces exists because of [OmniWM](https://github.com/OmniNull/OmniWM), by [BarutSRB](https://github.com/BarutSRB) and [its contributors](https://github.com/OmniNull/OmniWM/graphs/contributors). If you find this useful, [sponsor OmniWM](https://github.com/sponsors/BarutSRB).

The changes in this fork were built with a lot of help from Claude.

Licensed under [GPL-2.0](LICENSE), like OmniWM. The images are set in Anton and JetBrains Mono, both under the SIL Open Font License.
