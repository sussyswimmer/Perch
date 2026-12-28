# Temporary: lines.py NUMBERS LAST : how many of the lines 1 to LAST were read off the pictures, how many in a row at most were not, and which.
import re, sys
seen = {int(n) for n in re.findall(r"(?<!\d)\d{1,3}(?!\d)", open(sys.argv[1], encoding="utf-8").read())}; last = int(sys.argv[2]); row = most = 0
lost = [n for n in range(1, last + 1) if n not in seen]
for n in range(1, last + 1): row = 0 if n in seen else row + 1; most = max(most, row)
print(last - len(lost), most, "not read: " + (" ".join(map(str, lost[:40])) or "none"))
