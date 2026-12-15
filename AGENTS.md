# AGENTS

Awake keeps a Mac from idle sleep, from a cup in the menu bar: an open-source alternative to Amphetamine, in Swift for macOS 26 and later.

## Working here

- Work on `main`; commit and push there. Commit messages carry no `Co-Authored-By` or other attribution trailers.
- `direnv allow` loads the dev shell from `flake.nix`: Swift, SwiftPM, swift-format, the macOS 26 SDK and just. Xcode is not needed.
- `just check` builds, runs `swift-format lint --strict` and `nix flake check` (file hooks and nixfmt); CI runs it on every push to main. `just format` applies formatting. There are no tests: nothing here is worth testing apart from the system.
- `just release 1.2.3` sets the version in `App/Info.plist`, commits, tags `v1.2.3` and pushes; `.github/workflows/release.yml` then builds `Awake.zip`, signed ad hoc, and publishes the GitHub Release.
- Workflows pin each action to a full commit SHA with its version in a comment, and GitHub refuses unpinned ones; Dependabot bumps them monthly.

## Layout

- `Sources/Awake/main.swift`: the app: the status item, its menu, preferences and timed runs.
- `Sources/Awake/Power.swift`: the power assertions and the battery.
- `App/Info.plist`: the bundle's plist. `App/AppIcon.svg`: the Fine print cup. `just icon` renders it to `AppIcon.icns` with `rsvg-convert` and `iconutil`, simplifying the engraving at small sizes. `just app` builds `.build/Awake.app`, signed ad hoc unless `AWAKE_SIGNING_IDENTITY` names an identity, set in the environment or an untracked `.env`. `just run` also opens it.

## Code

- swift-format's defaults: two-space indents, 100 columns.
- Keep it small: two files, AppKit only, no settings window. Options are checkmarks in the menu.
- Hold IOKit power assertions rather than running `caffeinate`: macOS drops them when the process ends, so Awake can't leave a Mac stuck awake.
- An idle Awake should use no CPU and never wake: no polling or repeating timers. A timed run is one wall-clock timer, and the battery is watched through IOKit's notifications only while on.
