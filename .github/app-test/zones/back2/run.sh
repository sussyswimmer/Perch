# app: 3d5b3c3ba4da1e1c03fef46ab00b26f3dc5f1834 63101ad08e30e8ed21defc96dcfcfba5f4c7cc22
# os: macos-26 macos-15
# minutes: 39
# The second one is the version before: it gets only the tries that are new, to see that they tell the two apart.
case "$(git -C src rev-parse HEAD)" in 63101ad*) BEFORE=1 ;; *) BEFORE="" ;; esac
source .github/app-test/zones/back2/proof.sh
