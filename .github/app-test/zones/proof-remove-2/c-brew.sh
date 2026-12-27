# Uninstall with Homebrew: a made-up cask from a folder on this Mac.
if [ "$1" = make ]; then
  export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ANALYTICS=1 HOMEBREW_NO_INSTALL_CLEANUP=1 HOMEBREW_NO_ENV_HINTS=1
  brew --version | head -1; TAP="$(brew --repository)/Library/Taps/probe/homebrew-probe"; mkdir -p "$TAP/Casks" "$T/brew"
  mkapp "$T/brew/ProbeBrew.app" com.probe.brew; mkapp "$T/brew/ProbeBrewTwo.app" com.probe.brewtwo; ditto -c -k "$T/brew" "$T/probe-brew.zip"; mv "$T/brew" "$T/brew-made"; full com.probe.brew ProbeBrew
  cat > "$TAP/Casks/probe-brew.rb" <<X
cask "probe-brew" do
  version "1.0"
  sha256 "$(shasum -a 256 "$T/probe-brew.zip" | cut -d' ' -f1)"
  url "file://$T/probe-brew.zip"
  name "ProbeBrew"
  desc "Made-up app"
  homepage "https://example.com/"
  app "ProbeBrew.app"
  app "ProbeBrewTwo.app"
  zap trash: "~/Library/Application Support/com.probe.brew"
end
X
  git -C "$TAP" init -q; git -C "$TAP" add -A; git -C "$TAP" -c user.name=probe -c user.email=probe@localhost commit -qm probe
  brew trust probe/probe 2>&1 | head -2; guard 150 brew install --cask probe/probe/probe-brew 2>&1 | tail -5; xattr -dr com.apple.quarantine $A/ProbeBrew.app $A/ProbeBrewTwo.app 2>/dev/null
  echo "casks: $(brew info --cask --json=v2 --installed 2>/dev/null | jq -r '.casks[].token' | tr '\n' ' ')"
  return 0
fi
section "C1 Uninstall with Homebrew"
question() { tap 'AXButton desc="Uninstall with Homebrew…"' 1 1.5; dump > "$T/alert.txt"; shot "$1"; grep -E 'Perch runs brew|AXButton.*"Uninstall with Homebrew"' "$T/alert.txt" | sed 's/ \[.*//;s/^ */    | /'; }
yes_() { local i; NOTE=""; [ $OK = 1 ] || { tap 'AXButton.*"Cancel"' 1 1; page; return 1; }; tap 'AXButton.*"Uninstall with Homebrew"' 1 1.5; for i in $(seq 1 40); do page; NOTE=$(python3 $ZD/ui.py note "$SAID" < "$T/page.txt"); [ -n "$NOTE" ] && break; sleep 1; done; echo "    says: $NOTE"; shot "$1-after"; }
asked() { grep -q 'brew uninstall --cask --zap probe-brew' "$T/alert.txt"; }
try "the other app of the same cask is opened during the question"; pick ProbeBrew; had "its page" onpage com.probe.brew; had "both apps are there" is $A/ProbeBrewTwo.app; had "Homebrew has them" brew list --cask probe-brew; question brew0; had "the question" asked; had "neither runs" not pgrep -f "ProbeBrew(Two)?.app/Contents"; opened $A/ProbeBrewTwo.app; had "the other one runs now" runs $A/ProbeBrewTwo.app; had "this one does not" not runs $A/ProbeBrew.app
yes_ brew0; did "Perch says something" says .; saw "Perch names the one that is open" says '^Quit ProbeBrewTwo first\.$'; saw "both apps stay" is $A/ProbeBrew.app; saw "both apps stay" is $A/ProbeBrewTwo.app; saw "Homebrew still has them" brew list --cask probe-brew; pkill -f ProbeBrewTwo.app; sleep 2
try "opened during the question of Homebrew"; pick ProbeBrew; had "its page" onpage com.probe.brew; had "the app is there" is $A/ProbeBrew.app; had "Homebrew has it" brew list --cask probe-brew; question brew; had "the question" asked; had "it did not run" not runs $A/ProbeBrew.app; opened $A/ProbeBrew.app; had "it runs now" runs $A/ProbeBrew.app
yes_ brew; did "Perch says something" says .; saw "Perch says to quit it first" says '^Quit ProbeBrew first\.$'; saw "the app stays" is $A/ProbeBrew.app; saw "its data stays" is "$AS/com.probe.brew/data.json"; saw "Homebrew still has it" brew list --cask probe-brew; saw "it still runs" runs $A/ProbeBrew.app
pkill -f ProbeBrew.app; sleep 2; try "once it is closed Homebrew uninstalls it"; had "it is closed" not runs $A/ProbeBrew.app; had "the app is there" is $A/ProbeBrew.app; question brew2; had "the question" asked; yes_ brew2; did "the app went" gone $A/ProbeBrew.app; saw "Perch says so" says '^ProbeBrew is uninstalled\.$'; saw "the other app of the cask went too" gone $A/ProbeBrewTwo.app; saw "Homebrew no longer has it" not brew list --cask probe-brew
