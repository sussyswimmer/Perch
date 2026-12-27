# Writes test layouts. layouts.py KIND PATH
import json, sys, uuid
kind, path = sys.argv[1], sys.argv[2]
LOOK = json.load(open(".github/app-test/zones/proof-base-2/look.json"))
def tile(k, size="compact", path=None, paths=None, label=None):
    t = dict(id=str(uuid.uuid4()).upper(), kind=k, size=size)
    if path: t["path"] = path
    if paths is not None: t["paths"] = paths
    if label: t["label"] = label
    return t
def space(*tiles): return dict(id=str(uuid.uuid4()).upper(), pinned=[], look=dict(LOOK), tiles=list(tiles))
A = "/System/Applications/%s.app"
def apps(*names): return [tile("app", path=A % n) for n in names]
def file(*spaces, **more): return dict(version=1, current=0, displays={}, spaces=list(spaces), **more)
mine = file(space(*apps("Calculator", "Notes"), tile("spacer"), tile("battery"), tile("trash")),
            space(*apps("Maps", "Chess"), tile("digitalClock", "medium"), tile("link", path="http://localhost:8123/", label="Mine")),
            space(tile("date"), *apps("Mail")))
out = mine
if kind == "newer":
    out["version"] = 99; out["spaces"][0]["tiles"].insert(1, tile("teleporter")); out["spaces"][1]["later"] = {"a": 1}; out["future"] = [1, 2]
if kind == "newer2":
    out["version"] = 99; out["spaces"][2]["tiles"].insert(0, tile("teleporter")); out["spaces"][2]["tiles"].insert(1, tile("hologram"))
if kind == "nolook": del out["spaces"][2]["look"]
if kind == "badlook": out["spaces"][2]["look"]["radius"] = "round"
if kind == "newlook": out["spaces"][2]["look"]["palette"] = "aurora"
if kind in ("many", "many1"):
    names = "Calculator,Notes,Maps,Chess,Mail,Calendar,Contacts,Reminders,Photos,Music,TV,Books,Podcasts,Freeform,Clock,Weather,Stocks,Home,FaceTime,Messages,Dictionary,Stickies,TextEdit,Preview,Shortcuts,Siri,News,Photo Booth,Image Capture,Font Book,System Settings,App Store,Voice Memos,Find My,Tips,Passwords".split(",")
    out = file(space(*apps("Calculator")), space(*apps(*names)))
if kind == "wide":
    out = file(space(*[tile(k, "wide") for k in ("monitor", "music", "weather", "events", "topCPU", "listening", "network", "cpu", "timeConverter")] + apps("Calculator")))
import os
HOME = os.path.expanduser("~")
if kind == "ui":
    out = file(space(*apps("Calculator", "Notes", "Chess"), tile("spacer"), tile("digitalClock", "medium"), tile("battery"),
                     tile("appGroup", paths=[A % "Maps", A % "Mail", A % "Music"]), tile("folder", path=HOME + "/Stuff/F0"), tile("folder", path=HOME + "/Stuff/F1"),
                     tile("folder", path=HOME + "/Stuff/F19"), tile("folder", path=HOME + "/Stuff/F300"), tile("folder", path=HOME + "/Stuff/Gone"), tile("downloads"),
                     tile("shelf"), tile("link", path="http://localhost:8123/page"), tile("trash")))
if kind == "two":
    out = file(space(*apps("Calculator", "Notes"), tile("folder", path=HOME + "/Stuff/F19"), tile("trash")), space(*apps("Maps", "Chess"), tile("folder", path=HOME + "/Stuff/F19"), tile("digitalClock", "medium")), space(tile("date"), *apps("Mail")))
if kind == "text":
    out = file(space(*apps("Calculator", "TextEdit"), tile("folder", path=HOME + "/Stuff/F19"), tile("link", path="http://localhost:8123/page"), tile("trash")))
if kind == "many1": out["current"] = 1
json.dump(out, open(path, "w"))
