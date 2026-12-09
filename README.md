# Perch

A custom Dock for macOS 14.4 and later, written in Swift (AppKit + SwiftUI).

**[Download Perch.zip](https://github.com/sussyswimmer/Perch/releases/latest/download/Perch.zip)** (Apple silicon, macOS 14.4 or later) · [See what it looks like](https://sussyswimmer.github.io/Perch/)

The download is not notarized by Apple, so macOS stops it the first time you open it. Close that message, then choose
System Settings > Privacy & Security > Open Anyway, and open Perch again.

- One bar of tiles: widgets and apps side by side. Every tile is one height; widgets come in compact, medium and wide
- Widgets: dot-matrix, digital, analog and world clocks; date, month, days left, Daylight, next events; system monitor, CPU, GPU,
  memory, temperature and fan, network, disk, battery, memory and CPU by app; now playing (Music and Spotify);
  Pomodoro; weather; background sound; a pixel bird; any GIF; a picture; your own words in dots; a wallpaper stepper;
  the total of a Tally sheet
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
- Screen glow: light round the edges of the screen that moves with the music, in the colors of the album art
  ([Rimlight](https://github.com/sussyswimmer/bordervisualizer), built in)
- Lyrics on the desktop: the words of the song that is playing, above the wallpaper and under your windows, lit word
  by word in eleven styles
- Tally: a notepad that works out each line as you write it, with names, units, currencies, dates, subtotals and a
  total at the foot of each sheet
- Folders open over the blurred wallpaper: the tile grows into a glass panel and its icons fly into a grid
- Apps, links and spacers as tiles of their own, placed anywhere among the widgets; a row of pinned apps is optional
- A dock on every display, each showing a Space of its own
- Liquid Glass on macOS 26 and later, for the bar, the panel's glass backgrounds, open folders and the player

## Daylight

The Daylight tile shows how much of your day is done or left. It follows ranges of hours you set: a workday, an
evening of study, a night shift that ends after midnight. Compact shows a ring and the share. Medium and wide show
one dot for every quarter hour (every five minutes when wide), lit up to now, with the start and the end under them.

- Ranges: as many as you like, the same hours every day or other hours on each weekday. An end before the start runs
  into the next day. When two ranges overlap, the one that started last is shown.
- Menu bar: a readout in seven styles (pie, ring, dots, bar, thin bar, hours, battery) with the share, the time left
  or the minutes. Between ranges it rests empty, or steps out until the next one starts.
- Notch: a small ring with the time left beside the pill. It steps aside for a timer, a recording or a focus session.
- When a range ends: a notice if you want one, a shortcut of your choice, and always the distributed notification
  `dev.perch.Perch.daylightEnded` with the name and id of the range.
- Links for Shortcuts and scripts: `perch://daylight/on?range=Workday`, `perch://daylight/off?range=Workday`,
  `perch://daylight/set?range=Workday&days=mon,tue,wed&start=09:00&end=17:30` (or `days=all`), and
  `perch://daylight/add?name=Study&start=19:00&end=21:00` (today only, or tomorrow once that time has passed).
- `daylight.json` in Application Support/Perch holds the progress now (name, fraction, minutes left, start, end),
  for Get File in Shortcuts.

Daylight counts with the calendar of the Mac, so a day the clocks change is 23 or 25 hours long. It wakes once a
minute while a range is going and not at all between ranges. Settings > Daylight holds the ranges and the rest.

## Tally

Tally is a notepad that works out each line as you write it. Write `hotel 4 nights x $180` and $720.00 stands beside
the line. Words it cannot use are left alone as notes, so a sheet reads like a list and adds up like a table. Each
sheet has its lines, an answer beside every line that has one, and a total at its foot.

- Lines: sums and percentages (`lunch was $55 + 25% tip`, `10% off 200`, `20 is 10% of what`), units
  (`100 pounds in kg`, `$30 × 4 days`), currencies (`$100 in EUR`), dates and clock times (`June 20 + 3 weeks`,
  `days between June 1 and June 20`, `9:30am + 2h 45m`, `3pm London in Tokyo`).
- Names: `nights = 4` gives a name that the lines below can use, as far as the next divider (`---`). Rest the pointer
  on a name to see what it stands for. Escape finishes a name you have begun to write.
- Going on: a line that starts with an operator goes on from the answer above it (`+ 8% tax`). A line that says
  `subtotal` adds the lines above it back to the last subtotal, total, heading or divider, and `total` adds the lines
  back to the last divider or total. Command-T puts a subtotal in.
- Tags: `$20 lunch #food`, then `total of #food` or `average of #food`.
- Answers: double-click an answer to use it in a line below. It stays a reference, so it changes when that answer
  does. Command-\ refers to the nearest answer above. Option-double-click copies an answer, and a right-click sets
  the decimal places of its line.
- The foot: the total of the sheet, or its average, count or median. A click on it chooses which.
- The sheet's menu: Copy with Answers (Shift-Command-C), Copy as Image, and Export as plain text, PDF or HTML.
  Shorten Large Numbers writes 1.2M for 1,200,000. A Definition Sheet lends its names, and units of your own such
  as `1 sprint = 2 weeks`, to every other sheet and to the launcher.
- Two sizes: the window is either full, with the sheets in a sidebar, or small, floating above other windows with a
  number for each sheet (Command-1 to Command-9). The small one takes the place of the Scratchpad. The
  Scratchpad's pads become sheets the first time, and its file is kept as `scratch-migrated.json` in Application
  Support/Perch.
- Dock tile: the total of one sheet, its last three lines with their answers, or both. A click opens the sheet.
- Launcher: Tally, New Sheet, and Search Sheets, which finds a sheet by any line in it. The launcher answers a single
  line the same way. So does the search of the notch panel, except for dates and clock times.

The sheets are one file, `tally/sheets.json` in Application Support/Perch. A file Tally cannot read is moved aside
and never written over. Currency rates come from open.er-api.com and are kept twelve hours; nothing you write is
sent. Settings > Tally holds the switch, How to Use, the definition sheet, the sheet of the Dock tile and the keys:
Control-Option-Command-K opens Tally once you turn its key on. How to Use shows a short sheet with the answers Tally
gives it, and the clicks and keys of the window; Open This Sheet in Tally puts that sheet in Tally to try. `Perch --calc '$100 in EUR'` prints one answer in a
terminal.

## Build and run

Needs the Xcode Command Line Tools only.

```sh
Scripts/install.sh
```

That builds Perch when the source has changed, quits the running copy, puts the new one at
`/Applications/Perch.app` and opens it. Run it again after any change: it updates that one copy and leaves
no second one in `build/`. `./build.sh` alone only builds `build/Perch.app`, for the checks below.

`Scripts/package.sh` builds a separate copy for download, `dist/Perch.app` and `dist/Perch.zip`, and leaves
the installed copy alone. The page at `docs/index.html` is served by GitHub Pages.

Perch has no Dock icon of its own. Use the menu bar icon, or right-click the dock, for Settings and Quit.

### The wheel

Drag a file, tap Shift, Command or Control, and a wheel opens at the pointer: drop the file on a part of it to
convert it, run a tool on it (compress, remove metadata, merge PDFs) or do a file action (AirDrop, Copy Path,
Terminal). A second wheel, on Control-Option-G, runs your own shortcuts. The switch is in Settings, Wheel (and in
Features and the menu bar menu), and it is off until you turn it on. Everything happens on this Mac, and the
file you drag is never changed.

The wheel is a program of its own, written in Rust: the [grape](https://github.com/sussyswimmer/grape)
repository. Perch carries it whole as `Perch.app/Contents/Helpers/Perch Wheel.app` and runs it as a child
process with no menu bar icon, which quits when Perch does. `Scripts/wheel.sh` builds it into
`vendor/Perch Wheel.app` (not in git) from that repository on its `perch-embed` branch, by default at `../grape`.
It works on a copy of the source, where it writes Perch for the app's name in everything a person reads and
puts Perch's look over the windows: `Wheel/skin/tokens.css` takes the place of the colors (black glass and white
type for the wheel, the notices, the options panel and the shelf, with the accent of the dock's palette), and
`Wheel/skin/settings.css` lays the settings window out as System Settings, in light and dark. The script needs
Rust and pnpm, and the wheel's own FFmpeg, ffprobe, bsdtar and PDFium, which `--sidecars-from <app>` takes from
an app built from a release of that repository the first time. `build.sh` copies `vendor/Perch Wheel.app` into
the app and signs it; without it Perch still builds, and the Wheel pane says the helper is missing. FFmpeg is a
GPL program and stays a separate executable, with its license texts in the helper's
`Contents/Resources/licenses`. `Perch --wheel-check` starts the helper, stops it, and prints what happened; run
it when no other Perch is open. While the same wheel is open as an app of its own (Grape.app), the one in Perch
waits, so two wheels never open on one drag.

## Editing the dock

Right-click the bar and choose Edit Dock. Tiles wiggle, each gets a remove button, and they can be dragged to a new
place. Add Widgets opens the library: every tile with a live preview, and eighteen presets (a preset replaces the tiles
and colors of the current Space; Undo puts them back). Right-click a tile for its size. Drag a folder from Finder
onto the bar to add it as a folder tile. Right-click a pinned app for Move to Group and Choose Icon.

The layout is saved in `~/Library/Application Support/Perch/layout.json`. Custom icons and the wallpapers Perch
made are in the same folder.

The chevron at the left end of the bar opens the drawer, a row above the dock with emoji (typed into the app in
front, or copied without Accessibility), system controls, chosen apps and Shortcuts. Settings > Behavior > Drawer picks
the sections, the emoji, the controls and the apps; right-click anything in the drawer to remove it. A GIF tile starts
with one of thirteen animated stickers that come with Perch (right-click > Stickers); they are Noto Emoji Animation by
Google, CC BY 4.0, see `Resources/Stickers/CREDITS.txt`. The notch panel's + menu has Presets for the panel.

## Apps, links and spacers

A dock does not need the row of pinned apps. Right-click the bar for Add App, Add Link and Add Spacer, or drag an
app from Finder, or an address from a browser, onto the bar. Each becomes a tile of its own that moves like any
widget: choose Edit Dock and drag it. A link shows the picture of its site (fetched once from the site itself) and
opens with one click; any address works, including ones that open an app. A spacer comes in three widths, with or
without a line. Separate the Pinned Apps into Tiles, in the same menu, turns an existing row into such tiles.

## Displays

With Dock > A dock on every display, each display other than the main one gets a dock that shows a Space of
its own, so its tiles, apps and colors can differ. A display seen for the first time takes a Space no display
shows, or a copy of the current one. Right-click that dock to add widgets, or to show another Space there. A Space
is on one display at a time: showing it somewhere else trades the two.

## The notch panel

The panel is on by default (Settings > Notch, or the menu bar icon, turns it off). At rest it is black and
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

## Lyrics on the desktop

Undertone was an app of its own ([lyricsync](https://github.com/sussyswimmer/lyricsync)). It is part of Perch now,
with one switch and no icon of its own in the menu bar. With the switch on (Settings, Desktop Lyrics, or the menu
of the menu bar icon), the words of the song playing in Spotify or Music are drawn on the desktop: above the
wallpaper, under the icons and under every window, each word lit as it is sung.

- Style: Picked for Each Song chooses a layout, a typeface and a way of moving from the song, and the colors from
  its cover. Or pick one of eleven styles for every song: Slant, Pop, Reel, Cascade, Tape, Spotlight, Wave, Reveal,
  Collage, Lens, Poster.
- Pictures: a word that names something (fire, city, snow) becomes a small picture. Text effects, the karaoke dot,
  size, movement, glow and opacity each have a setting.
- Sync: one offset for all songs, and Earlier and Later for the song that is playing. A song you set keeps its
  own sync; other songs start from what the songs you set last have in common.
- Keys: Show or Hide Desktop Lyrics, Lyrics Earlier and Lyrics Later are Perch features, so Settings, Shortcuts
  can give each a key, and the launcher lists them.
- Lyrics come from LRCLIB and are kept in `~/Library/Application Support/Perch/Lyrics`, so a song is asked for once.
- Whoever used Undertone keeps the look and the sync chosen there: Perch reads Undertone's settings the first time.

The drawing is a web page. `Undertone/` holds its TypeScript source; `cd Undertone && pnpm install && pnpm build`
writes `Resources/Lyrics`, which is kept in the repository, so `build.sh` needs no Node. `DesktopLyrics.swift`
shows the page in a clear window at the level of the desktop and plays the part Undertone's Rust core played: it
tells the page the song, where the player is, the lyrics and the settings (`Undertone/src/bridge/perch.ts`).

To check it without a player: `--lyrics-test /some/folder` draws a made-up song on the desktop for a few seconds
and writes `lyrics.png`. `--style slant`, `--from 40` (seconds into the song), `--seconds 9` and
`--song "title|artist|album|seconds"` (a real song, asked from LRCLIB) change what it shows.

## Folders

Click an app group, the Active Apps tile, Downloads or a folder tile, in the dock or in the notch panel. The tile
grows into a panel over the blurred, dimmed wallpaper and its small icons fly to their places in a grid, with
their names. A click outside, Escape, or a second click on the tile plays it in reverse. More than eighteen items
get pages (the dots, or the left and right arrow keys). An app group can be renamed by clicking its name; drag
apps from Finder into the panel to add them, drag one out of the panel to remove it. Right-click an app or a file
for its menu. With Reduce Motion on, the panel fades in instead of growing.

## Settings

The settings window is laid out as System Settings is: panes in a sidebar, each setting a row in a group. The
search field above the sidebar finds a setting by its name, and Command-F puts the cursor there. Command-1 to
Command-9 open the first nine panes. The window can be made taller.

| Pane | What it holds |
| --- | --- |
| General | The switch for Perch's dock, hide the system Dock, open at login, the menu bar icon, the screen time count |
| Features | One switch for every part of Perch that can be turned off |
| Cleaner | Opens Perch Cleaner, a graphite window in the style of the Perch film, with a module for each job. Scan Everything: one scan of all the modules below, one number for what can go, and a line for each that opens it. Cleanup: caches, logs, leftovers of deleted apps, Xcode and developer caches, Homebrew, the Trash and purgeable space. Space Lens: a ring map of the home folder, the whole disk, another disk or any folder, with the largest files and a basket of ticked items. Applications: every app with its size, source, last use and what it runs on; uninstall, reset, the leftovers of apps already gone, and updates. Startup & Extensions: launch agents (the user's own turn off and on), background services, Chrome, Brave, Edge and Arc extensions, and plug-ins, with a button to the Login Items settings. Every path is listed before anything moves to the Trash. Also the places it skips and Full Disk Access. Clean Up tools in the Quick Panel and the launcher: Scan Everything, Space Lens, App Updates, Startup Items. Notices (Features › Notices): the end of a scan, on by default, and app updates once a week, off by default; a click on either, or on the full-disk alert, opens Perch Cleaner |
| Dock | Size, magnification, auto-hide, open apps, a dock on every display, middle, ⇧ and ⌥ clicks on its tiles |
| Appearance | Palettes, colors from the wallpaper, bar tint, a picture behind the bar, blur, tile color and accent, corners, border, shadow, app icons |
| Pinned Apps | Pinned apps and spacers (drag to reorder), app groups, the shortcuts of the Shortcuts tile, a copy of the system Dock layout |
| Widgets | The tiles of this Space and their sizes, clock format, weather by location or city, units |
| Spaces | Spaces and the keys that switch them |
| Notch | The panel, the pill, its look, live activities, the Claude Code hooks |
| Notices | The banners that drop from the notch, their keys, messages |
| Clipboard | Clipboard history, screenshots, the apps left out, text from the screen |
| Music | The music tile, card and player styles, song colors, the Spotify queue |
| Desktop Lyrics | Lyrics on the desktop: style, pictures, size, colors, displays, sync |
| Screen Glow | The light round the screen: its switch and key, look, presets, colors, motion, displays, power |
| Focus | Apps and sites kept away during a focus session |
| Daylight | Ranges of hours, remaining or elapsed, the readout in the menu bar, the notice and the shortcut when a range ends |
| Windows | The window switcher on Command-Tab, window tiling and its keys |
| Launcher | Search, commands, snippets and AI answers, in place of Spotlight |
| Screenshots | The screenshot tool and its keys, in place of Command-Shift-3, 4 and 5; the editor after each capture, the pointer, older screenshots into a folder, Open Latest Screenshot |
| Finder | Cut and paste for files, New File in the right-click menu, keys in Finder (Return, Delete, Esc, ⌘V as a file, ⇧⌘T, ⌘Q), middle click in the sidebar, column widths, Finder and the terminal on a key, invert, move and copy to a folder, sidebar gaps |
| Wheel | The wheel that converts a file while you drag it, and the door to its keys, folders and shortcuts |
| Shortcuts | Your own keys for apps, files, commands, scripts and Perch's features |
| Mouse & Keyboard | The wheel, the extra buttons, held keys, ⌘Q and ⌘W pressed twice or with ⇧, Caps Lock without its wait, a sound for chosen keys, small volume and brightness steps, keys for the keyboard light, the pointer after waking and at rest, trackpad taps and edges |
| Sound | A volume for each app, outputs, the microphone, media keys sent to one player, the next input, the microphone muted while typing, the volume after waking, Quick Look kept silent |
| Apps & System | Apps that quit or hide when left unused, apps Quit All leaves open, disk image licenses, the banners of running shortcuts, hidden accent colors, text clippings, Delete in Safari, TextEdit and Maps |
| Tools | Window fixes, window buttons, moving windows with keys held, minimized windows, the clipboard, AirDrop and Downloads, the keys of the tools |
| Tally | The switch for Tally, How to Use (a worked sheet, the clicks and keys of the window, and a button that opens the sheet in Tally), its window kept above the others, the total at the foot, whether a divider ends the names above it, the definition sheet, the sheet of the Dock tile, the keys |
| Carrier | Pictures from a phone to this Mac |
| Wallpaper | Light and abstract gradients, rings from any picture, set as wallpaper, put the earlier one back |
| Permissions | Screen Recording, Accessibility, control of Spotify and Music, folders, Full Disk Access, Calendar |

Every part of Perch can be switched off. The Features pane lists all the switches in one place: the dock and its
extras, the notch panel and each of its tabs, the search field, the live activities, each notice, the clipboard
history, the listening log, the window switcher, tiling, the launcher and its AI answers, snippets, the screenshot
tool, the Finder additions, Tally, Carrier, the menu bar icon and the screen time count. The other panes show the
same switches beside the rest of each part's settings. A new user sees the Features pane first. With the menu bar
icon off, open Perch again (from Applications or Spotlight) to bring up Settings.

The keys that switch Spaces are Control-Command-Left and Right by default. They are registered only while there is
more than one Space. Command-Left and Right can be chosen too, but they then stop moving the cursor in text in every app.

Spacers can also be added from the dock: right-click an app and choose Add Spacer After. Right-click a
spacer to resize or remove it.

## License

Perch runs only on a Mac that holds a license. On a Mac without one, Perch opens a single window that asks
for a key (`PERCH-XXXXX-XXXXX-XXXXX-XXXXX`) and starts nothing else: no dock, no menu bar item, and the system
Dock stays as it was. Closing that window quits Perch.

- Activating sends the key, the model of the Mac and a hash of its hardware ID to `maxwellolander.site/api/license`.
  The answer is a receipt signed with Ed25519, good for 30 days and bound to this Mac. Perch checks the
  signature with the public key in `License.swift` and keeps the receipt in
  `~/Library/Application Support/Perch/license.json`.
- Perch asks the server again about once a day and renews the receipt. With no network it keeps running
  until the receipt ends. A key that was turned off, has ended or was removed locks Perch at the next check.
- Settings > General shows who the license is for and has "Deactivate on This Mac", which frees the seat.
- From a terminal: `--license-status`, `--license-activate <key>`, `--license-check`, `--license-deactivate`, and
  `--license-shot <dir>` to write pictures of the license window. The other checks (`--snapshot` and the
  rest) need a licensed Mac too.

## Signing

macOS keeps Screen Recording, Accessibility, Full Disk Access and the other permissions with the signature of the app
they were given to. An ad-hoc signature is new on every build, so every rebuild loses them, while
System Settings still shows Perch switched on. Run `Scripts/signing.sh` once: it makes a signing
identity of its own in `~/.perch-signing`, `build.sh` signs with it from then on, and the permissions
stay from build to build. Without it `build.sh` signs ad-hoc.

To sign with an identity from your own keychain instead (`security find-identity -v -p codesigning`),
put its name on one line in `.signing-identity`, or pass it in `PERCH_SIGN_IDENTITY`.

When a build is signed differently from the copy it replaces, `Scripts/install.sh` clears the old
permissions (`tccutil reset All dev.perch.Perch`), so macOS asks again and the switch tells the truth.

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
| Full Disk Access (also) | Perch Cleaner: iPhone backups, Mail downloads, other apps' containers | Those rows show a lock and an Allow button |
| Screen Recording (also) | Particles that follow the real sound | A steady beat |
| System Audio Recording | The screen glow follows the sound the Mac plays | A soft glow that does not move with the music |
| Accessibility (also) | The options that read or change keys and clicks (Finder keys, window buttons, moving windows, ⌘Q and ⌘W, Delete in Safari, Mission Control keys, trackpad clicks), Notification Center, menu bar items, Copy Link in Notes | Those options wait and take no key |
| Automation (Finder, Mail) | ⌘V as a file, move and copy to a folder, invert, reopened windows, ⌘Q in Finder; the link of a Mail message | That one action says where to allow it |
| Screen Recording (also) | Capture and Translate, scanning a code on the screen | The box asks for it first |
| System Audio Recording (also) | Quick Look kept silent | Quick Look plays its sound |

While an app holds secure input (a password field, some terminals), keys pass Perch by. The Permissions pane says so
while it lasts.

The options that change a setting of macOS or of another app (Universal Clipboard, accent colors, text clippings,
TextEdit, Maps) keep the earlier value in `defaults-restore.json` in Application Support/Perch and put it back when
the option goes off or Perch quits. A small helper started with Perch puts them back if Perch ends any other way.
Caps Lock's wait is the exception: the keyboard driver keeps no earlier value, so it comes back with the next restart.

Perch keeps everything on the Mac, with these exceptions:

- The Weather tile sends the place to Open-Meteo: the city (then its coordinates), or with the location setting on,
  where the Mac is, rounded to about a kilometer. Apple's geocoder names the town for that rounded place.
- Now Playing loads a Spotify track's artwork from Spotify. So does the screen glow, for its colors.
- The screen glow listens to the sound the Mac plays, never the microphone, and keeps none of it.
- Lyrics, only while they are showing, send the title, artist, album and length of the track to LRCLIB.
- Link previews in the clipboard history, off unless you turn them on, open the copied address.
- Capture and Translate uses the translation built into macOS. A language it does not have yet is downloaded by macOS.
- A sum that turns one currency into another or adds two of them, in the search, the launcher or Tally, asks
  open.er-api.com for the rates and, once it has them, not again for twelve hours. The request is the same every time
  and holds nothing you wrote.

Temperature and fan speed are read from the SMC, graphics load from the IORegistry. A Mac that does not report one
of them shows its thermal state, or "--", instead.

Perch sees a new Screen Recording grant only after it restarts; the Permissions pane and the preview
prompt both have a Restart Perch button. After an ad-hoc rebuild, grant the permissions again (see Signing).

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
- `Sources/Perch/Migrations.swift`: the legacy tile table, so a saved layout or notch panel still reads after a tile
  kind is retired, and `--layout-check`
- `Sources/Perch/DockView.swift`: the bar. `TileChrome.swift`: what every tile shares (colors, shell, gauges, edit mode)
- `Sources/Perch/DotMatrix.swift`: the dot renderer behind the clock, the day grids and the dot glyphs
- `Sources/Perch/SystemStats.swift`, `StatsWidgets.swift`: sensors and the system tiles
- `Sources/Perch/TimeWidgets.swift`, `Widgets.swift` (music), `Pomodoro.swift`, `Weather.swift`, `Extras.swift` (bird, GIF, sounds)
- `Sources/Perch/FolderTiles.swift`, `Tiles.swift`, `Shelf.swift`: apps, folders and utility tiles
- `Sources/Perch/Spaces.swift`, `Library.swift`, `WallpaperStudio.swift`: Space switcher and keys, widget library, wallpapers
- `Sources/Perch/Notch.swift`, `NotchView.swift`, `NotchStore.swift`: the notch panel (windows and pointer, views, settings and tiles)
- `Sources/Perch/Notices.swift`, `NotchTools.swift`, `Clipboard.swift`: notices; countdown, shelf actions and search; clipboard history
- `Sources/Perch/Glow.swift`, `GlowPane.swift`: the screen glow's switch, key and settings pane. The other `Glow*.swift`
  files, `Sources/CRimlight`, `Resources/Glow` and `vendor/Rimlight` are Rimlight's own code and engine
  (`vendor/Rimlight/README.md`). `Perch --glow-test /some/folder` lights the screens for a few seconds and saves a picture.
- `Sources/Perch/MusicStyles.swift`, `PlayerWindow.swift`, `LayerMotion.swift`: music cards and lyrics, the full-screen and
  floating players, and the Core Animation views for motion that never stops
- `Sources/Perch/DesktopLyrics.swift`, `LyricsPane.swift`, `Undertone/`, `Resources/Lyrics`: the lyrics on the desktop, their
  settings pane, the source of the page that draws them, and that page built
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
- `Sources/Perch/FeatureSwitches.swift`: the list of every part that can be switched off, what each switch does, and the Features pane
- `Sources/Perch/TweakKit.swift`: what the smaller options share: focus checks, the app in front, other apps' settings kept and put
  back (with the helper that outlives a crash), and their commands and features
- `Sources/Perch/FinderTweaks.swift`: the keys in Finder (one key tap, with cut and paste), Finder windows, column widths, sidebar gaps
- `Sources/Perch/WindowClicks.swift`: window buttons, moving windows and Mission Control keys (one mouse tap), minimized windows,
  the window commands, clicks on Perch's dock
- `Sources/Perch/AppTweaks.swift`: apps left unused, app settings, permissions, disk image licenses, quiet key listeners, Caps Lock,
  the media keys, the keyboard light, the Shortcut Inspector
- `Sources/Perch/ScreenTweaks.swift`: translation, codes, screenshot options, the clipboard, volume and brightness steps, sound,
  the pointer and the trackpad (the multitouch library is looked up by name, like Hardware.swift does)
- `Sources/Perch/SystemTweaks.swift`: Notification Center, AirDrop and Downloads, the system's switches, Apple's apps
- `Sources/Perch/TweakPanes.swift`: their settings, in the panes they belong to, and the Apps & System pane
- `Sources/Perch/Tally*.swift`: Tally. `TallyEngine.swift` reads a line (with `TallyUnits`, `TallyDates`,
  `TallyFunctions` and `TallyFormat`), `TallyStore.swift` keeps the sheets, `TallyEditor.swift` and
  `TallyWindow.swift` are the sheet and its two windows, `TallyReferences.swift` the answers used in other lines,
  `TallyExport.swift` copying and saving, `TallyTile.swift` the Dock tile, `TallyCheck.swift` the checks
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

`--layout-check` reads a made-up `layout.json` and `notch.json` that hold every retired tile kind, a kind Perch never
had and entries that are not tiles, first as Perch reads them now and then as if every retired kind were already
gone. It prints PASS or FAIL for each case and exits 1 if any failed. No file on disk is read or written.

Clean up checks, which move nothing: `--cleanup-dry-run` prints, as JSON, every row the cleanup rules find on this
Mac (category, path, bytes, whether it starts ticked, confidence, and the reason when it does not).
`--leftovers-test com.example.App` prints what the uninstaller would offer for that app. Both take `--home /path`
to look at a made-up home folder instead, with `/path/root` standing for the top of the disk (`--root` names
another). `Scripts/make-cleanup-fixture.sh` builds such a home in `$TMPDIR/perch-fixture`: two apps from one team,
their leftovers in every place the uninstaller looks, an app that is gone, broken files, Apple and iCloud folders
that must never be offered, and a hard-linked pair of 50 MB files. With `--check` it runs both checks on it and
compares the rows with the lists written in the script. Run the checks outside the sandbox.

`--apps-check` lists the apps the Applications module reads on this Mac (name, version, source, what it runs on,
last opened, size) and checks the Mach-O reader. `--lens-test [folder]` first maps a made-up folder with known
sizes (a hard-linked file, small files, a link to `/`, a folder no one can open) and checks every number, then maps
the home folder, or the folder given, and prints its time and peak memory. On an M-series MacBook with a 291 GB
home folder of 3.7 million files it took 50 s and peaked at 268 MB (2026-12-07). Folders under 1 MB keep their size
but not what is inside them, so the map stays small. `--startup-check` lists what Startup & Extensions reads (takes
`--home`). `--updates-check` checks the version and appcast readers on made-up input, then runs the real check.

Updates in Perch Cleaner is the one part of it that uses the network, and only when Updates is opened: it reads each
Sparkle app's own appcast (the `SUFeedURL` in its Info.plist) and asks `itunes.apple.com` about App Store apps, at
most six requests at a time, and keeps the answer for 12 hours. Homebrew apps are asked of Homebrew. Nothing is
downloaded: a Sparkle app is opened so it offers its own update, the App Store opens at the app, and Homebrew
updates casks after a question that shows the command.

`--calc-check` works every example of Tally's language, with fixed rates and in US English, then checks the foot, the
sheet file, the pads taken over from the Scratchpad, the definition sheet, copying and saving, and references. It
prints each row that fails and the time a sheet of 300 lines takes, and exits 1 if any row failed.
`--calc '20% off $350'` prints one answer. With nothing to work out it prints `No answer.`, or
`No exchange rate yet.` for a currency it holds no rate for, and exits 1. `--tally-shot /some/folder` opens Tally on
made-up sheets with fixed rates, never your own, and writes pictures of the window, of a copied picture and of the
Dock tile. The pictures are drawn from the window itself, so nothing of the desktop is in them. With `--press` it
takes fewer pictures of the window, the ones the website and the What's New page are made from.

## Live status, focus and more

- Now tab of the panel, and marks beside the notch: Claude Code sessions (working, done, needs permission; a click
  brings the terminal forward), a green dot for the camera and an orange one for the microphone with the app using
  it and a mute switch, a screen recording Perch started (red dot, time, stop), a focus session, a sleep timer.
- Claude Code: Settings > Notch > Claude Code adds or removes three hooks in `~/.claude/settings.json`.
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
- Search answers a line as Tally does: sums ("12*8.5", "15% of 230"), units ("5 km to mi") and currencies ("45 usd to
  vnd", rates from open.er-api.com, kept twelve hours, with their time shown). Return copies the answer.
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
