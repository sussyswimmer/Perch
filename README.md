# Perch

A custom Dock for macOS 14.4 and later, written in Swift (AppKit + SwiftUI).

**[Download Perch.zip](https://github.com/sussyswimmer/Perch/releases/latest/download/Perch.zip)** (Apple silicon, macOS 14.4 or later) · [See what it looks like](https://sussyswimmer.github.io/Perch/)

The download is not notarized by Apple, so macOS stops it the first time you open it. Close that message, then choose
System Settings > Privacy & Security > Open Anyway, and open Perch again.

- One bar of tiles: widgets and apps side by side. Every tile is one height; widgets come in compact, medium and wide
- Widgets: dot-matrix, digital and Numerals clocks and a time converter; date, month, days left, Daylight, next events;
  a system monitor (CPU, GPU, memory, temperature and fan); CPU, memory, network, disk, battery, memory and CPU by app;
  now playing (Music and Spotify); Pomodoro, Focus and background sound; weather; the total of a Calculator sheet
- Widgets that open: rest the pointer on a clock, date, weather, music or system widget and it grows into a card out of
  the bar. The card of the time converter has a globe: click any place on Earth to put its time on the tile. The other
  clocks have the globe too, and share one list of cities
- Looks: dark and light, six bright colors, four deep ones, or the colors of the wallpaper
- Apps and folders: pinned apps in any order with spacers, an Active Apps tile for open apps that are not pinned,
  app groups (up to nine apps behind one tile), folder tiles with thumbnails, Downloads, file shelf, Trash, Shortcuts menu
- Spaces: several whole docks (tiles, pinned apps, colors) with a numbered switcher and global keys
- Also yours to set: the border of the bar and the strength of the tiles; a picture of your own for any app or folder in the
  dock, still or animated, and folders in a color with a symbol or an emoji
- Assistants: ChatGPT, Codex and Claude Code can draw an icon, animated if you like, and put it in the dock
- Window previews: hover an open app to see its windows, in rows when they are many; click one to bring it forward
- Notch panel: a black panel at the top of the display (it grows out of the notch of a MacBook, and is a small pill
  on any other display) with live activities, short notices, widgets, a file shelf with quick actions, clipboard
  history, a timer and a button that opens the launcher
- Music: five card styles, a floating player, lyrics, and a full-screen player in four styles
- Calculator: a notepad that works out each line as you write it, with names, units, currencies, dates, subtotals and a
  total at the foot of each sheet
- Folders open in place: the tile grows into a large rounded pane over a graphite veil and its icons fly into a grid
- Apps, links and spacers as tiles of their own, placed anywhere among the widgets
- A dock on every display, each showing a Space of its own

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
  `dev.perch.Perch.daylightEnded` with the name and id of the range and the time it ended. That goes for every range,
  also one that another hides, and while the screen is locked. What ended while the Mac slept follows on waking, in
  order; an end more than 15 minutes ago gets the notification alone.
- Links for Shortcuts and scripts: `perch://daylight/on?range=Workday`, `perch://daylight/off?range=Workday`,
  `perch://daylight/set?range=Workday&days=mon,tue,wed&start=09:00&end=17:30` (or `days=all`), and
  `perch://daylight/add?name=Study&start=19:00&end=21:00` (today only, or tomorrow once that time has passed).
  In a name, a space is written `%20`, & is `%26`, # is `%23` and % is `%25`; the links Settings copies have that done.
- `daylight.json` in Application Support/Perch holds the progress now (name, fraction, minutes left, start, end),
  for Get File in Shortcuts.

Daylight counts with the calendar of the Mac, so a day the clocks change is 23 or 25 hours long. It wakes once a
minute while a range is going and not at all between ranges. Settings > Daylight holds the ranges and the rest.

## Calculator

Calculator is a notepad that works out each line as you write it. Write `hotel 4 nights x $180` and $720.00 stands beside
the line. Words it cannot use are left alone as notes, so a sheet reads like a list and adds up like a table. Each
sheet has its lines, an answer beside every line that has one, and a total at its foot.

- Lines: sums and percentages (`lunch was $55 + 25% tip`, `10% off 200`, `20 is 10% of what`), units
  (`100 pounds in kg`, `$30 × 4 days`), currencies (`$100 in EUR`), dates and clock times (`June 20 + 3 weeks`,
  `days between June 1 and June 20`, `9:30am + 2h 45m`, `3pm London in Tokyo`).
- Names: `nights = 4` gives a name that the lines below can use, as far as the next divider (`---`). Rest the pointer
  on a name to see what it stands for. Escape finishes a name you have begun to write.
- Counts and rates: `3x $25` and `$25 x3` are $75.00, and `40 hours x $25/hour` is $1,000.00. A hyphen inside a word is
  part of the word (`T-shirt $20`, `3-night stay x $180`), and a sum goes on across a place (`4 nights at Hilton x $180`).
- Going on: a line that starts with an operator goes on from the answer above it (`+ 8% tax`). A line that says
  `subtotal` adds the lines above it back to the last subtotal, total, heading or divider, and `total` adds the lines
  back to the last divider or total. Command-T puts a subtotal in.
- Tags: `$20 lunch #food`, then `total of #food` or `average of #food`.
- Answers: double-click an answer to use it in a line below. It stays a reference, so it changes when that answer
  does, also after the lines are moved or a change is undone. Lines copied together refer to each other where they are
  pasted, in another sheet too. A reference pasted without its line becomes the figure it showed. Command-\ refers to
  the nearest answer above. Option-double-click copies an answer, and a right-click sets the decimal places of its line.
- The foot: the total of the sheet, or its average, count or median. A click on it chooses which.
- The sheet's menu: Copy with Answers (Shift-Command-C), Copy as Image, and Export as plain text, PDF or HTML.
  Shorten Large Numbers writes 1.2M for 1,200,000. A Definition Sheet lends its names, and units of your own such
  as `1 sprint = 2 weeks`, to every other sheet and to the launcher.
- Two sizes: the window is either full, with the sheets in a sidebar, or small, floating above other windows with a
  number for each sheet (Command-1 to Command-9). The small one takes the place of the Scratchpad. The
  Scratchpad's pads become sheets the first time, and its file is kept as `scratch-migrated.json` in Application
  Support/Perch.
- Dock tile: the total of one sheet, its last three lines with their answers, or both. A click opens the sheet.
- Launcher: Calculator, New Sheet, and Search Sheets, which finds a sheet by any line in it. Typing tally still finds
  them. The launcher answers a single line the same way.

The sheets are one file, `tally/sheets.json` in Application Support/Perch. A file the calculator cannot read is moved
aside and never written over. While the sheets cannot be saved, a line in the window says so and Perch keeps trying.
Currency rates come from open.er-api.com and are kept twelve hours; nothing you write is sent. Without them the line
and the foot say that there are no rates yet, and the answers fill in once the network is back. Rest the pointer on a
converted answer to see how old its rate is. Settings > Calculator holds the switch, How to Use, the definition sheet,
the sheet of the Dock tile and the key: Control-Option-Command-K opens the calculator once you turn the key on. How to
Use shows a short sheet with the answers it gives, and the clicks and keys of the window; Open This Sheet in
Calculator puts that sheet in the calculator to try. `Perch --calc '$100 in EUR'` prints one answer in a terminal.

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
type for the wheel, the notices, the options panel and the shelf, with the accent of the dock's palette, or Perch's
orange where that is too dark), and
`Wheel/skin/settings.css` lays the settings window out as System Settings, in light and dark. The script needs
Rust and pnpm, and the wheel's own FFmpeg, ffprobe, bsdtar and PDFium, which `--sidecars-from <app>` takes from
an app built from a release of that repository the first time. `build.sh` copies `vendor/Perch Wheel.app` into
the app and signs it; without it Perch still builds, and the Wheel pane says the helper is missing. FFmpeg is a
GPL program and stays a separate executable, with its license texts in the helper's
`Contents/Resources/licenses`. `Perch --wheel-check` starts the helper, stops it, and prints what happened; run
it when no other Perch is open. While the same wheel is open as an app of its own (Grape.app), the one in Perch
waits, so two wheels never open on one drag.

### Swoop

Say or type what you want done, and Swoop does it on the screen in front of you: it looks at the display, clicks,
types, scrolls, and opens apps and pages until it is done or has the answer. The switch is in Settings, Swoop, and
it is off until you turn it on. It works with Claude, ChatGPT or DeepSeek, whichever you choose there and have an API
key for, and it needs Screen Recording and Accessibility.

- Hold Control and Option and speak, or press Control-Option-S and type. In the launcher there are Ask Swoop and
  Stop Swoop, and Ask Swoop stands under words already typed there. Speaking uses the speech model of Dictation.
- A box at the bottom of the display shows what it is at, and a ring shows where it clicks. Speak or press the key
  again while it works to tell it more. A request within three minutes of the last one goes on from there.
- It waits while you speak and while your words are written down, and reads them before it does anything more. Words you began before a question came up are no
  answer to it: the question stays, and Swoop hears them as something you told it.
- Esc stops it. So does any click or key of your own. While a password field has the keyboard, macOS keeps keys from
  Perch, and only a click or the Stop button ends it; the box says so. While it asks you something, Esc means no, and
  your clicks and keys stop nothing.
- Before it sends, posts, submits, deletes, pays, signs, installs, quits an app or runs a line in a terminal, it asks.
  Perch looks at the name of the button or link under the click and at the field that has the keyboard, whatever the
  model thinks. In a web page it also looks at what stands around them: Return in a form asks when the form's button
  would, or when the page does not say what the form does. It counts as paying when the form ends with a card number or
  a Pay button, even if a Verify or an Apply is nearer. A plain Continue beside a card number or a total counts as paying,
  and so does a button with a price on it. The terminal of a code editor or a web page counts as a terminal, as far as
  its field says so. Perch knows the usual words for these steps in 33 languages. A button without a name, one painted on a
  canvas, or one that says it in words Perch does not know can still get by. One yes to quitting an app, or to a change in
  System Settings, holds for the rest of the request; logging out, restarting and shutting down are asked about each
  time. The switch for these questions leaves the one before it pays in place.
- It does not type, paste or press Return in a password field, as far as the app says that it is one. Password managers and the questions macOS asks about
  permissions are left out of the pictures and never clicked. It does not click Perch's own windows; one that lies
  behind the app in front is not in the way.
- Swoop is not among the commands the AI answers in the launcher can run. Those answers can open and quit apps, tidy
  folders and run your shortcuts or an AppleScript. Moving to the Trash, a shortcut, an AppleScript and commands such as
  Restart ask first, unless you turn on Do everything without asking in Settings > Features.

Each step sends a picture of the display, your request, the time, and the name of the app and window in front to the
service you chose, under your own key and at your own cost. A password manager in front is named, but its window is not.
The sound of your voice stays on the Mac.

- Claude (Anthropic): Opus 5.6 is the default; Sonnet and Haiku cost less. Anthropic keeps what is sent to Opus for 30
  days.
- ChatGPT (OpenAI): GPT-6.2 Sol, GPT-6.3 Astra, GPT-6.1 Terra or GPT-6 Luna. The key needs credit of its own at
  OpenAI: a ChatGPT plan does not include it. OpenAI may keep what is sent for up to 30 days to look for abuse.
- DeepSeek: DeepSeek Flash. Its guide does not say how it counts places in a picture, so the first time after Perch
  starts it is shown a square and asked to click it, and gets no pointer when it misses. DeepSeek keeps what it is sent
  in China.

The keys are in the Keychain. Claude's and DeepSeek's are the ones the launcher's AI answers use. After an update macOS
may ask for the keychain password before it gives a key to Perch. Swoop and the launcher say so and wait for your answer.

The idea is [Freefall](https://github.com/walidboulanouar/freefall)'s (MIT license). The code is Perch's own, and
Freefall does not have to be installed. `Perch --swoop-check` prints what is allowed and what is missing, and takes
one picture that is neither kept nor sent.

## Editing the dock

Right-click the bar and choose Edit Dock. Each tile gets an outline and a remove button and can be dragged to a new
place. Add Widgets opens the library: every tile with a live preview, and twelve presets (a preset replaces the tiles
and colors of the current Space; Undo puts them back). Right-click a tile for its size. Drag a folder from Finder
onto the bar to add it as a folder tile. Right-click an app for Move to Group and Customize Icon.

Rest the pointer on a clock or the time converter to open its card. Drag the globe to turn it, scroll to come nearer,
and click a place to add it; on open land or at sea the time zone of that spot is used. A card holds four cities, and a
new one takes the place of the last. Click a city first to replace that one, or type a name in Add City. Drag the small
curve to try another time. The globe works without a connection. The cards can be turned off in Settings, Behavior.

The weather is for the city your time zone is named after until you type one in Settings, Widgets. Short forms such as LA,
SF or HCMC work too. If there are several, a larger one in your own country usually comes first. Write the country or the
state after a comma for another, as in Paris, Texas, or pick one from Other Places beside the field.

The layout is saved in `~/Library/Application Support/Perch/layout.json`. Custom icons are in the same folder. If Perch
cannot read a part of the layout, or does not know a tile in it, the rest stays, and the file as it was is kept beside it as
`layout-with-retired-tiles.json`. A file it cannot read at all is kept as `layout-unreadable-` with a number, and Perch
says so. `layout.json` can be a link to a file elsewhere, such as in a folder you sync: Perch saves to that file and the link
stays. Perch reads it when it opens; when two Macs use one file, the last change made on either is the one that stays. If
the layout cannot be saved, a notice tells you once.

The notch panel's + menu has Presets for the panel.

## Icons

Right-click an app or a folder in the dock and choose Customize Icon, or use Settings > Icons. Choose File, Paste, or
drop a file on the picture. Only Perch shows the new icon: Finder, Launchpad and the app itself stay as they are.
Paste takes an animated picture as a file copied in Finder. A GIF copied from a web page comes in still, so save it first.

Calendar has today's date on its icon, as in the Dock of macOS, unless you chose a picture for it.

A GIF, an animated PNG, WebP or HEIC, or a film (MP4, MOV, M4V) becomes an animated icon. It rests on its first frame,
plays once when the pointer comes to it, and rests again. In an app group and in Active Apps it plays once the tile is
open. Up to 6 seconds and 120 frames are kept. A square that fills its frame is cut to the rounded square of a Mac icon;
one with a transparent background keeps its own outline. The film is made into small pictures once, when you choose it,
so an icon at rest takes no processor time. Reduce Motion keeps every icon still, and so does switching off Settings >
Icons > Play animated icons under the pointer.

### Icons from an assistant

Settings > Icons > Assistants connects ChatGPT, Codex or Claude Code. Then ask, for example, "Make an animated icon for
Finder and put it in my Perch dock". The assistant draws the icon with code of its own and hands Perch the file; it can do
one app or all of them, and put the originals back.

- ChatGPT and Codex: Perch adds a table to `~/.codex/config.toml`, which both read, and keeps a copy of the file as it
  was in `config.toml.before-perch`. Open them again after connecting. ChatGPT in a browser cannot reach a Mac.
- Claude Code: Perch runs `claude mcp add` for you, at the user scope. If you set `CLAUDE_CONFIG_DIR` in `~/.zshrc`, Perch
  does not see it. Run `claude mcp add --scope user perch -- "/Applications/Perch.app/Contents/MacOS/Perch" --mcp` in
  Terminal then, and turn on "Let assistants change icons" yourself.
- Anything else that starts local MCP servers: Copy Command gives the line, `"/Applications/Perch.app/Contents/MacOS/Perch" --mcp`.

"Let assistants change icons" is off until you turn it on or connect one. While it is off, Perch answers nobody. While
it is on, a program on this Mac can read from Perch the names, places and icons of your apps, of the folders in your dock
and of any other folder whose icon you changed or that it names, and change these icons in Perch, nothing else. Perch
sends nothing anywhere for this, but the assistant sees what it asks for, and what an assistant sees goes to its maker. An
icon it replaces is not kept: a picture you chose yourself is gone from Perch once an assistant puts another in its place.

## Apps, links and spacers

Right-click the bar for Add App, Add Link and Add Spacer, or drag an
app from Finder, or an address from a browser, onto the bar. Each becomes a tile of its own that moves like any
widget: choose Edit Dock and drag it. A link shows the picture of its site (fetched once from the site itself) and
opens with one click. Any web address works, with or without https://, and so do addresses that open an app; one that
a link does not open, such as that of a file, is refused with the reason when you type it. A spacer comes in three widths,
with or without a line. The row of pinned apps of a layout from before 0.6 becomes such tiles by itself.

## Displays

With Settings > Behavior > A dock on every display, each display other than the main one gets a dock that shows a Space of
its own, so its tiles, apps and colors can differ. A display seen for the first time takes a Space no display
shows, or a copy of the current one. Right-click that dock to add widgets, or to show another Space there. A Space
is on one display at a time: showing it somewhere else trades the two. When a Space is too wide for its display, the
tiles get smaller there, down to 24 points. Unplug a display, and what was open over its dock closes.

## The notch panel

The panel is on by default (Settings > Panel, or the menu bar icon, turns it off). At rest it is black and
the size of the notch, so it reads as part of the display. Rest the pointer on it, or click it, and it opens.
Move the pointer away or press Escape and it closes. After Escape it opens at a click, or when the pointer has left the
notch and comes back. Escape needs the Accessibility permission, except in a panel that its key opened or while Perch
itself has the keyboard, as right after its Settings was closed. Another app in front gets the key too.
Dragging files onto it opens the shelf.

- The panel springs open once the pointer has rested on it for 0.12 seconds (Settings > Panel, from 0 to 0.5), and
  closes 0.25 seconds after the pointer leaves. Both start over when the pointer crosses the edge, so brushing past
  the notch moves nothing. While a timer runs it waits 0.55 seconds, so its buttons can be reached.
- At rest: the artwork and moving bars of the music sit beside the notch, and dim once it has been paused for two
  seconds; a running timer or Pomodoro shows a ring, the time left, and buttons to pause and to stop it. A Pomodoro
  started in the dock shows here, because both read the same timer.
- Notices drop in for a few seconds: the charger was connected, the battery is at 20%, Bluetooth headphones became
  the sound output (with their battery level when macOS reports it), a download finished (off until you turn it on).
  A click on the battery notice turns on Low Power Mode; macOS asks for an administrator's password, because the setting is the system's.
  A click on a download shows it in the Finder. The panel does not open under a pointer that came to one of these.
- Widgets tab: the same tiles as the dock, larger. The + at the end adds one. The sliders button in the toolbar
  starts rearranging: drag a tile to a new place, or use its buttons to remove it, change its size or swap it for
  another widget. Right-click a tile for the same, and for its style.
- Calendar tab: one day along a line of hours, with the all-day events above it, a line for now, the date with
  buttons for the day before and after, and a month to pick a day from. App groups and folders open with the folder animation.
- Shelf tab: drop files to park them, drag them out later. Four actions take the selected files, or files dropped
  on them: Remove BG (cuts the subject out of a picture), Convert (PNG, JPEG, HEIC, TIFF), Archive (a zip; the
  second of two files with one name gets a number), AirDrop. With nothing selected they take the whole shelf,
  but Remove BG not its own cutouts, and Convert not its own pictures. A picture that did not work is named.
  Results go to `~/Library/Application Support/Perch/Shelf Output` and onto the shelf, and stay there until you
  remove them; originals are not touched. A converted picture keeps its rotation and drops the camera and place data.
  On macOS 26, earlier versions of Perch could park a copy made by macOS in place of the file. In the dock's shelf such a
  row reads "A copy, not the original"; remove it and drop the file itself there. A picture dragged there from the
  Clipboard tab still comes as a copy on macOS 26.
- Clipboard tab: off until you start it. Then Perch keeps up to 500 clips, sorted into Recent, Code, Text, Files,
  Screenshots, Images, Colors and Links, and into folders of your own. Click a clip to copy it again, drag it out,
  or use the buttons that appear on it: star, preview, copy, delete. A long text is kept whole; the card and the search
  use its first 20,000 characters. A text over 12 MB is not kept, nor a picture over 30 MB (as a PNG); a notice says so.
- Timer tab: a countdown set on a ruler from 1 to 120 minutes, and the Pomodoro. A Pomodoro goes on when Perch is
  restarted or updated. A session that ended meanwhile, or while the Mac slept, counts once and at the time it ended,
  and rings only if that was less than five minutes ago. Later than that the next session waits for you, also when
  focus starts automatically. Time asleep is not counted as focus.
- The magnifying glass in the toolbar opens the launcher, for apps, files, sums and commands, even with the
  launcher's key off.
- The window button in the corner opens the panel as a window of its own that stays where you put it.

What the clipboard history never keeps: a copy marked as secret or temporary by the app it came from (the marks
password managers use, see nspasteboard.org), any copy made while an app on the exclude list is in front or was
in front a moment before, and text with a key or a token in it (a private key block, the common API key shapes),
also when it stands in the middle of a settings file or a sentence. The list starts with the common password managers and
is edited in Settings. This is a filter, not a guarantee: a password copied in an app that is not on the list, and that
does not mark it, is kept like any text.
The history is a JSON file, with pictures and long texts beside it, in `~/Library/Application Support/Perch/Clips`, readable only by your
user, left out of backups, not encrypted. A clip that is not starred or in a folder goes after 30 days. If the file is
damaged, the clips that still read go on and the file stays beside the new one as `index-unreadable-<time>.json`. The pictures
and long texts of the clips that were lost stay there too, until you delete that file.
Titles and pictures for copied links are off by default, because loading a page opens the link once. With the
setting on, Perch still skips any address with a query or a fragment, where a one-time token would be.

## Music

One player state serves every music view (Spotify and Music, through their AppleScript interfaces).

- Dock tile: plain, tinted with the artwork's color, or dark. A long title scrolls while the pointer is on the tile.
  Click the artwork for the full-screen player.
- Cards in the notch panel and the floating player: Full Art, Art Beside, Light Card, Record, Record and
  Sleeve. Each has the title, the time gone and the time left on a bar you can drag, volume, shuffle, previous,
  play, next, full screen and lyrics. Right-click a card for its style.
- Floating player: a small window that stays on top; drag it by its background. Drag the music tile up out of the
  dock, or a music card down out of the panel, and the player appears where you let go. It also opens from the
  menu bar icon and from a music card's menu.
- A heart marks the track as a favorite in Music (Spotify has no way to do this from outside).
- Full-screen player: Record, Full Screen Art, Particles and Record in Its Sleeve, with a bar for the controls, the
  style, lyrics, and setting the blurred artwork as the wallpaper, with an arrow that puts the earlier
  one back. Escape closes it; Space plays and pauses.
- Lyrics come from LRCLIB, timed where it has them: the line being sung is bright, the lines around it dim.

Perch does not listen to the sound unless you turn on Particles follow the real sound: then the Particles style
listens through ScreenCaptureKit (Screen Recording permission), only while it is on the screen, and keeps nothing.
Otherwise the bars beside the notch and the particles move on a steady beat while something plays. The record's label, the bars and the drifting artwork are Core Animation layers, so they cost
no processor time in Perch.

## Folders

Click an app group, the Active Apps tile, Downloads or a folder tile, in the dock or in the notch panel. The tile
grows into a panel over a graphite veil and its small icons fly to their places in a grid, with
their names. A click outside, Escape, or a second click on the tile plays it in reverse. More than eighteen items
get pages (the dots, or the left and right arrow keys). Of a folder with more than 180 files the first are shown,
and the last place says how many more there are and opens the folder in Finder. An app group can be renamed by
clicking its name; drag apps from Finder into the panel to add them, drag one out of the panel to remove it. Let go on
the bar it becomes a tile there, and on another group it moves to that group. On the Trash it only leaves its group; the
app itself stays on the Mac. An app from Finder and a file out of an open folder or off the shelf do go to the Trash;
when one cannot be moved there, a notice says so.
Right-click an app or a file for its menu. With Reduce Motion on, the panel fades in instead of growing.

A folder you have opened since Perch started gets a dot when files come to it, until you open it again, and an open folder
follows what changes in it. If the folder was moved or deleted, its panel says so and has a button that removes the tile;
a folder on a drive that is not connected keeps its tile. The Trash tile shows whether the Trash holds something, also
when Finder filled or emptied it. macOS tells Perch that only with Full Disk Access; without it the tile shows an empty
Trash.

## Settings

The settings window is laid out as System Settings is: panes in a sidebar, each setting a row in a group. The
search field above the sidebar finds a setting by its name, and Command-F puts the cursor there. Command-1 to
Command-9 open the first nine panes. The window can be made taller. ⌘W, ⌘M and ⌘Q do in it what they do in
any app. ⌘H puts Perch's windows away and leaves the dock and the notch where they are. The windows come back
with the next one you open.

| Pane | What it holds |
| --- | --- |
| General | The switch for Perch's dock, hide the system Dock, open at login, the menu bar icon, the screen time count |
| Features | One switch for every part of Perch that can be turned off |
| Cleaner | Opens Perch Cleaner, a graphite window in the style of the Perch film, with a module for each job. Cleanup: caches, logs, leftovers of deleted apps, Xcode and developer caches, Homebrew, the Trash and purgeable space. Applications: every app with its size, source, last use and what it runs on; uninstall, reset, the leftovers of apps already gone, and updates. Every path is listed before anything moves to the Trash. An app that is open has to quit first, also when it was opened while the question stood, and so does a second copy of it. An app goes before its data, and if macOS will not let the app go, its data stays. Of an app that is only a link in the Applications folder the link goes: the app stays where it is, and its data starts unticked. With a second copy of the app on the Mac, the data both use starts unticked, and so does data the apps of one maker can share. What belongs to another installed app is not listed, also when its name starts the same. A cache that holds more than a cache, such as the Python environments Poetry keeps there, starts unticked. Updates offers a beta only for an app that is one already, and says when apps could not be checked. Also the places it skips, which stay even inside a folder that is emptied, and Full Disk Access. The buttons that run a command of Homebrew, Xcode or macOS go by the rules of that command. Clean Up tools in the menu bar panel and the launcher: Perch Cleaner, Uninstall an App, App Updates. Notices (Features › Notices): app updates once a week, off by default; a click on it opens Updates, and a click on the full-disk alert opens Cleanup |
| Behavior | Size, magnification, auto-hide, widgets that open into cards, open apps, a dock on every display, middle, ⇧ and ⌥ clicks on its tiles |
| Appearance | Palettes, colors from the wallpaper, the border of the bar, tile strength, one color for every gauge |
| Icons | New icons for apps and folders, whether animated ones play, the assistants that may change them |
| Apps | Pinned apps and spacers (drag to reorder), app groups, the shortcuts of the Shortcuts tile, a copy of the system Dock layout |
| Widgets | The tiles of this Space and their sizes, clock format, weather by location or city, units |
| Spaces | Spaces and the keys that switch them |
| Panel | The panel, the pill, its look, live activities, the Claude Code hooks |
| Notices | The banners that drop from the notch |
| Clipboard | Clipboard history, screenshots, the apps left out, text from the screen |
| Now Playing | The music tile, card and player styles, song colors, the Spotify queue |
| Focus | Apps and sites kept away during a focus session |
| Daylight | Ranges of hours, remaining or elapsed, the readout in the menu bar, the notice and the shortcut when a range ends |
| Windows | The window switcher on Command-Tab, window tiling and its keys |
| Launcher | Search, commands, snippets and AI answers, in place of Spotlight |
| Dictation | Speaking in place of typing: its keys, the speech model and its download, the microphone |
| Swoop | Doing what you say or type on the screen: its keys, the model, what it asks about first, permissions, what leaves the Mac |
| Screenshots | The screenshot tool and its keys, in place of Command-Shift-3, 4 and 5; the editor after each capture, the pointer, older screenshots into a folder, Open Latest Screenshot |
| Finder | Cut and paste for files, New File in the right-click menu, keys in Finder (Return, Delete, Esc, ⌘V as a file, ⇧⌘T for the window closed last, ⌘Q), middle click in the sidebar, column widths, Finder and the terminal on a key, invert, move and copy to a folder |
| Wheel | The wheel that converts a file while you drag it, and the door to its keys, folders and shortcuts |
| Shortcuts | Your own keys for apps, files, commands, scripts and Perch's features |
| Mouse & Keyboard | The wheel, the extra buttons, held keys, ⌘Q and ⌘W pressed twice or with ⇧, Caps Lock without its wait, keys for the keyboard light, the pointer after waking and at rest, trackpad taps |
| Sound | A volume for each app, outputs, the microphone, media keys sent to one player, the next input, the microphone muted while typing, the volume after waking |
| Apps & System | Apps that quit or hide when left unused, apps Quit All leaves open, disk image licenses, the banners of running shortcuts, text clippings, Delete in Safari and TextEdit |
| Tools | Window fixes, window buttons, moving windows with keys held, minimized windows, the clipboard, AirDrop and Downloads, the keys of the tools |
| Calculator | The switch for the calculator, How to Use (a worked sheet, the clicks and keys of the window, and a button that opens the sheet in the calculator), its window kept above the others, the total at the foot, whether a divider ends the names above it, the definition sheet, the sheet of the Dock tile, the key that opens the calculator |
| Carrier | Pictures from a phone to this Mac |
| Portal | How a picture from the phone arrives on the screen |
| Menu Bar | The menu bar icon and the panel it opens, the readings beside it, the alerts |
| Permissions | Screen Recording, Accessibility, the microphone, control of Spotify and Music, folders, Full Disk Access, Calendar |

Every part of Perch can be switched off. The Features pane lists all the switches in one place: the dock and its
extras, the notch panel and each of its tabs, the live activities, each notice, the clipboard history, the listening
log, the window switcher, tiling, the launcher and its AI answers, snippets, Dictation, Swoop, the wheel, Daylight,
custom icons and the assistants that may change them, the screenshot tool, the Finder additions, the calculator,
Carrier, the small tools, the menu bar icon and the screen time count. The other panes show the same switches beside
the rest of each part's settings. A new user does not start here but with three short steps: a starting point for the
dock, whether it hides, and where to find things. With the menu bar icon off, open Perch again (from Applications or
Spotlight) to bring up Settings.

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
- While the date on the Mac is wrong Perch waits at the license window, and opens by itself once the date is right.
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
| Accessibility | Focus or close one exact window from a preview; Escape closes the notch panel while another app has the keys | Click brings the whole app forward; the panel closes when the pointer leaves it |
| Automation (Music, Spotify, Finder) | Current track and playback buttons, Empty Trash | The music tile reads Not playing |
| Calendar | The Next Events tile | The tile asks for access when clicked |
| Files and Folders | The contents of a folder tile, the finished-downloads notice, shelf actions | macOS asks when the folder is first read |
| Location | Weather for where the Mac is (only with that setting on) | The weather uses the city |
| Full Disk Access | Perch Cleaner: iPhone backups, Mail downloads, other apps' containers | Those rows show a lock and an Allow button |
| Full Disk Access (also) | Whether the Trash is full, for the Trash tile | The tile shows an empty Trash |
| Screen Recording (also) | Particles that follow the real sound | A steady beat |
| System Audio Recording | A volume for each app (Settings, Sound) | That app's level is left alone |
| Accessibility (also) | The options that read or change keys and clicks (Finder keys, window buttons, moving windows, ⌘Q and ⌘W, Delete in Safari, trackpad clicks), Notification Center, menu bar items, Copy Link in Notes | Those options wait and take no key |
| Automation (Finder, Mail) | ⌘V as a file, move and copy to a folder, invert, reopened windows, ⌘Q in Finder; the link of a Mail message | That one action says where to allow it |
| Screen Recording (also) | Capture and Translate, scanning a code on the screen | The box asks for it first |
| Screen Recording and Accessibility (also) | Swoop, to see the screen and to click and type | Swoop says what is missing and does nothing |
| Microphone | Dictation, and speaking to Swoop | Neither hears you; Swoop still takes typed requests |
| Camera | The camera mirror | The mirror stays empty |

While a switch is on without the permission it needs, a line at the top of its pane in Settings says so, with a button
to allow it. The line goes by itself once the permission is there. macOS does not tell an app whether System Audio
Recording or Files and Folders is allowed, so those two have no such line.

Switch Accessibility off while Perch runs and those options let go of the keys and clicks within a second or two.
They start again by themselves a few seconds after it is back on. Perch need not be started again for that.

While an app holds secure input (a password field, some terminals), keys pass Perch by. The Permissions pane says so
while it lasts.

The options that change a setting of macOS or of another app (Universal Clipboard, text clippings, TextEdit, the
edge tiling of macOS) keep the earlier value in `defaults-restore.json` in Application Support/Perch and put it back
when the option goes off or Perch quits. A small helper started with Perch puts them back if Perch ends any other way.
A setting that nobody had set is taken away again, and one you changed yourself in the meantime stays as you set it.
Caps Lock's wait is the exception: the keyboard driver keeps no earlier value, so it comes back with the next restart.
The helper also gives Caps Lock back when that is your one key for ⌃⌥⇧⌘. Key mappings of other tools stay as they are.

Perch keeps everything on the Mac, with these exceptions:

- The Weather tile sends the place to Open-Meteo: a city typed in Settings (then its coordinates), without one the
  coordinates of the city your time zone is named after, or with the location setting on, where the Mac is, rounded to
  about a kilometer. Apple's geocoder names the town for that rounded place.
- Now Playing loads a Spotify track's artwork from Spotify. Up Next asks Spotify for the queue, if you sign in with a
  Client ID of your own.
- Lyrics, only while they are showing, send the title, artist, album and length of the track to LRCLIB.
- Link previews in the clipboard history, off unless you turn them on, open the copied address.
- Capture and Translate uses the translation built into macOS. A language it does not have yet is downloaded by macOS.
- Swoop, off unless you turn it on, sends a picture of the display, your request, the time, and the name of the app and
  window in front to Anthropic, OpenAI or DeepSeek, whichever you chose for it, for each step it takes.
- AI answers in the launcher, with a key of your own, send your question to Anthropic or DeepSeek, with what the command
  was given to work on and what the model looked up on the Mac to answer, such as file names.
- A link tile fetches the picture of its site once, from the site itself.
- A sum that turns one currency into another or adds two of them, in the launcher or the calculator, asks
  open.er-api.com for the rates and, once it has them, not again for twelve hours. The request is the same every time
  and holds nothing you wrote.
- Perch asks GitHub once a day whether there is a newer version, and downloads that version, and the speech model of
  Dictation, from GitHub when you say so.
- Updates in Perch Cleaner asks the App Store and the makers of your apps for their newest versions, when it is opened or
  when its weekly notice is on.
- The speed test in the menu bar panel, when you press it, sends and fetches test data at Apple, with the tool built
  into macOS.
- The license is checked at maxwellolander.site, see License.

A connected assistant is the other way out: Perch sends nothing for it, but what the assistant reads from Perch goes to
the assistant's maker (see Icons).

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
notices within two seconds and puts the Dock back the same way. When Perch restarts, for an update for example, the
Dock stays hidden for the new copy; if none comes up, the helper puts the Dock back after about 20 seconds.

The values to put back are in Perch's own settings (`defaults read dev.perch.Perch | grep nativeDock`) until the Dock
has them again. What you change in the Dock's settings while Perch is closed counts as yours from then on. Should the
helper be gone too (a power cut), open Perch and quit it to get the Dock back, or do it by hand:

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
- `Sources/Perch/CalendarIcon.swift`: the date on the icon of Calendar
- `Sources/Perch/Icons.swift`: the picker, the folder maker and the Icons pane. `IconFilm.swift`: icons that move, from
  the file to the frames in the dock. `IconFilmCheck.swift`: their checks
- `Sources/Perch/AssistantServer.swift`: what an assistant sees of Perch, an MCP server (`Perch --mcp`).
  `AssistantDoor.swift`: its way to the running Perch, and the buttons that connect an assistant
- `Sources/Perch/Layout.swift`: tiles, Spaces, palettes and presets as data, saved as JSON
- `Sources/Perch/ListFile.swift`: how the snippets, the shortcuts and the floating notes are read, also from a damaged file
- `Sources/Perch/Migrations.swift`: the legacy tile table, so a saved layout or notch panel still reads after a tile
  kind is retired, `--layout-check`, and the heal that runs once at launch: it puts back what features that left
  Perch changed outside it and moves their settings to what took their place
- `Sources/Perch/DockView.swift`: the bar. `TileChrome.swift`: what every tile shares (colors, shell, gauges, edit mode)
- `Sources/Perch/DotMatrix.swift`: the dot renderer behind the clock, the day grids and the dot glyphs
- `Sources/Perch/SystemStats.swift`, `StatsWidgets.swift`: sensors and the system tiles
- `Sources/Perch/HoverCards.swift`, `HoverCardViews.swift`: the cards that widgets open into: their window and shape,
  and what each holds
- `Sources/Perch/Globe.swift`, `GlobeView.swift`, `GlobeData.swift`: places, time zones and the sun as plain
  calculation; the globe; its data, written by `Scripts/make-globe-data.py`
- `Sources/Perch/TimeWidgets.swift`, `Widgets.swift` (music), `Pomodoro.swift`, `Weather.swift`, `Extras.swift` (background sound)
- `Sources/Perch/FolderTiles.swift`, `Tiles.swift`, `Shelf.swift`: apps, folders and utility tiles
- `Sources/Perch/Spaces.swift`, `Library.swift`: Space switcher and keys, widget library
- `Sources/Perch/Notch.swift`, `NotchView.swift`, `NotchStore.swift`: the notch panel (windows and pointer, views, settings and tiles)
- `Sources/Perch/Notices.swift`, `NotchTools.swift`, `Clipboard.swift`: notices; countdown and shelf actions; clipboard history
- `Sources/Perch/MusicStyles.swift`, `PlayerWindow.swift`, `LayerMotion.swift`: music cards and lyrics, the full-screen and
  floating players, and the Core Animation views for motion that never stops
- `Sources/Perch/FolderExpand.swift`, `NotchSettings.swift`: the folder animation, the settings pane
- `Sources/Perch/AppTiles.swift`, `Displays.swift`, `CalendarTab.swift`: app, link and spacer tiles; docks on other displays; the Calendar tab
- `Sources/Perch/Hardware.swift`: headphone battery, the keyboard light, the special keys and loudness. It looks the
  keyboard light up by name while the app runs, because macOS has no public way to read it, and does nothing where
  the lookup fails.

The player state (`MediaController`), the timers (`Pomodoro`, `Countdown`), the layout (`LayoutStore`), the shelf
(`Shelf`) and the icons (`DockModel.icon`) are shared objects outside any view. The dock and the notch panel read the
same ones, and a later launcher can too. The panel's own tiles are in `notch.json`, beside `layout.json`.
- `Sources/Perch/NativeDock.swift`: hiding and restoring the system Dock
- `Sources/Perch/Previews.swift`: window previews (ScreenCaptureKit) and window actions (Accessibility)
- `Sources/Perch/SettingsView.swift`, `SettingsPanes.swift`, `Prefs.swift`: settings
- `Sources/Perch/FeatureSwitches.swift`: the list of every part that can be switched off, what each switch does, and the Features pane
- `Sources/Perch/FeaturePermissions.swift`: the permissions those switches wait for, and the line in Settings while one is missing
- `Sources/Perch/TweakKit.swift`: what the smaller options share: focus checks, the app in front, other apps' settings kept and put
  back (with the helper that outlives a crash), and their commands and features
- `Sources/Perch/Swoop*.swift`: Swoop. `Swoop.swift` is what a person sees of it (the keys, the box, the pane),
  `SwoopBrain.swift` the talk with the model and the loop, `SwoopHands.swift` the pictures, clicks and keys,
  `SwoopRules.swift` what it asks about first and what it stays out of, `SwoopWords.swift` the words for that in other
  languages
- `Sources/Perch/FinderTweaks.swift`: the keys in Finder (one key tap, with cut and paste), Finder windows, column widths
- `Sources/Perch/WindowRing.swift`, `KeySigns.swift`: the window ring; which keys type something only with ⌥, so the ring
  leaves them to the app
- `Sources/Perch/WindowClicks.swift`: window buttons and moving windows (one mouse tap), minimized windows,
  the window commands, clicks on Perch's dock
- `Sources/Perch/AppTweaks.swift`: apps left unused, app settings, permissions, disk image licenses, quiet key listeners, Caps Lock,
  the media keys, the keyboard light, the Shortcut Inspector
- `Sources/Perch/ScreenTweaks.swift`: translation, codes, screenshot options, the clipboard, sound,
  the pointer and the trackpad (the multitouch library is looked up by name, like Hardware.swift does)
- `Sources/Perch/SystemTweaks.swift`: Notification Center, AirDrop and Downloads, the system's switches, Apple's apps
- `Sources/Perch/TweakPanes.swift`: their settings, in the panes they belong to, and the Apps & System pane
- `Sources/Perch/Tally*.swift`: Calculator, still named Tally in the code. `TallyEngine.swift` reads a line (with
  `TallyUnits`, `TallyDates`, `TallyFunctions` and `TallyFormat`), `TallyStore.swift` keeps the sheets, `TallyEditor.swift` and
  `TallyWindow.swift` are the sheet and its two windows, `TallyReferences.swift` the answers used in other lines,
  `TallyMemory.swift` how a line that is moved, pasted or undone stays the line they point at,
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
| `--preset "Control Room"`, `--palette Light` | A library preset, a palette |
| `--edit` | Edit mode |
| `--dock-only` | Only `dock.png` |
| `--demo-focus` | A focus session under way, for the Focus tile (`--tiles focus,focus:wide --dock-only`) |
| `--shots focus` | Only the notch, music, card and folder pictures whose name has that text in it (`--shots card-`, `--shots look-`) |

Any plain setting can be tried without saving it: `-iconSize 44`, `-showSpaces NO`.

`--tiles` takes a path or address as a third part (`app:compact:/System/Applications/Notes.app`,
`link:compact:example.com`); `--notch-tiles` sets the panel's tiles the same way.

Other checks: `--probe` prints what the sensors read on this Mac. `--idle-test 20` shows the dock for 20 seconds
and prints the processor time it used. `--notch-test 12` does the same for the notch panel alone, and prints what
it measured on each display (`--demo` adds a track and a timer, `--open home` measures the open panel). Run a
check once after each build before you trust its number: the first launch of a new build does extra work.
`--sound-test` prints the loudness of each background sound.

`--layout-check` reads a made-up `layout.json` and `notch.json` that hold every retired tile kind, a kind Perch never
had and entries that are not tiles, first as Perch reads them now and then as if every retired kind were already
gone, and a layout with damaged Spaces and values. It prints PASS or FAIL for each case and exits 1 if any failed. No
file on disk is read or written.

`python3 Scripts/check-settings-search.py` reads the panes in the source and prints each row that the search field of
the settings window would not find by its name. Run it after adding a row. It needs no build.

Clean up checks, which move nothing: `--cleanup-dry-run` prints, as JSON, every row the cleanup rules find on this Mac
(category, path, bytes, whether it starts ticked, confidence, and the reason when it does not).
`--leftovers-test com.example.App` prints what the uninstaller would offer for that app. Both take `--home /path` to
look at a made-up home folder instead, with `/path/root` standing for the top of the disk (`--root` names another).
`Scripts/make-cleanup-fixture.sh` builds such a home in `$TMPDIR/perch-fixture`: three apps from one team, one of them
with an identifier that starts like another's, their leftovers in every place the uninstaller looks, an app without a
plain identifier, an app that is gone, broken files, a cache with Python environments in it, Apple and iCloud folders
that must never be offered, and a hard-linked pair of 50 MB files. With `--check` it runs both checks on it and
compares the rows with the lists written in the script, then adds a second copy of one app and looks again. Run the
checks outside the sandbox.

`--apps-check` lists the apps the Applications module reads on this Mac (name, version, source, what it runs on,
last opened, size) and checks the Mach-O reader. `--updates-check` checks the version and appcast readers on
made-up input, then runs the real check.

Updates in Perch Cleaner is the one part of it that uses the network, and only when Updates is opened or its weekly
notice is on: it reads each Sparkle app's own appcast (the `SUFeedURL` in its Info.plist) and asks `itunes.apple.com`
about App Store apps, at most six requests at a time, and keeps the answer for 12 hours, unless nobody answered.
Versions for another system or another macOS are left out, and betas unless the app here is one. Homebrew apps are
asked of Homebrew. Nothing is downloaded: a Sparkle app is opened so it offers its own update, the App Store opens at
the app, and Homebrew updates casks after a question that shows the command.

`--calc-check` works every example of the calculator's language, with fixed rates and in US English, then checks the foot, the
sheet file, the pads taken over from the Scratchpad, the definition sheet, copying and saving, and references. It
prints each row that fails and the time a sheet of 300 lines takes, and exits 1 if any row failed.
`--calc '20% off $350'` prints one answer. With nothing to work out it prints `No answer.`, or
`No exchange rate yet.` for a currency it holds no rate for, and exits 1. `--tally-shot /some/folder` opens the calculator on
made-up sheets with fixed rates, never your own, and writes pictures of the window, of a copied picture and of the
Dock tile. The pictures are drawn from the window itself, so nothing of the desktop is in them. With `--press` it
takes fewer pictures of the window, the ones the website and the What's New page are made from.

`--icon-film-check /some/folder` draws small films, makes icons of them in that folder and reads them back, then asks the
assistants' server its questions. It prints PASS or FAIL for each and exits 1 if any failed. No icon of Perch changes.

## Live status, focus and more

- Now tab of the panel, and marks beside the notch: Claude Code sessions (working, done, needs permission; a click
  brings the terminal forward), a screen recording Perch started (red dot, time, stop), a focus session, a sleep
  timer. The Now tab also says whether the camera and the microphone are in use, with the app using the microphone
  and a mute switch.
- Claude Code: Settings > Panel > Claude Code adds Perch's hooks to `~/.claude/settings.json` or takes them out.
  The rest of the file stays as you wrote it, also when it is a link to a file elsewhere. A copy of it as it was
  before Perch is kept as `settings.json.before-perch` and never written over. The hooks write one small file per
  session in `Application Support/Perch/Claude`; it goes when the session ends or the hooks are taken out. A turn that
  an error ended is told by Claude Code 2.1.78 and later, an interrupted one by 2.1.335 and later. Perch asks the
  `claude` command for its version when you add the hooks, and leaves out what that version does not know: after an
  update from an older one, take the hooks out and add them again. A given permission shows once the tool it was for has run.
- Focus session: 25, 50, 90 minutes or your own; a blocked app that comes to the front is hidden, and so is Safari
  or Chrome on a blocked site. `x.com` on the list is x.com and mobile.x.com, not netflix.com; `youtube` alone is
  youtube.com and youtube.co.uk, and `youtube.com/shorts` only the pages below that. An app or site that is already in front when the session starts is treated the same.
  A session stays on until the time is up: nothing in Perch ends it early, short of quitting Perch. It cannot run
  beside the Pomodoro or the countdown. A click on the pill during a session opens the Now tab.
- Focus tile (library, Focus; medium or wide; dock or panel): a switch that turns a session on, the time left,
  and how much is kept away. A click on the time steps through 25, 50 and 90 minutes; the menu has more lengths.
- Window ring: with right ⌥ held, a key goes to the app and not to the ring if it types an everyday sign (one a US
  keyboard has printed on a key, or €) or a letter of your language that your keyboard has only with ⌥: @ on a Spanish
  keyboard, } on a French one, ż on a Polish one. Marks like ™, ∞ and “ do not count, so on a US keyboard in English the
  ring keeps all its keys. A letter that is there twice counts on the key of its plain letter (ń on N, not on F).
  Settings > Windows names the keys the app gets; one you record there yourself is the ring's. While a password field
  has the keyboard, the ring does nothing.
- Tiles: Quick Toggles (Focus through a shortcut you name "Perch Focus", dark mode, keep awake, desktop icons,
  microphone; from its right-click menu also brightness, volume, mute, lock screen and Wi-Fi), Screen Time (apps in front today, counted by Perch
  itself, paused while idle or locked), Listening (this week's artists and tracks, from Perch's own log).
- Screenshots: a menu that is open stays in the picture with the full screen key, and with the area key while "Freeze
  the screen while choosing" is on. Choosing on the live screen closes it. Esc ends a scrolling capture without a picture.
- Text from pictures: Copy Text on the Shelf tab and on picture clips, and Control-Option-Command-T to drag a box
  on the screen (English, Vietnamese, Chinese where macOS reads them).
- The launcher answers a line as the calculator does: sums ("12*8.5", "15% of 230"), units ("5 km to mi") and currencies ("45 usd to
  vnd", rates from open.er-api.com, kept twelve hours, with their time shown). Return copies the answer.
- The launcher's snippets and floating notes and your own shortcuts are one file each in `~/Library/Application Support/Perch`
  (`snippets.json`, `notes.json`, `shortcuts.json`). If one is damaged, what still reads of it goes on and the file as it
  was stays beside the new one as `snippets-unreadable-<time>.json` and so on.
- Music: colors from the album art (optional), a menu of sound outputs, a sleep timer that fades the volume, and
  Spotify's Up Next. The queue needs an app of your own at developer.spotify.com with the redirect address
  `perch://spotify`; its Client ID goes in Settings, and the token is kept in the Keychain.

## Not built yet

- Moving artwork from the players (neither offers it), and a like button for Spotify (it has no way in from outside).
- The café sound is made from noise like the others. It is a murmur of a room, not a recording of one.
