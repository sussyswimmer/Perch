# Temporary: shown.py WORDS ANSWER : 1 when all of the answer is among the words on the screen, whatever stands between them
import sys, unicodedata
bare = lambda s: "".join(c for c in unicodedata.normalize("NFC", s) if not c.isspace() and c not in "*`/")
words, answer = (bare(open(p, encoding="utf-8").read()) for p in sys.argv[1:3])
print(int(len(answer) > 20 and answer in words))
