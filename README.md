# Perch

A custom Dock for macOS 14 and later, written in Swift (AppKit + SwiftUI).

**[Download Perch.zip](https://github.com/sussyswimmer/Perch/releases/latest/download/Perch.zip)** (Apple silicon, macOS 14 or later) · [See what it looks like](https://sussyswimmer.github.io/Perch/)

The download is not notarized by Apple, so macOS stops it the first time you open it. Close that message, then choose
System Settings > Privacy & Security > Open Anyway, and open Perch again.

- One bar of tiles: widgets and apps side by side. Every tile is one height; widgets come in compact, medium and wide
- Widgets: dot-matrix, digital, analog and world clocks; date, month, days left, next events; system monitor, CPU, GPU,
  memory, temperature and fan, network, disk, battery, memory and CPU by app; now playing (Music and Spotify);
  Pomodoro; weather; background sound; a pixel bird; any GIF; a picture; your own words in dots; a wallpaper stepper
- Apps and folders: pinned apps in any order with spacers, an Active Apps tile for open apps that are not pinned,
  app groups (up to nine apps behind one tile), folder tiles with thumbnails, Downloads, file shelf, Trash, Shortcuts menu
- Spaces: several whole docks (tiles, pinned apps, colors) with a numbered switcher and global keys
- Look: twelve palettes, or tint, blur, tile color and accent of your own; a palette matched to the wallpaper;
  a custom picture for any app icon; icons tinted in the accent color
- Wallpaper: gradients Perch draws, and any picture redrawn as rings
- Window previews: hover an open app to see its windows; click one to bring it forward
- Notch panel: a black panel at the top of the display (it grows out of the notch of a MacBook, and is a small pill
  on any other display) with live activities, short notices, widgets, a file shelf with quick actions, clipboard
  history, a timer and a search for apps and files
- Music: six card styles, a floating player, lyrics, and a full-screen player in four styles
- Folders open over the blurred wallpaper: the tile grows into a glass panel and its icons fly into a grid
- Apps, links and spacers as tiles of their own, placed anywhere among the widgets; a row of pinned apps is optional
- A dock on every display, each showing a Space of its own
- Liquid Glass on macOS 26 and later, for the bar, the panel's glass backgrounds, open folders and the player

## Build and run

Needs the Xcode Command Line Tools only.

```sh
./build.sh
open build/Perch.app
```

`Scripts/package.sh` builds a separate copy for download, `dist/Perch.app` and `dist/Perch.zip`, and leaves
`build/Perch.app` alone. The page at `docs/index.html` is served by GitHub Pages.

Perch has no Dock icon of its own. Use the menu bar icon, or right-click the dock, for Settings and Quit.

## Editing the dock

Right-click the bar and choose Edit Dock. Tiles wiggle, each gets a remove button, and they can be dragged to a new
place. Add Widgets opens the library: every tile with a live preview, and ten presets (a preset replaces the tiles
and colors of the current Space; Undo puts them back). Right-click a tile for its size. Drag a folder from Finder
onto the bar to add it as a folder tile. Right-click a pinned app for Move to Group and Choose Icon.

The layout is saved in `~/Library/Application Support/Perch/layout.json`. Custom icons and the wallpapers Perch
made are in the same folder.

## Apps, links and spacers

A dock does not need the row of pinned apps. Right-click the bar for Add App, Add Link and Add Spacer, or drag an
app from Finder, or an address from a browser, onto the bar. Each becomes a tile of its own that moves like any
widget: choose Edit Dock and drag it. A link shows the picture of its site (fetched once from the site itself) and
opens with one click; any address works, including ones that open an app. A spacer comes in three widths, with or
without a line. Separate the Pinned Apps into Tiles, in the same menu, turns an existing row into such tiles.

## Displays

With General > A dock on every display, each display other than the main one gets a dock that shows a Space of
its own, so its tiles, apps and colors can differ. A display seen for the first time takes a Space no display
shows, or a copy of the current one. Right-click that dock to add widgets, or to show another Space there. A Space
is on one display at a time: showing it somewhere else trades the two.

## The notch panel

The panel is on by default (Settings > Notch & Music, or the menu bar icon, turns it off). At rest it is black and
the size of the notch, so it reads as part of the display. Rest the pointer on it, or click it, and it opens.
Move the pointer away or press Escape and it closes. Dragging files onto it opens the shelf.

- Resting the pointer on it makes the pill swell, then the panel springs open and its tiles pop in one by one.
- At rest: while music plays, the artwork and moving bars sit beside the notch; a running timer or Pomodoro shows a
  ring, the time left, and buttons to pause and to stop it. A Pomodoro started in the dock shows here, because both read the same timer.
- Notices drop in for a few seconds: the charger was connected, the battery is at 20%, Bluetooth headphones became
  the sound output (with their battery level when macOS reports it), a download finished, the volume changed, the
  brightness or keyboard-light keys were pressed (needs Accessibility), a message arrived (needs Full Disk Access;
  it takes a text answer). All but the first three are off until you turn them on. A click on the battery notice
  turns on Low Power Mode; macOS asks for an administrator's password, because the setting is the system's.
- Widgets tab: the same tiles as the dock, larger. The + at the end adds one. The sliders button in the toolbar
  starts rearranging: drag a tile to a new place, or use its buttons to remove it, change its size or swap it for
  another widget. Right-click a tile for the same, and for its style.
- Calendar tab: one day along a line of hours, with the all-day events above it, a line for now, the date with
  buttons for the day before and after, and a month to pick a day from. App groups and folders open with the folder animation.
- Shelf tab: drop files to park them, drag them out later. Four actions take the selected files, or files dropped
  on them: Remove BG (cuts the subject out of a picture), Convert (PNG, JPEG, HEIC, TIFF), Archive (a zip), AirDrop.
  Results go to `~/Library/Application Support/Perch/Shelf Output` and onto the shelf, and stay there until you
  remove them; originals are not touched. A converted picture keeps its rotation and drops the camera and place data.
- Clipboard tab: off until you start it. Then Perch keeps up to 500 clips, sorted into Recent, Code, Text, Files,
  Screenshots, Images, Colors and Links, and into folders of your own. Click a clip to copy it again, drag it out,
  or use the buttons that appear on it: star, preview, copy, delete.
- Timer tab: a countdown set on a ruler from 1 to 120 minutes, and the Pomodoro.
- Search: type in the pill at the top. Apps come first, files come from Spotlight. Return opens the first app;
  a file opens with a click.
- The window button in the corner opens the panel as a window of its own that stays where you put it.

What the clipboard history never keeps: a copy marked as secret or temporary by the app it came from (the marks
password managers use, see nspasteboard.org), any copy made while an app on the exclude list is in front or was
in front a moment before, and text that is plainly a key or a token (a private key block, the common API key
shapes). The list starts with the common password managers and is edited in Settings. This is a filter, not a
guarantee: a password copied in an app that is not on the list, and that does not mark it, is kept like any text.
The history is a JSON file and pictures in `~/Library/Application Support/Perch/Clips`, readable only by your
user, left out of backups, not encrypted. A clip that is not starred or in a folder goes after 30 days.
Titles and pictures for copied links are off by default, because loading a page opens the link once. With the
setting on, Perch still skips any address with a query or a fragment, where a one-time token would be.

## Music

One player state serves every music view (Spotify and Music, through their AppleScript interfaces).

- Dock tile: plain, tinted with the artwork's color, or dark. A long title scrolls while the pointer is on the tile.
  Click the artwork for the full-screen player.
- Cards in the notch panel and the floating player: Full Art, Art Beside, Light Card, Record, Record and Sleeve,
  Glow. Each has the title, the time gone and the time left on a bar you can drag, volume, shuffle, previous,
  play, next, full screen and lyrics. Right-click a card for its style.
- Floating player: a small window that stays on top; drag it by its background. Drag the music tile up out of the
  dock, or a music card down out of the panel, and the player appears where you let go. It also opens from the
  menu bar icon and from a music card's menu.
- A heart marks the track as a favorite in Music (Spotify has no way to do this from outside).
- Full-screen player: Record, Full Screen Art, Particles and Glowing Beats, with a bar for the controls, the style,
  lyrics, and setting the blurred artwork as the wallpaper. Escape closes it; Space plays and pauses.
- Lyrics come from LRCLIB, timed where it has them: the line being sung is bright, the lines around it dim.

Perch does not listen to the sound unless you turn on Particles follow the real sound: then the Particles style
listens through ScreenCaptureKit (Screen Recording permission), only while it is on the screen, and keeps nothing.
Otherwise the bars beside the notch and the particles move on a steady beat while something plays. The record's label, the bars and the drifting artwork are Core Animation layers, so they cost
no processor time in Perch.

## Folders

Click an app group, the Active Apps tile, Downloads or a folder tile, in the dock or in the notch panel. The tile
grows into a panel over the blurred, dimmed wallpaper and its small icons fly to their places in a grid, with
their names. A click outside, Escape, or a second click on the tile plays it in reverse. More than eighteen items
get pages (the dots, or the left and right arrow keys). An app group can be renamed by clicking its name; drag
apps from Finder into the panel to add them, drag one out of the panel to remove it. Right-click an app or a file
for its menu. With Reduce Motion on, the panel fades in instead of growing.

## Settings

The settings window has seven panes. Command-1 to Command-7 switch between them.

| Pane | What it holds |
| --- | --- |
| General | The switch for Perch's dock, hide the system Dock, auto-hide Perch, open apps, window previews, open at login |
| Appearance | Palettes, bar tint, a picture behind the bar, blur, tile color and accent, corners, border, shadow, tile and icon size, magnification |
| Layout | Pinned apps and spacers (drag to reorder), app groups, the shortcuts of the Shortcuts tile |
| Widgets & Spaces | The tiles of this Space and their sizes, Spaces and their keys, clock format, music, weather by location or city, units |
| Wallpaper | Light and abstract gradients, rings from any picture, set as wallpaper, put the earlier one back |
| Notch & Music | The panel, its look and live activities, notices, clipboard history and its exclude list, music styles |
| Permissions | Screen Recording, Accessibility, control of Spotify and Music, Calendar |

The keys that switch Spaces are Control-Command-Left and Right by default. They are registered only while there is
more than one Space. Command-Left and Right can be chosen too, but they then stop moving the cursor in text in every app.

Spacers can also be added from the dock: right-click an app and choose Add Spacer After. Right-click a
spacer to resize or remove it.

## Signing

`build.sh` signs ad-hoc unless you name a signing identity. With an ad-hoc signature macOS treats every
rebuild as a new app and forgets its permissions. To keep them, put the name of an identity from your
keychain (`security find-identity -v -p codesigning`) on one line in `.signing-identity`, or pass it
in `PERCH_SIGN_IDENTITY`.

## Permissions

| Permission | Used for | Without it |
| --- | --- | --- |
| Screen Recording | Window preview thumbnails | Preview shows a prompt instead |
| Accessibility | Focus or close one exact window from a preview | Click brings the whole app forward |
| Automation (Music, Spotify, Finder) | Current track and playback buttons, Empty Trash | The music tile reads Not playing |
| Calendar | The Next Events tile | The tile asks for access when clicked |
| Files and Folders | The contents of a folder tile, the finished-downloads notice, shelf actions | macOS asks when the folder is first read |
| Location | Weather for where the Mac is (only with that setting on) | The weather uses the city |
| Accessibility (also) | The brightness and keyboard-light meters | No meters |
| Full Disk Access | Message notices (only with that setting on) | No message notices |
| Screen Recording (also) | Particles that follow the real sound | A steady beat |

Perch keeps everything on the Mac, with these exceptions:

- The Weather tile sends the place to Open-Meteo: the city (then its coordinates), or with the location setting on,
  where the Mac is, rounded to about a kilometer. Apple's geocoder names the town for that rounded place.
- Now Playing loads a Spotify track's artwork from Spotify.
- Lyrics, only while they are showing, send the title, artist, album and length of the track to LRCLIB.
- Link previews in the clipboard history, off unless you turn them on, open the copied address.

Temperature and fan speed are read from the SMC, graphics load from the IORegistry. A Mac that does not report one
of them shows its thermal state, or "--", instead.

Perch sees a new Screen Recording grant only after it restarts; the Permissions pane and the preview
prompt both have a Restart Perch button. After an ad-hoc rebuild, grant the permissions again.

## System Dock

Perch hides the system Dock while it runs (General > Hide the system Dock, on by default). It sets the
Dock's own auto-hide with a long delay and parks the Dock on the right screen edge, so that a Dock
macOS shows anyway (during a file drag, for example) is not behind Perch. It checks every few seconds
that the Dock is still hidden, and restores your previous values when you turn the option off, switch
Perch's dock off, or quit Perch.

If Perch crashes or is force-quit, a small helper process (a shell script Perch starts when it hides the Dock)
notices within two seconds and puts the Dock back the same way. The values to put back are in
`~/Library/Application Support/Perch/dock-restore` while the Dock is hidden. Should both be gone (a power cut),
the next launch of Perch with its dock switched off restores the Dock, or do it by hand:

```sh
defaults delete com.apple.dock autohide-delay
defaults delete com.apple.dock orientation
defaults write com.apple.dock autohide -bool false
killall Dock
```

If the system Dock stays on screen while it should be hidden, Perch notes when and what the pointer
was doing in `~/Library/Logs/Perch.log`.

Run one dock replacement at a time. If another one already hid the Dock when Perch starts, Perch leaves
the Dock as it found it on quit.

## Layout of the code

- `Sources/Perch/DockController.swift`: dock window, placement, auto-hide
- `Sources/Perch/DockModel.swift`: pinned apps, spacers, open apps, custom icons
- `Sources/Perch/Layout.swift`: tiles, Spaces, palettes and presets as data, saved as JSON
- `Sources/Perch/DockView.swift`: the bar. `TileChrome.swift`: what every tile shares (colors, shell, gauges, edit mode)
- `Sources/Perch/DotMatrix.swift`: the dot renderer behind the clock, the day grids and the dot glyphs
- `Sources/Perch/SystemStats.swift`, `StatsWidgets.swift`: sensors and the system tiles
- `Sources/Perch/TimeWidgets.swift`, `Widgets.swift` (music), `Pomodoro.swift`, `Weather.swift`, `Extras.swift` (bird, GIF, sounds)
- `Sources/Perch/FolderTiles.swift`, `Tiles.swift`, `Shelf.swift`: apps, folders and utility tiles
- `Sources/Perch/Spaces.swift`, `Library.swift`, `WallpaperStudio.swift`: Space switcher and keys, widget library, wallpapers
- `Sources/Perch/Notch.swift`, `NotchView.swift`, `NotchStore.swift`: the notch panel (windows and pointer, views, settings and tiles)
- `Sources/Perch/Notices.swift`, `NotchTools.swift`, `Clipboard.swift`: notices; countdown, shelf actions and search; clipboard history
- `Sources/Perch/MusicStyles.swift`, `PlayerWindow.swift`, `LayerMotion.swift`: music cards and lyrics, the full-screen and
  floating players, and the Core Animation views for motion that never stops
- `Sources/Perch/FolderExpand.swift`, `MoreTiles.swift`, `NotchSettings.swift`: the folder animation, the picture and words tiles, the settings pane
- `Sources/Perch/AppTiles.swift`, `Displays.swift`, `CalendarTab.swift`: app, link and spacer tiles; docks on other displays; the Calendar tab
- `Sources/Perch/Glass.swift`, `Hardware.swift`, `Messages.swift`: Liquid Glass; headphone battery, brightness, the special keys and
  loudness; message notices. Glass.swift and Hardware.swift look system parts up by name while the app runs
  (the glass view, because this kit is older than it; two brightness readings, because macOS has no public ones),
  and do nothing where the lookup fails.

The player state (`MediaController`), the timers (`Pomodoro`, `Countdown`), the layout (`LayoutStore`), the shelf
(`Shelf`) and the icons (`DockModel.icon`) are shared objects outside any view. The dock and the notch panel read the
same ones, and a later launcher can too. The panel's own tiles are in `notch.json`, beside `layout.json`.
- `Sources/Perch/NativeDock.swift`: hiding and restoring the system Dock
- `Sources/Perch/Previews.swift`: window previews (ScreenCaptureKit) and window actions (Accessibility)
- `Sources/Perch/SettingsView.swift`, `SettingsPanes.swift`, `Prefs.swift`: settings
- `Scripts/make-icon.sh`: regenerates the app icon

## Checking the interface without launching it

```sh
build/Perch.app/Contents/MacOS/Perch --snapshot /some/folder --demo
```

writes `dock.png`, two library pictures, one `settings-<pane>.png` per pane, the notch panel at rest, with a notice
and open on each tab (`notch-*.png` with a notch, `island-*.png` without), the music cards, the full-screen player in
each style, an open folder and a focus session (`*-focus.png` the pill, `*-focus-blocked.png` the banner,
`notch-focus-open.png` the Now tab), then exits. It never touches the system Dock or the saved layout. Add
`-clips.enabled YES` to see the Clipboard tab with clips in it. Options:

| Option | Effect |
| --- | --- |
| `--demo` | Fixed readings, track, events and weather instead of live ones |
| `--tiles cpu:wide,ram,dotClock,apps` | That list of tiles (`kind` or `kind:size`) |
| `--preset "Control Room"`, `--palette Ice` | A library preset, a palette |
| `--edit` | Edit mode |
| `--dock-only` | Only `dock.png` |
| `--demo-focus` | A focus session under way, for the Focus tile (`--tiles focus,focus:wide --dock-only`) |
| `--shots focus` | Only the notch, music and folder pictures whose name has that text in it |

Any plain setting can be tried without saving it: `-iconSize 44`, `-showSpaces NO`.

`--tiles` takes a path or address as a third part (`app:compact:/System/Applications/Notes.app`,
`link:compact:example.com`); `--notch-tiles` sets the panel's tiles the same way. `--glass-test /some/folder`
saves a picture of a pane of Liquid Glass as the window server draws it.

Other checks: `--probe` prints what the sensors read on this Mac. `--idle-test 20` shows the dock for 20 seconds
and prints the processor time it used. `--notch-test 12` does the same for the notch panel alone, and prints what
it measured on each display (`--demo` adds a track and a timer, `--open home` measures the open panel). Run a
check once after each build before you trust its number: the first launch of a new build does extra work. `--wallpaper-test /some/folder` writes sample wallpapers (rings from the
desktop picture, or from `--picture file`). `--sound-test` prints the loudness of each background sound.

## Live status, focus and more

- Now tab of the panel, and marks beside the notch: Claude Code sessions (working, done, needs permission; a click
  brings the terminal forward), a green dot for the camera and an orange one for the microphone with the app using
  it and a mute switch, a screen recording Perch started (red dot, time, stop), a focus session, a sleep timer.
- Claude Code: Settings > Notch & Music > Claude Code adds or removes three hooks in `~/.claude/settings.json`.
  Other hooks stay; the file is written again in sorted form and a copy of it as it was is kept as
  `settings.json.before-perch`. The hooks write one small file per session in `Application Support/Perch/Claude`.
- Focus session: 25, 50, 90 minutes or your own; a blocked app that comes to the front is hidden, and so is Safari
  or Chrome on a blocked site. An app or site that is already in front when the session starts is treated the same.
  A session stays on until the time is up: nothing in Perch ends it early, short of quitting Perch. It cannot run
  beside the Pomodoro or the countdown. A click on the pill during a session opens the Now tab.
- Focus tile (library, Mindfulness; medium or wide; dock or panel): a switch that turns a session on, the time left,
  and how much is kept away. A click on the time steps through 25, 50 and 90 minutes; the menu has more lengths.
- Tiles: Quick Toggles (Focus through a shortcut you name "Perch Focus", dark mode, keep awake, desktop icons,
  microphone), Habits (a square a day, up to four habits), Screen Time (apps in front today, counted by Perch
  itself, paused while idle or locked), Listening (this week's artists and tracks, from Perch's own log).
- Text from pictures: Copy Text on the Shelf tab and on picture clips, and Control-Option-Command-T to drag a box
  on the screen (English, Vietnamese, Chinese where macOS reads them).
- Search answers sums ("12*8.5", "15% of 230"), units ("5 km to mi") and currencies ("45 usd to vnd", rates from
  open.er-api.com, kept twelve hours, with their time shown). Return copies the answer.
- Music: colors from the album art (optional), a menu of sound outputs, a sleep timer that fades the volume, and
  Spotify's Up Next. The queue needs an app of your own at developer.spotify.com with the redirect address
  `perch://spotify`; its Client ID goes in Settings, and the token is kept in the Keychain.

## Not built yet

- Messages: only text. A notice shows who wrote and what, and takes a text answer. Pictures, video and voice
  messages show as "Attachment"; names come as the number or address, not from Contacts.
- The brightness, keyboard-light and volume meters show beside the system's own displays, which stay.
- On a display that is not the main one, the apps of a row of pinned apps open and quit but cannot be reordered
  there; bring that Space to the main display to change them. Separate app tiles have no such limit.
- Moving artwork from the players (neither offers it), and a like button for Spotify (it has no way in from outside).
- The café sound is made from noise like the others. It is a murmur of a room, not a recording of one.
