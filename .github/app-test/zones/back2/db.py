# Temporary: writes down each change of what macOS has stored about Perch, with the time.
import sqlite3, sys, time
db = "/Library/Application Support/com.apple.TCC/TCC.db"; last = None; con = None; bad = 0
end = time.time() + 60 * float(sys.argv[1])
while time.time() < end:
    try:
        con = con or sqlite3.connect("file:" + db.replace(" ", "%20") + "?mode=ro", uri=True, timeout=0.2)
        now = con.execute("SELECT service,auth_value,auth_reason,length(csreq),flags FROM access WHERE client='dev.perch.Perch' AND service IN ('kTCCServiceAccessibility','kTCCServicePostEvent','kTCCServiceListenEvent') ORDER BY service").fetchall()
    except Exception as e:
        con = None; bad += 1
        if bad < 5: print("%.4f %s" % (time.time(), e), flush=True)
        time.sleep(0.05); continue
    if now != last:
        print("%.4f %s" % (time.time(), " ".join("%s=%s reason %s sign %s flags %s;" % (r[0][11:], *r[1:]) for r in now) or "no row"), flush=True); last = now
    time.sleep(0.006)
