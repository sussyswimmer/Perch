# Temporary: did the bar of the launcher go from Stop to the answer's own buttons, by itself and in time?
import re,sys
s=re.findall(r"([+-][\d.]+) \[([^\]]*)\] ([^>;]*)",sys.argv[1]); e=re.search(r"ended at ([+-][\d.]+)",sys.argv[1])
stop=[float(t) for t,x,n in s if x.startswith("Stop")]; after=[float(t) for t,x,n in s if "Paste Answer" in x and "Copy" in x and "Continue in Chat" in x and "Stop" not in x]
named=[float(t) for t,x,n in s if x.startswith("Stop") and "claude-opus-5-5" in n]
print(int(bool(stop and after and e and stop[0]<after[0]<float(e[1])+1.2 and named)))
