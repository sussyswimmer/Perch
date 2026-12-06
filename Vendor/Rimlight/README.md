# Rimlight in Perch

The screen glow in Perch is Rimlight (https://github.com/sussyswimmer/bordervisualizer), version 1.0.4, under
the MIT license in `LICENSE`. Perch carries a copy of its Mac code and of its engine.

| In Perch | From Rimlight 1.0.4 |
| --- | --- |
| `vendor/Rimlight/libRimlightCore.dylib` | The engine, from `Rimlight.app/Contents/Frameworks`. Only the arm64 half, signed again ad hoc. |
| `Sources/CRimlight` | `mac/Sources/CRimlight`, unchanged, and a module map so swiftc finds it. |
| `Sources/Perch/Glow*.swift` | `mac/Sources/RimlightKit`. Each file names the files it came from. The types have a Glow prefix. |
| `Resources/Glow/Glow.metal` | `mac/Resources/Shaders/Glow.metal`, unchanged. |

`Glow.swift` and `GlowPane.swift` are Perch's own: the switch, the hot key and the settings pane. Perch left out what
Rimlight did as an app of its own: the icon in the menu bar, the settings window, updates, opening at login.

`build.sh` compiles the C part, links the library weakly, copies it to `Perch.app/Contents/Frameworks` and writes
the shader with `glow_math.h` in place of its include line.

## A newer Rimlight

The library and `Sources/CRimlight/include/rimlight_core.h` must be from the same version. Perch compares
`rl_abi_version()` with `RL_ABI_VERSION` when the glow starts, and the Screen Glow pane says so when they differ.

1. Copy the library from the new Rimlight.app:
   `lipo Rimlight.app/Contents/Frameworks/libRimlightCore.dylib -thin arm64 -output vendor/Rimlight/libRimlightCore.dylib`
2. Copy `mac/Sources/CRimlight` and `Glow.metal` from the tag of that version.
3. Bring the changes in `mac/Sources/RimlightKit` since the last tag into the `Glow*.swift` files.
4. Run `build/Perch.app/Contents/MacOS/Perch --glow-test <folder>`. It lights the screens for a few seconds from
   the engine's own demo beat and saves a picture of the glow.
