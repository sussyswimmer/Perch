section "locked with the keys of macOS, at the very end"
ask " sound awake" 3 sound; echo "  before: $A"; ask " muted " 3 "mute $TP"; echo "  $A"; puppet key ctrl+cmd+q; sleep 4; shot locked; again "really locked: a muted app that is opened anew stays silent" 0 0.003; shot locked-2
