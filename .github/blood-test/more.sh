#!/bin/bash
# Temporary: the second half of the checks, on a Mac of its own: the window switcher, pictures from a phone, pictures of
# the screen, the Calculator, window control and Swoop. The first half is app.sh.
. .github/blood-test/common.sh

section "ready"
# What the sections count on: a first start is behind them, which wrote the layout, Perch may move windows and read them,
# and there is a folder for their files. What a section switches on, it switches off again.
mkdir -p "$HOME/probe"
echo "on the screen of a fresh Mac:"; puppet windows | cut -c1-160 | head -40
start "starts for the first time"; shot first; puppet windows Perch
[ -s "$L" ] && pass "the first start writes the layout" || fail "the first start writes the layout"
stop || fail "quits after the first start"
allow kTCCServiceAccessibility

. .github/blood-test/sessions.sh
. .github/blood-test/capture.sh
. .github/blood-test/reach.sh
finish
