# Temporary: take.py SRC : the keys that can be chosen and when each is down, out of the app's source
import sys
s=open(sys.argv[1]+'/Sources/Perch/WindowRing.swift').read(); i=s.index('enum RingTrigger')
print('import AppKit\nimport Carbon.HIToolbox\nimport CoreAudio\n'+s[i:s.index('    /// What macOS does when the')]+'}\n')
