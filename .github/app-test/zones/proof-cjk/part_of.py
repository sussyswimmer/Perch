# Temporary: part_of.py PART WHOLE LEAST|all : 1 when the first file is a piece of the answer in the second, or all of it
import sys
bare = lambda s: " ".join(s.replace("**", "").replace("```", "").replace(" / ", " ").split())
part, whole, least = open(sys.argv[1], encoding="utf-8").read(), open(sys.argv[2], encoding="utf-8").read(), sys.argv[3]
if least == "all": print(int(part.replace(" / ", "\n").strip() == whole.strip()))
else: print(int(len(part) >= int(least) and bare(part) in bare(whole)))
