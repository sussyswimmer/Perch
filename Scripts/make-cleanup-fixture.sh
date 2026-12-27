#!/bin/bash
# Builds a made-up home folder for the cleanup checks in $TMPDIR/perch-fixture, then, with
# --check, runs Perch's two cleanup checks on it and compares what they find with the lists below.
#
#   Scripts/make-cleanup-fixture.sh           builds the fixture and prints where it is
#   Scripts/make-cleanup-fixture.sh --check   builds it and checks build/Perch.app against it
#
# The fixture's "root" folder stands for the top of the disk: given --home, Perch reads
# /Applications and /Library from there. Nothing here touches the real home folder.
# The checks need a licensed Mac and must run outside the sandbox, like Perch's other checks.
set -euo pipefail
cd "$(dirname "$0")/.."

BASE="${TMPDIR:-/tmp}"
mkdir -p "$BASE"
# Perch prints /var/… and /tmp/… without the /private in front, so the fixture path is written the same way.
FIX="$(cd "$BASE" && pwd -P)/perch-fixture"
FIX="${FIX#/private}"
H="$FIX"
R="$FIX/root"
L="$H/Library"
PERCH="build/Perch.app/Contents/MacOS/Perch"
OLD=202601010000

# A fixture from an earlier run is replaced. Anything else at that path is left alone.
if [ -e "$FIX" ]; then
    if [ ! -f "$FIX/.perch-fixture" ]; then
        echo "$FIX exists and is not a fixture; leaving it alone." >&2
        exit 1
    fi
    rm -rf "$FIX"
fi
mkdir -p "$FIX"
touch "$FIX/.perch-fixture"

# A small file, with optional text.
put() { mkdir -p "$(dirname "$1")"; printf '%s\n' "${2:-perch fixture}" > "$1"; }
# A file of random bytes of the given size, so it takes that room on disk.
blob() { mkdir -p "$(dirname "$1")"; head -c "$2" /dev/urandom > "$1"; }
# Makes files and folders look untouched since the start of 2026.
age() { find "$@" -exec touch -t "$OLD" {} +; }

PLIST_HEAD='<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">'

# A launch agent: agent <file> <label> <program>
agent() {
    mkdir -p "$(dirname "$1")"
    printf '%s\n<dict><key>Label</key><string>%s</string><key>Program</key><string>%s</string></dict></plist>\n' "$PLIST_HEAD" "$2" "$3" > "$1"
}

# An app bundle: bundle <path.app> <bundle id> <executable>
bundle() {
    mkdir -p "$1/Contents/MacOS"
    cp /usr/bin/true "$1/Contents/MacOS/$3"
    printf '%s\n<dict><key>CFBundleIdentifier</key><string>%s</string><key>CFBundleExecutable</key><string>%s</string><key>CFBundleName</key><string>%s</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>\n' \
        "$PLIST_HEAD" "$2" "$3" "$(basename "$1" .app)" > "$1/Contents/Info.plist"
}

# The same, signed and in the shared app group.
printf '%s\n<dict><key>com.apple.security.application-groups</key><array><string>ABCDE12345.com.example.shared</string></array></dict></plist>\n' "$PLIST_HEAD" > "$FIX/.entitlements.plist"
app() {
    bundle "$@"
    codesign --force --sign - --entitlements "$FIX/.entitlements.plist" "$1" 2>/dev/null
}

# Three apps from the same team. The identifier of the third starts with the whole identifier of the
# first, and it lies deeper than the list of apps looks. A fourth app has no plain identifier.
app "$R/Applications/Fixture.app" com.example.Fixture Fixture
app "$H/Applications/Fixture Two.app" com.example.FixtureTwo FixtureTwo
app "$R/Applications/Suite/Tools/Fixture Beta.app" com.example.Fixture.beta FixtureBeta
bundle "$R/Applications/Odd.app" com.example/Odd Odd

# Everything Fixture leaves, in every place the uninstaller looks.
put "$L/Application Support/com.example.Fixture/data.json"
blob "$L/Caches/com.example.Fixture/big.bin" 52428800
ln "$L/Caches/com.example.Fixture/big.bin" "$L/Caches/com.example.Fixture/big-link.bin"
put "$L/Containers/com.example.Fixture/Data/Library/state"
put "$L/HTTPStorages/com.example.Fixture/httpstorages.sqlite"
put "$L/HTTPStorages/com.example.Fixture.binarycookies"
put "$L/WebKit/com.example.Fixture/WebsiteData/local"
blob "$L/Logs/com.example.Fixture/fixture.log" 2000000
put "$L/Application Scripts/com.example.Fixture/run.sh"
put "$L/Saved Application State/com.example.Fixture.savedState/windows.plist"
printf '%s\n<dict><key>Shown</key><true/></dict></plist>\n' "$PLIST_HEAD" > "$FIX/.valid.plist"
mkdir -p "$L/Preferences/ByHost"
cp "$FIX/.valid.plist" "$L/Preferences/com.example.Fixture.plist"
cp "$FIX/.valid.plist" "$L/Preferences/ByHost/com.example.Fixture.0F1E2D3C-1111-2222-3333-444455556666.plist"
put "$L/Cookies/com.example.Fixture.binarycookies"
put "$L/Group Containers/ABCDE12345.com.example.shared/shared.db"
agent "$L/LaunchAgents/com.example.Fixture.helper.plist" com.example.Fixture.helper "$R/Applications/Fixture.app/Contents/MacOS/Fixture"
put "$L/Logs/DiagnosticReports/Fixture-2026-01-02-030405.ips"
put "$L/Logs/DiagnosticReports/Fixture_2026-01-03-030405_Mac.crash"
put "$L/Logs/DiagnosticReports/Fixture-2026-12-01-030405.ips"
put "$L/Logs/DiagnosticReports/FixtureTwo-2026-01-02-030405.ips"
age "$L/Logs/DiagnosticReports"/Fixture-2026-01-02-030405.ips "$L/Logs/DiagnosticReports"/Fixture_2026-01-03-030405_Mac.crash "$L/Logs/DiagnosticReports"/FixtureTwo-2026-01-02-030405.ips
put "$L/Application Support/Fixture/by-name"
blob "$L/Caches/Fixture/by-name.bin" 2000000
blob "$L/Logs/Fixture/by-name.log" 2000000
agent "$R/Library/LaunchDaemons/com.example.Fixture.daemon.plist" com.example.Fixture.daemon "$R/Applications/Fixture.app/Contents/MacOS/Fixture"
put "$R/Library/PrivilegedHelperTools/com.example.Fixture.helper"
mkdir -p "$L/QuickLook/Fixture.qlgenerator/Contents"
printf '%s\n<dict><key>CFBundleIdentifier</key><string>com.example.Fixture.quicklook</string></dict></plist>\n' "$PLIST_HEAD" > "$L/QuickLook/Fixture.qlgenerator/Contents/Info.plist"

# What the second app keeps. None of it may show up among Fixture's leftovers.
put "$L/Application Support/com.example.FixtureTwo/data.json"
blob "$L/Caches/com.example.FixtureTwo/cache.bin" 2000000
agent "$L/LaunchAgents/com.example.FixtureTwo.agent.plist" com.example.FixtureTwo.agent "$H/Applications/Fixture Two.app/Contents/MacOS/FixtureTwo"
agent "$R/Library/LaunchDaemons/com.example.FixtureTwo.daemon.plist" com.example.FixtureTwo.daemon "$H/Applications/Fixture Two.app/Contents/MacOS/FixtureTwo"

# What the third app keeps, by names that start like Fixture's. None of it is Fixture's either.
cp "$FIX/.valid.plist" "$L/Preferences/ByHost/com.example.Fixture.beta.0F1E2D3C-1111-2222-3333-444455556666.plist"
put "$L/Group Containers/group.com.example.Fixture.beta/shared.db"
agent "$L/LaunchAgents/com.example.Fixture.beta.agent.plist" com.example.Fixture.beta.agent "$R/Applications/Suite/Tools/Fixture Beta.app/Contents/MacOS/FixtureBeta"

# A folder that an identifier with a slash in it leads to. Only the app itself is offered for that one.
put "$L/Application Support/com.example/Odd/data.json"

# A cache folder that also holds the environments of somebody's projects.
blob "$L/Caches/pypoetry/virtualenvs/project/bin/python" 2000000

# An app that is gone and left data, a fresh folder of one that may be reinstalling, a folder
# that is not named like an app, and an Apple folder.
put "$L/Application Support/org.departed.Gone/data.json"
put "$L/Caches/org.departed.Gone/cache.db"
put "$L/Containers/org.departed.Gone/Data/state"
cp "$FIX/.valid.plist" "$L/Preferences/org.departed.Gone.plist"
put "$L/Saved Application State/org.departed.Gone.savedState/windows.plist"
put "$L/Group Containers/ZZZZZ99999.org.departed.gone/shared.db"
age "$L/Application Support/org.departed.Gone" "$L/Caches/org.departed.Gone" "$L/Containers/org.departed.Gone" \
    "$L/Preferences/org.departed.Gone.plist" "$L/Saved Application State/org.departed.Gone.savedState" "$L/Group Containers/ZZZZZ99999.org.departed.gone"
put "$L/Application Support/org.departed.Fresh/data.json"
put "$L/Application Support/Some Folder/notes.txt"
put "$L/Application Support/com.apple.ghost/data"
age "$L/Application Support/Some Folder" "$L/Application Support/com.apple.ghost"

# Broken files: a settings file that can't be read, an Apple one, and a login item whose program is gone.
put "$L/Preferences/com.example.Broken.plist" "this is not a property list"
put "$L/Preferences/com.apple.broken.plist" "this is not a property list"
agent "$L/LaunchAgents/com.example.Missing.plist" com.example.Missing "$R/opt/missing/tool"

# Developer tools.
put "$L/Developer/Xcode/DerivedData/Project-abc/Build/out.o"
put "$L/Developer/Xcode/Archives/2026-01-01/Project.xcarchive/Info.plist"
put "$L/Developer/Xcode/iOS DeviceSupport/18.0 (22A100)/Symbols/dyld"
put "$L/Developer/CoreSimulator/Caches/dyld/cache"
put "$H/.npm/_cacache/index-v5/entry"
put "$L/Caches/Yarn/v6/package.tgz"

# A device backup, an iOS update, a Mail attachment, installers, the Trash.
mkdir -p "$L/Application Support/MobileSync/Backup/00008030-FIXTURE"
printf '%s\n<dict><key>Device Name</key><string>Fixture iPhone</string><key>Last Backup Date</key><date>2026-01-01T00:00:00Z</date></dict></plist>\n' "$PLIST_HEAD" > "$L/Application Support/MobileSync/Backup/00008030-FIXTURE/Info.plist"
put "$L/iTunes/iPhone Software Updates/iPhone_Fixture_Restore.ipsw"
put "$L/Containers/com.apple.mail/Data/Library/Mail Downloads/attachment.pdf"
put "$H/Downloads/Old.dmg"
age "$H/Downloads/Old.dmg"
put "$H/Downloads/New.zip"
put "$H/Downloads/notes.txt"
put "$H/.Trash/thrown-away.txt"

# The system's own caches and logs, which only an administrator can clean.
put "$R/Library/Caches/system.cache"
put "$R/Library/Logs/system-service.log"
put "$R/private/var/log/system.log"

# Places that must never be offered.
put "$R/System/Library/never"
put "$R/usr/lib/never"
put "$L/Mobile Documents/com~apple~CloudDocs/never"
put "$L/Keychains/never"
put "$L/Messages/never"
put "$H/Pictures/Photos Library.photoslibrary/never"
blob "$L/Caches/com.apple.never/cache.bin" 2000000

# What --cleanup-dry-run must find: 1 when it starts ticked, then the path inside the fixture.
expected_dry_run() {
    cat <<'EOF'
1 Library/Caches/com.example.Fixture
1 Library/Caches/com.example.FixtureTwo
1 Library/Caches/Fixture
0 Library/Caches/pypoetry
0 root/Library/Caches
1 Library/Logs/com.example.Fixture
1 Library/Logs/Fixture
1 Library/Logs/DiagnosticReports
0 root/private/var/log
0 root/Library/Logs
0 Library/Preferences/com.example.Broken.plist
0 Library/LaunchAgents/com.example.Missing.plist
0 Library/Application Support/org.departed.Gone
0 Library/Caches/org.departed.Gone
0 Library/Containers/org.departed.Gone
0 Library/Group Containers/ZZZZZ99999.org.departed.gone
0 Library/Preferences/org.departed.Gone.plist
0 Library/Saved Application State/org.departed.Gone.savedState
1 Library/Developer/Xcode/DerivedData
1 Library/Developer/CoreSimulator/Caches
0 Library/Developer/Xcode/iOS DeviceSupport
0 Library/Developer/Xcode/Archives
0 .npm/_cacache
0 Library/Caches/Yarn
0 Library/Application Support/MobileSync/Backup/00008030-FIXTURE
1 Library/iTunes/iPhone Software Updates/iPhone_Fixture_Restore.ipsw
0 Library/Containers/com.apple.mail/Data/Library/Mail Downloads
0 Downloads/Old.dmg
0 .Trash
EOF
}

# What --leftovers-test com.example.Fixture must find.
expected_leftovers() {
    cat <<'EOF'
1 root/Applications/Fixture.app
1 Library/Application Support/com.example.Fixture
1 Library/Caches/com.example.Fixture
1 Library/Containers/com.example.Fixture
1 Library/HTTPStorages/com.example.Fixture
1 Library/HTTPStorages/com.example.Fixture.binarycookies
1 Library/WebKit/com.example.Fixture
1 Library/Logs/com.example.Fixture
1 Library/Application Scripts/com.example.Fixture
1 Library/Saved Application State/com.example.Fixture.savedState
1 Library/Preferences/com.example.Fixture.plist
1 Library/Cookies/com.example.Fixture.binarycookies
1 Library/Preferences/ByHost/com.example.Fixture.0F1E2D3C-1111-2222-3333-444455556666.plist
1 Library/LaunchAgents/com.example.Fixture.helper.plist
1 Library/Logs/DiagnosticReports
0 Library/QuickLook/Fixture.qlgenerator
0 Library/Group Containers/ABCDE12345.com.example.shared
0 Library/Application Support/Fixture
0 Library/Caches/Fixture
0 Library/Logs/Fixture
0 root/Library/LaunchDaemons/com.example.Fixture.daemon.plist
0 root/Library/PrivilegedHelperTools/com.example.Fixture.helper
EOF
}

echo "Fixture: $FIX"
[ "${1:-}" = "--check" ] || exit 0

if [ ! -x "$PERCH" ]; then
    echo "Build Perch first: ./build.sh" >&2
    exit 1
fi

failed=0
fail() { echo "FAIL: $*"; failed=1; }

# Turns Perch's JSON into the lines above, sorted.
rows() { jq -r --arg fix "$FIX/" '.[] | "\(if .chosen then 1 else 0 end) \(.path | ltrimstr($fix))"' | sort; }
# Every path in the output, members too, that is not inside the fixture.
outside() { jq -r --arg fix "$FIX" '.[] | .path, (.members // [])[] | select(. != $fix and (startswith($fix + "/") | not))'; }

dry="$("$PERCH" --cleanup-dry-run --home "$FIX" 2>/dev/null)"
if ! printf '%s' "$dry" | jq -e 'type == "array"' >/dev/null 2>&1; then
    fail "--cleanup-dry-run printed no JSON. Is this Mac licensed, and is this run outside the sandbox?"
else
    if ! diff <(expected_dry_run | sort) <(printf '%s' "$dry" | rows) >"$FIX.diff"; then
        fail "--cleanup-dry-run found other rows than expected (< expected, > found):"
        cat "$FIX.diff"
    fi
    stray="$(printf '%s' "$dry" | outside)"
    [ -z "$stray" ] || fail "paths outside the fixture: $stray"
    bytes="$(printf '%s' "$dry" | jq --arg p "$L/Caches/com.example.Fixture" '[.[] | select(.path == $p) | .bytes][0] // 0')"
    if [ "$bytes" -lt 50000000 ] || [ "$bytes" -gt 60000000 ]; then
        fail "the hard-linked pair counts $bytes bytes; it must count once, between 50 and 60 MB"
    fi
fi

left="$("$PERCH" --leftovers-test com.example.Fixture --home "$FIX" 2>/dev/null)"
if ! printf '%s' "$left" | jq -e 'type == "array"' >/dev/null 2>&1; then
    fail "--leftovers-test printed no JSON"
else
    if ! diff <(expected_leftovers | sort) <(printf '%s' "$left" | rows) >"$FIX.diff"; then
        fail "--leftovers-test found other rows than expected (< expected, > found):"
        cat "$FIX.diff"
    fi
    stray="$(printf '%s' "$left" | outside)"
    [ -z "$stray" ] || fail "paths outside the fixture: $stray"
    two="$(printf '%s' "$left" | jq -r '.[] | .path | select(contains("FixtureTwo") or contains("Fixture.beta"))')"
    [ -z "$two" ] || fail "the files of another app are among Fixture's leftovers: $two"
    shared="$(printf '%s' "$left" | jq -r --arg p "$L/Group Containers/ABCDE12345.com.example.shared" '.[] | select(.path == $p) | .reason // ""')"
    [ "$shared" = "Shared with Fixture Beta, Fixture Two" ] || fail "the shared group container says \"$shared\", not \"Shared with Fixture Beta, Fixture Two\""
fi

# An identifier with a slash in it is not looked for in the Library.
odd="$("$PERCH" --leftovers-test com.example/Odd --home "$FIX" 2>/dev/null | rows)"
[ "$odd" = "1 root/Applications/Odd.app" ] || fail "for the app without a plain identifier: $odd"

# With a second copy of Fixture on the Mac, the same data is in use by both. Only the app itself and
# the login item that starts a program inside it may start ticked.
app "$H/Applications/Fixture Old.app" com.example.Fixture Fixture
twin="$("$PERCH" --leftovers-test com.example.Fixture --home "$FIX" 2>/dev/null | rows | sed -n 's/^1 //p')"
expected_twin="$(printf '%s\n' "Library/LaunchAgents/com.example.Fixture.helper.plist" "root/Applications/Fixture.app")"
[ "$twin" = "$expected_twin" ] || fail "with a second copy of the app these start ticked: $twin"

rm -f "$FIX.diff"
if [ "$failed" = 0 ]; then
    echo "PASS: the checks found exactly the expected paths, nothing outside the fixture, the hard links counted once, and nothing another app or a second copy uses starts ticked."
fi
exit "$failed"
