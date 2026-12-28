# Temporary: makeears.py SRC ZONE OUTFILE : Perch's own code that takes the sound of an app, with the small program behind it
import sys
s = open(sys.argv[1] + "/Sources/Perch/SoundTools.swift").read()
own = s[:s.index("@MainActor\nfinal class AppVolumes")]
new = "mutes: Bool = true" in own
make = """
func earsRoute(_ object: AudioObjectID, _ level: Float, _ mutes: Bool) -> AppRoute? {
    %s
}
""" % ("AppRoute(objects: [object], output: AudioHW.defaultOutput, level: level, mutes: mutes)" if new else "AppRoute(objects: [object], output: AudioHW.defaultOutput, level: level)")
open(sys.argv[3], "w").write(own + make + open(sys.argv[2] + "/ears.swift").read())
print("ears from", "the new source" if new else "the source of 0.19.0")
