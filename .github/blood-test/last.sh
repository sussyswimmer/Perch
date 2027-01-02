#!/bin/bash
# Temporary: the third part of the checks, on a Mac of its own: the switches for macOS itself, the Cleaner, and docks on
# two displays. The first two parts are app.sh and more.sh.
. .github/blood-test/common.sh

section "ready"
# What the sections count on is the same as in more.sh: the layout is written, Perch may read and move windows, and there
# is a folder for their files. displays.sh is the last, as a second display moves what is on the first.
mkdir -p "$HOME/probe"
echo "on the screen of a fresh Mac:"; puppet windows | cut -c1-160 | head -40
start "starts for the first time"; shot first; puppet windows Perch
[ -s "$L" ] && pass "the first start writes the layout" || fail "the first start writes the layout"
stop || fail "quits after the first start"
allow kTCCServiceAccessibility

. .github/blood-test/system.sh
. .github/blood-test/cleaner.sh
. .github/blood-test/displays.sh
finish
