# Temporary: shown.py WORDS ANSWER : 1 when all of the answer is among the words on the screen, whatever stands between them.
# Of a link only its words are on the screen, not its address.
# shown.py WORDS QUESTION pieces : of how many texts the answer is made there
import re, sys, unicodedata
if sys.argv[3:] == ["pieces"]:
    words = open(sys.argv[1], encoding="utf-8").read().split("words: ", 1)[-1].split(" / "); print(len([w for w in words[words.index(sys.argv[2]) + 1:] if w.strip()]) if sys.argv[2] in words else 0); sys.exit()
bare = lambda s: "".join(c for c in unicodedata.normalize("NFC", s) if not c.isspace() and c not in "*`/")
words, answer = (bare(re.sub(r"\[([^\]\n]*)\]\([^)\n]*\)", r"\1", open(p, encoding="utf-8").read())) for p in sys.argv[1:3])
print(int(len(answer) > 20 and answer in words))
