# Temporary: take.py SRC : the real key logic of the app, so the measuring uses it and not a copy
import sys
s=sys.argv[1]; ring=open(s+'/Sources/Perch/WindowRing.swift').read(); d=open(s+'/Sources/Perch/Dictation.swift').read()
def block(t,a): i=t.index(a); return t[i:t.index('\n}\n',i)+3]
e=block(ring,'enum RingTrigger'); print('import AppKit\nimport Carbon.HIToolbox'); print(e[:e.index('    /// What macOS does when the')]+'}\n'); print(block(d,'extension RingTrigger')); print(block(d,'struct KeyRecord')); print(block(d,'struct HeldKey'))
