#!/bin/bash
# Builds Blood/build/Perch.app from the Blood sources. Needs Blood 0.0.30 and Apple Clang 17 or
# later. The signature is ad hoc, which is for trying and not for sharing: macOS forgets what Perch
# was allowed at every build. PERCH_SIGN_IDENTITY names an identity from your keychain instead.
set -euo pipefail
cd "$(dirname "$0")"

APP=build/Perch.app
# AppIcon.icns is the icon of ../Resources with one change: in the sizes up to 256 pixels the shadow is in proportion. There
# it ran to the edge of the picture, and macOS 15 showed a gray square behind a small icon. The two smallest entries are PNG
# pictures in it (icp4 and icp5), which macOS draws as colored noise when they come from an app. iconutil writes them as it
# should. Without the two, macOS makes the small sizes from larger ones, and then the perch and the bird run together. Only
# when iconutil does not do it are they left out.
ICON=build/AppIcon.icns
icon() {
  local set=build/AppIcon.iconset; rm -rf "$set"; mkdir -p "$set"
  SET="$set" perl -0777 -ne 'my ($at, $to) = (8, $ENV{SET});
    my %name = (icp4 => "16x16", icp5 => "32x32", ic11 => "16x16\@2x", ic12 => "32x32\@2x", ic07 => "128x128",
      ic13 => "128x128\@2x", ic08 => "256x256", ic14 => "256x256\@2x", ic09 => "512x512", ic10 => "512x512\@2x");
    while ($at + 8 <= length) { my ($kind, $long) = unpack "a4N", substr($_, $at, 8); last if $long < 8;
      if (my $n = $name{$kind}) { open my $f, ">:raw", "$to/icon_$n.png" or die; print $f substr($_, $at + 8, $long - 8); close $f }
      $at += $long }' AppIcon.icns
  if iconutil -c icns -o "$ICON" "$set"; then return; fi
  echo "iconutil does not make the icon, so it has no small sizes of its own" >&2
  perl -0777 -ne 'my ($at, $out) = (8, "");
    while ($at + 8 <= length) { my ($kind, $long) = unpack "a4N", substr($_, $at, 8); last if $long < 8;
      $out .= substr($_, $at, $long) unless $kind =~ /^icp[45]$/; $at += $long }
    print "icns", pack("N", 8 + length $out), $out' AppIcon.icns > "$ICON"
}
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
blood build app/ --release -o "$APP/Contents/MacOS/Perch"
cp ../Resources/Info.plist "$APP/Contents/Info.plist"
plutil -replace LSMinimumSystemVersion -string 15.0 "$APP/Contents/Info.plist"
# Blood starts as many threads as the Mac has processors. Perch has more workers than that, and most of
# them wait inside macOS: for a helper, a phone, another app. Once all threads wait, each further job
# starts 0.2 to 0.4 s late. Threads are made only when they are needed.
plutil -insert LSEnvironment -json '{"BLOOD_THREADS":"48"}' "$APP/Contents/Info.plist"
icon; cp "$ICON" "$APP/Contents/Resources/AppIcon.icns"
for one in Carrier WhatsNew Intro Cleaner Licenses; do
  if [ -e "../Resources/$one" ]; then cp -R "../Resources/$one" "$APP/Contents/Resources/$one"; fi
done

# The Finder extension that adds New File to Finder's menus. Finder loads it only from inside an
# app, and only if it is sandboxed.
APPEX="$APP/Contents/PlugIns/PerchFinder.appex"
mkdir -p "$APPEX/Contents/MacOS"
blood build finder_sync/ --release -o "$APPEX/Contents/MacOS/PerchFinder"
cp ../Resources/PerchFinder-Info.plist "$APPEX/Contents/Info.plist"
plutil -replace LSMinimumSystemVersion -string 15.0 "$APPEX/Contents/Info.plist"

# The helpers, which are programs of their own: the wheel (Scripts/wheel.sh builds it) and Perch
# Listen for dictation (Scripts/listen.sh). Without them Perch still builds, and its settings say
# that the helper is missing.
WHEEL="$APP/Contents/Helpers/Perch Wheel.app"
if [ -d "../vendor/Perch Wheel.app" ]; then
  mkdir -p "$APP/Contents/Helpers"
  ditto "../vendor/Perch Wheel.app" "$WHEEL"
  # macOS draws the helper's own icon wherever it shows it; give it the one Perch has now.
  cp "$ICON" "$WHEEL/Contents/Resources/icon.icns"
fi
LISTEN="$APP/Contents/Helpers/PerchListen"
if [ -f ../vendor/PerchListen ]; then
  mkdir -p "$APP/Contents/Helpers"
  cp ../vendor/PerchListen "$LISTEN"
fi

# Signing goes from the inside out, since each signature covers what lies in it: the programs of
# the wheel, the wheel, Perch Listen, the extension with its sandbox, and the app around them.
IDENTITY="${PERCH_SIGN_IDENTITY:-}"
sign() { codesign --force --sign "${IDENTITY:--}" "$@"; }
if [ -d "$WHEEL" ]; then
  for part in "$WHEEL"/Contents/MacOS/* "$WHEEL"/Contents/Frameworks/*.dylib; do
    # The wheel's own program is signed with the wheel.
    if [ -f "$part" ] && [ "$(basename "$part")" != PerchWheel ]; then sign "$part"; fi
  done
  sign "$WHEEL"
fi
if [ -f "$LISTEN" ]; then sign "$LISTEN"; fi
sign --entitlements ../Resources/PerchFinder.entitlements "$APPEX"
sign "$APP"
echo "Built Blood/$APP (signed: ${IDENTITY:-ad hoc})"
