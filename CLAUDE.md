# Perch

A custom Dock for macOS 14.4 and later, Apple silicon, in Swift (AppKit + SwiftUI). `README.md` describes every
feature, the code layout ("Layout of the code") and all the checks ("Checking the interface without launching it").
Read the section you need there before changing a feature.

This repository is public. `docs/index.html` is the live website (GitHub Pages).

## Build

- `./build.sh` builds `build/Perch.app` with `swiftc` from the Command Line Tools. There is no Xcode project.
  `Package.swift` is only for editors, so do not build with `swift build`.
- `Scripts/install.sh` builds, then quits the running Perch and replaces `/Applications/Perch.app`. Ask before
  running it: it changes the copy in use.
- Every `Sources/Perch/*.swift` file is compiled, so a new file there needs no registration.
- Language mode is Swift 5 (`-swift-version 5`), target `arm64-apple-macos14.4`. Guard newer APIs with `#available`.
- The helpers in `vendor/` are optional: without them Perch builds and the matching settings pane says so.

Perch builds only on a Mac. In a Linux or cloud session you cannot compile or run it: say that the change is not
built, and list the checks to run on a Mac.

## Check

There is no test suite. Run the checks that cover what you changed, on `build/Perch.app/Contents/MacOS/Perch`:

| Changed | Run |
| --- | --- |
| Anything drawn | `--snapshot <dir> --demo`, then look at the pictures |
| `Tally*.swift` (Calculator) | `--calc-check` |
| Daylight | `--daylight-check` |
| Tile kinds, saved layouts | `--layout-check` |
| Screenshots | `--freeze-check <dir>` (needs Screen Recording) |
| Clean up, uninstaller | `Scripts/make-cleanup-fixture.sh --check` |
| Timers, animation, polling | `--idle-test 20`, `--notch-test 12` |

The checks need a Mac with a Perch license, except the `--license-*` ones.

## Rules of the code

- State lives in shared objects outside the views (`MediaController`, `LayoutStore`, `Shelf`, `DockModel`). The dock
  and the notch panel read the same ones. Do not copy that state into a view.
- A part that can be switched off goes in `FeatureSwitches.swift`, and settings panes reuse it with `FeatureToggle`.
- Saved files must keep reading. When a tile kind is retired, add it to `Migrations.swift` and to `--layout-check`.
- Perch runs all day: wake only when something is due, and stop work that is not on screen.
- Anything Perch changes outside itself (the system Dock, other apps' settings) must be put back on quit and after
  a crash.
- Calculator is named Tally in the code.

## Release

- The version is `CFBundleShortVersionString` in `Resources/Info.plist`. A release page is
  `Resources/WhatsNew/<version>/article.json` with its pictures.
- When behavior changes, update the matching section of `README.md` in the same change.
- Do not run `Scripts/package.sh` or `Scripts/signing.sh`, or change signing, unless asked. Installed copies refuse
  an update signed by another certificate.
- Never commit `.signing-identity`, anything from `~/.perch-signing`, or a license key.

## Git

- Work on a branch and open a pull request. Look at the open ones first: several often touch the same files.
- Commit titles say what the user sees, with the area first: `Notch: the Calendar tab opens on today after the day
  has changed`.
