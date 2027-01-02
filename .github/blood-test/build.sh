#!/bin/bash
# Temporary: builds the app for app.sh, more.sh and last.sh. Without a license Perch shows nothing but its license
# window, and no license of a person belongs into a test. So this copy takes receipts signed by a key that is made here,
# on a Mac that is thrown away after the run; the one line that says whose signature counts is the only difference.
# What is pushed and what people get keeps the key of the real server.
set -euo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "only for a GitHub Mac"; exit 1; }
mkdir -p bin out "$HOME/seat"
swiftc -O .github/blood-test/seat.swift -o bin/seat
KEY=$(bin/seat key "$HOME/seat")
sed -i '' -E "s|^(pub const SIGNER: str = )\"[^\"]*\"|\1\"$KEY\"|" Blood/license/server.blood
[ "$(git diff --numstat -- Blood | tr '\t' ' ')" = "1 1 Blood/license/server.blood" ] || { echo "the key is not in"; git diff --stat; exit 1; }
bash Blood/build.sh 2>&1 | tail -40
