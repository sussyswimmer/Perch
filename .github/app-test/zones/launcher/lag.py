# Temporary: how long the launcher needs, after the last key, to show what was typed.
import subprocess, sys, time
t = sys.argv[1]
a = time.time(); subprocess.run(["bin/puppet", "type", t]); b = time.time(); v = ""
while time.time() - b < 6:
    v = subprocess.run(["bin/eye", "field"], capture_output=True, text=True).stdout.rstrip("\n")
    if v == t: break
print("  lag «%s»: %d ms after the last key (typing took %d ms), shows «%s»" % (t, (time.time() - b) * 1000, (b - a) * 1000, v))
