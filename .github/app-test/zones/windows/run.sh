# app: 0.19.0
# os: macos-26
# minutes: 44
source .github/app-test/zones/windows/common.sh
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool false; defaults write com.apple.WindowManager EnableTopTilingByEdgeDrag -bool false
tilekeys; start; closewin
source $Z/part-spaces.sh
source $Z/part-switchoff.sh
source $Z/part-swoop3.sh
hand state
