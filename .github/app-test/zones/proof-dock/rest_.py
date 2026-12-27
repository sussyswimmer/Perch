# Temporary: groups and folders to act on.
from pt import *
import displays as ds
DUMMY = APPS + "/Dummy.app"; BIN = "^trash$|^Trash$"
def prepare():
    shutil.rmtree(APPS, ignore_errors=True)
    for n in ("Dummy", "Acorn", "Birch", "Cedar", "Sheets", "Reader", "Late"): mk(n)
    fresh(S + "/F19", ["note %d.txt" % i for i in range(1, 20)]); fresh(S + "/Desk", ["shelf.txt", "plain.txt"])
def full(): return T("appGroup", label="Full", paths=["/System/Applications/%s.app" % n for n in "Mail Maps Music Photos Reminders Stocks Books Podcasts TV".split()])
def one(): return layout(space(app("Calculator"), app("TextEdit"), group("First", *[APPS + "/%s.app" % n for n in ("Dummy", "Acorn", "Birch")]), group("Second", "Chess"), full(), T("folder", path=S + "/F19"), T("activeApps"), T("shelf"), T("trash")))
def names(): return [says(r) for r in cells() if r["w"] > 14 and not r["desc"].startswith("Page ")]
def open_(c, tile_name, wanted, dock=0):
    """Opens a group or a folder and gives the place of one thing in it."""
    c.there(shut(), "no folder is open"); at = tile(tile_name, dock); c.there(at, "the tile %s at %s" % (tile_name, at)); click(at); c.there(wait(pane, 3), "its panel is open"); nap(0.6)
    at = wait(lambda: cell(wanted), 4); c.there(at, "%s in the panel at %s" % (wanted, at)); return at
def alone(c, name="Dummy"): c.there(os.path.exists(APPS + "/%s.app/Contents/Info.plist" % name) and not intrash(name), name + ".app is in its folder and not in the Trash")
def stays(c, name="Dummy"):
    c.right(os.path.exists(APPS + "/%s.app/Contents/Info.plist" % name), name + ".app is still in its folder"); c.right(not intrash(name), name + ".app is not in the Trash")
