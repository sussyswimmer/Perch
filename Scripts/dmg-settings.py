# dmgbuild settings for Perch.dmg. Scripts/make-dmg.sh runs dmgbuild with this file and passes
# the paths in with -D. The icon places come from layout.json, which make-dmg-background writes
# together with the picture, so the picture and the icons always agree.
import json
import os.path

app = defines["app"]
app_name = os.path.basename(app)
with open(defines["layout"]) as f:
    layout = json.load(f)

# LZMA: the smallest image; macOS 10.15 and later open it, and Perch needs 14.4.
format = defines.get("format", "ULMO")
files = [app]
symlinks = {"Applications": "/Applications"}
# No hide_extensions: it writes a Finder info flag onto Perch.app, and codesign --strict then
# rejects the copied app ("Finder information ... detritus"), which the updater must not meet.
icon = defines.get("icon")
background = defines["background"]

show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
# Finder's window bounds include the 28-point title bar.
window_rect = ((200, 140), (layout["width"], layout["height"] + 28))
default_view = "icon-view"
include_icon_view_settings = True
include_list_view_settings = False
show_icon_preview = False
show_item_info = False
arrange_by = None
label_pos = "bottom"
text_size = layout["textSize"]
icon_size = layout["iconSize"]
icon_locations = {
    app_name: (layout["appX"], layout["iconY"]),
    "Applications": (layout["folderX"], layout["iconY"]),
}
