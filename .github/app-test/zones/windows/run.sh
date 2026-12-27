# app: 0.19.0
# os: macos-26
# minutes: 42
source .github/app-test/zones/windows/common.sh
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool false; defaults write com.apple.WindowManager EnableTopTilingByEdgeDrag -bool false
tilekeys; start; closewin
source $Z/part-gone.sh
source $Z/part-swoop2.sh
crashes; quit; hand state
