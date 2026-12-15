# Awake

Awake keeps your Mac from going to sleep, from a cup in the menu bar. It's an open-source alternative to Amphetamine.

## What it does

- **Click the cup** to keep the Mac awake (filled cup with steam) or let it sleep again (outline).
- **Right-click** (or Option-click) for the menu: keep awake indefinitely or for 5 minutes to 5 hours. A plain click starts the duration you last picked.
- **Allow Display to Sleep** keeps only the system awake, so downloads and builds carry on with the screen off.
- **Turn Off Below 10% Battery**, on by default, so a forgotten session doesn't drain a laptop.
- **Keep Awake at Launch** with **Start at Login** keeps your Mac awake from login.

Awake only holds off idle sleep: locking, the screensaver and closing the lid work as usual. It uses macOS power assertions (see `pmset -g assertions`), which end when the app quits or crashes, so it can't leave your Mac stuck awake.

## Install

Awake needs macOS 26 or later on Apple silicon.

1. Download `Awake.zip` from the [latest release](https://github.com/adamgrav/awake/releases/latest), unzip it and move `Awake.app` to Applications.
2. Open it. macOS will say it can't verify the developer, because releases aren't notarized yet.
3. Open System Settings › Privacy & Security, scroll down and click **Open Anyway**.

### Build from source

Awake builds with the Swift toolchain and macOS SDK from Nix; Xcode isn't needed. In the dev shell (`direnv allow`, or `nix develop`):

```sh
just run     # build Awake.app into .build and open it
just check   # build, formatting and lints
```

## Uninstall

Quit Awake from its menu and move `Awake.app` to the Trash. To remove its settings too:

```sh
defaults delete io.github.adamgrav.Awake
```

## License

[MIT](LICENSE)
