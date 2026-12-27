# app: 0.19.0
# os: macos-26
# minutes: 42
source .github/app-test/zones/windows/common.sh
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool false; defaults write com.apple.WindowManager EnableTopTilingByEdgeDrag -bool false
tilekeys; start; closewin; hand taps; feel
source $Z/part-switch.sh
crashes
source $Z/part-tile.sh
crashes; quit; hand state
