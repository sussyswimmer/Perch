# The list of macOS that says which app was asked about the screen, and when.
# show [WHO] | forget WHO... (never asked) | old WHO DAYS (asked that long ago) | rig WHO... (the date the test Mac is set up with)
# rig-N WHO : the same, with N looks since | asked-N WHO : a person who said yes 5 days ago, with N looks since
import sys, os, plistlib, datetime as dt
P = os.path.expanduser("~/Library/Group Containers/group.com.apple.replayd/ScreenCaptureApprovals.plist")
try: d = plistlib.load(open(P, "rb"))
except Exception as e: print("cannot read the list:", e); d = {}
what, who = sys.argv[1], sys.argv[2:]
now = dt.datetime.now(dt.timezone.utc).replace(tzinfo=None)
if what == "show":
    for w in who or sorted(d):
        v = d.get(w); print("  list, " + w + ": " + ("nothing" if v is None else str(v) if not isinstance(v, dict) else ", ".join("%s %s" % (k.replace("kScreenCapture", ""), x) for k, x in sorted(v.items()))))
    sys.exit()
if what == "forget":
    for w in who: d.pop(w, None)
elif what == "old":
    t = now - dt.timedelta(days=float(who[1])); d[who[0]] = {"kScreenCaptureApprovalLastAlerted": t, "kScreenCaptureApprovalLastUsed": t, "kScreenCapturePrivacyHintDate": t, "kScreenCaptureAlertableUsageCount": 1}
elif what == "rig":
    for w in who: d[w] = dt.datetime(2036, 1, 1)
elif what.startswith("rig-") or what.startswith("asked-"):
    kind, n = what.split("-"); far = dt.datetime(2036, 1, 1); t = far if kind == "rig" else now - dt.timedelta(days=5)
    for w in who:
        d[w] = {"kScreenCaptureApprovalLastAlerted": t, "kScreenCaptureApprovalLastUsed": t, "kScreenCapturePrivacyHintDate": far if kind == "rig" else t + dt.timedelta(days=30), "kScreenCaptureAlertableUsageCount": int(n)}
        if kind == "asked": d[w]["kScreenCapturePrivacyHintPolicy"] = 2592000
os.makedirs(os.path.dirname(P), exist_ok=True); plistlib.dump(d, open(P, "wb"))
